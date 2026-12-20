"""The rope bridge: a pack runs along it from the left, the power is filled by mashing the fire button and cuts the ropes the faster
the more of it there is. Cut before the pack gets there and the bridge falls (won), else the room starts again."""
from common import check, continue_in, village_key

D, MINE, BRIDGE = 34, 35, 36
ENEMY, PLAYER = 0x44, 0x2C
key = village_key()


def at(n, low=0):
    mem = bytearray(key)
    mem[0x7E06] = n << 4 | low
    return mem


def v(n, i=0): return e.ram[e.sym[n] - 0x80 + i]
def poke(n, x, i=0): e.ram[e.sym[n] - 0x80 + i] = x


def start():
    global e
    e = continue_in(at(7), D, 77, 100)
    e.run(10)
    poke("room", BRIDGE)
    e.run(3)


def ink(color, y0=17):
    out = {}
    for y, r in enumerate(e.frames[-1][1]):
        xs = [x for x in range(160) if r[x] == color]
        if xs and y >= y0: out[y] = xs
    return out


def cols(color):
    return sorted({x for xs in ink(color).values() for x in xs})


def runs(xs):
    """[(first, last)] of the stretches of consecutive x."""
    out = []
    for x in xs:
        if out and x == out[-1][1] + 1: out[-1][1] = x
        else: out.append([x, x])
    return [tuple(r) for r in out]


# ---- the room, and its picture: 262 lines
start()
check("in the bridge", v("room") == BRIDGE, v("room"))
lines = set()
for _ in range(60):
    e.frame(); lines.add(e.frames[-1][0])
check("every frame is 262 lines", lines == {262}, lines)
r = runs(cols(PLAYER))
check("the player is at the right end, 8 pixels wide", r and r[-1][1] <= 159 and 140 <= r[-1][0] <= 150 and r[-1][1] - r[-1][0] <= 7, r)
r = runs(cols(ENEMY))
r = [q for q in r if q[0] > 20]
check("the pack is three, 16 apart, from x 40", len(r) == 3 and r[0][0] >= 40 and r[1][0] - r[0][0] == 16 and r[2][0] - r[1][0] == 16, r)
bars = ink(ENEMY, 0)
top = [y for y in bars if y < 16]
check("the time bar is the full bar at the start", len(top) == 4 and max(bars[top[0]]) - min(bars[top[0]]) >= 118, [(y, min(bars[y]), max(bars[y])) for y in top])

# ---- the power: a press is 16, held is nothing more, one is lost a frame, 128 the most
start()
e.run(2)
check("no power at the start", v("bpow") == 0)
e.frame("fire")
check("a press: 16 power (less what a frame took)", 12 <= v("bpow") <= 16, v("bpow"))
p = v("bpow")
for _ in range(10): e.frame("fire")
check("... held, it only goes down", v("bpow") < p, (p, v("bpow")))
e.run(40)
check("... and is gone in a moment", v("bpow") == 0, v("bpow"))
for i in range(40):
    e.frame("fire"); e.frame()
check("... mashed, it stops at the top", v("bpow") >= 120 and v("bpow") <= 128, v("bpow"))
start()
for i in range(30):                   # a hand: six presses a second
    e.frame("fire"); e.run(9)
    if i == 17: three = v("bpow")
check("a hand (6 presses a second) has it near the top in three seconds", three >= 90, three)
check("... and at the top after five", v("bpow") >= 110, v("bpow"))
start()
for i in range(40):                   # a tired one, three a second, does not keep it
    e.frame("fire"); e.run(19)
check("... three a second does not keep it up", v("bpow") <= 30, v("bpow"))
start()
for i in range(40):
    e.frame("fire"); e.frame()
pb = ink(0x1E, 0)
pw = [y for y in pb if y < 16]
check("... and the power bar shows it", len(pw) == 4 and max(pb[pw[0]]) - min(pb[pw[0]]) >= 100, [(y, pb[y][0], pb[y][-1]) for y in pw])
sw = v("bswing")
e.frame("fire"); e.frame(); e.frame("fire"); e.frame()
check("... each press swings the machete", v("bswing") == sw, (sw, v("bswing")))

# ---- the pack: a pixel every 28 frames, and the time bar with it
start()
x0 = v("bex")
e.run(28 * 4)
check("the pack runs a pixel every 28 frames", v("bex") - x0 in (3, 4), (x0, v("bex")))
poke("bex", 40); poke("btic", 0)
e.run(2)
poke("bex", 72); e.run(2)
bars = ink(ENEMY, 0)
w = max(bars[y][-1] - bars[y][0] for y in bars if y < 16)
check("the time bar shrinks as it comes (half way: half the bar)", 56 <= w <= 72, w)

