"""Below the dinner room: the bells and the camera, the dark gallery, the idol and the ladder."""
import collections
from common import check, continue_in, village_key

DIN, BELL, GAL, RIT, DUN, LIB, HALL = 20, 22, 23, 24, 25, 26, 27
key = village_key()


def at(n, inv=()):
    mem = bytearray(key)
    mem[0x7E06] = n << 4
    for i, item in enumerate(inv):
        mem[0x7E08 + i] = item
        mem[0x7E10 + 4 * (item - 1):0x7E14 + 4 * (item - 1)] = bytes((item, 0xFE, 0, 0))
    return mem


def arrive(mem, room, x=20, y=72):
    global e
    e = continue_in(mem, room, x, y)
    e.run(10)


def v(n, i=0): return e.ram[e.sym[n] - 0x80 + i]
def poke(n, x, i=0): e.ram[e.sym[n] - 0x80 + i] = x
def place(x, y):
    for n, a in (("px", x), ("opx", x), ("py", y), ("opy", y)): poke(n, a)
def objects(): return [(v("fid", i) & 0x1f, v("fx", i) + 24, v("fr", i)) for i in range(1, 8) if v("fid", i)]
def count(k): return sum(o[0] == k for o in objects())
def carried(): return [v("inv", i) & 15 for i in range(v("nInv"))]
def saved(): return e.key.mem[0x7E06] >> 4
def settle():
    for _ in range(400):
        e.frame()
        if not v("saveStep"): break
    e.run(100)
def walk(d, to, frames=150):
    for _ in range(frames):
        e.frame(d)
        if v("room") == to: break
    return v("room")
