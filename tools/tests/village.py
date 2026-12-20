"""Karmapore: walk every exit between its eight rooms, and the sides that are closed."""
from collections import deque
from common import check, continue_in, village_key
e = continue_in(village_key(), 4, 76, 72)
S = lambda n, i=0: e.sym[n] - 0x80 + i
def v(n, i=0): return e.ram[S(n, i)]
def poke(n, x, i=0): e.ram[S(n, i)] = x
def run(n, *k):
    for _ in range(n): e.frame(*k)
txt = open("art/rooms.txt").read()
names = ["village", "bar", "temple", "common", "mayor", "store", "cemetery", "square"]
def grid(z):
    t = txt.split(f"[{names[z]}]")[1].split("\n[")[0]
    return [l for l in t.splitlines() if len(l) == 20 and set(l) <= set("#.")]
plug = [1, 0, 0, 2, 1, 0, 0, 2]
def path(z, start, goal):
    g = grid(z)
    def solid(x, y):
        c = x // 4
        if y // 8 in (9, 10) and (plug[z], c) in ((1, 0), (2, 39)): return True
        c = c if c < 20 else 39 - c
        return g[y // 8][c] == "#"
    free = lambda x, y: (x >= 6 or 66 <= y <= 78) and all(not solid(i, j) for i in range(x, x + 6) for j in range(y, y + 16))
    prev = {start: None}; q = deque([start])
    while q:
        p = q.popleft()
        if goal(*p):
            out = []
            while p: out.append(p); p = prev[p]
            return out[::-1]
        for n in ((p[0]+1,p[1]),(p[0]-1,p[1]),(p[0],p[1]+1),(p[0],p[1]-1)):
            if 1 <= n[0] <= 153 and 0 <= n[1] <= 144 and n not in prev and free(*n):
                prev[n] = p; q.append(n)
goals = {"up": lambda x, y: y == 0, "down": lambda x, y: y >= 143, "left": lambda x, y: x < 6 and 68 <= y <= 76, "right": lambda x, y: x >= 152}
def clear_people():
    for i in range(1, 7): poke("fid", 0, i)
def walk(d):
    r0 = v("room"); clear_people(); run(3)
    pts = path(r0 - 4, (v("px"), v("py")), goals[d])
    if not pts: return "no path"
    for t in pts[1:]:
        for _ in range(12):
            if v("room") != r0: return v("room") - 4
            x, y = v("px"), v("py")
            if (x, y) == t: break
            run(1, "right" if x < t[0] else "left" if x > t[0] else "down" if y < t[1] else "up")
    for _ in range(40):
        if v("room") != r0: return v("room") - 4
        run(1, d)
    return f"stuck at {v('px')},{v('py')}"
seen = set(); lens = {}
def look():
    z = v("room") - 4
    if z in seen: return
    seen.add(z); run(6)
    ls = []
    for _ in range(12):
        e.frame(); ls.append(e.frames[-1][0])
    lens[names[z]] = sorted(set(ls))
    e.image(f"shots/v{z}_{names[z]}.png")
look()
route = [("right",1),("right",2),("right",3),("left",2),("down",6),("right",7),("up",3),("down",7),("left",6),("left",5),("left",4),("up",0),
         ("down",4),("right",5),("up",1),("down",5),("right",6),("up",2),("left",1),("left",0)]
for d, want in route:
    a = names[v("room") - 4]
    got = walk(d)
    check(f"{a:8} {d:5} -> {names[want]}", got == want, "" if got == want else got)
    if got != want: break
    look()
check("262 lines in all eight", len(lens) == 8 and all(x == [262] for x in lens.values()), lens)
def push(z, d):
    poke("room", z + 4); clear_people()
    for n, x in (("px", 40 if d == "left" else 110), ("opx", 40 if d == "left" else 110), ("py", 72), ("opy", 72)): poke(n, x)
    run(12); clear_people(); run(150, d)
    check(f"{names[z]}: the closed {d} side holds", v("room") == z + 4, (v("room") - 4, v("px"), v("py")))
for z, d in ((0, "left"), (4, "left"), (7, "right"), (3, "right")):
    if len(seen) == 8: push(z, d)
