"""The mine cart: a track that scrolls down a line a frame, walls (a hit loses all three hearts and starts it again), enemy
carts (a heart each) and a shot that kills them. Won after MC_SECONDS."""
import re
from common import check, continue_in, village_key

DIN, RIT, DUN = 20, 24, 25
A, INS, B, WALL, C, SUN, D = 28, 29, 30, 31, 32, 33, 34
MINE = 35
ENEMY, LURKER, CART = 0x44, 0xCA, 0x2C
key = village_key()


def at(n, low=0):
    mem = bytearray(key)
    mem[0x7E06] = n << 4 | low
    return mem


def v(n, i=0): return e.ram[e.sym[n] - 0x80 + i]
def poke(n, x, i=0): e.ram[e.sym[n] - 0x80 + i] = x


def start():
    """Into the mine cart, the way the ladder does it."""
    global e
    e = continue_in(at(7), D, 77, 100)
    e.run(10)
    poke("room", MINE)
    e.run(3)


def immortal(n=1):
    for _ in range(n):
        e.frame(); poke("mpause", 0); poke("mlife", 3)


def ink(color, y0=17):
    """{screen line: (first x, last x)} of one colour in the last frame, from line y0 down."""
    out = {}
    for y, r in enumerate(e.frames[-1][1]):
        xs = [x for x in range(160) if r[x] == color]
        if xs and y >= y0: out[y] = (min(xs), max(xs))
    return out


def clear():
    for k in range(23):
        poke("mE", 0, k)
        poke("mT", v("mT", k) & 0x1F, k)        # (and no row is a lurker's)


# ---- the data: every row of a chunk can be driven through from the one before it, and the enemies ride where it is open
src = open("tools/gen.py").read()
ns = {}
exec(src[src.index("MT_ROWS = "):src.index("def pf(a, b)")], ns)
rows, chunks = ns["MT_ROWS"], ns["MT_CHUNKS"]
lane = [ns["lanes"](a, b) for a, b in rows]       # x; mE holds x - 24 (bit 7: a zig-zagger going left)
OFF = 24


def free(row):
    a, b = rows[row]
    iv = [(4 * a, 160 - 4 * a)] if b >= 20 else [(4 * a, 4 * b), (160 - 4 * b, 160 - 4 * a)]
    return iv


def overlap(r1, r2):
    return any(min(h1, h2) - max(l1, l2) >= 12 for l1, h1 in free(r1) for l2, h2 in free(r2))


bad = []
for i, c in enumerate(chunks):
    ids = [(x & 0x1F) for x in c]
    for a, b in zip(ids, ids[1:] + [0]):
        if not overlap(a, b): bad.append((i, a, b))
    if ids[0] != 0 or ids[-1] != 0: bad.append((i, "does not start and end open"))
check("every row of a chunk opens into the next one, and chunks start and end open", not bad, bad)
bad = [(r, l) for r, l in enumerate(lane) if any(lo < 25 or hi < lo for lo, hi in l)]
check("every row has room for an enemy (at x 25 or more: the kernel's x - 24 is 0 for 'no enemy')", not bad, bad)
foes = [sum(1 for x in c if x & 0x80) for c in chunks]
check("at most one enemy in a chunk, none in the first", foes[0] == 0 and max(foes) <= 1, foes)

# ---- the picture: 262 lines, the track a line a frame, rows come in at the top
start()
check("in the mine cart", v("room") == MINE and e.bank == 3, (v("room"), e.bank))
lines = set()
for _ in range(60):
    e.frame(); lines.add(e.frames[-1][0]); poke("mpause", 0); poke("mlife", 3)
check("every frame is 262 lines", lines == {262}, lines)
poke("ms", 0); poke("mcp", 0)
rows0 = [v("mT", k) for k in range(23)]
e.frame(); poke("mpause", 0); poke("mlife", 3)
check("the track goes down a line a frame", v("ms") == 1, v("ms"))
immortal(7)
check("... and after 8 lines a row comes in at the top", [v("mT", k) for k in range(1, 23)] == rows0[:22], (rows0, [v("mT", k) for k in range(23)]))
def lines_in(n):
    t = 0
    for _ in range(n):
        a = v("ms"); immortal(1); t += (v("ms") - a) % 8
        for k in range(23): poke("mT", 0, k)    # (open all the way: a wall would stop it)
    return t