def frames_262(name, spots, dirs=("up", "down", "left", "right")):
    a = e.sym["grace"] - 0x80 + 1
    for i in range(a, 0x78): e.ram[i] = 0xA7
    lens = collections.Counter()
    for i in range(160):
        if i % 20 == 0: place(*spots[i // 20 % len(spots)])
        poke("hp", 1)
        e.frame(dirs[i // 7 % len(dirs)])
        lens[e.frames[-1][0]] += 1
    check(f"{name}: 262 lines", set(lens) == {262}, dict(lens))
    low = next((i for i in range(a, 0x80) if e.ram[i] != 0xA7), 0x80)
    check(f"{name}: the stack never reached the variables", low > a, f"{low - a} bytes to spare")


# ---- the bells
SPOTS = [(32, 20), (120, 36), (32, 108), (120, 124)]
def tune(seed=None):
    a = 1 * 0x1000 + (e.sym["Tunes"] & 0xfff) + 2 * ((v("seed") if seed is None else seed) & 15)
    return [e.rom[a] >> 2 * i & 3 for i in range(4)] + [e.rom[a + 1] & 3]
def listen():
    """wait for the room to finish playing; the bells that lit, in order"""
    heard, last = [], None
    for _ in range(200):            # a bell he rang himself may still be lit
        if not any(v("fid", i) & 0x40 for i in range(1, 8)): break
        e.frame()
    for _ in range(900):
        e.frame()
        lit = [v("fid", i) & 0x1f for i in range(1, 8) if v("fid", i) & 0x40 and 11 <= v("fid", i) & 0x1f <= 14]
        now = lit[0] - 11 if lit else None
        if now is not None and now != last: heard.append(now)
        last = now
        if not v("stones") & 0x80 and not lit: break
    return heard
def ring(b):
    place(76, 64); e.run(16)
    place(*SPOTS[b]); e.run(5)
    place(76, 64); e.run(30)

arrive(at(3), BELL, 76, 64)
check("four bells, no camera yet", sorted(o[0] for o in objects()) == [11, 12, 13, 14], objects())
e.image("shots/bells.png")
poke("stones", 0x80); poke("mk", 60, 3)     # from the top
for i in range(1, 8): poke("fid", v("fid", i) & 0xbf, i)
t = tune()
runs = [tune(i) for i in range(16)]
check("no tune has the same bell three times in a row", not any(r[i] == r[i+1] == r[i+2] for r in runs for i in range(3)), runs)
check("the room plays three notes", listen() == t[:3], t)
ring(t[0]); ring((t[1] + 1) % 4)
check("a wrong bell costs a heart", v("hp") >> 6 == 1, hex(v("hp")))
check("... and the round is played again", listen() == t[:3])
for b in t[:3]: ring(b)
check("three right: four notes next", listen() == t[:4], (t, hex(v("stones"))))
poke("face", v("face") | 1); e.run(3)
check("the flute asks for it again", v("stones") & 0x80 and listen() == t[:4])
for b in t[:4]: ring(b)
check("four right: five notes", listen() == t[:5], (t, hex(v("stones"))))
check("not done until the last one", v("prog") == 3)
for b in t[:4]: ring(b)
place(76, 30); e.run(16)
place(*SPOTS[t[4]]); e.run(5); place(20, 72)
check("five right: progress 4", v("prog") == 4)
settle()
check("... saved", saved() == 4)
check("... and there is the camera", count(3) == 1, objects())
place(74, 9 * 8 - 6); e.run(8)
check("... to take", carried() == [3], (carried(), objects()))

arrive(at(4), BELL, 20, 72)
check("coming back without the camera: it is on the floor", count(3) == 1, objects())
arrive(at(4, [3]), BELL, 20, 72)
check("coming back with it: it is not", count(3) == 0 and carried() == [3], objects())
arrive(at(3), BELL, 76, 64)
listen(); poke("hp", 0x80); ring((tune()[0] + 1) % 4)
for _ in range(160):
    e.frame()
    if e.bank == 5: break
check("the third wrong bell is GAME OVER", e.bank == 5, e.bank)
e.run(40); e.run(5, "fire"); e.run(40)
check("... back at the jungle door, progress kept", (v("room"), v("hp"), v("prog")) == (19, 0, 3), (v("room"), hex(v("hp")), v("prog")))
arrive(at(3), BELL, 76, 64)
frames_262("bells", [(76, 64), (20, 100), (140, 70), (77, 30)])

# ---- the dark gallery
def brightness():
    e.frame(); f = e.frame()
    return f[1]
def use():
    e.run(6, "fire"); e.run(6)
arrive(at(5, [3]), GAL, 77, 8)
dark = brightness()
e.image("shots/gallery_dark.png")
check("five shots of film", v("stones") == 31, v("stones"))
use()
check("the camera flashes", v("mk", 3) > 0 and v("stones") == 15, (v("mk", 3), v("stones")))
lit = brightness()
check("... and the room is lit", lit != dark)
e.image("shots/gallery_flash.png")
e.run(60)
check("... for a moment", v("mk", 3) == 0)
for _ in range(4):
    use(); e.run(60)
check("five flashes and the film is out", v("stones") == 0)
use()
check("... no more", v("mk", 3) == 0)
for x, y, what in ((37, 22, "the first pits"), (41, 38, "a block in the way"), (17, 70, "the second, left"), (134, 70, "the second, right"), (37, 110, "the third")):
    poke("hp", 0); place(x, y); e.run(5)
    check(f"{what}: a heart, and back to the door", v("hp") >> 6 == 1 and (v("px"), v("py")) == (77, 8), (hex(v("hp")), v("px"), v("py")))
poke("hp", 0); e.run(5)

# a way across on foot, found on the map (with his whole body clear of every pit), then walked
rows_ = open("art/rooms.txt").read().split("[gallery]\n")[1].split("\n")[:20]
def pit(x, y):
    x = x if x < 80 else 159 - x
    return rows_[y // 8][x // 4] == "p"
def safe(px, py):
    # his whole body (8 x 16) is clear of every pit, not just his feet: that is what the player sees
    return 9 <= px <= 144 and 8 <= py <= 134 and not any(pit(px + dx, py + dy) for dx in (0, 3, 4, 7) for dy in (0, 8, 15))
prev, todo = {(77, 8): None}, collections.deque([(77, 8)])
end = None
while todo:
    q = todo.popleft()
    if q[1] >= 133: end = q; break
    for n in ((q[0]+1, q[1]), (q[0]-1, q[1]), (q[0], q[1]+1), (q[0], q[1]-1)):
        if n not in prev and safe(*n): prev[n] = q; todo.append(n)
check("there is a way across", end is not None)
path = []
while end: path.append(end); end = prev[end]
path.reverse()
turns = [path[i] for i in range(1, len(path) - 1) if (path[i-1][0] == path[i][0]) != (path[i][0] == path[i+1][0])] + [path[-1]]
for tx, ty in turns:
    for _ in range(300):
        dx, dy = tx - v("px"), ty - v("py")
        if (abs(dx) <= 1 and abs(dy) <= 1) or v("hp") >> 6 or v("prog") == 6: break
        e.frame(("right" if dx > 0 else "left") if abs(dx) > abs(dy) else ("down" if dy > 0 else "up"))
check("... and he can walk it", v("hp") >> 6 == 0 and v("py") >= 130, (v("px"), v("py"), hex(v("hp"))))
e.run(6)
check("across: progress 6", v("prog") == 6)
settle()
check("... saved", saved() == 6)
place(20, 136); e.run(4); place(77, 136); e.run(6)
check("on to the ritual room", walk("down", RIT, 120) == RIT, (v("room"), v("px"), v("py")))
e.run(20)
check("and back up to the gallery", walk("up", GAL, 120) == GAL, (v("room"), v("px"), v("py")))
arrive(at(5), GAL, 77, 8)
poke("hp", 0x80); place(37, 22)
for _ in range(160):
    e.frame()
    if e.bank == 5: break
check("the third fall is GAME OVER", e.bank == 5, e.bank)
arrive(at(5, [3]), GAL, 77, 8)
frames_262("gallery", [(14, 10), (14, 46), (77, 48), (14, 120)], ("left", "right"))

# ---- the loop: every door goes where the map says
def door(room, prog, d, to, inv=()):
    spot = {"up": (77, 22), "down": (77, 136), "left": (16, 72), "right": (138, 72)}[d]
    arrive(at(prog, inv), room, 30, 24 if d != "down" else 120)
    poke("hp", 0); place(*spot); e.run(2)
    return walk(d, to, 160)
for name, room, d, to in (("dinner right: library", DIN, "right", LIB), ("library left: dinner", LIB, "left", DIN),
                          ("library down: bells", LIB, "down", BELL), ("bells up: library", BELL, "up", LIB),
                          ("bells left: hall", BELL, "left", HALL), ("hall right: bells", HALL, "right", BELL),
                          ("dinner down: hall", DIN, "down", HALL), ("hall up: dinner", HALL, "up", DIN),
                          ("hall down: gallery", HALL, "down", GAL), ("gallery up: hall", GAL, "up", HALL)):
    got = door(room, 6, d, to)
    check(name, got == to, (got, v("px"), v("py"), v("gate")))
for name, room, d in (("dinner has no left door", DIN, "left"), ("the library has no right door", LIB, "right"),
                      ("the bells have no right door", BELL, "right"), ("the hall has no left door", HALL, "left")):
    check(name, door(room, 6, d, -1) == room, (v("room"), v("px"), v("py")))
check("the way to the gallery is shut until the statues are done", door(HALL, 4, "down", GAL) == HALL)
check("the dinner room's side door is shut until the key", door(DIN, 2, "right", LIB) == DIN)

# ---- the hall of idols
ROWS_ = [4, 6, 15, 13]
AT = [(28, 26), (118, 42), (118, 114), (28, 98)]
DONE = [18, 17, 17, 18]
def facing():
    return [next(o[0] for o in objects() if o[2] == r) for r in ROWS_]
def touch(i):
    place(56, 40 if i < 2 else 120); e.run(5)
    place(*AT[i]); e.run(5)
    place(56, 40 if i < 2 else 120); e.run(5)
arrive(at(3), HALL, 56, 40)
e.image("shots/hall.png")
f0 = facing()
check("four statues, not all looking at the altar", sorted(o[2] for o in objects()) == sorted(ROWS_) and f0 != DONE, f0)
touch(0)
check("before the bells have rung they do not move", facing() == f0, (f0, facing()))
arrive(at(4), HALL, 56, 40)
f0 = facing(); touch(1)
check("touching one turns it and the next", [a != b for a, b in zip(f0, facing())] == [False, True, True, False], (f0, facing()))
touch(1)
check("... and again turns them back", facing() == f0)
import itertools
wrong = [a != b for a, b in zip(facing(), DONE)]
def flips(ts):
    s_ = [False] * 4
    for t_ in ts: s_[t_] ^= True; s_[(t_ + 1) % 4] ^= True
    return s_
sol = next(c for n_ in range(1, 4) for c in itertools.combinations(range(4), n_) if flips(c) == wrong)
for i in sol: touch(i)
check("all looking at the altar: progress 5", v("prog") == 5 and facing() == DONE, (sol, facing(), v("prog")))
settle()
check("... saved", saved() == 5)
check("... and the way down is open", v("gate") == 1)
touch(0)
check("... and they stay put", facing() == DONE)
arrive(at(4), HALL, 56, 40)
frames_262("hall", [(56, 40), (20, 120), (130, 60), (77, 24)])

# ---- the library
SH = [(32, 3), (120, 7), (32, 8), (120, 12), (32, 16), (120, 17)]
def behind(i):
    return e.rom[1 * 0x1000 + (e.sym["ShelfLay"] & 0xfff) + (v("seed") & 7) + i]
def search(i):
    x_, r_ = SH[i]
    place(x_ - 4, r_ * 8 - 4); e.run(5)
    place(76, 72); e.run(5)
    return next((o[0] for o in objects() if o[2] == r_), None)
arrive(at(3), LIB, 76, 72)
e.image("shots/library.png")
check("six shelves and no revolver to be seen", count(19) == 6 and count(4) == 0, objects())
lay = [behind(i) for i in range(6)]
check("two snakes, one revolver", sorted(lay) == [0, 0, 0, 1, 1, 2], lay)
i = lay.index(0)
check("an empty shelf", search(i) is None and v("hp") >> 6 == 0, objects())
i = lay.index(1)
check("a shelf with a snake", search(i) == 10 and v("hp") >> 6 == 1, (objects(), hex(v("hp"))))
i = lay.index(2)
x_, r_ = SH[i]
place(x_ - 4, r_ * 8 - 4); e.run(5)
check("the revolver", any(o[0] == 4 for o in objects()) or 4 in carried(), objects())
place(76, 72); e.run(6)
place(x_ - 4, r_ * 8 - 4); e.run(8)
check("... to take", carried() == [4], (carried(), objects()))
arrive(at(3, [4]), LIB, 76, 72)
i = [behind(k) for k in range(6)].index(2)
check("with the revolver already, that shelf is empty", search(i) is None and carried() == [4], objects())
arrive(at(3), LIB, 76, 72)
frames_262("library", [(76, 72), (20, 130), (138, 40), (76, 10)])

# ---- the idol and the ladder
arrive(at(6), RIT, 20, 20)
place(77, 30); e.run(3)
for _ in range(80):
    e.frame("down")
    if e.bank == 5 or v("prog") == 7: break
check("without the whip the altar says so, and does not give the idol", e.bank == 5 and v("prog") == 6, (e.bank, v("prog")))
e.run(40); e.run(5, "fire"); e.run(40)
check("... and he is moved off it", v("room") == RIT and v("py") < 40 and v("prog") == 6, (v("room"), v("py"), v("prog")))
for _ in range(80):
    e.frame("down")
    if e.bank == 5: break
check("... every time he comes back", e.bank == 5)
arrive(at(6, [2]), RIT, 20, 20)
check("the idol is on its altar", objects() == [(15, 76, 7)], objects())
check("the altar is whole", v("gate") == 0)
e.image("shots/ritual.png")
place(77, 30); e.run(3)
for _ in range(60):
    e.frame("down")
    if v("prog") == 7: break
check("walking up to it takes it: progress 7", v("prog") == 7, (v("px"), v("py")))
place(20, 120)
settle()
check("... saved", saved() == 7)
check("... the idol is gone and there is a ladder", sorted(objects()) == [(16, 76, 9), (16, 76, 10), (16, 76, 11)], objects())
e.image("shots/ladder.png")
place(77, 30); e.run(3)
check("down the ladder", walk("down", DUN, 120) == DUN, (v("room"), v("px"), v("py")))
e.run(20)
check("... into the dungeon, beside it", v("room") == DUN and v("px") == 32 and abs(v("py") - 72) < 3 and count(16) == 3, (v("room"), v("px"), v("py"), objects()))
e.run(40)
check("... and he stays there", v("room") == DUN)
place(77, 110); e.run(3)
check("and up again", walk("up", RIT, 120) == RIT, (v("room"), v("px"), v("py")))
e.run(40)
check("... beside it, in the ritual room", v("room") == RIT and v("px") == 32 and abs(v("py") - 72) < 3, (v("room"), v("px"), v("py")))
arrive(at(7), RIT, 20, 20)
check("another day: the ladder is still there", count(16) == 3 and count(15) == 0, objects())
frames_262("ritual", [(20, 20), (32, 72), (140, 130), (20, 130)], ("left", "right"))
arrive(at(7), DUN, 20, 20)
frames_262("dungeon", [(20, 20), (32, 72), (140, 130), (20, 130)], ("left", "right"))

# ---- the way back is shut once the idol is taken
arrive(at(6), DIN, 77, 12)
check("before the idol the door to the forest is open", walk("up", 19, 80) == 19, v("room"))
arrive(at(7), DIN, 77, 12)
e.run(3)
check("after the idol it is shut for good", walk("up", 19, 80) == DIN and v("py") > 4, (v("room"), v("py")))
e.image("shots/dinner_shut.png")
check("... the other doors are not", v("gate") == 1)
arrive(at(7), HALL, 77, 40)
poke("hp", 0xC0)
for _ in range(120):
    e.frame()
    if e.bank == 5: break
e.run(40); e.run(5, "fire"); e.run(40)
check("a game over after the idol starts at the foot of the ladder, not at the door", v("room") == DUN and v("prog") == 7 and v("hp") == 0, (v("room"), v("prog"), hex(v("hp"))))
