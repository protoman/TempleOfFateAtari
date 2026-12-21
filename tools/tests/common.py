"""What the tests share. They run from the project root, on bin/temple.bin, in tools/emu.py."""
import os
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
os.chdir(ROOT)
sys.path.insert(0, str(ROOT / "tools"))
(ROOT / "shots").mkdir(exist_ok=True)

from emu import Emu  # noqa: E402


def check(what, ok, info=""):
    print("ok  " if ok else "FAIL", what, info, flush=True)


def press_start(e):
    e.run(8); e.run(40); e.run(3, "fire"); e.run(12); e.run(3, "fire")


def village_key():
    """The SaveKey of a game that has just reached the village: a new game, skipped to the end of the maze."""
    e = Emu(savekey=True)
    press_start(e)
    e.run(60)
    ram = lambda n, i=0: e.sym[n] - 0x80 + i
    e.ram[ram("room")] = 3
    e.run(5)
    e.ram[ram("mk", 2)] = 4
    e.ram[ram("npcWho")] = 0x20
    e.ram[ram("sfxT")] = 0
    for _ in range(500):
        e.frame()
        if e["room"] == 4:
            break
    assert e["room"] == 4, "could not get to the village"
    e.run(220)
    for _ in range(400):
        if not e["saveStep"]:
            break
        e.frame()
    mem = bytes(e.key.mem)
    assert mem[0x7E00:0x7E02] == b"TD", "the game did not save on the way"
    return mem


def continue_in(key, room, px=20, py=120, rom=None):
    """A console switched on with that key, the save moved to `room`, and CONTINUE pressed. `rom`: another build (the PAL ones)."""
    e = Emu(savekey=True, **({"rom": rom} if rom else {}))
    mem = bytearray(key)
    mem[0x7E03:0x7E06] = bytes((room, px, py))
    x = 0xA5
    for b in mem[0x7E00:0x7E07]:
        x ^= b
    mem[0x7E07] = x
    e.key.mem[:] = mem
    press_start(e)
    e.run(150)
    assert e["room"] == room, f"asked for room {room}, continued in {e['room']}"
    return e
