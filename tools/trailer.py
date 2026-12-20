#!/usr/bin/env python3
"""trailer.py [out.mp4]: a short video made of real gameplay, rendered by the headless emulator, with the game's sound.

Each scene puts the game in a room (through a SaveKey, as the tests do), plays a scripted stretch of walking, shooting or
steering, and records every frame and every sound register. It only shows the places and the action, never a solution:
nobody talks to anybody, no puzzle is touched. The sound is made from what the game writes to the TIA's audio registers
(see Audio below), the title tune included. Needs ffmpeg and numpy.
  PYTHONPATH=/usr/lib/python3/dist-packages .venv/bin/python tools/trailer.py docs/trailer.mp4
(the venv has no numpy, so it borrows the system's; both are Python 3.12). With --dry nothing is recorded: it only
plays the walks and reports where he got.

The player is never put inside the walls: each room's art (art/rooms.txt) tells where he fits, and the walks are made by
steering towards a target through the open floor, watching where he really is."""
import collections
import subprocess
import sys
import wave
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent / "tests"))
from common import ROOT, continue_in, village_key  # noqa: E402  (also changes into the project root)
import numpy as np  # noqa: E402
from PIL import Image, ImageDraw, ImageFont  # noqa: E402
from emu import Emu, ntsc  # noqa: E402

W, H = 1280, 720
SX, SY = 5, 3                    # one game pixel is 5 by 3 on the screen: 800 by 576
BG = (28, 22, 18)
PAL = np.array([ntsc(c) for c in range(256)], dtype=np.uint8)
ID_WHIP, ID_REVOLVER = 2, 4
RATE = 44100


