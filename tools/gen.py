#!/usr/bin/env python3
"""art/*.txt -> gen/*.inc (dasm). Usage: gen.py art gen"""
import sys
from pathlib import Path

art, out = Path(sys.argv[1]), Path(sys.argv[2])
out.mkdir(exist_ok=True)


def byte(bits):
    return "    .byte %" + bits


# ---- rooms: PF0 (cols 0-3 -> bits 4-7), PF1 (cols 4-11 -> bits 7-0), PF2 (cols 12-19 -> bits 0-7)
rooms, cur = {}, None
for l in (art / "rooms.txt").read_text().splitlines():
    if l.startswith("["):
        cur = l.strip("[]")
        rooms[cur] = []
    elif l and not l.startswith("# "):
        rooms[cur].append(l)
for n, r in rooms.items():
    assert len(r) == 20 and all(len(x) == 20 for x in r), f"room {n} must be 20x20"


def pf(row, state):
    # state 0: the gates are shut, 1: open, 2: the temple's door (T) shut again, the others open (the idol is taken)
    solid = [c == "#" or (c == "G" and state == 0) or (c == "T" and state != 1) or (c == "A" and state == 0) or (c == "B" and state < 2) for c in row]
    pf0 = sum(1 << (4 + c) for c in range(4) if solid[c])
    pf1 = sum(1 << (7 - (c - 4)) for c in range(4, 12) if solid[c])
    pf2 = sum(1 << (c - 12) for c in range(12, 20) if solid[c])
    return pf0, pf1, pf2


# Every room is a "variant" of 20 rows, a room with a gate has a second one with the gate open. A variant is a list of 20
# bytes, each naming a row in a dictionary of the distinct rows (PF0, PF1, PF2, which the kernel reads straight from ROM);
# rooms have a lot of rows in common, so this is a lot smaller than three bytes a row. The low nibble of PF0 is not
# wired to anything: it carries the marker for that row (the plane's slot markers, the plug of a closed side exit).
# The kernel finds the list through a pointer that the vblank sets. There are three sets of maps because the display
# is assembled once with each (-DMAPSET=0 / 1 / 2): set 1, the forest, becomes bank 4 and set 2, the temple, bank 7
# (tools/splice.py).
MARKS = {"plane": [3, 7, 11, 15]}      # kernel row A of each slot row (the plane's markers)
zoned = ("village", "bar", "temple", "common", "mayor", "store", "cemetery", "square", "forest",
         "dinner", "bell", "library", "hall", "dungeon")
def mapset(n):
    return 1 if n.startswith("forest") else 2 if n in ("dinner", "bell", "gallery", "ritual", "library", "hall") or n.startswith("dungeon") else 0
