#!/usr/bin/env python3
"""trailer.py [out.mp4]: a short video made of real gameplay, rendered by the headless emulator.

Each scene puts the game in a room (through a SaveKey, as the tests do), plays a scripted stretch of walking, shooting or
steering, and records every frame. It only shows the places and the action, never a solution: nobody talks to anybody,
no puzzle is touched. There is no sound (the emulator does not make any). Needs ffmpeg and numpy.
  PYTHONPATH=/usr/lib/python3/dist-packages .venv/bin/python tools/trailer.py docs/trailer.mp4
(the venv has no numpy, so it borrows the system's; both are Python 3.12)"""
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent / "tests"))
from common import ROOT, continue_in, village_key  # noqa: E402  (also changes into the project root)
import numpy as np  # noqa: E402
from PIL import Image, ImageDraw, ImageFont  # noqa: E402
from emu import ntsc  # noqa: E402

OUT = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "docs/trailer.mp4"
W, H = 1280, 720
SX, SY = 5, 3                    # one game pixel is 5 by 3 on the screen: 800 by 576
BG = (28, 22, 18)
PAL = np.array([ntsc(c) for c in range(256)], dtype=np.uint8)
ID_WHIP, ID_REVOLVER = 2, 4

key = village_key()
ff = subprocess.Popen(["ffmpeg", "-y", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}", "-r", "60",
                       "-i", "-", "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "18", "-movflags", "+faststart", str(OUT)],
                      stdin=subprocess.PIPE)
total = 0


def font(size, bold=True):
    for f in ("/usr/share/fonts/truetype/dejavu/DejaVuSans%s.ttf" % ("-Bold" if bold else ""),
              "/usr/share/fonts/truetype/liberation/LiberationSans-%s.ttf" % ("Bold" if bold else "Regular")):
        if Path(f).exists():
            return ImageFont.truetype(f, size)
    return ImageFont.load_default()


def background(title, sub=""):
    img = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(img)
    d.rectangle((0, 576 + 6, W, 576 + 10), fill=(184, 50, 26))
    f = font(34)
    d.text(((W - d.textlength(title, font=f)) / 2, 598), title, font=f, fill=(245, 236, 214))
    if sub:
        g = font(20, False)
        d.text(((W - d.textlength(sub, font=g)) / 2, 648), sub, font=g, fill=(200, 180, 150))
    return np.array(img)


def put(bg, rows):
    arr = np.zeros((192, 160), dtype=np.uint8)
    for y, r in enumerate(rows[:192]):
        arr[y] = np.frombuffer(bytes(r), dtype=np.uint8)
    pix = PAL[arr]
    pix = np.repeat(np.repeat(pix, SY, axis=0), SX, axis=1)
    out = bg.copy()
    h, w = pix.shape[:2]
    x0 = (W - w) // 2
    out[0:h, x0:x0 + w] = pix
    ff.stdin.write(out.tobytes())


def emit_still(bg, seconds):
    global total
    for _ in range(int(seconds * 60)):
        ff.stdin.write(bg.tobytes())
    total += seconds


def with_items(items):
    mem = bytearray(key)
    for i, item in enumerate(items):
        mem[0x7E08 + i] = item
        mem[0x7E10 + 4 * (item - 1):0x7E14 + 4 * (item - 1)] = bytes((item, 0xFE, 0, 0))
    return mem


def scene(room, caption, sub, script, items=(), x=20, y=120, prog=0, keep=(), wait=20):
    """Play `script` (a list of (frames, buttons) or (frames, buttons, 'fire every N')) in `room` and record it.
    `keep` are variables held at a value every frame so nothing ends the scene."""
    global total
    mem = with_items(items)
    mem[0x7E06] = prog << 4
    e = continue_in(mem, room, x, y)
    e.run(wait)
    bg = background(caption, sub)
    n = 0
    for step in script:
        frames, held = step[0], step[1]
        every = step[2] if len(step) > 2 else 0
        for i in range(frames):
            for name, val in keep:
                e.ram[e.sym[name] - 0x80] = val
            btn = tuple(held)
            if every and i % every < every // 2:
                btn = btn + ("fire",)
            e.frame(*btn)
            put(bg, e.frames[-1][1])
            n += 1
    total += n / 60
    print(f"scene {room:2d} {caption!r}: {n / 60:.1f}s", flush=True)


