"""The PAL builds against the NTSC one. PAL60 has the NTSC timing, so each of its frames must be the NTSC frame with every
colour turned into its PAL one (the same luminance, the hue of the table): a colour that the conversion missed is a pixel that
differs. PAL has the 312 lines of 50 Hz: its picture (the 192 lines) must be the PAL60 one."""
from pathlib import Path
from common import check, continue_in, village_key
from emu import Emu

NTSC, PAL60, PAL = Path("bin/temple.bin"), Path("bin/temple_pal60.bin"), Path("bin/temple_pal.bin")
HUE = [0, 2, 4, 4, 6, 8, 10, 10, 12, 11, 9, 7, 5, 3, 2, 4]          # NTSC hue -> PAL hue (macros.inc, PALHUE0-3)
conv = lambda c: (HUE[c >> 4] << 4) | (c & 15)
key = village_key()
MINE, BRIDGE = 35, 36


def poke(e, n, val): e.ram[e.sym[n] - 0x80] = val


def diff(a, b):
    """The pixels of two pictures that are not the same, as (y, x, ntsc colour, pal colour)."""
    return [(y, x, ra[x], rb[x]) for y, (ra, rb) in enumerate(zip(a, b)) for x in range(160) if conv(ra[x]) != rb[x]]


def same(a, b):
    return [(y, x) for y, (ra, rb) in enumerate(zip(a, b)) for x in range(160) if ra[x] != rb[x]]


def scene(name, room, setup=None, frames=(5, 40, 90), x=20, y=120, keep=()):
    """Both builds in `room`, the same inputs; at those frames the state of the NTSC one is given to the others (they boot with
    slightly different timing, the grace being a second of frames, 50 or 60; and a snake's new place comes from the timer, which
    is not the same in each) and the pictures of the next frame are compared."""
    a, b, c = (continue_in(key, room, x, y, rom=r) for r in (NTSC, PAL60, PAL))
    if setup:
        for e in (a, b, c): setup(e)
    bad, bad50, n, lens = [], [], 0, [set(), set(), set()]
    for f in frames:
        while n < f:
            for var, val in keep: poke(a, var, val)
            a.frame(); n += 1
        for e in (b, c): e.ram[:] = a.ram
        for k, e in enumerate((a, b, c)): lens[k].add(e.frame()[0])
        n += 1
        d = diff(a.frames[-1][1], b.frames[-1][1])
        if d: bad.append((f, len(d), d[:3]))
        d50 = same(b.frames[-1][1], c.frames[-1][1])
        if d50: bad50.append((f, len(d50)))
    check(f"{name}: PAL60 is the NTSC picture in PAL colours", not bad, bad[:2])
    check(f"{name}: PAL is the PAL60 picture", not bad50, bad50[:2])
    check(f"{name}: frames of 262, 262 and 312 lines", lens == [{262}, {262}, {312}], lens)


for room in range(0, 37):
    scene(f"room {room}", room)


# ---- the screens that are not rooms: the title and its menu, every dialog, the two text screens, the lift, the ending
def trio():
    return [Emu(rom=r, savekey=False) for r in (NTSC, PAL60, PAL)]


def compare(name, es, frames=5):
    lens = [set() for _ in es]
    for i in range(frames):
        for k, e in enumerate(es):
            n = e.frame()[0]
            if i >= 3: lens[k].add(n)         # (the first ones come from the jump into the routine)
    d = diff(es[0].frames[-1][1], es[1].frames[-1][1])
    d50 = same(es[1].frames[-1][1], es[2].frames[-1][1])
    check(f"{name}: PAL60 is the NTSC picture in PAL colours", not d, d[:3])
    check(f"{name}: PAL is the PAL60 picture", not d50, len(d50))
    check(f"{name}: frames of 262, 262 and 312 lines", lens == [{262}, {262}, {312}], lens)


def call(e, bank, name, **regs):
    """Start a routine of `bank` in the middle of the running game; its frames are then run with e.frame()."""
    e.bank = bank
    m = e.mpu
    m.sp = 0xFD
    e.ram[0x7E], e.ram[0x7F] = 0x33, 0x12
    m.pc = e.sym[name]
    for k, val in regs.items(): setattr(m, k, val)


def synced(es):
    for e in es[1:]: e.ram[:] = es[0].ram
    return es


es = trio()
for e in es: e.run(40)
compare("the title", es, 20)
for sel in (0x80, 0x81):                                   # the menu, each option selected
    es = trio()
    for e in es: e.run(40)
    for e in synced(es): poke(e, "sel", sel)
    compare(f"the title's menu ({sel & 1})", es, 8)
n_dialogs = sum(1 for l in open("gen/dialogid.inc") if l.startswith("DLG_"))
for k in range(1, n_dialogs + 1):
    es = trio()
    for e in es: e.run(20)
    for e in synced(es):
        poke(e, "msg", k)
        call(e, 5, "DialogShow")
    compare(f"dialog {k}", es, 8)
for k, y in ((1, 40), (2, 40)):                              # the password and the GAME SAVED screens
    es = trio()
    for e in es: e.run(20)
    for e in synced(es):
        poke(e, "msg", k)
        call(e, 1, "MessageFrames", y=y)
    compare(f"text screen {k}", es, 8)
# the lift: the code keyed in, then its frames
es = trio()
for e in es:
    e.run(40)
    for d in ("up", "up", "down", "down", "left", "right", "left", "right"):
        e.run(2, d); e.run(2)
for e in es: e.run(30)
compare("the lift", es, 100)
for e in es: e.run(400)
compare("the lift's ark", es, 10)

# the mine cart and the river for a while (nothing ends them), with the enemies and the objects that come later
scene("the mine cart", MINE, frames=(150, 400, 800, 1200), x=76, y=100, keep=(("mlife", 3), ("mpause", 0)))
scene("the river", 2, frames=(150, 400, 800, 1200), x=76, y=100, keep=(("rlife", 3), ("rpause", 0)))
# the ending: the bridge won, then the temple crumbling, the sun coming up
es = [continue_in(key, BRIDGE, 20, 120, rom=r) for r in (NTSC, PAL60, PAL)]
for e in es:
    e.run(150)
    poke(e, "bst", 2); poke(e, "bpause", 1)
last = 0
for frames in (60, 300, 700, 1100, 1500):
    for e in es: e.run(frames if frames == 60 else frames - last)
    last = frames
    for e in es[1:]: e.ram[:] = es[0].ram
    compare(f"the ending after {frames} frames", es, 6)