immortal(1)
slow = lines_in(100)
poke("msec", 88); poke("mfc", 0)
fast = lines_in(100)
check("the track goes a line a frame at first, and 1.6 lines a frame at the end", slow == 100 and 155 <= fast <= 165, (slow, fast))
steps = []
for sec in range(0, 90, 8):
    poke("msec", sec); poke("mfc", 0); poke("macs", 0); immortal(1)
    steps.append(lines_in(64))
check("... and in small steps (the lines gone in 64 frames, every 8 seconds)", all(0 <= b - a <= 12 for a, b in zip(steps, steps[1:])), steps)

# ---- the enemies: where they are drawn, in a row of the middle of the screen, in the first (partly shown) one, and in the last
start(); clear()
wrong = []
for x in range(25, 146, 5):
    for k in (1, 6, 12, 21):
        clear(); poke("mE", x - OFF, k); immortal(2)
        f = ink(ENEMY)
        xs = sorted({lo for y, (lo, hi) in f.items() if y > 17} | {hi for y, (lo, hi) in f.items() if y > 17})
        if not xs or xs[0] < x + 1 or xs[-1] > x + 6 or x + 1 not in xs and x + 6 not in xs: wrong.append((x, k, xs))
check("an enemy is drawn at its x (+1 to +6), wherever it is from 25 to 145, in rows 1, 6, 12 and 21", not wrong, wrong[:4])
wrong = []
for x in (25, 51, 100, 140):
    clear(); poke("ms", 4); poke("mE", x - OFF, 0); immortal(1)
    f = ink(ENEMY)
    xs = {lo for y, (lo, hi) in f.items() if y > 17} | {hi for y, (lo, hi) in f.items() if y > 17}
    if not xs or min(xs) < x + 1 or max(xs) > x + 6: wrong.append((x, sorted(xs)))
check("... the first row, that shows only its last lines, has it in the same place", not wrong, wrong)

# ---- they zig-zag, a pixel every other frame, between the two ends of the open part of their row: the narrow rows (4) and the island's (7)
def flat(row, cart):
    start(); clear(); poke("mx", cart)
    for k in range(23): poke("mT", row, k)
def track(row, n):
    xs = []
    for _ in range(n):
        e.frame(); poke("mpause", 0); poke("mlife", 3)
        for k in range(23): poke("mT", row, k)
        xs.append([v("mE", k) for k in range(23) if v("mE", k)])
    return xs
flat(4, 80)
poke("mE", 66 - OFF, 2)
xs = track(4, 110)
alone = all(len(f) == 1 for f in xs)
x = [(f[0] & 0x7F) + OFF for f in xs]
lo, hi = lane[4][0]
check("a zig-zagger goes a pixel every other frame, to the end of its row, turns, and comes back", alone and x[19] == 76 and max(x) == hi and x[-1] < hi and min(x) >= lo and all(abs(b - a) <= 1 for a, b in zip(x, x[1:])), (alone, x[::10], lo, hi))
check("... and the way it goes is bit 7 of its x: right going up to the end, left coming back", all(f[0] < 128 for f in xs[:60]) and all(f[0] >= 128 for f in xs[80:]), (xs[40], xs[100]))
flat(7, 120)
poke("mE", 30 - OFF, 2)
xs = track(7, 100)
x = [(f[0] & 0x7F) + OFF for f in xs]
lo, hi = lane[7][0]
check("... in a row with an island it zig-zags in its lane, the left one, with the cart in the right one", min(x) == lo and max(x) == hi, (lo, hi, min(x), max(x)))
flat(4, 80)
poke("mE", 66 - OFF, 14); poke("mE", (90 - OFF) | 128, 5)
for _ in range(2):
    e.frame(); poke("mpause", 0); poke("mlife", 3)
