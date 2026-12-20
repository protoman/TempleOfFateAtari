#!/usr/bin/env python3
"""worldmap.py [out.png]: a map of every room and mini-game, each one a real picture from the game.

The headless emulator is put into each room through a SaveKey (tools/tests/common.py does the same) and the picture
is taken after a short wait. The rooms are laid out the way they join: the village and the jungle and the dungeon as
grids, the temple as the graph it is, and the journey and the two last mini-games as a strip.
Run from anywhere:  .venv/bin/python tools/worldmap.py docs/map.png"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent / "tests"))
from common import ROOT, continue_in, village_key  # noqa: E402  (also changes into the project root)
from PIL import Image, ImageDraw, ImageFont  # noqa: E402
from emu import ntsc  # noqa: E402

OUT = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "docs/map.png"
TW, TH = 320, 0          # a room is drawn 320 wide; the height follows the picture
GAP, PAD, HEAD = 26, 40, 64

# room number -> (title, frames to wait before the picture)
ROOMS = {
    0: ("The nightclub", 40), 1: ("The plane", 40), 2: ("The river", 120), 3: ("The landing maze", 40),
    4: ("Entrance", 30), 5: ("The bar", 30), 6: ("The temple", 30), 7: ("Common house", 30),
    8: ("Mayor's house", 30), 9: ("The store", 30), 10: ("The cemetery", 30), 11: ("Main square", 30),
    12: ("Jungle: entrance", 30), 13: ("Jungle", 30), 14: ("Jungle", 30), 15: ("Jungle", 30),
    16: ("Jungle: the man", 30), 17: ("Jungle", 30), 18: ("Jungle", 30), 19: ("Jungle: the great door", 30),
    20: ("Dinner room", 30), 26: ("Library", 30), 27: ("Hall of idols", 30), 22: ("Bell room", 30),
    23: ("Dark gallery", 30), 24: ("Ritual room", 30),
    25: ("Ladder room", 30), 28: ("Combat A", 40), 29: ("Insect room", 30), 30: ("Combat B", 40),
    31: ("Wall room", 30), 32: ("Combat C", 40), 33: ("Sun room", 30), 34: ("Combat D", 40),
    35: ("MINE CART", 90), 36: ("ROPE BRIDGE", 60),
}

# the layout: zones, each a list of (room, column, row) on its own grid, and the links to draw between rooms
ZONES = [
    ("THE JOURNEY", [(0, 0, 0), (1, 1, 0), (2, 2, 0), (3, 3, 0)], [(0, 1), (1, 2), (2, 3)], 4),
    ("KARMAPORE, THE VILLAGE", [(4, 0, 0), (5, 1, 0), (6, 2, 0), (7, 3, 0), (8, 0, 1), (9, 1, 1), (10, 2, 1), (11, 3, 1)], [], 4),
    ("THE JUNGLE", [(12, 0, 0), (13, 1, 0), (14, 2, 0), (15, 3, 0), (16, 0, 1), (17, 1, 1), (18, 2, 1), (19, 3, 1)], [], 4),
    ("THE TEMPLE", [(20, 0, 0), (26, 1, 0), (27, 0, 1), (22, 1, 1), (23, 0, 2), (24, 0, 3)],
     [(20, 26), (20, 27), (26, 22), (27, 22), (27, 23), (23, 24)], 2),
    ("THE DUNGEON", [(25, 0, 0), (28, 1, 0), (29, 2, 0), (30, 3, 0), (31, 0, 1), (32, 1, 1), (33, 2, 1), (34, 3, 1)], [], 4),
    ("THE ESCAPE", [(35, 0, 0), (36, 1, 0)], [(35, 36)], 2),
]
# arrows between zones, drawn as text under the zone titles
ENTERS = {"THE JOURNEY": "nightclub → plane → river → landing maze → the village",
          "KARMAPORE, THE VILLAGE": "the maze opens into the entrance; the temple door leads on to the jungle",
          "THE JUNGLE": "the great door (bottom right) opens into the temple",
          "THE TEMPLE": "from the dinner room to the ritual room; the ladder goes down to the dungeon",
          "THE DUNGEON": "the ladder room is the way in; the way out is a ladder in a combat room",
          "THE ESCAPE": "the mine cart, then the rope bridge, then the ending"}


def font(size, bold=False):
    for f in ("/usr/share/fonts/truetype/dejavu/DejaVuSans%s.ttf" % ("-Bold" if bold else ""),
              "/usr/share/fonts/truetype/liberation/LiberationSans-%s.ttf" % ("Bold" if bold else "Regular")):
        if Path(f).exists():
            return ImageFont.truetype(f, size)
    return ImageFont.load_default()


def picture(e):
    """The last frame as an image, at half the size image() uses: 320 wide."""
    shot = e.frames[-1][1]
    img = Image.new("RGB", (160, len(shot)))
    for y, row in enumerate(shot):
        for x in range(160):
            img.putpixel((x, y), ntsc(row[x]))
    return img.resize((TW, len(shot) * 2 * TW // 320 // 1), Image.NEAREST)


def take(key, room, wait):
    e = continue_in(key, room)
    e.run(wait)
    return picture(e)


def main():
    key = village_key()
    pics = {}
    for room, (name, wait) in ROOMS.items():
        try:
            pics[room] = take(key, room, wait)
            print("ok  ", room, name, pics[room].size, flush=True)
        except Exception as ex:  # a mini-game that will not start from a save is drawn as a blank
            print("FAIL", room, name, ex, flush=True)
            pics[room] = Image.new("RGB", (TW, 200), (30, 30, 30))
    th = max(p.height for p in pics.values())
    cw, ch = TW + GAP, th + GAP + 22
    # each zone is a block: a heading, a line of text, then its grid
    blocks = []
    for title, cells, links, cols in ZONES:
        rows = 1 + max(r for _, _, r in cells)
        ncol = 1 + max(c for _, c, _ in cells)
        blocks.append((title, cells, links, ncol, rows))
    width = PAD * 2 + 4 * cw - GAP
    height = PAD * 2 + HEAD + sum(54 + b[4] * ch for b in blocks) + 20 * len(blocks)
    img = Image.new("RGB", (width, height), (28, 22, 18))
    d = ImageDraw.Draw(img)
    d.text((PAD, PAD - 6), "TEMPLE OF FATE  —  THE WORLD", font=font(34, True), fill=(242, 194, 26))
    d.text((PAD, PAD + 36), "every room and mini-game, from a real picture of the game", font=font(15), fill=(200, 180, 150))
    y = PAD + HEAD
    for title, cells, links, ncol, rows in blocks:
        d.rectangle((PAD, y, width - PAD, y + 3), fill=(184, 50, 26))
        d.text((PAD, y + 10), title, font=font(22, True), fill=(245, 236, 214))
        d.text((PAD, y + 38), ENTERS[title], font=font(14), fill=(200, 180, 150))
        top = y + 62
        pos = {}
        # the temple is a graph, its grid is only for the layout: columns are spread across the zone
        spread = (4 * cw - cw * ncol) // max(1, ncol) if title == "THE TEMPLE" else 0
        for room, c, r in cells:
            x0 = PAD + c * (cw + spread)
            y0 = top + r * ch
            pos[room] = (x0, y0)
        for a, b in links:
            (xa, ya), (xb, yb) = pos[a], pos[b]
            d.line((xa + TW // 2, ya + th // 2, xb + TW // 2, yb + th // 2), fill=(184, 50, 26), width=6)
        for room, c, r in cells:
            x0, y0 = pos[room]
            p = pics[room]
            d.rectangle((x0 - 3, y0 - 3, x0 + TW + 2, y0 + th + 2), fill=(245, 236, 214))
            img.paste(p, (x0, y0 + (th - p.height) // 2))
            d.text((x0, y0 + th + 6), ROOMS[room][0], font=font(15, True), fill=(245, 236, 214))
        y = top + rows * ch + 20
    OUT.parent.mkdir(exist_ok=True)
    img.save(OUT, optimize=True)
    print("saved", OUT, img.size)


main()
