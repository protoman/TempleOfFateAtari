"""The dungeon below the ritual room: eight rooms on a grid of four by two, snakes in the combat rooms."""
import collections
from common import check, continue_in, village_key

DIN, RIT, DUN = 20, 24, 25
A, INS, B, WALL, C, SUN, D = 28, 29, 30, 31, 32, 33, 34
key = village_key()
NAMES = {DUN: "dungeon", A: "dungeon_a", INS: "dungeon_insect", B: "dungeon_b", WALL: "dungeon_wall", C: "dungeon_c", SUN: "dungeon_sun", D: "dungeon_d"}
#         up,  down, left, right
GRID = {DUN: (0, WALL, 0, A), A: (0, C, DUN, INS), INS: (0, 0, A, B), B: (0, D, INS, 0),
        WALL: (DUN, 0, 0, C), C: (A, 0, WALL, SUN), SUN: (0, 0, C, D), D: (B, 0, SUN, 0)}


def at(n, inv=(), low=0):
    mem = bytearray(key)
    mem[0x7E06] = n << 4 | low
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
def walk(d, to, frames=150):
    for _ in range(frames):
        e.frame(d)
        if v("room") == to: break
    return v("room")


# ---- the map: every room's art has a way between all its doors, with his whole body clear of the walls
text = open("art/rooms.txt").read()
def art(name): return text.split(f"[{name}]\n")[1].split("\n")[:20]
SPOT = {"up": (77, 8), "down": (77, 134), "left": (9, 72), "right": (144, 72)}
def open_doors(room):
    g = GRID[room]
    return [d for d, to in zip(("up", "down", "left", "right"), g) if to]