def emit(f, which):
    variants, at, owner, marks, third = [], {}, {}, {}, {}
    insect_at = None
    for n, r in rooms.items():
        if mapset(n) != which:
            at[n] = [0, 0]
            continue
        gated = any("G" in x or "T" in x or "A" in x for x in r)
        key = tuple(r)
        if key not in owner:
            owner[key] = len(variants)
            for st in ((0, 1, 2) if any("T" in x or "A" in x for x in r) else (0, 1) if gated else (0,)):
                variants.append([pf(x.replace("b", "#").replace("p", "#"), st) for x in r])
            if n == "dungeon_insect":
                # the roof coming down: three more maps after it, its last row 4, 7, 10 (the room's step picks one)
                for last in (4, 7, 10):
                    variants.append([pf(("#" * 20 if k <= last else x).replace("b", "#").replace("p", "#"), 0) for k, x in enumerate(r)])
                insect_at = owner[key]
        o = owner[key]
        at[n] = [o, o + gated]
        if any("T" in x or "A" in x for x in r):
            # set 2 has no test room: its two slots say where the third variant of the dinner room (door shut) and of
            # the wall room (both walls broken) are
            third["wall" if "A" in "".join(r) else "dinner"] = o + 2
        if n == "plane":
            marks[o] = {row_a + 1: t for t, row_a in enumerate(MARKS["plane"], 1)}
        elif n.startswith(zoned) and r[9][0] in ".G":
            marks[o] = {9: 1, 10: 1, 11: 1}    # the ball over a closed side exit: rows 9 and 10
            marks[o + gated] = marks[o]        # ... with the gate open too
            if any("T" in x or "A" in x for x in r):
                marks[o + 2] = marks[o]
    if third:
        at["testroom"] = [third.get("dinner", 0), third.get("wall", 0)]
    test = which == 0
    n_real = owner[tuple(rooms["testroom"])] if test else len(variants)
    assert n_real + (2 if test else 0) == len(variants) or not test, "the test room must come last in its set"
    assert len(variants) < 64, f"map set {which}: the variant number is multiplied by 20 in one byte pair"
    if insect_at is not None:
        f.write(f"INSECT_LIST = {insect_at}          ; the insect room's maps, the roof 0-3 steps down\n")
    base = [x for n in rooms for x in at[n]]
    skip = 0
    if which == 2:                        # the first rooms (the forest, the village) are not in this set: do not keep their zeros
        skip = 2 * min(i for i, n in enumerate(rooms) if mapset(n) == 2)
        assert not any(base[:skip])
        base = base[skip:]
    f.write(f"VariantBase = VariantData - {skip}   ; indexed by room * 2 + gate: the number of the list of 20 rows (see RoomRows)\nVariantData:\n    .byte " + ",".join(str(b) for b in base) + "\n")
    # The marker of entry k is read at line 5 of row k-1: the kernel has already moved on to the next row's entry.
    entries, index = [], {}
    def row_no(vi, k):
        e = variants[vi][k] + (marks.get(vi, {}).get(k, 0),)
        if e not in index:
            index[e] = len(entries)
            entries.append(e)
        return index[e]
    lists = [[row_no(vi, k) for k in range(20)] for vi in range(len(variants))]
    main_rows = len({e for vi in range(n_real) for e in [variants[vi][k] + (marks.get(vi, {}).get(k, 0),) for k in range(20)]})
    assert entries[0][3] == 0, "entry 0 is what the kernel reads past the end of the last list: no marker"
    assert len(entries) < 256
    f.write("RoomRows:\n")
    for vi, l in enumerate(lists):
        if vi == n_real and test:
            f.write("    IF START_ROOM == ROOM_TESTROOM\n")
        f.write("    .byte " + ",".join(map(str, l)) + "\n")
    if test:
        f.write("    ENDIF\n")
    f.write("    .byte 0                 ; (what line 5 of the last row reads)\n")
    for name, i in (("DictPF0", 0), ("DictPF1", 1), ("DictPF2", 2)):
        f.write(f"{name}:\n")
        for k, e in enumerate(entries):
            if test and k == main_rows:
                f.write("    IF START_ROOM == ROOM_TESTROOM\n")
            f.write(f"    .byte ${(e[0] | e[3]) if i == 0 else e[i]:02X}\n")
        if test and len(entries) > main_rows:
            f.write("    ENDIF\n")

with open(out / "room.inc", "w") as f:
    f.write("; generated by tools/gen.py from art/rooms.txt, do not edit\n")
    f.write(f"N_ROOMS = {len(rooms)}\n")
    for i, n in enumerate(rooms):
        f.write(f"ROOM_{n.upper()} = {i}\n")
with open(out / "maps.inc", "w") as f:
    f.write("; generated by tools/gen.py from art/rooms.txt, do not edit\n    IF MAPSET == 0\n")
    emit(f, 0)
    f.write("    ENDIF\n    IF MAPSET == 1\n")
    emit(f, 1)
    f.write("    ENDIF\n    IF MAPSET == 2\n")
    emit(f, 2)
    f.write("    ENDIF\n")

# the pits of the dark gallery: rectangles of p in its left half, as first and last pixel, first and last line
with open(out / "pits.inc", "w") as f:
    f.write("; generated by tools/gen.py from art/rooms.txt, do not edit\nPits:\n")
    g_ = rooms["gallery"]
    seen_ = set()
    for y in range(20):
        for x in range(20):
            if g_[y][x] != "p" or (x, y) in seen_:
                continue
            x1 = x
            while x1 + 1 < 20 and g_[y][x1 + 1] == "p":
                x1 += 1
            y1 = y
            while y1 + 1 < 20 and all(g_[y1 + 1][i] == "p" for i in range(x, x1 + 1)):
                y1 += 1
            seen_ |= {(i, j) for i in range(x, x1 + 1) for j in range(y, y1 + 1)}
            f.write(f"    .byte {x * 4},{x1 * 4 + 3},{y * 8},{y1 * 8 + 7}\n")
    f.write("    .byte $FF\n")

