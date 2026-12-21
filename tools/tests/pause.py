"""SELECT pauses: PAUSED on the screen, nothing moves and nothing sounds until SELECT is let go, pressed and let go again. In the
mini-games the values the text screen uses as scratch (tmp, msg, dropR) are live ones: the mine cart's track must come out the same."""
from common import check, continue_in, village_key
import emu

D, RIVER, MINE, BRIDGE = 34, 2, 35, 36
key = village_key()
AUDV0, AUDV1 = 0x19, 0x1A
LOW = [0xFF]                                          # the lowest stack pointer seen: the variables end at $F3, so it must stay at $F3 or above
_step = emu.Emu.step


def _watch(self):
    _step(self)
    if self.mpu.sp < LOW[0]: LOW[0] = self.mpu.sp


emu.Emu.step = _watch
SCRATCH = set(range(0x00, 0x0C)) | {0x14, 0x15}       # tPtr (pptr ... icon 5), tmp, tmp2: made again in every vblank


def at(n, low=0):
    mem = bytearray(key)
    mem[0x7E06] = n << 4 | low
    return mem


def make(room):
    """The game in `room`, 30 frames in: the village and a dungeon room from a save, the mini-games the way the ladder enters them."""
    if room in (RIVER, MINE, BRIDGE):
        e = continue_in(at(7), D, 77, 100)
        e.run(10)
        e.ram[e.sym["room"] - 0x80] = room
    else:
        e = continue_in(key if room == 4 else at(7), room, 60, 100)
    e.run(30)
    return e


def val(e, n, i=0): return e.ram[e.sym[n] - 0x80 + i]


def scene(name, room, live):
    """`live`: the variables that count the game's frames (they stop in the pause and go on after it)."""
    e = make(room)
    tick = lambda: tuple(val(e, n) for n in live)
    n0 = tick()
    LOW[0] = 0xFF
    e.run(3, "select")
    e.run(2)                                                 # let go of it: on the PAUSED screen now
    snap, n1 = bytes(e.ram[:0x74]), tick()
    white = sum(1 for r in e.frames[-1][1] for x in range(160) if r[x] == 0x0E)
    check(f"{name}: SELECT shows PAUSED", white > 60 and e.bank == 1, (white, e.bank))
    for i in range(120): e.frame("right", "fire")            # (the stick and the button do nothing)
    now = bytes(e.ram[:0x74])
    d = [i for i in range(0x74) if snap[i] != now[i] and i not in SCRATCH]
    check(f"{name}: nothing moves in the pause", not d and tick() == n1, [hex(0x80 + i) for i in d[:6]])
    check(f"{name}: no sound", e.audio.get(AUDV0, 0) == 0 and e.audio.get(AUDV1, 0) == 0, (e.audio.get(AUDV0), e.audio.get(AUDV1)))
    check(f"{name}: the pause stays in the stack (lowest stack pointer ${LOW[0]:02X}, the variables end at $F3)", LOW[0] >= 0xF3)
    e.run(3, "select")
    e.run(20)
    a = tick()
    check(f"{name}: it goes on after the second press", a != n1 and e.bank != 1, (n1, a, e.bank))
    e.run(60)
    check(f"{name}: and keeps going", tick() != a and e.ram[e.sym["room"] - 0x80] == room, (a, tick()))
    return e


scene("the village", 4, ("frame",))
scene("a dungeon room", 28, ("frame",))
scene("the river", RIVER, ("rsec", "rfc"))
scene("the mine cart", MINE, ("msec", "mfc"))
scene("the bridge", BRIDGE, ("bfc",))


# ---- the mine cart's track: the same run with and without a pause: the same track, a frame or two apart
def track(e): return tuple(val(e, "mT", k) for k in range(23)) + tuple(val(e, "mE", k) for k in range(23))


def immortal(e):
    e.ram[e.sym["mpause"] - 0x80] = 0
    e.ram[e.sym["mlife"] - 0x80] = 3


def mine_run(pause_at):
    e = make(MINE)
    seen = []
    for f in range(400):
        immortal(e)
        if f == pause_at:
            e.run(3, "select"); e.run(2)
            for i in range(80): e.frame()
            e.run(3, "select"); e.run(2)
        else:
            e.frame()
        seen.append(track(e))
    return seen


plain, paused = mine_run(None), mine_run(150)
# (later on the chunks it picks differ: its random numbers come from the frame counter, which a pause shifts)
ok = all(paused[i] in plain[i - 10:i + 1] for i in range(158, 212, 6))
check("the mine cart: the track just after a pause is the track of the run without one (a frame or two behind)", ok)


# ---- RESET still leaves the mini-games (and with SELECT held too it is a restart, not a pause): back to the title, bank 5
for name, room in (("the river", RIVER), ("the mine cart", MINE)):
    for held in (("reset",), ("reset", "select")):
        e = make(room)
        e.run(3, *held)
        e.run(120)
        check(f"{name}: {' + '.join(held).upper()} goes back to the title", e.bank == 5 and val(e, "room") != room, (e.bank, val(e, "room")))