f = ink(ENEMY)
xs = sorted({lo for y, (lo, hi) in f.items() if y > 17})
check("... one going left is drawn where its x says, the bit is not part of it", any(abs(x - 91) <= 2 for x in xs) and any(abs(x - 67) <= 2 for x in xs), xs)

# ---- a lurker (bit 7 of its row's id) stays where it is until its row is 9 or more down; then it zig-zags, first to the cart's side
def lurker(row, x, cart):
    start(); clear(); poke("mx", cart)
    for k in range(23): poke("mT", 4, k)
    poke("mT", 4 | 0xC0, row); poke("mE", x - OFF, row)
def foe():
    f = [(k, v("mE", k) & 0x80, (v("mE", k) & 0x7F) + OFF, v("mT", k) >> 7) for k in range(23) if v("mE", k)]
    return f[0] if len(f) == 1 else f
def run(n):
    for _ in range(n):
        e.frame(); poke("mpause", 0); poke("mlife", 3)
        for k in range(23):
            if not v("mE", k): poke("mT", 4, k)
lurker(3, 60, 80); run(6)
check("a lurker far up the screen does not move", foe()[2] == 60 and foe()[3] == 1, foe())
lurker(10, 60, 100); run(1)
check("... near the cart it becomes a zig-zagger, and goes first right, the cart being there", foe()[1] == 0 and foe()[3] == 0, foe())
run(40)
check("... and goes on a pixel every other frame, and does not follow the cart", 78 <= foe()[2] <= 82, foe())
lurker(10, 90, 66); run(1)
check("... or left, the cart being on that side", foe()[1] == 0x80 and foe()[3] == 0, foe())
lurker(10, 90, 66); run(1); poke("mx", 92); run(30)
check("... and a cart that goes to the other side does not turn it", 72 <= foe()[2] <= 78 and foe()[1] == 0x80, foe())

# ---- the shot: from the cart's middle, six lines, four up a frame, gone at the top, and one at a time
start(); clear(); poke("mx", 100)
e.frame("fire"); poke("mpause", 0)
first = v("mshot")
check("fire: a shot above the cart", first != 200 and v("mshx") == 104, (first, v("mshx")))
e.frame("fire"); poke("mpause", 0)
f = ink(CART)
shotrows = [y for y, (lo, hi) in f.items() if (lo, hi) == (103, 104)]
check("... two pixels wide and six lines tall, in the middle of the cart, on the line the cart's top was", len(shotrows) == 6 and shotrows[0] == 17 + first - 1, (shotrows, first))
check("... four lines a frame up", first - v("mshot") == 4, (first, v("mshot")))
e.frame("fire"); e.frame("fire")
check("... the button held does not fire another", v("mshot") != 200, v("mshot"))
for _ in range(60):
    e.frame(); poke("mpause", 0); poke("mlife", 3)
    if v("mshot") == 200: break
check("... it is gone at the top of the screen", v("mshot") == 200, v("mshot"))
e.frame("fire"); e.frame()
e.frame("fire"); e.frame()
check("... and the button, pressed again, fires again", v("mshot") != 200, v("mshot"))

# ---- the shot kills an enemy in its way, and misses one that is not
for foe, hit in ((66, True), (36, False), (96, False)):
    start(); clear(); poke("mx", 63); poke("mE", foe - OFF, 12)
    for _ in range(40):
        e.frame("fire"); poke("mpause", 0); poke("mlife", 3)
        if not v("mE", 12) and not v("mE", 13): break
        for k in (12, 13):
            if v("mE", k): poke("mE", foe - OFF, k)     # (held where it is: it would zig-zag away, and the test is the shot's)
    gone = not any(v("mE", k) for k in range(23))
    check(f"a shot from x 63 {'kills the enemy at ' if hit else 'goes past the enemy at '}{foe}", gone == hit, [v("mE", k) for k in range(23)])