# ------------------------------------------------------------------------------------------------------------ sound
class Audio:
    """The TIA's two voices, from the registers the game leaves each frame (AUDC 0x15/0x16, AUDF 0x17/0x18, AUDV 0x19/0x1A).
    The chip's sound clock is 31440 Hz (two a scanline); a voice divides it by AUDF+1 and shapes the result by AUDC: pure
    tones, or the 4, 5 and 9 bit noise generators, as on the console. One frame is 524 ticks, resampled to 735 samples."""
    BIT4 = (1, 1, 0, 1, 1, 1, 0, 0, 0, 0, 1, 0, 1, 0, 0)
    BIT5 = (0, 0, 1, 0, 1, 1, 0, 0, 1, 1, 1, 1, 1, 0, 0, 0, 1, 1, 0, 1, 1, 1, 0, 1, 0, 1, 0, 0, 0, 0, 1)
    DIV31 = (1,) * 13 + (0,) * 18

    def __init__(self):
        self.ch = [dict(n=0, p4=0, p5=0, p31=0, p9=0x1FF, out=1, third=0, odd=0) for _ in range(2)]
        self.pcm = []

    def clock(self, s, c):
        """One divided clock of a voice with waveform c."""
        if c in (12, 13, 14, 15):                       # the "divide by 3" family
            s["third"] += 1
            if s["third"] < 3:
                return
            s["third"] = 0
        if c in (0, 11):
            s["out"] = 1
        elif c == 1:
            s["p4"] = (s["p4"] + 1) % 15; s["out"] = self.BIT4[s["p4"]]
        elif c == 2:
            s["odd"] ^= 1
            if s["odd"]:
                s["p4"] = (s["p4"] + 1) % 15
            s["out"] = self.BIT4[s["p4"]]
        elif c == 3:
            s["p5"] = (s["p5"] + 1) % 31
            if self.BIT5[s["p5"]]:
                s["p4"] = (s["p4"] + 1) % 15
            s["out"] = self.BIT4[s["p4"]]
        elif c in (4, 5, 12, 13):
            s["out"] ^= 1
        elif c in (6, 10, 14):
            s["p31"] = (s["p31"] + 1) % 31; s["out"] = self.DIV31[s["p31"]]
        elif c in (7, 9, 15):
            s["p5"] = (s["p5"] + 1) % 31; s["out"] = self.BIT5[s["p5"]]
        elif c == 8:
            b = (s["p9"] ^ (s["p9"] >> 4)) & 1
            s["p9"] = (s["p9"] >> 1) | (b << 8); s["out"] = s["p9"] & 1

    def frame(self, regs):
        """Add one frame of sound for these register values."""
        mix = np.zeros(524)
        for i in (0, 1):
            c, f, v = regs.get(0x15 + i, 0) & 15, regs.get(0x17 + i, 0) & 31, regs.get(0x19 + i, 0) & 15
            s = self.ch[i]
            bits = np.zeros(524)
            for t in range(524):
                s["n"] += 1
                if s["n"] >= f + 1:
                    s["n"] = 0
                    self.clock(s, c)
                bits[t] = s["out"]
            mix += (bits - 0.5) * v * (2 / 15)
        idx = (np.arange(735) * 524 // 735)
        self.pcm.append(mix[idx])

    def silence(self, seconds):
        self.pcm.append(np.zeros(int(seconds * RATE)))

    def save(self, path):
        pcm = np.concatenate(self.pcm) * 0.45
        with wave.open(str(path), "wb") as w:
            w.setnchannels(1); w.setsampwidth(2); w.setframerate(RATE)
            w.writeframes((np.clip(pcm, -1, 1) * 32767).astype("<i2").tobytes())


# ----------------------------------------------------------------------------------------------- where he fits
TEXT = open(ROOT / "art/rooms.txt").read()
NAMES = [l.strip()[1:-1] for l in TEXT.splitlines() if l.startswith("[")]    # the art's names, in room number order


def art(name):
    rows = TEXT.split(f"[{name}]\n")[1].split("\n[")[0].split("\n")
    return [r for r in rows if len(r) == 20 and " " not in r][:20]      # (a letter: b bush and p pit are open, the rest are doors and gates)


def people(room):
    """Where the people and things stand in a room, from src/objects.asm: (x, y) of the top left of each."""
    consts = {}
    for l in open(ROOT / "gen/room.inc"):
        if l.startswith("ROOM_"):
            n, v = l.split("="); consts[n.strip()] = int(v)
    out = []
    for l in open(ROOT / "src/objects.asm"):
        parts = [t.strip() for t in l.split(";")[0].replace(".byte", "").split(",")]
        if len(parts) == 4 and consts.get(parts[0]) == room:
            try:
                out.append((int(parts[2].replace("-BIAS", "")), int(parts[3]) * 8))
            except ValueError:
                pass
    return out


KEEP_OUT = {31: [(34, 54, 92, 44)]}                              # the wall room: the walls that break stand in the middle


def free_cells(room):
    """The pixels where he can stand in that room: a numpy array [y][x] of bool. The sprite is 6 wide in a byte of 8 (mirrored when he faces left) and 16 lines, and
    the game's own wall test (TIA collisions) was measured against this art with a pixel of margin; people and the
    dinner room's dishes are kept out with a margin as well."""
    rows = art(NAMES[room])
    wall = np.ones((200, 200), dtype=bool)                  # outside the picture is wall
    for y in range(8 * len(rows)):
        for x in range(160):
            c = x // 4 if x < 80 else (159 - x) // 4
            wall[y, x] = rows[y // 8][c] not in ".bp"             # bushes and pits do not stop him
    sat = np.pad(wall.astype(int), ((1, 0), (1, 0))).cumsum(0).cumsum(1)     # a summed area table: walls in any box in one go
    ok = np.zeros((150, 152), dtype=bool)
    for y in range(1, 149):
        for x in range(1, 151):
            x0, x1, y0, y1 = x - 1, x + 9, y - 1, y + 17        # the box with its margin, [x0, x1) by [y0, y1); he is drawn mirrored facing left
            ok[y, x] = sat[y1, x1] - sat[y0, x1] - sat[y1, x0] + sat[y0, x0] == 0
    for (x, y) in people(room):
        ok[max(0, y - 20):y + 26, max(0, x - 16):x + 24] = False
    for (x, y, w, h) in KEEP_OUT.get(room, []):
        ok[max(0, y - 18):y + h, max(0, x - 8):x + w] = False
    return ok


def region(room):
    """The biggest connected part of the room where he can stand: a set of (x, y)."""
    ok = free_cells(room)
    cells = {(int(x), int(y)) for y, x in zip(*np.nonzero(ok))}
    best, seen = set(), set()
    for s in sorted(cells):
        if s in seen:
            continue
        comp, todo = {s}, collections.deque([s])
        while todo:
            q = todo.popleft()
            for n in ((q[0] + 1, q[1]), (q[0] - 1, q[1]), (q[0], q[1] + 1), (q[0], q[1] - 1)):
                if n in cells and n not in comp:
                    comp.add(n); todo.append(n)
        seen |= comp
        if len(comp) > len(best):
            best = comp
    return best


def route(cells, start, goal):
    """Pixels to walk from start to goal inside the cells (breadth first)."""
    prev, todo = {start: None}, collections.deque([start])
    while todo:
        q = todo.popleft()
        if q == goal:
            out = []
            while q:
                out.append(q); q = prev[q]
            return out[::-1]
        for n in ((q[0] + 1, q[1]), (q[0] - 1, q[1]), (q[0], q[1] + 1), (q[0], q[1] - 1)):
            if n in cells and n not in prev:
                prev[n] = q; todo.append(n)
    return None


def nearest(cells, x, y):
    return min(cells, key=lambda c: abs(c[0] - x) + abs(c[1] - y))


# ----------------------------------------------------------------------------------------------- the picture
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


def pixels(rows):
    arr = np.zeros((192, 160), dtype=np.uint8)
    for y, r in enumerate(rows[:192]):
        arr[y] = np.frombuffer(bytes(r), dtype=np.uint8)
    return np.repeat(np.repeat(PAL[arr], SY, axis=0), SX, axis=1)


class Video:
    def __init__(self, out):
        self.out, self.tmp = Path(out), Path(out).with_suffix(".silent.mp4")
        self.ff = subprocess.Popen(["ffmpeg", "-y", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}",
                                    "-r", "60", "-i", "-", "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "18", str(self.tmp)],
                                   stdin=subprocess.PIPE)
        self.audio = Audio()
        self.seconds = 0.0

    def still(self, bg, seconds):
        for _ in range(int(seconds * 60)):
            self.ff.stdin.write(bg.tobytes())
        self.audio.silence(int(seconds * 60) / 60)
        self.seconds += seconds

    def card(self, title, sub, seconds, cover=False):
        bg = Image.new("RGB", (W, H), BG)
        d = ImageDraw.Draw(bg)
        if cover:
            art_ = Image.open(ROOT / "art/cover_002.png").convert("RGB")
            art_ = art_.resize((int(H * art_.width / art_.height), H), Image.LANCZOS)
            bg.paste(art_, ((W - art_.width) // 2, 0))
            d.rectangle((0, H - 120, W, H), fill=(0, 0, 0))
        f, g = font(46), font(24, False)
        d.text(((W - d.textlength(title, font=f)) / 2, H - 112), title, font=f, fill=(242, 194, 26))
        d.text(((W - d.textlength(sub, font=g)) / 2, H - 52), sub, font=g, fill=(245, 236, 214))
        self.still(np.array(bg), seconds)

    def emit(self, bg, e):
        pix = pixels(e.frames[-1][1])
        out = bg.copy()
        h, w = pix.shape[:2]
        out[0:h, (W - w) // 2:(W - w) // 2 + w] = pix
        self.ff.stdin.write(out.tobytes())
        self.audio.frame(e.audio)
        self.seconds += 1 / 60

    def finish(self):
        self.ff.stdin.close()
        self.ff.wait()
        wav = self.out.with_suffix(".wav")
        self.audio.save(wav)
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", str(self.tmp), "-i", str(wav), "-c:v", "copy", "-c:a", "aac",
                        "-b:a", "128k", "-movflags", "+faststart", str(self.out)], check=True)
        self.tmp.unlink(); wav.unlink()
        print(f"saved {self.out}, {self.seconds:.1f} s")


# ----------------------------------------------------------------------------------------------- the scenes
R, L, U, D = ("right",), ("left",), ("up",), ("down",)
NOHARM = (("hp", 0),)
KEY = None


def with_items(items, prog):
    mem = bytearray(KEY)
    for i, item in enumerate(items):
        mem[0x7E08 + i] = item
        mem[0x7E10 + 4 * (item - 1):0x7E14 + 4 * (item - 1)] = bytes((item, 0xFE, 0, 0))
    mem[0x7E06] = prog << 4
    return mem


def scene(video, room, caption, sub, steps, items=(), start=(20, 120), prog=0, keep=(), wait=20, dry=False):
    """Play the steps in `room` and record them. A step is
      ("wait", frames[, buttons])   stand (or hold the buttons)
      ("go", x, y)                  walk to where he fits nearest to (x, y), steering by where he is
      ("fire", frames, every)       tap the button every so many frames while standing
    `keep` are variables held at a value every frame so nothing ends the scene."""
    cells = region(room) if room not in (2, 23, 35, 36) else None     # (the gallery's pits do not stop him: no walls to plan around)
    sx, sy = nearest(cells, *start) if cells else start
    e = continue_in(with_items(items, prog), room, sx, sy)
    e.run(wait)
    bg = background(caption, sub)
    v = lambda n: e.ram[e.sym[n] - 0x80]
    frames = 0

    def tick(*held):
        nonlocal frames
        for name, val in keep:
            e.ram[e.sym[name] - 0x80] = val
        e.frame(*held)
        frames += 1
        if not dry:
            video.emit(bg, e)

    log = [f"start ({v('px')},{v('py')}) asked ({sx},{sy})"]
    for st in steps:
        if st[0] == "wait":
            for _ in range(st[1]):
                tick(*(st[2] if len(st) > 2 else ()))
        elif st[0] == "fire":
            for i in range(st[1]):
                tick(*(("fire",) if i % st[2] < st[2] // 2 else ()))
        elif st[0] == "go" and cells is not None:
            goal = nearest(cells, st[1], st[2])
            path = route(cells, nearest(cells, v("px"), v("py")), goal)
            if not path:
                log.append(f"no way to {goal}"); continue
            stuck, last = 0, (v("px"), v("py"))
            for _ in range(500):
                px, py = v("px"), v("py")
                if abs(px - goal[0]) <= 1 and abs(py - goal[1]) <= 1:
                    break
                if (px, py) not in path:                    # off the way (something pushed him): plan again from here
                    path = route(cells, nearest(cells, px, py), goal)
                    if not path:
                        break
                    if (px, py) not in path:
                        path = [(px, py)] + path
                j = path.index((px, py))
                nx, ny = path[min(j + 1, len(path) - 1)]
                held = R if nx > px else L if nx < px else D if ny > py else U if ny < py else ()
                tick(*held)
                stuck = stuck + 1 if (v("px"), v("py")) == last else 0
                last = (v("px"), v("py"))
                if stuck > 20:
                    log.append(f"STUCK at {last} on the way to {goal}"); break
            log.append(f"-> ({v('px')},{v('py')}) for {goal}")
    print(f"scene {room:2d} {caption[:22]!r}: {frames / 60:.1f}s  " + "; ".join(log), flush=True)
    return e


def main():
    global KEY
    dry = "--dry" in sys.argv
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    KEY = village_key()
    video = None if dry else Video(args[0] if args else ROOT / "docs/trailer.mp4")
    only = {int(n) for a in sys.argv if a.startswith("--only=") for n in a[7:].split(",")}
    S = lambda *a, **k: None if only and a[0] not in only else scene(video, *a, dry=dry, **k)

    # the intro: the cover, then the game's own title screen with its tune
    if not dry:
        video.card("TEMPLE OF FATE", "an adventure for the Atari 2600", 2.5, cover=True)
        e = Emu(savekey=True)
        bg = background("TEMPLE OF FATE", "an original game for the Atari 2600")
        for _ in range(60 * 13):
            e.frame()
            video.emit(bg, e)

    S(0, "It starts in a smoky nightclub", "", [("wait", 40), ("go", 120, 120), ("wait", 20), ("go", 40, 40), ("wait", 30)], start=(24, 130))
    S(1, "Narrow corridors. A guard on patrol.", "", [("wait", 30), ("go", 130, 128), ("wait", 20), ("go", 130, 64), ("wait", 30)], start=(24, 128))
    S(2, "Down the river", "", [("wait", 40), ("wait", 50, R), ("wait", 60, L), ("wait", 50, R), ("wait", 60, L), ("wait", 50, R), ("wait", 40, L)],
      keep=(("rlife", 3),), wait=60)
    S(4, "Karmapore", "", [("wait", 40), ("go", 110, 100), ("wait", 20), ("go", 50, 60), ("wait", 20)], start=(30, 100))
    S(5, "Karmapore", "", [("wait", 40), ("go", 120, 100), ("wait", 20), ("go", 40, 120), ("wait", 20)], start=(30, 120))
    S(11, "Karmapore", "", [("wait", 30), ("go", 120, 110), ("wait", 20), ("go", 40, 40), ("wait", 20)], start=(24, 100))
    S(10, "Karmapore", "", [("wait", 40), ("go", 120, 110), ("wait", 20), ("go", 40, 60), ("wait", 20)], start=(24, 120))
    S(13, "The jungle bites back", "", [("wait", 40), ("go", 70, 100), ("fire", 70, 14), ("go", 120, 60), ("fire", 70, 14), ("wait", 20)],
      items=(ID_WHIP,), keep=NOHARM, start=(30, 110), prog=1)
    S(17, "The jungle bites back", "", [("wait", 30), ("go", 80, 70), ("fire", 70, 14), ("go", 40, 120), ("fire", 70, 14), ("wait", 20)],
      items=(ID_WHIP,), keep=NOHARM, start=(30, 110), prog=1)
    S(20, "A temple of riddles", "", [("wait", 40), ("go", 12, 14), ("wait", 10), ("go", 140, 14), ("wait", 10), ("go", 142, 100), ("wait", 20)], start=(12, 100), prog=2)
    S(26, "A temple of riddles", "", [("wait", 40), ("go", 110, 100), ("wait", 20), ("go", 40, 40), ("wait", 20)], start=(24, 120), prog=2)
    S(23, "A temple of riddles", "", [("wait", 90), ("wait", 60, D), ("wait", 50, L), ("wait", 100, R), ("wait", 40, D), ("wait", 50, L), ("wait", 50)], start=(77, 8), prog=2)
    S(28, "Something waits below", "", [("wait", 30), ("go", 80, 80), ("fire", 60, 14), ("go", 120, 110), ("fire", 60, 14), ("go", 40, 100), ("wait", 20)],
      items=(ID_REVOLVER,), keep=NOHARM, start=(30, 100), prog=3)
    S(31, "Something waits below", "", [("wait", 40), ("go", 110, 100), ("wait", 20), ("go", 40, 100), ("wait", 20)], start=(24, 120), prog=3)
    S(33, "Something waits below", "", [("wait", 100), ("go", 110, 120), ("wait", 20), ("go", 40, 120), ("wait", 60)], start=(24, 120), prog=3)
    S(35, "Hold on!", "", [("wait", 40), ("wait", 60, R), ("wait", 60, L), ("wait", 60, R), ("wait", 60, L), ("wait", 60, R), ("wait", 60, L), ("wait", 60, R)],
      keep=(("mlife", 3), ("mpause", 0)), wait=10)
    S(36, "Don't look back.", "", [("wait", 40), ("fire", 260, 6)], wait=10)

    if not dry:
        video.card("TEMPLE OF FATE", "an original game for the Atari 2600  ·  free software, GPL v2", 3.5, cover=True)
        video.finish()


if __name__ == "__main__":
    main()
