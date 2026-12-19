"""The insect room: a side view, the roof comes down, four lamps and one of them is the switch."""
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


# ---- the insect room: a side view, the roof comes down, four lamps, one of them the switch
def lamps():
    return [(v("fid", x) & 0x5F, v("fx", x)) for x in (4, 5, 6, 7)]
arrive(at(7), INS, 40, 72); e.run(4)
check("the insect room: he is on the floor (his line is fixed) even when he asks to go up", v("py") == 128, v("py"))
for _ in range(30): e.frame("up")
check("... and can only walk along it (the move is undone in the next frame, before the picture)", v("py") in (127, 128), v("py"))
check("... four lamps, one of them the switch", sorted(f for f, _ in lamps()) == [22] * 4 and 4 <= v("snakeY") <= 7, (lamps(), v("snakeY")))
poke("frame", 255); e.run(2)
check("... the roof comes down a step every 256 frames", v("stones") == 1, v("stones"))
for k in range(2): poke("frame", 255); e.run(2)
check("... again", v("stones") == 3, v("stones"))
hp0 = v("hp") >> 6
poke("frame", 255); e.run(2)
check("... at the end it costs a heart, and goes back up", v("stones") == 0 and v("hp") >> 6 == hp0 + 1, (v("stones"), hex(v("hp"))))

def under(slot):
    place(v("fx", slot) + 24 + 6 - 4, 128)
def press(): e.run(1, "fire"); e.run(3)
seen = collections.Counter()
for k in range(24):
    arrive(at(7), INS, 40, 72); e.run(2 + 3 * k); poke("snakeY", 0); e.run(1); seen[v("snakeY")] += 1
check("the switch is any of the four, picked as he comes in", len(seen) >= 3 and all(4 <= k <= 7 for k in seen), dict(seen))
arrive(at(7), INS, 40, 72); e.run(4)
right = v("snakeY"); wrong = next(x for x in (4, 5, 6, 7) if x != right)
under(wrong); press()
check("a wrong switch: that lamp goes dark, and a heart", v("fx", wrong) == 0 and v("hp") >> 6 == 1 and v("face") & 4 == 0, (v("fx", wrong), hex(v("hp"))))
under(right); press()
check("the right switch: solved", v("face") & 4 == 4, hex(v("face")))
e.run(5)
check("... all the lamps are lit, and the roof stays up", all(f == 0x5F & (22 | 0x40) for f, _ in lamps()) and v("stones") == 0, lamps())
for _ in range(400):
    if not v("saveStep"): break
    e.frame()
check("... and it is saved (bit 2 of the flags)", e.key.mem[0x7E06] & 4 == 4, hex(e.key.mem[0x7E06]))
arrive(at(7, low=4), INS, 40, 72); e.run(6)
check("coming back with it solved: the lamps are lit, no roof", v("face") & 4 == 4 and all(f & 0x40 for f, _ in lamps()) and v("stones") == 0, (hex(v("face")), lamps()))
arrive(at(7), INS, 40, 72); e.run(6)
check("a game without it (a new one): not solved", v("face") & 4 == 0)
arrive(at(7, (1,)), INS, 40, 72); e.run(1)
right = v("snakeY"); lit = 0
for _ in range(128):
    e.frame(); lit += (v("fid", right) & 0x40) != 0
others = 0
for _ in range(128):
    e.frame(); others += any((v("fid", x) & 0x40) for x in (4, 5, 6, 7) if x != right)
check("with the beetle the switch blinks (a half of the time), and only it", 40 < lit < 90 and others == 0, (lit, others))
arrive(at(7), INS, 40, 72); e.run(1)
right = v("snakeY"); lit = 0
for _ in range(128):
    e.frame(); lit += (v("fid", right) & 0x40) != 0
check("without it, only a flicker", 0 < lit < 10, lit)

# ---- the way on: a ladder in the combat room the sun room named (the hour mod 4: A, B, C, D), once the insect room is solved
def ladder():
    return [(v("fid", x), v("fx", x), v("fr", x)) for x in (1, 2, 3, 4) if v("fid", x) & 0x1F == 16]
for hour in range(7):
    for room, name in ((A, "A"), (B, "B"), (C, "C"), (D, "D")):
        arrive(at(8 + hour, low=4), room, 40, 72); e.run(4)
        want = (hour % 4) == (room - A) // 2
        got = ladder()
        check(f"hour {hour}, room {name}: {'the ladder is there' if want else 'no ladder'}", bool(got) == want and (not want or got[0][1:] == (76, 17)), got)
arrive(at(8 + 1), B, 40, 72); e.run(4)
check("... not before the insect room is solved", not ladder(), ladder())
arrive(at(7, low=4), B, 40, 72); e.run(4)
check("... nor before he has the clock", not ladder(), ladder())
arrive(at(8 + 1, low=4), B, 40, 72); e.run(4)
x = [s for s in (1, 2, 3, 4) if v("fid", s) & 0x1F == 16][0]
place(100, 126); e.run(3)
bank = e.bank
for _ in range(10):
    if e.bank == 5: break
    e.frame()
check("touching it: a message (the mine cart is not built yet)", e.bank == 5, e.bank)
e.run(60); e.run(3, "fire"); e.run(20)
check("... and he is still in the room, with the ladder", v("room") == B and bool(ladder()), (v("room"), ladder()))
e.run(30)
check("... standing on it does not say it again", e.bank != 5, e.bank)
place(100, 60); e.run(10); place(100, 126)
for _ in range(10):
    if e.bank == 5: break
    e.frame()
check("... walking off and on again does", e.bank == 5, e.bank)