# the bushes of the forest rooms, for the collision and the stones: per room 4 bytes for each of its two bushes
# (left half): first and last pixel, first and last line
with open(out / "bush.inc", "w") as f:
    f.write("; generated by tools/gen.py from art/rooms.txt, do not edit\nBushes:\n")
    for k in range(1, 8):
        r = rooms[f"forest{k}"]
        cells = {(y, x) for y in range(20) for x in range(20) if r[y][x] == "b"}
        blobs = []
        while cells:
            todo = [min(cells)]; blob = set()
            while todo:
                c = todo.pop()
                if c in cells:
                    cells.remove(c); blob.add(c)
                    todo += [(c[0] + dy, c[1] + dx) for dy in (-1, 0, 1) for dx in (-1, 0, 1)]
            blobs.append(blob)
        assert len(blobs) == 2, f"forest{k}: {len(blobs)} bushes in the half, it has to be 2"
        for blob in blobs:
            y0, y1 = min(c[0] for c in blob), max(c[0] for c in blob)
            x0, x1 = min(c[1] for c in blob), max(c[1] for c in blob)
            for y in range(max(0, y0 - 2), min(20, y1 + 3)):
                for x in range(max(0, x0 - 2), min(20, x1 + 3)):
                    assert r[y][x] != "#", f"forest{k}: the bush at column {x0}, row {y0} is closer than 2 tiles to a wall"
            f.write(f"    .byte {x0 * 4}, {x1 * 4 + 3}, {y0 * 8}, {y1 * 8 + 7}\n")

# ---- sprites
groups, cur = {}, None
for line in (art / "sprites.txt").read_text().splitlines():
    line = line.strip()
    if not line or line.startswith("# "):
        continue
    if line.startswith("["):
        cur = line.strip("[]")
        groups[cur] = []
    else:
        assert len(line) == 8, line
        groups[cur].append(line.replace(".", "0").replace("#", "1"))

assert all(len(groups[k]) == 16 for k in ("player", "player2", "stand"))
items = ["key", "whip", "torch", "revolver", "coin", "flute", "shovel", "compass"]   # ids 1..8: can be carried, have an icon
tall = ["bartender", "patron1", "patron2", "patron3", "patron4", "guard", "priest", "mayor", "statue", "ghost", "bigwhip", "bigflute", "hole"]  # ids 11-23
lowers = ["statue", "ghost", "bigwhip", "bigflute", "hole"]     # ids 24-28
blank = "0" * 8
full = {}
for n in items:
    g = groups[n]
    assert len(g) == 6, n
    full[n] = [blank, blank] + g
full["bonfire"] = [blank, blank] + groups["bonfire"]            # id 9
full["person_bottom"] = groups["person_bottom"]                 # id 10
for n in tall:
    assert len(groups[n + "_top"]) == 6, n
    full[n + "_top"] = [blank, blank] + groups[n + "_top"]
for n in lowers:
    assert len(groups[n + "_lo"]) == 8, n
    full[n + "_lo"] = groups[n + "_lo"]
full["snake"] = [blank] * 8                                         # id 30 has no glyph
full["snake2"] = [blank] * 8
for n in ("slot",):                                                  # id 29
    full[n] = [blank, blank] + groups[n]
# The snake: frame k is the wave moved down 2k lines. Not glyphs: the kernel reads them through a pointer of their own,
# so that the snake can start on any line. 9 empty lines before each frame and 8 after: the rows it is drawn in reach that far.
def snake_frame(k):
    wave = groups["snake"]
    return [wave[(i - 2 * k) % 14] for i in range(14)]
import math
sun = ["...##...", ".#.##.#.", "..####..", ".######.", "########", "########", "########", "########", ".######.", "..####..", ".#.##.#.", "...##..."]
night = [".######.", "#......#", "#..##..#", "#..##..#", ".######."]      # the clock at night: the hand straight down
def clock6(h):
    g = [list(r) for r in ["..####..", ".#....#.", ".#....#.", ".#....#.", ".#....#.", "..####.."]]
    th = math.pi - h * math.pi / 6                  # hour 0 is the sun coming up on the left, 3 noon, 6 going down on the right
    c = math.cos(th)
    tx = min(3, max(0, int(math.floor(2 + 2 * c + (0.5 if c > 0.1 else -0.5 if c < -0.1 else 0)))))
    ty = min(3, max(0, int(round(2 - 2 * math.sin(th)))))
    n = max(abs(tx - 2), abs(ty - 2)) or 1
    for i in range(n + 1):
        g[1 + round(2 + (ty - 2) * i / n)][2 + round(2 + (tx - 2) * i / n)] = "#"
    return ["".join(r) for r in g]
