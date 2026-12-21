#!/usr/bin/env python3
"""egg_video.py [out.mp4]: a video of the easter egg (the title screen, the code keyed in, the lift raising the hero to the ark),
with the game's own sound and music, rendered by the headless emulator like trailer.py.
  PYTHONPATH=/usr/lib/python3/dist-packages .venv/bin/python tools/egg_video.py docs/easter_egg.mp4"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import trailer as T  # noqa: E402
from emu import Emu  # noqa: E402

out = sys.argv[1] if len(sys.argv) > 1 else "docs/easter_egg.mp4"
e = Emu(savekey=False)
vid = T.Video(out)
bg = T.background("A SECRET ON THE TITLE SCREEN", "up, up, down, down, left, right, left, right")
bank = lambda: e.bank


def play(n, *held):
    for _ in range(n):
        e.frame(*held)
        vid.emit(bg, e)


vid.card("TEMPLE OF FATE", "an easter egg", 2.5, cover=True)
play(150)                                                       # the title and its tune
for d in ("up", "up", "down", "down", "left", "right", "left", "right"):
    play(10, d)
    play(10)
    bg = T.background("A SECRET ON THE TITLE SCREEN", "up, up, down, down, left, right, left, right")
seen3 = False
for _ in range(900):                                            # the lift: about 8 s up, 2 s of glow, then the title
    e.frame()
    vid.emit(T.background("THE LIFT", "a tribute"), e)
    seen3 = seen3 or bank() == 3
    if seen3 and bank() != 3:
        break
play(120)                                                       # the title again
vid.finish()