for room, name in NAMES.items():
    rows = art(name)
    def wall(x, y):
        x = x if x < 80 else 159 - x
        return rows[y // 8][x // 4] == "#"
    def safe(px, py):
        return 9 <= px <= 144 and 8 <= py <= 134 and not any(wall(px + dx, py + dy) for dx in (0, 3, 4, 7) for dy in (0, 8, 15))
    ds = open_doors(room)
    start = SPOT[ds[0]]
    seen, todo = {start}, collections.deque([start])
    while todo:
        q = todo.popleft()
        for n in ((q[0]+1, q[1]), (q[0]-1, q[1]), (q[0], q[1]+1), (q[0], q[1]-1)):
            if n not in seen and safe(*n): seen.add(n); todo.append(n)
    check(f"{name}: the doors {ds} are all reachable from each other", all(SPOT[d] in seen for d in ds), [d for d in ds if SPOT[d] not in seen])

# ---- every door goes where the map says
DOOR = {"up": (77, 22), "down": (77, 136), "left": (16, 72), "right": (138, 72)}
DOOR_SUN = {"up": (77, 10), "down": (77, 136), "left": (10, 72), "right": (141, 72)}      # (the window is in the middle: the doors are reached around it)
for room in NAMES:
    for d, to in zip(("up", "down", "left", "right"), GRID[room]):
        arrive(at(7), room, *(DOOR_SUN if room == SUN else DOOR)[d])
        got = walk(d, to) if to else walk(d, -1, 40)
        check(f"{NAMES[room]} {d}: {NAMES.get(to, 'no way')}", got == (to or room), (got, v("px"), v("py")))

# ---- the snake is in the room when he comes in, on its way down, and not at the top where he comes in by the door
for room, top in ((A, 0), (C, 56)):
    arrive(at(7), room, 77, 72 if room == A else 40)
    poke("snakeX", 0); e.run(3)
    check(f"{NAMES[room]}: the snake is already there, from y {top} on", v("snakeX") > 0 and top <= v("snakeY") < 150 and v("fid", 7) & 0x1E == 30, (v("snakeX"), v("snakeY"), v("fid", 7)))

# ---- a snake in each combat room, and the third bite is GAME OVER, back at the foot of the ladder
for room in (A, B, C, D):
    arrive(at(7), room, 77, 72)
    seen = 0
    for _ in range(600):
        e.frame()
        poke("hp", 0)
        seen += v("fid", 7) & 0x1E == 30
    check(f"{NAMES[room]}: a snake comes down the room", seen > 100, seen)
arrive(at(7), A, 77, 72)
for _ in range(900):
    if v("snakeY") < 150 and v("snakeX"): place(v("snakeX") + 24, v("snakeY"))
    e.frame()
    if v("hp") >> 6: break
check("... and he can be bitten", v("hp") >> 6 == 1, (hex(v("hp")), v("snakeX"), v("snakeY")))
poke("hp", 0xC0 | 55)               # (as a third bite leaves it: he cannot be bitten again at once)
for _ in range(200):
    e.frame()
    if e.bank == 5: break
check("the third bite is GAME OVER", e.bank == 5, e.bank)
e.run(40); e.run(5, "fire"); e.run(40)
check("... back at the foot of the ladder, the idol kept", (v("room"), v("px"), v("py"), v("hp"), v("prog")) == (DUN, 32, 72, 0, 7), (v("room"), v("px"), v("py"), hex(v("hp")), v("prog")))

# ---- the picture takes the same time as any other
def frames_262(name, spots):
    a = e.sym["grace"] - 0x80 + 1
    for i in range(a, 0x78): e.ram[i] = 0xA7
    lens = collections.Counter()
    for i in range(160):
        if i % 20 == 0: place(*spots[i // 20 % len(spots)])
        poke("hp", 1)
        e.frame(("up", "down", "left", "right")[i // 7 % 4])
        lens[e.frames[-1][0]] += 1
    check(f"{name}: 262 lines", set(lens) == {262}, dict(lens))
    low = next((i for i in range(a, 0x80) if e.ram[i] != 0xA7), 0x80)
    check(f"{name}: the stack never reached the variables", low > a, f"{low - a} bytes to spare")
for room in (DUN, A, INS, B, D, WALL, SUN):
    arrive(at(7), room, 120, 40)
    frames_262(NAMES[room], [(20, 20), (120, 60), (120, 100), (20, 120)])

# ---- rooms B and D have a rat in them when he comes in, which goes after him over the floor and never through a wall
for room in (B, D):
    rows = art(NAMES[room])
    def in_wall(x, y):
        x = x if x < 80 else 159 - x
        return rows[y // 8][x // 4] == "#"
    for n, (start, x, y) in enumerate((((20, 72), 80, 110), ((77, 134), 144, 110), ((9, 72), 30, 90), ((77, 8), 76, 30), ((77, 134), 144, 110), ((77, 134), 144, 110), ((77, 134), 144, 110)) ):
        arrive(at(7), room, *start)
        poke("snakeX", 0); poke("hp", 0); e.run(2 + n)       # (the test puts him in after the room was set up: let the rat choose again)
        check(f"{NAMES[room]}: the rat is there when he comes in", v("snakeY") < 150 and v("snakeX") > 0, (v("snakeX"), v("snakeY")))
        place(x, y)
        bitten, inside, worst = False, 0, 0   # (the centre of the rat on a wall pixel for a frame or two: it was flush against it)
        for i in range(1500):
            e.frame()
            if v("hp") >> 6: bitten = True; break
            place(x, y)
            cx, cy = v("snakeX") + 25 + 4, v("snakeY") + 2 + 4
            inside += in_wall(cx, cy)
        check(f"{NAMES[room]}: ... it comes to him at {(x, y)}, and never through a wall", bitten and inside <= 2, (bitten, inside, v("snakeX"), v("snakeY")))
arrive(at(7, [2]), B, 80, 110)
e.run(30)
e.image("shots/dun_rat.png")

# ---- the wall room: the whip breaks the vault's two walls, one hit each, and the clock is inside
def fire(x, y, d):
    place(x, y); e.run(3, d); place(x, y)
    e.run(6, "fire")
    for _ in range(50):
        e.frame()
arrive(at(7, [2]), WALL, 20, 72)
e.run(5)
clock = [i for i in range(1, 8) if v("fid", i) & 0x1f == 29]
check("the wall room: a clock in the vault, both walls up", len(clock) == 1 and v("gate") == 0, (clock, v("gate")))
e.image("shots/dun_wall0.png")
fire(30, 76, "right")
check("... a whip hit breaks the outer wall", v("gate") == 1, v("gate"))
e.image("shots/dun_wall1.png")
place(40, 76); e.run(3, "right"); place(40, 76); e.run(30, "right")
check("... which he can walk up to", v("px") > 40, v("px"))
fire(44, 76, "right")
check("... and the inner one", v("gate") == 2, v("gate"))
e.image("shots/dun_wall2.png")
check("... the clock is not his yet", v("prog") == 7)
place(52, 76)
for _ in range(80):
    e.frame("right")
    if v("prog") == 8: break
check("... he walks in and takes it: progress 8 plus the hour", 8 <= v("prog") <= 14 and v("px") > 60, (v("prog"), v("px")))
for _ in range(400):
    e.frame()
    if not v("saveStep"): break
e.run(100); e.run(5, "fire"); e.run(20)
check("... saved, and it is gone from the floor", not [i for i in range(1, 8) if v("fid", i) & 0x1f == 29])
arrive(at(8), WALL, 20, 72)
e.run(5)
check("coming back with it: no clock", not [i for i in range(1, 8) if v("fid", i) & 0x1f == 29])
arrive(at(12), WALL, 81, 60); e.run(5)
check("coming back with the clock, even to where he saved it, inside the vault: the walls are gone", v("gate") == 2, v("gate"))
place(81, 76); e.run(60, "left")
check("... and he walks about in it, free", v("px") < 30, v("px"))
for y in (60, 90, 100):
    arrive(at(7, [2]), WALL, 76, y); e.run(5)
    fire(76, y, "left"); fire(76, y, "right")
    check(f"from inside the vault, at line {y}: both walls break, either way he faces", v("gate") == 2, (v("gate"), y))
arrive(at(7, [2]), WALL, 130, 76)
fire(125, 76, "left")
check("the right wall breaks as well, from the other side", v("gate") == 1, v("gate"))
arrive(at(7), WALL, 30, 76)
fire(30, 76, "right")
check("without the whip, no", v("gate") == 0, v("gate"))
arrive(at(7, [2]), WALL, 30, 30)
fire(30, 30, "right")
check("a whip against the room's own wall breaks nothing", v("gate") == 0, v("gate"))

# ---- the sun room: the sun crosses the top, the clock in the corner shows the hour, and a tile lights at the hour he has
def slot(i): return v("fid", i) & 0x5f, v("fx", i) + 24, v("fr", i)
def sun(t, prog=7, x=77, y=100):
    arrive(at(prog), SUN, x, y); e.run(1)
    poke("prog", prog)                               # (coming in picks the hour: it is set again, after that)
    poke("stones", t); poke("frame", 1); e.run(3)
sun(0)
check("the sun room: at dawn the sun is behind the sill", v("snakeY") + 2 == 72 and v("fid", 7) == 30 and v("fid", 6) == 0, (v("snakeY"), v("fid", 7), v("fid", 6)))
tops = []
for t in (0, 20, 40, 55, 70, 90, 111):
    sun(t); tops.append((v("snakeY") + 2, v("snakeX") + 24))
check("... it climbs to the top of the window at noon (all of it above the sill) and goes down again", tops[3][0] == 45 and tops[3][0] + 12 <= 71 and tops[0][0] == 72 == tops[-1][0] and tops[1][0] < tops[0][0] and tops[5][0] > tops[3][0], tops)
check("... moving to the right all the time", all(tops[i][1] < tops[i + 1][1] for i in range(len(tops) - 1)), tops)
check("... and stays over the sill, in sight of the window", all(26 <= x and x + 16 <= 140 for _, x in tops), tops)
sun(130)
check("at night there is nothing in the window, and the clock's hand is down", v("fid", 7) == 0 and v("snakePose") == 8, (v("fid", 7), v("snakePose")))
sun(111 + 1)
check("... from the end of the day", v("fid", 7) == 0)
for h in range(7):
    sun(h * 16 + 4)
    assert v("snakePose") == h, (h, v("snakePose"))
check("the clock (the HUD's) has a hand for each of the seven hours", True)
sun(150); sun(159)
sun(0)
poke("stones", 159); e.run(40)
check("the night ends: a new day", v("stones") < 5 or v("fid", 7) == 30, v("stones"))
sun(3 * 16 + 2)
check("no tile is lit without the clock", slot(2)[0] == 0)
for h, want in ((0, (50, 14)), (1, (126, 14)), (2, (50, 16)), (3, (126, 16)), (4, (50, 14)), (5, (126, 14)), (6, (50, 16))):
    sun(h * 16 + 2, 8 + h)
    check(f"clock at hour {h}: the tile is combat room {'ABCD'[h & 3]}'s", slot(2) == (0x40 | 22, ) + want, slot(2))
sun(3 * 16 + 9, 8 + 3)
check("... for a few seconds only", slot(2)[0] == 0, slot(2))
sun(2 * 16 + 2, 8 + 3)
check("... and not in the hour before", slot(2)[0] == 0, slot(2))
sun(130, 8 + 3)
check("... nor at night", slot(2)[0] == 0, slot(2))
sun(0 * 16 + 2, 8 + 3, 77, 100)
e.image("shots/dun_sun.png")
# coming in picks another hour
hours = set()
for k in range(12):
    arrive(at(8 + 3), SUN, 77, 100); e.run(5 + 7 * k)     # (a different moment each time, and the first moment in the room again)
    poke("snakeY", 0); poke("prog", 8 + 3); e.run(1)
    hours.add(v("prog"))
    assert 8 <= v("prog") <= 14 and v("prog") != 11, v("prog")
check("coming into the sun room with the clock: another hour to wait for, each time, and not the same", len(hours) > 2 and 11 not in hours, sorted(hours))
now = v("prog"); e.run(30)
check("... only once, not every frame", v("prog") == now)
arrive(at(7), SUN, 77, 100); e.run(8)
check("... and not before he has the clock from the wall room", v("prog") == 7)
sun(3 * 16 + 2, 8 + 3)
check("the clock on the floor shows the hour: noon is id 29", v("fid", 1) == 29, v("fid", 1))
sun(0 * 16 + 2, 8 + 3)
check("... dawn is id 23", v("fid", 1) == 23, v("fid", 1))
sun(130, 8 + 3)
check("... and at night it is dim", v("fid", 1) == 0x40 | 29, v("fid", 1))

# ---- the rat's four places are in the open, in both rooms that have one
for room in (B, D):
    rows = art("dungeon_b" if room == B else "dungeon_d")
    for k, (rx, ry) in enumerate(((51, 38), (5, 86), (107, 86), (107, 120))):
        x0, y0 = rx + 25, ry + 2                      # the sprite's left and top line
        hit = [(x, y) for x in range(x0, x0 + 8) for y in range(y0, y0 + 8) if rows[y // 8][x // 8] == "#"]
        check(f"the rat's place {k} in room {'B' if room == B else 'D'} is clear of the walls", not hit, hit[:2])

# ---- the wall room's state must not leak into the pictures of other rooms (once, the room right of the sun room came out as garbage)
from PIL import Image
import os
def shot_d():                                        # (D's walls only: what the sprites and the HUD do does not matter here)
    place(80, 100); e.run(4); e.image("shots/_leak.png")
    im = Image.open("shots/_leak.png").convert("RGB")
    wallc = im.getpixel((100, 5))
    return [im.getpixel((x, y)) == wallc for y in range(0, 330, 2) for x in range(0, 640, 2)]
arrive(at(7), D, 80, 100); clean = shot_d()
arrive(at(12), WALL, 81, 76); e.run(5)
check("the wall room has its walls gone (gate 2)", v("gate") == 2, v("gate"))
for room, x in ((C, 1), (SUN, 1), (D, 1)):      # (out by the right door of each: the gate stays as the wall room left it)
    place(*( (141, 72) if room != C else (141, 72) ))
    if x: walk("right", room, 60)
check("... and in room D, after C and the sun room, it is still left over", (v("room"), v("gate")) == (D, 2), (v("room"), v("gate")))
leaked = shot_d()
check("... yet room D looks as it does with none", leaked == clean, v("room"))
os.remove("shots/_leak.png")