def room_clock(h):
    g = [list(r) for r in ["..####..", ".#....#.", "#......#", "#......#", "#......#", "#......#", ".#....#.", "..####.."]]
    th = math.pi - h * math.pi / 6                  # hour 0 is the sun coming up on the left, 3 noon, 6 going down on the right
    for i in range(1, 7):
        t = i / 6 * 3.0
        x = min(6, max(1, int(round(3.5 + t * math.cos(th) - 0.5))))
        y = min(6, max(1, int(round(3.5 - t * math.sin(th) - 0.5))))
        g[y][x] = "#"
    return ["".join(r) for r in g]
def hud_clock(h):
    g = [list(r) for r in [".######.", "#......#", "#......#", "#......#", ".######."]]
    th = math.pi - h * math.pi / 6
    for i in range(1, 7):
        t = i / 6
        x = min(6, max(1, int(round(3.5 + t * 2.6 * math.cos(th) - 0.5))))
        y = min(3, max(1, int(round(2 - t * 1.6 * math.sin(th)))))
        g[y][x] = "#"
    return ["".join(r) for r in g]
glyph_ids = items + ["bonfire", "person_bottom"] + [n + "_top" for n in tall] + [n + "_lo" for n in lowers] + ["slot", "snake", "snake2"]      # ids 1..31

