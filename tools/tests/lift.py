"""The easter egg: up, up, down, down, left, right, left, right on the title screen shows the lift raising the hero to
the ark, to a tune of its own, and the title is back after it. Other inputs do not start it."""
from common import check, Emu

FID = None


def v(e, i=0): return e.ram[e.sym["fid"] - 0x80 + i]


def key_in(e, code):
    for d in code:
        e.run(2, d)
        e.run(2)


def title():
    e = Emu(savekey=True)
    e.run(40)
    return e


CODE = ("up", "up", "down", "down", "left", "right", "left", "right")

# the code starts it
e = title()
key_in(e, CODE)
check("the code starts the lift", e.bank == 3 and v(e) == 144, f"bank {e.bank} top {v(e)}")

# the whole thing: 192 lines every frame, the hero rises line by line to the ark, the tune plays, the title comes back
heights, tops, voices, bank_ok = set(), [], [], True
for i in range(640):
    e.frame()
    heights.add(len(e.frames[-1][1]))
    tops.append(v(e))
    voices.append(e.ram[e.sym["fid"] - 0x80 + 5])
    if i == 30:
        e.image("shots/lift_start.png")
    if i == 300:
        e.image("shots/lift_mid.png")
    if i == 520:
        e.image("shots/lift_arrived.png")
check("every frame of the lift is 192 lines", heights == {192}, str(sorted(heights)))
check("the hero rises one line at a time and stops under the ark", max(b - a for a, b in zip(tops, tops[1:])) <= 0 and min(tops) == 64 and tops[0] >= 140,
      f"{tops[0]} .. {min(tops)}")
rise = next(i for i, t in enumerate(tops) if t == 64)
check("it takes about eight seconds", 470 <= rise <= 490, f"{rise} frames")
check("the tune plays through the climb", len(set(voices)) > 3, f"{len(set(voices))} different waits")
e.run(30)
e.image("shots/lift_back.png")
banks = set()
for _ in range(10):
    e.frame()
    banks.add(e.bank)
check("the title is back", 3 not in banks and v(e, 7) == 0, f"banks {sorted(banks)} seq {v(e, 7)}")

# wrong codes do nothing
WRONG = (("one up short", CODE[1:]),
         ("a wrong direction", ("up", "up", "down", "up", "left", "right", "left", "right")),
         ("the end of it twice", ("left", "right", "left", "right") * 2),
         ("the code backwards", CODE[::-1]))
for name, code in WRONG:
    e = title()
    key_in(e, code)
    seen = set()
    for _ in range(20):
        e.frame()
        seen.add(e.bank)
    check(f"{name}: no lift", 3 not in seen, f"banks {sorted(seen)}")

# a fire press ends it at once
e = title()
key_in(e, CODE)
e.run(40)
e.run(3, "fire")
e.run(5)
check("fire leaves the lift", e.bank != 3)