def card(title, sub, seconds, cover=False):
    bg = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(bg)
    if cover:
        art = Image.open(ROOT / "art/cover_002.png").convert("RGB")
        art = art.resize((int(H * art.width / art.height), H), Image.LANCZOS)
        bg.paste(art, ((W - art.width) // 2, 0))
        d.rectangle((0, H - 120, W, H), fill=(0, 0, 0))
    f, g = font(46), font(24, False)
    d.text(((W - d.textlength(title, font=f)) / 2, H - 112), title, font=f, fill=(242, 194, 26))
    d.text(((W - d.textlength(sub, font=g)) / 2, H - 52), sub, font=g, fill=(245, 236, 214))
    emit_still(np.array(bg), seconds)


R, L, U, D = ("right",), ("left",), ("up",), ("down",)
STAY = ()
NOHARM = (("hp", 0),)

# ---- the video
card("TEMPLE OF FATE", "an adventure for the Atari 2600", 3.5, cover=True)

scene(0, "It starts in a smoky nightclub", "", [(40, STAY), (50, R), (40, U), (50, L), (40, D), (40, STAY)], x=24, y=130)
scene(1, "Narrow corridors. A guard on patrol.", "", [(30, STAY), (60, R), (40, U), (60, L), (30, STAY)], x=20, y=130)
scene(2, "Down the river", "", [(40, STAY), (50, R), (60, L), (50, R), (60, L), (50, R), (40, L)], keep=(("rlife", 3),), wait=60)
scene(4, "Karmapore", "", [(60, R), (30, D), (40, STAY)], x=30, y=100, prog=0)
scene(5, "Karmapore", "", [(40, STAY), (60, R), (40, U), (30, STAY)], x=30, y=120)
scene(11, "Karmapore", "", [(30, STAY), (70, R), (50, D), (30, STAY)], x=24, y=100)
scene(10, "Karmapore", "", [(40, STAY), (60, R), (50, STAY)], x=24, y=130)
scene(13, "The jungle bites back", "", [(40, STAY), (50, R), (14, STAY, 14), (40, R), (14, STAY, 14), (60, STAY)],
      items=(ID_WHIP,), keep=NOHARM, x=20, y=130, prog=1)
scene(17, "The jungle bites back", "", [(30, STAY), (60, R), (40, U), (14, STAY, 14), (50, STAY)],
      items=(ID_WHIP,), keep=NOHARM, x=20, y=130, prog=1)
scene(20, "A temple of riddles", "", [(60, STAY), (60, R), (40, D), (30, STAY)], x=20, y=100, prog=2)
scene(26, "A temple of riddles", "", [(40, STAY), (60, R), (40, STAY)], x=20, y=120, prog=2)
scene(23, "A temple of riddles", "", [(120, STAY), (60, R), (60, STAY)], x=20, y=100, prog=2)
scene(28, "Something waits below", "", [(30, STAY), (50, R), (14, STAY, 14), (40, D), (14, STAY, 14), (50, R), (14, STAY, 14), (30, STAY)],
      items=(ID_REVOLVER,), keep=NOHARM, x=20, y=100, prog=3)
scene(31, "Something waits below", "", [(40, STAY), (70, R), (40, STAY)], x=20, y=120, prog=3)
scene(33, "Something waits below", "", [(100, STAY), (80, R), (60, STAY)], x=20, y=120, prog=3)
scene(35, "Hold on!", "", [(40, STAY), (60, R), (60, L), (60, R), (60, L), (60, R), (60, L), (60, R)], keep=(("mlife", 3), ("mpause", 0)), wait=10)
scene(36, "Don't look back.", "", [(40, STAY), (200, STAY, 6), (60, STAY, 6)], wait=10)
card("TEMPLE OF FATE", "an original game for the Atari 2600  ·  free software, GPL v2", 3.5, cover=True)

ff.stdin.close()
ff.wait()
print(f"saved {OUT}, {total:.1f} s")