# ---- touching an enemy: a heart, and he is gone; three of them and it starts again
start(); clear(); poke("mx", 66); poke("mE", 66 - OFF, 19)
for i in range(30):
    e.frame(); poke("mpause", 0)
    if v("mlife") < 3: break
check("an enemy at the cart costs a heart, and is gone", v("mlife") == 2 and not any(v("mE", k) for k in range(23)), (v("mlife"), [v("mE", k) for k in range(23)]))
for n in (2, 1):
    poke("mE", 66 - OFF, 19)
    for i in range(30):
        e.frame()
        if v("mlife") < n: break
check("... the third one loses the last, and the game waits a moment", v("mlife") == 0 and v("mpause") > 0, (v("mlife"), v("mpause")))
e.run(100)
check("... then the track starts again with all three hearts, the cart in the middle", (v("mlife"), v("ms"), v("mx"), v("msec")) in [(3, s, 76, 0) for s in range(8)] and v("mpause") == 0, (v("mlife"), v("ms"), v("mx"), v("msec"), v("mpause")))

# ---- a wall: all three at once
start(); clear(); poke("mx", 4)
for i in range(60):
    e.frame()
    if v("mpause"): break
check("a wall loses all three hearts", v("mlife") == 0 and v("mpause") > 0, (v("mlife"), v("mpause")))
e.run(100)
check("... and starts it again", v("mlife") == 3 and v("mx") == 76 and v("msec") == 0, (v("mlife"), v("mx"), v("msec")))

# ---- steering: a pixel and a bit a frame (30% less than a pixel and a half), and the edges
start(); clear(); poke("mx", 76)
for _ in range(10): e.frame("left"); poke("mpause", 0); poke("mlife", 3)
check("left: about 10 pixels in 10 frames", 65 <= v("mx") <= 67, v("mx"))
for _ in range(10): e.frame("right"); poke("mpause", 0); poke("mlife", 3)
check("right: back", 75 <= v("mx") <= 77, v("mx"))

# ---- the time: the bar shortens, and after 90 seconds it is won
start(); clear()
poke("msec", 89); poke("mfc", 58)
for _ in range(3): e.frame()
check("90 seconds won it: a pause with all of it frozen", v("mwon") == 1 and v("mpause") > 0, (v("mwon"), v("mpause")))
for _ in range(200):
    e.frame()
    if e.bank == 5: break
check("... then the message: the bridge is next", e.bank == 5, e.bank)
for _ in range(60): e.frame()
for _ in range(10):
    e.frame("fire"); e.frame()
    if v("room") == 36: break
for _ in range(600):
    e.frame()
    if e.bank == 6: break
check("... which takes you to the bridge, saved there, and it runs", v("room") == 36 and e.key.mem[0x7E03] == 36 and e.bank == 6, (v("room"), e.key.mem[0x7E03], e.bank))

# ---- by the real ladder (not by CONTINUE): the ladder's slot must not stay in `talk`, or winning sends him back to the mine
def by_the_ladder():
    global e
    m = at(8, low=4)                                    # the insect room solved, the ladder in combat room A
    e = continue_in(m, A, 76, 100)
    e.run(8)
    poke("px", 30); poke("opx", 30); poke("py", 72); poke("opy", 72); e.run(8)
    for py in range(96, 150, 2):                        # onto the ladder (x 100: fx + 24)
        poke("px", 100); poke("opx", 100); poke("py", py); poke("opy", py)
        for _ in range(6):
            e.frame()
            if v("room") == MINE: return True
    return False


check("the ladder in combat room A leads to the mine cart", by_the_ladder(), v("room"))
check("... and leaves nothing in `talk`", v("talk") == 0, v("talk"))
e.run(160)
poke("msec", 89); poke("mfc", 58)
seen = []
for i in range(700):
    e.frame(*(("fire",) if i > 100 and i % 40 in (0, 1) else ()))
    if (v("room"), e.bank) not in seen: seen.append((v("room"), e.bank))
    if e.bank == 6: break
