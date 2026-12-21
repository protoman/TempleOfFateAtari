#!/usr/bin/env python3
"""egg_video.py [out.mp4]: a video of the easter egg itself, the lift raising the hero to the ark, with the game's own sound and
music, rendered by the headless emulator like trailer.py. Nothing else is shown (no title screen, no captions): the code is
keyed in off camera, and the recording starts with the lift and ends when it is over.
  PYTHONPATH=/usr/lib/python3/dist-packages .venv/bin/python tools/egg_video.py docs/easter_egg.mp4"""
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import trailer as T  # noqa: E402
from emu import Emu  # noqa: E402

out = sys.argv[1] if len(sys.argv) > 1 else "docs/easter_egg.mp4"
e = Emu(savekey=False)
e.run(40)                                                       # the title, not recorded
for d in ("up", "up", "down", "down", "left", "right", "left", "right"):
    e.run(2, d)
    e.run(2)
vid = T.Video(out)
bg = np.zeros((T.H, T.W, 3), dtype=np.uint8)
bg[:] = T.BG
started = False
for _ in range(900):                                            # the lift: about 8 s up, 2 s of glow
    e.frame()
    if e.bank == 3:
        started = True
    elif started:
        break                                                   # (the title is back: not shown)
    if started:
        vid.emit(bg, e)
vid.finish()