with open(out / "sprites.inc", "w") as f:
    f.write("; generated by tools/gen.py, do not edit\n")
    # The player's pointer is offset by -py so Y indexes it: it reads [-152, +159] around the sprite, all zeros but the
    # sprite itself. One 160 byte gap serves as the right margin of a frame and the left margin of the next.
    f.write("    ds 160, 0\n")
    for label, key in (("PlayerGfx", "player"), ("PlayerGfx2", "player2"), ("PlayerGfx3", "stand")):
        f.write(f"{label}:\n")
        for l in groups[key]:
            f.write(byte(l) + "\n")
        f.write("    ds 160, 0\n")
    rat = (["..##....", ".####...", "#######.", ".#######", "..#####.", "..#..#..", ".#....#.", "........"],      # from the side, looking left
           ["..##....", ".####...", "#######.", ".#######", "..#####.", "...##...", "..#..#..", "........"])
    # In the padding that the next page leaves (the player's pictures end 160 empty lines after the last one): what is not
    # read in the picture's lines with a page crossing to count -- the rats' and the sun's frames, the HUD's counter, and
    # the colour tables.
    f.write("    IF MAPSET == 2\n")
    f.write("SprGfx:\n")                       # the rats' two frames and the sun room's sun, drawn by player 1 like the snake: 9 empty lines
    for l in ["........"] * 9 + rat[0] + ["........"] * 14 + rat[1] + ["........"] * 14 + sun + ["........"] * 11:      # before a frame (the rows it is
        f.write(byte(l.replace(".", "0").replace("#", "1")) + "\n")                                                    # drawn in reach 21 lines past its first)
    f.write("    ENDIF\n")
    # the forest's HUD counter: a stone and how many he carries, 0-5
    digits = ["### #.# #.# #.# ###", ".#. ##. .#. .#. ###", "##. ..# .#. #.. ###", "##. ..# .#. ..# ##.", "#.# #.# ### ..# ..#", "### #.. ##. ..# ##."]
    stone = ["....", ".##.", "####", "####", ".##.", "...."]
    f.write("StoneCtr:\n")
    for d in digits:
        rows_ = d.split() + ["..."]
        for y in range(6):
            f.write(byte((stone[y] + "." + rows_[y]).replace(".", "0").replace("#", "1")) + "\n")
        f.write("    .byte 0, 0\n")
    f.write("    IF MAPSET == 2\n")
    for h in range(8):                                   # the HUD's clock in the dungeon (hours 0-6, then the empty one), 5 lines each
        for l in (hud_clock(h) if h < 7 else ["........"] * 5):
            f.write(byte(l.replace(".", "0").replace("#", "1")) + "\n")
    f.write("    ENDIF\n")
    f.write('    include "dtables.inc"\n')
    # floor items, top line first. Block 0 is empty, and one extra empty block follows.
    f.write("    align 256\nItemGfx:\n    IF MAPSET == 2\n")
    # the temple's copy: the dishes of the dinner room, in ids it has no use for otherwise
    temple = dict(zip((9, 10, 20, 21, 11, 12, 13, 14, 15, 16, 17, 18, 19, 29), ("dish_key", "dish_snake", "dish", "dish_empty", "bell", "bell", "bell", "bell", "idol", "ladder", "idol_left", "idol_right", "books", "clock")))
    tl = ["00000000"] * 8
    for i, n in enumerate(glyph_ids, 1):
        g_ = [blank, blank] + groups[temple[i]] if i in temple else full[n]
        tl += [l.replace(".", "0").replace("#", "1") for l in g_]
    # id 22: the sun room's lit tile, a solid bar 6 wide (drawn double width: 12, as wide as a slab of the floor) from line 2
    tl[176:184] = ["00000000"] * 2 + ["01111110"] * 6
    for h, gid in enumerate((23, 24, 25, 29, 26, 27, 28)):          # the sun room's clock on the floor, a picture a daylight hour: ids 23-28 and 29
        tl[8 * gid:8 * gid + 8] = ["00000000"] * 2 + [l.replace(".", "0").replace("#", "1") for l in clock6(h)]
    for l in tl:
        f.write(byte(l) + "\n")
    f.write("SnakeGfx:\n")                       # (its first 9 lines are empty: the extra empty block the table needs after its last glyph)
    sdata = ["00000000"] * (9 + 7 * 23 + 8 - 9 + 9)       # the dungeon's snake: its 7 frames one after the other, as in the forest
    for k in range(7):
        sdata[23 * k + 9:23 * k + 23] = [r.replace(".", "0").replace("#", "1") for r in snake_frame(k)]
    for l in sdata[:9 + 7 * 23 + 8 - 9 + 9 - 9]:
        f.write(byte(l) + "\n")
    f.write("    ENDIF\n    IF MAPSET == 0\n")
    f.write("    ds 8, 0\n")
    for n in glyph_ids:
        f.write(f"; {n}\n")
        for l in full[n]:
            f.write(byte(l) + "\n")
    f.write("    ds 16, 0\n    ENDIF\n    IF MAPSET == 1\n")
    # the forest's copy: most of the snake's frames are in the glyphs of people and things that are never in the forest
    # (ids 14-22, 24-27 and 30-31), the last two frames right after the table
    data = ["00000000"] * 8
    for n in glyph_ids:
        data += full[n]
    data += ["00000000"] * 16
    def put(at, frames):
        for k in frames:
            data[at:at + 9] = ["00000000"] * 9
            data[at + 9:at + 23] = [r.replace(".", "0").replace("#", "1") for r in snake_frame(k)]
            data[at + 23:at + 31] = ["00000000"] * 8
            at += 23
    put(14 * 8, [0, 1])
    put(24 * 8, [3])
    put(30 * 8, [4])
    data += ["00000000"] * 77
    put(len(data) - 77, [2, 5, 6])
    for l in data:
        f.write(byte(l) + "\n")
    f.write("    ENDIF\n")
    # HUD icons, bottom line first (the 48 pixel loop counts down)
    f.write("    align 256\nIcons:\n")
    f.write("    ds 8, 0\n")
    for n in items:
        f.write(f"; {n}\n")
        for l in reversed(full[n]):
            f.write(byte(l) + "\n")