check("winning it by the ladder goes on to the bridge, not back to the mine", e.bank == 6 and v("room") == 36 and e.key.mem[0x7E03] == 36, (seen, e.key.mem[0x7E03]))

# ---- RESET leaves it
start(); e.run(70)
for _ in range(5): e.frame("reset")
check("RESET leaves the mini-game for the title", v("room") != MINE or e.bank != 3, (v("room"), e.bank))

# ---- the two kinds of enemy look different: the zig-zagger red (the crab), the one that waits green (the bat), until it wakes
start(); clear()
for k in range(23): poke("mT", 0, k)
poke("mT", 0xC0, 8); poke("mE", 100 - OFF, 8); poke("ms", 3); immortal(1)
poke("mT", 0xC0, 8); poke("mE", 100 - OFF, 8); poke("ms", 3); e.run(1)
bat, crab = ink(LURKER), ink(ENEMY)
check("the one that waits is a bat, green", len(bat) >= 6 and not crab, (sorted(bat)[:3], sorted(crab)[:3]))
xs = sorted({lo for y, (lo, hi) in bat.items()} | {hi for y, (lo, hi) in bat.items()})
check("... and eight pixels wide, from its x", xs[0] == 100 and xs[-1] == 107, xs)
start(); clear()
for k in range(23): poke("mT", 0, k)
poke("mE", 100 - OFF, 8); poke("ms", 3); immortal(1)
poke("mE", 100 - OFF, 8); poke("ms", 3); e.run(1)
bat, crab = ink(LURKER), ink(ENEMY)
check("the zig-zagger is a crab, red", len(crab) >= 6 and not bat, (sorted(bat)[:3], sorted(crab)[:3]))
# ... and once it wakes it goes on being a bat
start(); clear()
for k in range(23): poke("mT", 0, k)
poke("mT", 0xC0 | 4, 10); poke("mE", 70 - OFF, 10); poke("mx", 90); poke("ms", 0)
for _ in range(20):
    e.frame(); poke("mpause", 0); poke("mlife", 3)
    for k in range(23):
        if not v("mE", k) and v("mT", k) == 0: poke("mT", 4, k)
f = [(k, v("mE", k) & 0x80, (v("mE", k) & 0x7F) + OFF, v("mT", k) >> 7) for k in range(23) if v("mE", k)]
f = f[0] if len(f) == 1 else f
bat, crab = ink(LURKER), ink(ENEMY)
check("... and once it wakes and zig-zags it is still a bat", f[3] == 0 and len(bat) >= 6 and not crab, (f, len(bat), len(crab)))

# ---- the joystick: up is 20% faster, down 20% slower, and a chunk-chunk while it is held
def lines_held(n, stick):
    t = 0; seen = []
    for _ in range(n):
        a = v("ms"); e.frame(*([stick] if stick else [])); poke("mpause", 0); poke("mlife", 3)
        t += (v("ms") - a) % 8
        for k in range(23): poke("mT", 0, k)
        if v("sfxT") == 4 and e.audio.get(0x15) == 6: seen.append(v("mrail") & 15)       # (a thump has just begun)
    return t, seen
for msec, (nor, up, dn) in ((0, (100, 120, 80)), (88, (160, 192, 128))):
    out = []
    for stick in (None, "up", "down"):
        start(); clear(); poke("msec", msec); poke("mfc", 0)
        out.append(lines_held(100, stick))
    check(f"at second {msec}: 100 frames go {nor} lines, up {up}, down {dn}", abs(out[0][0] - nor) <= 3 and abs(out[1][0] - up) <= 3 and abs(out[2][0] - dn) <= 3, [o[0] for o in out])
    if msec == 0:
        check("... and the chunk-chunk is only with the joystick up or down", not out[0][1] and out[1][1] and out[2][1], [len(o[1]) for o in out])
        seen = sorted(set(out[1][1]))
        check("... two thumps in 16 frames, 5 apart", seen == [0, 5], seen)