# ---- cutting: the more power, the faster; at the top about eleven seconds
def cut_time(hold):
    start(); n = 0
    while v("bst") == 0 and n < 3000:
        if hold: poke("bpow", 128)
        e.frame(); n += 1
        poke("bex", 40)       # (the pack kept away, to measure the cutting alone)
    return n
full = cut_time(True)
check("with the power at the top the ropes are cut in about eleven seconds", 640 <= full <= 740, full)
start(); n = 0
while v("bst") == 0 and n < 4000:
    poke("bpow", 64); e.frame(); n += 1; poke("bex", 40)
check("... with half of it, twice as long", 1.9 * full <= n <= 2.1 * full, (n, full))

# ---- the ropes go: the rail frays from the ends, then the bridge falls with the pack, and it is won
start()
poke("bch", 64); poke("bex", 40); e.run(2)
rp = ink(0xF4)
rope = [y for y in range(80, 100) if y in rp and len(rp[y]) > 40]
check("half cut: the rope is half as long", rope and 55 <= len(rp[rope[0]]) <= 75, [(y, len(rp[y])) for y in range(80, 100) if y in rp])
poke("bch", 127); poke("bpow", 128); poke("bcl", 250)
for _ in range(8):
    e.frame(); poke("bex", 40)
check("cut: the bridge is falling", v("bst") == 1, v("bst"))
d0 = len(ink(0xF4).get(130, []))
n = 0
while v("bst") == 1 and n < 200:
    e.frame(); poke("bex", 40); n += 1
    if n == 30:
        fall1 = [y for y in ink(ENEMY) if y > 40]
check("... the pack falls with it: lower than the deck", fall1 and min(fall1) > 112, fall1[:3])
check("... and it is over after about a second", 40 <= n <= 70, n)
check("... then it waits a moment, won", v("bst") == 2, v("bst"))
n = 0
while e.bank != 4 and n < 300:
    e.frame(); n += 1
check("... and leaves for the ending: the temple crumbling", e.bank == 4, (e.bank, n))
lines = set()
for _ in range(100):
    e.frame(); lines.add(e.frames[-1][0])
check("... every frame of it 262 lines", lines == {262}, lines)
n = 0
notes = []; rumble = 0
while v("esun") < 19 and n < 1000:
    e.frame("fire"); n += 1          # (he is still mashing it)
    if v("esun") == 0 and e.audio.get(0x19, 0) and e.audio.get(0x15) == 8: rumble += 1
    if v("esun") and e.audio.get(0x19, 0) == 6 and e.audio.get(0x15) == 4:
        f = e.audio.get(0x17)
        if not notes or notes[-1] != f: notes.append(f)
check("... the castle crumbles with a rumble", rumble > 100, rumble)
check("... the sun rises with a tune: ten notes, rising to the high one", notes == [19, 15, 17, 14, 15, 11, 14, 9, 11, 9], notes)
check("... the castle goes and the sun rises, about ten seconds in all", 450 <= n + 100 <= 700 and e.bank == 4, (n, e.bank))
sun = [y for y in ink(0x1E) if y < 140]
check("... the sun is up in the sky, whole (a ball of 32 lines)", sun and max(sun) < 112 and 28 <= max(sun) - min(sun) + 1 <= 34, (min(sun), max(sun)) if sun else None)
for _ in range(120): e.frame("fire")
check("... held from the mashing, it does not go on", e.bank == 4, e.bank)
check("... and when it is up, silence", e.audio.get(0x19, 0) == 0, e.audio.get(0x19))
e.run(120)
check("... let go: it waits for a press, the sun still there", e.bank == 4, e.bank)
e.frame("fire"); e.frame("fire"); e.run(2)
check("... a press and let go: THE END", e.bank == 5 and v("msg") == 22, (e.bank, v("msg")))

# ---- lost: the pack gets to him, a moment, and the room starts again
start()
poke("bpow", 100); poke("bch", 10)
poke("bex", 103); poke("btic", 27)
e.frame(); e.frame()
check("the pack is on him: lost", v("bst") == 3, v("bst"))
e.run(70)
check("... a moment later it is the same room again", v("bst") == 3 and v("room") == BRIDGE, (v("bst"), v("room")))
e.run(20)
check("... from the start", v("bst") == 0 and v("bex") <= 41 and v("bpow") == 0 and v("bch") == 0 and v("room") == BRIDGE, (v("bst"), v("bex"), v("bpow"), v("bch"), v("room")))

# ---- RESET leaves it
start()
e.run(5)
e.frame("reset"); e.frame("reset")
e.run(5)
check("RESET: the title", v("room") != BRIDGE or e.bank == 5, (v("room"), e.bank))