# ---- text: a 3x5 font, strings as 48 pixels (6 columns of 5 rows, bottom up) for the two player trick
FONT = {
    " ": "... ... ... ... ...", "A": ".X. X.X XXX X.X X.X", "B": "XX. X.X XX. X.X XX.",
    "C": ".XX X.. X.. X.. .XX", "D": "XX. X.X X.X X.X XX.", "E": "XXX X.. XX. X.. XXX",
    "F": "XXX X.. XX. X.. X..", "G": ".XX X.. X.X X.X .XX", "H": "X.X X.X XXX X.X X.X",
    "I": "XXX .X. .X. .X. XXX", "J": "..X ..X ..X X.X .X.", "K": "X.X X.X XX. X.X X.X",
    "L": "X.. X.. X.. X.. XXX", "M": "X.X XXX XXX X.X X.X", "N": "XX. X.X X.X X.X X.X",
    "O": ".X. X.X X.X X.X .X.", "P": "XX. X.X XX. X.. X..", "Q": ".X. X.X X.X XXX .XX",
    "R": "XX. X.X XX. X.X X.X", "S": ".XX X.. .X. ..X XX.", "T": "XXX .X. .X. .X. .X.",
    "U": "X.X X.X X.X X.X XXX", "V": "X.X X.X X.X X.X .X.", "W": "X.X X.X XXX XXX X.X",
    "X": "X.X X.X .X. X.X X.X", "Y": "X.X X.X .X. .X. .X.", "Z": "XXX ..X .X. X.. XXX",
    "0": "XXX X.X X.X X.X XXX", "1": ".X. XX. .X. .X. XXX", "2": "XX. ..X .X. X.. XXX",
    "3": "XX. ..X .X. ..X XX.", "4": "X.X X.X XXX ..X ..X", "5": "XXX X.. XX. ..X XX.",
    "6": ".XX X.. XXX X.X XXX", "7": "XXX ..X .X. .X. .X.", "8": "XXX X.X XXX X.X XXX",
    "9": "XXX X.X XXX ..X XX.", "(": ".X. X.. X.. X.. .X.", ")": ".X. ..X ..X ..X .X.",
    "-": "... ... XXX ... ...", "?": "XX. ..X .X. ... .X.", ",": "... ... ... .X. X..", "'": ".X. .X. ... ... ...", "!": ".X. .X. .X. ... .X.", ".": "... ... ... ... .X.",
}


def text_bytes(s):
    assert len(s) <= 12, s
    left = (48 - (len(s) * 4 - 1)) // 2
    bitmap = [[0] * 48 for _ in range(5)]
    for i, ch in enumerate(s):
        for y, line in enumerate(FONT[ch].split()):
            for x, p in enumerate(line):
                if p == "X":
                    bitmap[y][left + i * 4 + x] = 1
    out = []
    for col in range(6):
        for y in range(4, -1, -1):
            out.append(sum(bitmap[y][col * 8 + b] << (7 - b) for b in range(8)))
    return out


title_labels = ("TxTitle1", "TxTitle2", "TxCopy1", "TxCopy2", "TxStart", "TxNewGame", "TxContinue")
with open(out / "text.inc", "w") as main_f, open(out / "introtext.inc", "w") as intro_f:
    for f in (main_f, intro_f):
        f.write("; generated by tools/gen.py from art/texts.txt, do not edit\n")
    for line in (art / "texts.txt").read_text().splitlines():
        if not line.strip() or line.startswith("#"):
            continue
        label, text = (x.strip() for x in line.split("=", 1))
        vals = text_bytes(text)
        # 32 byte alignment: a string never crosses a page, which would cost a cycle in the text loop. The title's
        # strings are in its bank; PASSWORD is a line of the title menu too
        where = [(intro_f, label)] if label in title_labels else [(main_f, label)]
        if label == "TxPassword":
            where.append((intro_f, "TxPassword2"))
        for f, name in where:
            f.write(f"    align 32\n{name}:    ; {text}\n")
            f.write("    .byte " + ",".join(f"${v:02x}" for v in vals) + "\n")
# ---- dialogs: bank 5. Strings like the ones above, and per dialog its three lines (string ids, 0 = none) and colour.
dialogs, strings = [], {}
for line in (art / "dialogs.txt").read_text().splitlines():
    if not line.strip() or line.startswith("#"):
        continue
    if line.startswith("["):
        head = line.strip().strip("[]").split()
        dialogs.append([head[0], head[1] if len(head) > 1 else "$1E", []])
    else:
        t = line.strip()
        dialogs[-1][2].append(strings.setdefault(t, len(strings) + 1))
assert len(strings) < 256 and len(dialogs) < 255
with open(out / "dialogid.inc", "w") as f:
    f.write("; generated by tools/gen.py from art/dialogs.txt, do not edit\n")
    for i, (name, _, _) in enumerate(dialogs, 1):
        f.write(f"DLG_{name.upper()} = {i}\n")
with open(out / "dialog.inc", "w") as f:
    f.write("; generated by tools/gen.py from art/dialogs.txt, do not edit\n")
    for t, i in strings.items():
        f.write(f"    align 32\nDlgTx{i}:    ; {t}\n    .byte " + ",".join(f"${v:02x}" for v in text_bytes(t)) + "\n")
    def table(label, vals):
        f.write(f"{label}:\n    .byte " + ",".join(["0"] + vals) + "\n")
    table("DlgLo", [f"<DlgTx{i}" for i in strings.values()])
    table("DlgHi", [f">DlgTx{i}" for i in strings.values()])
    for d in dialogs:
        assert 1 <= len(d[2]) <= 3, d[0]
    for k in range(3):
        table(f"DlgL{k + 1}", [str(d[2][k] if k < len(d[2]) else 0) for d in dialogs])
    f.write("DlgCol:\n    .byte 0\n" + "".join(f"    COLB {d[1]}\n" for d in dialogs))      # (colours: macros.inc turns them into PAL ones)
    table("DlgWait", [str((121, 132, 143)[len(d[2]) - 1]) for d in dialogs])    # where the text starts: centred
# ---- the title screen (bank 1 reads these: the kernel's tables are in bank 0). Top line first, one zero line after the
# last so the sprite register ends up empty. Items: 8 bytes each, id 0 = nothing.
with open(out / "lifthero.inc", "w") as f:             # the lift's picture is in bank 3: its own copy of the hero (16 lines)
    f.write("; generated by tools/gen.py, do not edit\nLiftHero:\n")
    for l in groups["stand"]:
        f.write(byte(l) + "\n")
with open(out / "intro.inc", "w") as f:
    f.write("; generated by tools/gen.py, do not edit\n")
    f.write("IntroPlayer:\n")
    for l in [blank] * 4 + groups["stand"] + [blank] * 5:    # the ring draws 25 lines: the player sits in their middle
        f.write(byte(l) + "\n")
    f.write("IntroItems:\n    ds 8, 0\n")
    for n in items[:4] + ["checkpoint"]:              # the ring shows the save point, not the coin
        f.write(f"; {n}\n")
        for l in groups[n]:
            f.write(byte(l) + "\n")
        f.write("    .byte 0, 0\n")
# ---- password characters: 32 symbols, one 8 pixel glyph each (bottom row first, like the strings), then blank and cursor
with open(out / "pwfont.inc", "w") as f:
    f.write("; generated by tools/gen.py, do not edit\n    align 256\nPwFont:\n")
    glyphs = [FONT[c].split() for c in "023456789ABCDEFGHJKLMNPQRSTUVWXY "] + [["...", "...", "...", "XXX", "XXX"]]
    for rows_ in glyphs:
        vals = [sum(1 << (5 - x) for x, q in enumerate(r) if q == "X") for r in reversed(rows_)]
        f.write("    .byte " + ",".join(f"${v:02x}" for v in vals) + "\n")
# ---- the river (bank 3). The boat's table is indexed by the river line; the objects' glyphs by a pointer offset by their
# top line, so each has zeros around it for as far as it is read.
rv, cur = {}, None
for line in (art / "river.txt").read_text().splitlines():
    line = line.strip()
    if not line or line.startswith("# "):
        continue
    if line.startswith("["):
        cur = line.strip("[]")
        rv[cur] = []
    else:
        assert len(line) == 8, line
        rv[cur].append(line.replace(".", "0").replace("#", "1"))
assert all(len(g) == 16 for g in rv.values())
with open(out / "river.inc", "w") as f:
    f.write("; generated by tools/gen.py from art/river.txt, do not edit\n    align 256\nRvBoat:\n")
    for l in [blank] * 4 + rv["boat"] + [blank] * 156:
        f.write(byte(l) + "\n")
    names = ["stump", "bush", "rock", "fish"]
    f.write("    ds 96, 0\nRvNone:\n    ds 112, 0\n")
    for n in names:
        f.write(f"Rv_{n}:\n")
        for l in rv[n]:
            f.write(byte(l) + "\n")
        f.write("    ds 112, 0\n")
    f.write("RvGlo:  .byte <RvNone, " + ", ".join(f"<Rv_{n}" for n in names) + "\n")
    f.write("RvGhi:  .byte >RvNone, " + ", ".join(f">Rv_{n}" for n in names) + "\n")
print("gen ok")

# ---- the mine cart (bank 3): the track's rows, as (wall cells on each side, first cell of the middle island, 20 = none),
# drawn in a reflected playfield of 20 cells a side; the sprites; and the chunks the track is made of.
MT_ROWS = [(2, 20), (4, 20), (7, 20), (10, 20), (13, 20), (2, 18), (2, 16), (2, 14), (2, 19)]
MT_CART = ["..####..", "########", "#......#", "#.####.#", "#.####.#", "#.####.#", "#.####.#", "#.####.#",
           "#......#", "########", "##.##.##", ".##..##."]
MT_FOE = ["........", "........", "..####..", ".#.##.#.", ".######.", "..####..", ".##..##.", ".##..##."]
MT_LURK = ["........", "........", "#..##..#", "########", ".######.", "..#..#..", ".#....#.", "#......#"]      # the one that waits: a bat
# a chunk is its rows, top of the screen last (it comes down), bit 7 = an enemy rides in it. 0 = open. $FF ends it
E = 0x80
LK = 0x40       # a lurker: still until the cart is near, then it goes to the cart's side
MT_CHUNKS = [
    [0] * 14,
    [0, 1, 2, 3, 4, 4, 4, 4 | E | LK, 4, 4, 4, 4, 3, 2, 1, 0, 0],
    [0, 8, 5, 6, 7, 7, 7, 7 | E, 7, 7, 7, 6, 5, 8, 0, 0],
    [0, 0, 0 | E, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    [0, 1, 1 | E | LK, 2, 5, 6, 6, 6, 5, 2, 3, 3, 2, 1, 0, 0],
]


def lanes(a, b):
    """Where an enemy's left edge may be in a row, for the one or two open stretches of it (x >= 25: 0 is "no enemy" to the kernel, and x - 24 is what it gets)."""
    iv = [(4 * a, 160 - 4 * a)] if b >= 20 else [(4 * a, 4 * b), (160 - 4 * b, 160 - 4 * a)]
    out = [(max(25, lo + 3), hi - 8 - 3) for lo, hi in iv]
    return out * 2 if len(out) == 1 else out


def pf(a, b):
    cells = [c < a or c >= b for c in range(20)]
    p0 = sum(1 << (4 + c) for c in range(4) if cells[c])
    p1 = sum(1 << (7 - (c - 4)) for c in range(4, 12) if cells[c])
    p2 = sum(1 << (c - 12) for c in range(12, 20) if cells[c])
    return p0, p1, p2


with open(out / "mine.inc", "w") as f:
    f.write("; generated by tools/gen.py, do not edit\n    align 256\nMtPage:\n")
    f.write("MtZero:\n    ds 9, 0\nMtFoe:\n")
    for l in MT_FOE + ["00000000"]:
        f.write(byte(l.replace(".", "0").replace("#", "1")) + "\n")
    f.write("MtLurk:\n")
    for l in MT_LURK + ["00000000"]:
        f.write(byte(l.replace(".", "0").replace("#", "1")) + "\n")
    f.write("MtCart:\n    ds 8, 0\n")
    for l in MT_CART:
        f.write(byte(l.replace(".", "0").replace("#", "1")) + "\n")
    f.write("    ds 8, 0\nMtShot:\n    ds 8, 0\n    ds 6, 2\n    ds 8, 0\n")
    rows = [pf(a, b) for a, b in MT_ROWS]
    for k in range(3):
        f.write(f"MtPF{k}:\n    .byte " + ", ".join(f"${r[k]:02x}" for r in rows) + "\n")
    # (in these tables, and in mE, an enemy's x is x - 24: what the kernel's divide loop takes, and never 0)
    ln = [lanes(a, b) for a, b in MT_ROWS]
    for name, fn in (("MtL1", lambda r: r[0][0]), ("MtH1", lambda r: r[0][1]), ("MtL2", lambda r: r[1][0]), ("MtH2", lambda r: r[1][1])):
        f.write(f"{name}:\n    .byte " + ", ".join(str(fn(r) - 24) for r in ln) + "\n")
    # where an enemy starts in a row: a third and two thirds of the way along the open part, or the middle of each of two
    start_l = [(r[0][0] + r[0][1]) // 2 if r[0] != r[1] else r[0][0] + (r[0][1] - r[0][0]) // 3 for r in ln]
    start_r = [(r[1][0] + r[1][1]) // 2 if r[0] != r[1] else r[0][0] + 2 * (r[0][1] - r[0][0]) // 3 for r in ln]
    f.write("MtEnL:\n    .byte " + ", ".join(str(v - 24) for v in start_l) + "\n")
    f.write("MtEnR:\n    .byte " + ", ".join(str(v - 24) for v in start_r) + "\n")
    f.write("MtChunk:\n")
    starts = []
    pos = 0
    for c in MT_CHUNKS:
        starts.append(pos)
        f.write("    .byte " + ", ".join(f"${v:02x}" for v in c + [0xFF]) + "\n")
        pos += len(c) + 1
    f.write("MtStart:\n    .byte " + ", ".join(str(s) for s in starts[1:]) + "\n")
