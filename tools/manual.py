#!/usr/bin/env python3
"""The instruction manual, in the style of the Atari 2600 booklets of the 80s: docs/Temple_of_Fate_Manual.pdf.
A 5.5 x 8.25 inch booklet (the cover art is 2:3), 24 pages (a multiple of 4, as it would be stapled).
Art from art/ (front cover, back cover, two full page plates, the logo in every footer), and the game's own sprites
(art/sprites.txt, art/river.txt) at the bottom right of each page.   usage: python3 tools/manual.py   (needs reportlab, pillow, numpy)"""
import io, os, re, sys
import numpy as np
from PIL import Image
from reportlab.lib.colors import HexColor, white, black
from reportlab.lib.enums import TA_CENTER, TA_LEFT
from reportlab.lib.styles import ParagraphStyle
from reportlab.lib.units import inch
from reportlab.lib.utils import ImageReader
from reportlab.pdfgen import canvas as pdfcanvas
from reportlab.platypus import (BaseDocTemplate, Flowable, Frame, KeepTogether, NextPageTemplate, PageBreak, PageTemplate,
                                Paragraph, Spacer, Table, TableStyle)

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ART = os.path.join(ROOT, "art")
OUT = os.path.join(ROOT, "docs", "Temple_of_Fate_Manual.pdf")

W, H = 5.5 * inch, 8.25 * inch
M = 34                      # side margin
FOOT = 56                   # the footer
TOP = 28                    # room above the text for the stripes
SPR = 70                    # the strip above the footer where the sprite stands: text goes round it
SPR_W = 84

PAPER = HexColor("#F5ECD6")
INK = HexColor("#1B1410")
RED = HexColor("#B8321A")
ORANGE = HexColor("#E8691E")
YELLOW = HexColor("#F2AE1B")
DARK = HexColor("#2A1A10")
SOFT = HexColor("#E9DCBC")
STRIPES = (YELLOW, ORANGE, RED)

# ------------------------------------------------------------------------------------------------------------ styles
BODY = ParagraphStyle("body", fontName="Helvetica", fontSize=9.4, leading=12.8, textColor=INK, spaceAfter=5)
SMALL = ParagraphStyle("small", parent=BODY, fontSize=8.3, leading=11, spaceAfter=3)
H1 = ParagraphStyle("h1", fontName="Helvetica-Bold", fontSize=22, leading=24, textColor=RED, spaceAfter=3, spaceBefore=0)
H2 = ParagraphStyle("h2", fontName="Helvetica-Bold", fontSize=11.6, leading=14, textColor=INK, spaceBefore=8, spaceAfter=3)
KICK = ParagraphStyle("kick", fontName="Helvetica-Bold", fontSize=7.5, leading=9, textColor=ORANGE, spaceAfter=1)
CELL = ParagraphStyle("cell", parent=BODY, fontSize=8.8, leading=11.2, spaceAfter=0)
CELLB = ParagraphStyle("cellb", parent=CELL, fontName="Helvetica-Bold")
BUL = ParagraphStyle("bul", parent=BODY, fontSize=9.1, leading=12.2, leftIndent=11, bulletIndent=0, spaceAfter=2.6)
TOCS = ParagraphStyle("toc", parent=BODY, fontSize=10.5, leading=17, spaceAfter=0)
CAP = ParagraphStyle("cap", parent=SMALL, alignment=TA_CENTER, textColor=HexColor("#6A5A48"))
QUOTE = ParagraphStyle("quote", parent=BODY, fontName="Helvetica-Oblique", leftIndent=8, rightIndent=8, textColor=HexColor("#4A3A2A"))

# ------------------------------------------------------------------------------------------------------------ sprites
def read_sprites():
    s, name = {}, None
    for path in ("sprites.txt", "river.txt"):
        for ln in open(os.path.join(ART, path)):
            ln = ln.rstrip("\n")
            m = re.match(r"\[(\w+)\]", ln)
            if m: name = m[1]; s[name] = []
            elif name and re.fullmatch(r"[.#]{8}", ln): s[name].append(ln)
    # the ones that are in tools/gen.py (the dungeon's rat, the mine cart and its enemies, the sun)
    s["rat"] = ["..##....", ".####...", "#######.", ".#######", "..#####.", "..#..#..", ".#....#.", "........"]
    s["cart"] = ["..####..", "########", "#......#", "#.####.#", "#.####.#", "#.####.#", "#.####.#", "#.####.#", "#......#", "########", "##.##.##", ".##..##."]
    s["crab"] = ["........", "........", "..####..", ".#.##.#.", ".######.", "..####..", ".##..##.", ".##..##."]
    s["bat"] = ["........", "........", "#..##..#", "########", ".######.", "..#..#..", ".#....#.", "#......#"]
    s["ghost"] = s["ghost_top"] + s["ghost_lo"]
    s["guard"] = s["guard_top"] + s["person_bottom"]
    s["sun"] = ["...##...", ".#.##.#.", "..####..", ".######.", "########", "########", "########", "########", ".######.", "..####..", ".#.##.#.", "...##..."]
    return s

SPRITES = read_sprites()
COLOR = dict(player="#C98B52", stand="#C98B52", player2="#C98B52", snake="#3E9B45", rat="#8B7B6A", cart="#9A6A38", crab="#D23A2A",
             bat="#4CAF3C", sun="#F2C21A", boat="#B07040", fish="#E8703A", key="#4CAF3C", whip="#B07840", torch="#9AA0A8",
             revolver="#7C8088", coin="#F2C21A", flute="#D8C090", shovel="#9A8060", compass="#D4A62A", clock="#E8E0C8",
             idol="#C9A050", bell="#E8B830", ghost="#9FB0D0", guard="#C03030", ghost_top="#DDE4F0", priest_top="#8A4A9A", mayor_top="#4A7AB0", statue_top="#A09890",
             guard_top="#C03030", bartender_top="#C07A4A", stump="#8A5A30", bush="#3E9B45", rock="#8A8A8A", ladder="#B07840", books="#A05A30")

def draw_sprite(c, name, x, y, scale, color=None):
    """The sprite's bottom left at (x, y); a pixel is `scale` points. Rows trimmed of empty lines at both ends."""
    rows = SPRITES[name]
    while rows and set(rows[0]) == {"."}: rows = rows[1:]
    while rows and set(rows[-1]) == {"."}: rows = rows[:-1]
    c.setFillColor(HexColor(color or COLOR.get(name, "#C98B52")))
    for j, r in enumerate(rows):
        for i, ch in enumerate(r):
            if ch == "#": c.rect(x + i * scale, y + (len(rows) - 1 - j) * scale, scale + 0.15, scale + 0.15, stroke=0, fill=1)
    return len(rows) * scale

class Sprite(Flowable):
    def __init__(self, name, scale=3, w=None, h=None):
        super().__init__(); self.name, self.scale = name, scale
        rows = [r for r in SPRITES[name] if set(r) != {"."}]
        self.w, self.h = w or 8 * scale, h or len(rows) * scale
        if h and len(rows) * self.scale > h - 4:          # taller than its cell: shrink to fit, never spill over the row above
            self.scale = (h - 4) / len(rows)
    def wrap(self, aw, ah): return self.w, self.h
    def draw(self): draw_sprite(self.canv, self.name, (self.w - 8 * self.scale) / 2, 0, self.scale)

# ------------------------------------------------------------------------------------------------------------ pictures
def jpeg(path, crop_bottom=0, q=88):
    im = Image.open(path).convert("RGB")
    if crop_bottom: im = im.crop((0, 0, im.width, im.height - crop_bottom))
    b = io.BytesIO(); im.save(b, "JPEG", quality=q, optimize=True); b.seek(0)
    return ImageReader(b), im.size

def logo_image():
    """The title logo with a transparent background (white to alpha), cropped to the lettering."""
    im = np.asarray(Image.open(os.path.join(ART, "logo.webp")).convert("RGB")).astype(float)
    a = 1 - im.min(axis=2) / 255.0
    a = np.clip((a - 0.03) / 0.97, 0, 1)
    rgb = np.where(a[..., None] > 0.004, (im - (1 - a[..., None]) * 255) / np.maximum(a[..., None], 0.004), 0)
    out = np.dstack([np.clip(rgb, 0, 255), a * 255]).astype(np.uint8)
    img = Image.fromarray(out, "RGBA")
    img = img.crop(img.getchannel("A").point(lambda v: 255 if v > 12 else 0).getbbox())
    b = io.BytesIO(); img.save(b, "PNG"); b.seek(0)
    return ImageReader(b), img.size

COVER, _ = jpeg(os.path.join(ART, "cover_002.png"))
BACK, _ = jpeg(os.path.join(ART, "Templo do Destino_ Aventura na Selva.png"))
PLATE_LEVERS, PL_SIZE = jpeg(os.path.join(ART, "lever_puzzle_022.png"), crop_bottom=140)
PLATE_CART, PC_SIZE = jpeg(os.path.join(ART, "mine_cart.png"), crop_bottom=140)
LOGO, LOGO_SIZE = logo_image()

# ------------------------------------------------------------------------------------------------------------ page parts
class Book:
    toc = {}                # key -> page, filled by the first pass
    sprites = ["stand"]
    n = 0

def stripes(c, y, h=1.7, gap=0.5, x0=0, x1=None):
    x1 = W if x1 is None else x1
    for k, col in enumerate(STRIPES):
        c.setFillColor(col); c.rect(x0, y + (2 - k) * (h + gap), x1 - x0, h, stroke=0, fill=1)

def footer(c, doc):
    c.setFillColor(PAPER); c.rect(0, 0, W, FOOT, stroke=0, fill=1)
    stripes(c, FOOT - 8)
    lh = 34; lw = lh * LOGO_SIZE[0] / LOGO_SIZE[1]
    c.drawImage(LOGO, M, 9, lw, lh, mask="auto")
    c.setFillColor(INK); c.setFont("Helvetica-Bold", 8)
    c.drawRightString(W - M, 20, str(doc.page))
    c.setFont("Helvetica", 6.2); c.setFillColor(HexColor("#6A5A48"))
    c.drawRightString(W - M, 11, "INSTRUCTION MANUAL")

def on_cover(c, doc):
    c.drawImage(COVER, 0, 0, W, H)

def on_back(c, doc):
    c.drawImage(BACK, 0, 0, W, H)
    c.saveState(); c.setFillColor(HexColor("#120A06")); c.setFillAlpha(0.80)
    c.roundRect(24, 58, W - 48, 150, 8, stroke=0, fill=1); c.restoreState()
    stripes(c, 200, x0=24, x1=W - 24)
    y = 186
    c.setFillColor(HexColor("#F6C21A")); c.setFont("Helvetica-Bold", 10.5)
    c.drawString(38, y, "THE CURSE IS REAL. THE IDOL IS WAITING.")
    c.setFillColor(HexColor("#F5ECD6")); c.setFont("Helvetica", 7.8)
    for ln in ("Talk your way out of a nightclub, fly, raft and wade through the jungle,",
               "solve the temple's riddles, outrun the mine cart and cut the rope",
               "bridge behind you. One joystick, one button, and one chance",
               "to lift the curse of Karmapore.",
               "",
               "Atari 2600 · one player · joystick (left port) · optional SaveKey / AtariVox (right port)",
               "Saves your progress, or gives you a password."):
        y -= 11.5; c.drawString(38, y, ln)
    c.setFillColor(HexColor("#B9A98C")); c.setFont("Helvetica", 5.9)
    c.drawString(38, 65, "Temple of Fate is an independent, free homebrew game (GPL v2). Atari and Atari 2600 are trademarks of their")
    c.drawString(38, 58.5, "owners; this game is not made, sold or endorsed by them.   © Iuri Fiedoruk")

def on_text(c, doc):
    c.setFillColor(PAPER); c.rect(0, 0, W, H, stroke=0, fill=1)
    stripes(c, H - 14)
    footer(c, doc)

# who stands in the corner of each page: the player on a few, the rest are the game's creatures, vehicles and hazards,
# none twice within six pages
PAGE_SPRITE = {2: "stand", 3: "idol", 4: "key", 5: "player", 6: "whip", 7: "coin", 8: "snake", 9: "compass", 10: "guard", 11: "boat",
               12: "ghost", 13: "bush", 15: "bell", 16: "torch", 17: "rat", 19: "crab", 20: "player2", 21: "shovel",
               22: "revolver", 23: "sun"}

def on_text_end(c, doc):
    name = PAGE_SPRITE.get(doc.page, "stand")
    rows = [r for r in SPRITES[name] if set(r) != {"."}]
    scale = 4 if len(rows) <= 8 else 3.6 if len(rows) <= 12 else 3.2
    h = len(rows) * scale
    x = W - M - 8 * scale - 4
    c.saveState()
    c.setFillColor(SOFT); c.setStrokeColor(HexColor("#CDBB90")); c.setLineWidth(0.6)
    c.roundRect(x - 9, FOOT + 6, 8 * scale + 18, h + 14, 5, stroke=1, fill=1)
    draw_sprite(c, name, x, FOOT + 13, scale)
    c.restoreState()

def on_plate(art, size):
    def f(c, doc):
        c.setFillColor(PAPER); c.rect(0, 0, W, H, stroke=0, fill=1)
        ah = W * size[1] / size[0]
        c.drawImage(art, 0, H - ah, W, ah)
        footer(c, doc)
    return f

class Mark(Flowable):
    """Nothing to see: where a section starts (for the contents) and which sprites stand at the bottom of its pages."""
    def __init__(self, key=None, sprites=None): super().__init__(); self.key, self.sp = key, sprites
    def wrap(self, aw, ah): return 0, 0
    def draw(self):
        if self.key: Book.toc[self.key] = self.canv.getPageNumber()
        if self.sp: Book.sprites, Book.n = self.sp, 0

class Doc(BaseDocTemplate):
    def __init__(self, path):
        super().__init__(path, pagesize=(W, H), leftMargin=M, rightMargin=M, topMargin=TOP, bottomMargin=FOOT + SPR,
                         title="Temple of Fate — Instruction Manual", author="Iuri Fiedoruk",
                         subject="Instruction manual for the Atari 2600 game Temple of Fate")
        fw = W - 2 * M
        none = [Frame(0, 0, 4, 4, id="n", leftPadding=0, rightPadding=0, topPadding=0, bottomPadding=0)]
        main = Frame(M, FOOT + SPR, fw, H - FOOT - SPR - TOP, id="main", leftPadding=0, rightPadding=0, topPadding=0, bottomPadding=0)
        self.addPageTemplates([
            PageTemplate(id="cover", frames=none, onPage=on_cover, autoNextPageTemplate="text"),
            PageTemplate(id="text", frames=[main], onPage=on_text, onPageEnd=on_text_end),
            PageTemplate(id="levers", frames=none, onPage=on_plate(PLATE_LEVERS, PL_SIZE)),
            PageTemplate(id="cart", frames=none, onPage=on_plate(PLATE_CART, PC_SIZE)),
            PageTemplate(id="back", frames=none, onPage=on_back),
        ])

# ------------------------------------------------------------------------------------------------------------ pieces
def P(t, s=BODY): return Paragraph(t, s)
def B(t): return Paragraph(t, BUL, bulletText="•")

def head(kicker, title):
    return [P(kicker.upper(), KICK), P(title, H1), Rule()]

class Rule(Flowable):
    def wrap(self, aw, ah): self.aw = aw; return aw, 9
    def draw(self): stripes(self.canv, 1, h=1.5, gap=0.5, x1=self.aw)

def box(title, rows):
    body = [P("<b>%s</b>" % title.upper(), ParagraphStyle("bt", parent=SMALL, textColor=RED, fontSize=8.2, spaceAfter=2))]
    body += [P(r, SMALL) for r in rows]
    t = Table([[body]], colWidths=[W - 2 * M])
    t.setStyle(TableStyle([("BOX", (0, 0), (-1, -1), 1.1, RED), ("BACKGROUND", (0, 0), (-1, -1), HexColor("#FBF4E2")),
                           ("LEFTPADDING", (0, 0), (-1, -1), 7), ("RIGHTPADDING", (0, 0), (-1, -1), 7),
                           ("TOPPADDING", (0, 0), (-1, -1), 5), ("BOTTOMPADDING", (0, 0), (-1, -1), 3)]))
    return t

def table(rows, widths, head_row=True):
    t = Table(rows, colWidths=widths, repeatRows=1 if head_row else 0)
    st = [("VALIGN", (0, 0), (-1, -1), "TOP"), ("LINEBELOW", (0, 0), (-1, -1), 0.4, HexColor("#CDBB90")),
          ("TOPPADDING", (0, 0), (-1, -1), 2.6), ("BOTTOMPADDING", (0, 0), (-1, -1), 2.6),
          ("LEFTPADDING", (0, 0), (-1, -1), 4), ("RIGHTPADDING", (0, 0), (-1, -1), 4)]
    if head_row: st += [("BACKGROUND", (0, 0), (-1, 0), DARK), ("TEXTCOLOR", (0, 0), (-1, 0), white)]
    t.setStyle(TableStyle(st)); return t

def th(t): return Paragraph("<b>%s</b>" % t, ParagraphStyle("th", parent=CELL, textColor=white, fontSize=8.2))

class Hud(Flowable):
    """The status bar of the game, drawn the way it looks: four slots, the cursor under the chosen one, and the hearts."""
    def wrap(self, aw, ah): self.aw = aw; return aw, 86
    def draw(self):
        c = self.canv; w = self.aw
        c.translate(0, -4)
        c.setFillColor(black); c.roundRect(0, 28, w, 56, 4, stroke=0, fill=1)
        x0 = 22
        for k, name in enumerate(("whip", "revolver", "coin", "flute")):
            x = x0 + k * 46
            c.setStrokeColor(HexColor("#555555")); c.setLineWidth(0.8); c.rect(x, 42, 34, 34, stroke=1, fill=0)
            rows = [r for r in SPRITES[name] if set(r) != {"."}]
            draw_sprite(c, name, x + 17 - 12, 59 - len(rows) * 1.5, 3)
        c.setFillColor(white); c.circle(x0 + 46 + 17, 36, 3.2, stroke=0, fill=1)
        for k in range(3):                      # hearts
            hx = w - 70 + k * 20
            c.setFillColor(HexColor("#D9302A"))
            p = c.beginPath(); p.moveTo(hx + 7, 49); p.curveTo(hx - 5, 62, hx + 3, 74, hx + 7, 66); p.curveTo(hx + 11, 74, hx + 19, 62, hx + 7, 49); c.drawPath(p, stroke=0, fill=1)
        c.setFillColor(INK); c.setFont("Helvetica-Bold", 7.4)
        c.drawString(x0, 14, "THE FOUR POCKETS")
        c.setFont("Helvetica", 7); c.drawString(x0 + 100, 14, "(the white dot is the cursor)")
        c.setFont("Helvetica-Bold", 7.4); c.drawRightString(w - 4, 14, "HEARTS")

class Joy(Flowable):
    """A joystick seen from above, with the directions and the button."""
    def wrap(self, aw, ah): return 120, 70
    def draw(self):
        c = self.canv
        c.setFillColor(DARK); c.roundRect(0, 4, 120, 62, 6, stroke=0, fill=1)
        c.setFillColor(HexColor("#555555")); c.circle(40, 35, 17, stroke=0, fill=1)
        c.setFillColor(HexColor("#222222")); c.circle(40, 35, 9, stroke=0, fill=1)
        c.setFillColor(RED); c.circle(96, 35, 11, stroke=0, fill=1)
        c.setFillColor(white); c.setFont("Helvetica-Bold", 7)
        c.drawCentredString(40, 55, "▲"); c.drawCentredString(40, 12, "▼"); c.drawCentredString(16, 33, "◀"); c.drawCentredString(64, 33, "▶")
        c.setFont("Helvetica-Bold", 6); c.drawCentredString(96, 32.5, "FIRE")

class Legend(Flowable):
    """A row of sprites with a name under each: who is who."""
    def __init__(self, entries, scale=3.4): super().__init__(); self.e, self.sc = entries, scale
    def wrap(self, aw, ah): self.aw = aw; return aw, 16 * self.sc + 16
    def draw(self):
        c = self.canv; n = len(self.e); cw = self.aw / n
        for k, (name, label) in enumerate(self.e):
            rows = [r for r in SPRITES[name] if set(r) != {"."}]
            h = len(rows) * self.sc
            c.setFillColor(SOFT); c.setStrokeColor(HexColor("#CDBB90")); c.setLineWidth(0.5)
            c.roundRect(k * cw + 3, 12, cw - 6, 16 * self.sc + 4, 4, stroke=1, fill=1)
            draw_sprite(c, name, k * cw + cw / 2 - 4 * self.sc, 14 + (16 * self.sc - h) / 2, self.sc)
            c.setFillColor(INK); c.setFont("Helvetica-Bold", 7.2); c.drawCentredString(k * cw + cw / 2, 2, label)

class Grid(Flowable):
    """A map of rooms in rows, drawn the way the game lays them out."""
    def __init__(self, rows, hi=(), h=34): super().__init__(); self.r, self.hi, self.rh = rows, hi, h
    def wrap(self, aw, ah): self.aw = aw; return aw, len(self.r) * (self.rh + 6)
    def draw(self):
        c = self.canv; n = len(self.r[0]); cw = self.aw / n
        for j, row in enumerate(self.r):
            for i, name in enumerate(row):
                x, y = i * cw + 2, (len(self.r) - 1 - j) * (self.rh + 6) + 3
                c.setFillColor(HexColor("#F2D9A0") if name in self.hi else HexColor("#FBF4E2")); c.setStrokeColor(DARK); c.setLineWidth(1)
                c.roundRect(x, y, cw - 4, self.rh, 3, stroke=1, fill=1)
                c.setFillColor(INK); c.setFont("Helvetica-Bold", 7.4)
                lines = name.split("|")
                for q, ln in enumerate(lines): c.drawCentredString(x + (cw - 4) / 2, y + self.rh / 2 + (len(lines) - 1) * 4.2 - q * 8.4 - 2.6, ln)

class TempleMap(Flowable):
    """The temple's rooms and how they are joined."""
    def wrap(self, aw, ah): self.aw = aw; return aw, 5 * 36 + 6
    def draw(self):
        c = self.canv; bw, bh = 104, 24
        cx = (self.aw - 2 * bw - 40) / 2
        pos = {"door": (0, 4, "The jungle door"), "dinner": (0, 3, "Dinner room"), "library": (1, 3, "Library"),
               "hall": (0, 2, "Hall of idols"), "bell": (1, 2, "Bell room"), "gallery": (0, 1, "Dark gallery"),
               "ritual": (0, 0, "Ritual room"), "dungeon": (1, 0, "The dungeon")}
        def xy(k): i, j, _ = pos[k]; return cx + i * (bw + 40), 4 + j * 36
        c.setStrokeColor(DARK); c.setLineWidth(1.4)
        for a, b in (("door", "dinner"), ("dinner", "library"), ("dinner", "hall"), ("library", "bell"), ("hall", "bell"),
                     ("hall", "gallery"), ("gallery", "ritual"), ("ritual", "dungeon")):
            (xa, ya), (xb, yb) = xy(a), xy(b)
            c.line(xa + bw / 2, ya + bh / 2, xb + bw / 2, yb + bh / 2)
        for k in pos:
            x, y = xy(k); name = pos[k][2]
            c.setFillColor(HexColor("#F2D9A0") if k in ("door", "dungeon") else HexColor("#FBF4E2")); c.setStrokeColor(DARK)
            c.roundRect(x, y, bw, bh, 3, stroke=1, fill=1)
            c.setFillColor(INK); c.setFont("Helvetica-Bold", 7.6); c.drawCentredString(x + bw / 2, y + 8, name)
        x, y = xy("ritual"); c.setFont("Helvetica-Oblique", 6.8); c.setFillColor(RED)
        c.drawCentredString(x + bw + 20, y + 14, "ladder")

def item_row(name, title, text):
    return [Sprite(name, 3, w=34, h=36) if name else "", [P("<b>%s</b>" % title, CELLB), P(text, CELL)]]

def rooms_table(rows):
    data = [[th("Room"), th("What you do")]] + [[P("<b>%s</b>" % a, CELL), P(b, CELL)] for a, b in rows]
    return table(data, [78, W - 2 * M - 78])

# ------------------------------------------------------------------------------------------------------------ the book
def story():
    s = []
    s += [Spacer(1, 1), PageBreak()]                  # the cover is the first page; the text pages follow it
    s += [Mark(None, ["stand"])]
    s += head("Prologue", "THE CURSE<br/>OF KARMAPORE")
    s += [Spacer(1, 4),
          P("For three generations the village of Karmapore, at the edge of the great jungle, was a quiet and happy place. Then, "
            "one night, the <b>Kismet Stone</b> — the sacred idol that watched over the village from its temple — was stolen."),
          P("Since then the wells have turned bitter and the fields have gone to dust. The villagers whisper of a curse, and nobody "
            "leaves their houses after dark."),
          P("The trail begins far from Karmapore, in a smoky nightclub where a man will sell you the way there. You are an adventurer "
            "with a worn hat, a coiled whip and a rare talent for finding trouble. The plane, the river, the jungle and an old, angry "
            "temple stand between you and the idol."),
          P("Find it. Bring back what was taken. And when the temple starts to fall, <i>run</i>."),
          Spacer(1, 6),
          box("Quick start", ["1. Switch the console <b>off</b> and push the cartridge in.",
                               "2. Plug a joystick into the <b>left</b> controller port.",
                               "3. Switch on. Press <b>fire</b> at the title screen, then choose NEW GAME.",
                               "4. Walk with the stick. Touch people and objects. Use items with the fire button.",
                               "5. Press <b>RESET</b> any time to go back to the title."]),
          PageBreak()]
    return s

def contents():
    items = [("Getting started", "start"), ("Controls and the screen", "controls"), ("Your pockets: the items", "items"),
             ("Hearts, danger and saving", "hearts"), ("The journey at a glance", "journey"),
             ("The nightclub and the plane", "plane"), ("The river and the landing", "river"),
             ("Karmapore, the village", "village"), ("The jungle", "jungle"),
             ("The temple", "temple"), ("The dungeon", "dungeon"), ("The mine cart", "cart"),
             ("The rope bridge", "bridge"), ("Hints from the Explorers' Club", "hints"), ("Care, credits and notes", "credits")]
    rows = [[P(t, TOCS), P("<b>%s</b>" % (Book.toc.get(k, 0) or ""), ParagraphStyle("pn", parent=TOCS, alignment=2))] for t, k in items]
    tb = Table(rows, colWidths=[W - 2 * M - 30, 30])
    tb.setStyle(TableStyle([("LINEBELOW", (0, 0), (-1, -1), 0.4, HexColor("#CDBB90")), ("TOPPADDING", (0, 0), (-1, -1), 1),
                            ("BOTTOMPADDING", (0, 0), (-1, -1), 1), ("LEFTPADDING", (0, 0), (-1, -1), 0), ("RIGHTPADDING", (0, 0), (-1, -1), 0)]))
    s = [Mark(None, ["player"])] + head("Contents", "WHAT'S INSIDE") + [Spacer(1, 8), tb, PageBreak()]
    return s

def getting_started():
    return ([Mark("start", ["player2", "snake"])] + head("Before you play", "GETTING STARTED") + [
        P("<b>Temple of Fate</b> is a one player adventure. It plays with a single joystick and needs no other accessory, but a "
          "<b>SaveKey</b> or <b>AtariVox</b> in the right controller port will remember your progress for you."),
        P("Setting up", H2),
        B("Switch the console <b>OFF</b> before you insert or take out the cartridge."),
        B("Plug the joystick into the <b>left</b> controller port. If you have a SaveKey or AtariVox, plug it into the <b>right</b> port."),
        B("Switch the console on. The title screen shows the name of the game; press <b>fire</b>."),
        P("The title menu", H2),
        P("<b>NEW GAME</b> starts at the nightclub. <b>CONTINUE</b> picks up where your SaveKey says you were. Without a SaveKey the "
          "menu offers <b>PASSWORD</b> instead."),
        P("Passwords", H2),
        P("Without a SaveKey, the game shows a six character <b>password</b> at its checkpoints, and when you finish a room. "
          "<b>Write it down.</b> To continue later, choose PASSWORD on the title screen: <b>left / right</b> picks a character, "
          "<b>up / down</b> changes it, <b>fire</b> confirms. A password remembers the room you are in and what you carry; "
          "everything else starts where it began. The screen opens with <b>000000</b>, which starts a new game."),
        box("The RESET switch", ["Press RESET at any time to go back to the title screen. In a mini-game it leaves the game and returns "
                                  "you to the title, so use it only when you really want to stop."])])

def controls():
    rows = [[th("To..."), th("Do this")],
            [P("Walk", CELL), P("Move the <b>stick</b> in any direction. You do not walk while the fire button is held.", CELL)],
            [P("Use the chosen item", CELL), P("<b>Tap</b> the fire button. The item is used when you <b>let go</b>.", CELL)],
            [P("Choose another item", CELL), P("<b>Hold</b> fire and push the stick <b>left</b> or <b>right</b>.", CELL)],
            [P("Drop the item", CELL), P("<b>Hold</b> fire and push the stick <b>down</b>.", CELL)],
            [P("Take, talk, open", CELL), P("Walk over an item to take it, and into people, doors, lids and shelves.", CELL)],
            [P("Pause", CELL), P("<b>SELECT</b> stops the game. Press it again to go on.", CELL)],
            [P("Restart", CELL), P("<b>RESET</b> switch.", CELL)]]
    return ([Mark("controls", ["stand", "player2"])] + head("Learn the ropes", "CONTROLS AND THE SCREEN") + [
        Table([[Joy(), [P("Everything is played with <b>one joystick</b> and its single button.", BODY),
                        P("Changing or dropping an item cancels the hold: letting go of the button afterwards does nothing.", SMALL)]]],
              colWidths=[132, W - 2 * M - 132], style=TableStyle([("VALIGN", (0, 0), (-1, -1), "MIDDLE"), ("LEFTPADDING", (0, 0), (-1, -1), 0)])),
        Spacer(1, 4), table(rows, [100, W - 2 * M - 100]),
        P("The status bar", H2),
        Hud(),
        P("The bar at the bottom of most screens shows the <b>four pockets</b> where your items go. A small round <b>cursor</b> sits "
          "under the chosen one: <b>white</b> when it is waiting, <b>gold</b> while you hold fire (it will use the item when you let go), "
          "and <b>red</b> once you have cancelled the hold. Where there is danger the bar also shows your <b>hearts</b>.", SMALL)])

def items():
    rows = [item_row("whip", "Whip", "A short-range lash that flies out left or right and comes back to you, like a boomerang. It hurts enemies and breaks "
                                     "things that are brittle."),
            item_row("revolver", "Revolver", "A long-range shot, fired in the direction you last walked (diagonals too). A shot can only "
                                              "be in the air one at a time."),
            item_row("coin", "Coin", "Money. To buy what a shop shows you, stand on the goods and use a coin: a beep tells you the sale is made."),
            item_row("flute", "Flute", "Press fire to start its tune; press again to stop it. Snakes do not like music, and a good ear may "
                                       "recognise a melody it plays back."),
            item_row("shovel", "Shovel", "Use it where the ground looks worth digging."),
            item_row("compass", "Compass", "An old brass compass. Somebody wanted it to point somewhere."),
            item_row("torch", "Camera", "A flash that shows a dark room for half a second. Every flash uses up film, and the film is limited."),
            item_row("key", "Green beetle", "A curious little insect, and a friend of those who study lamps. It does not last forever."),
            item_row("clock", "Pocket clock", "It remembers an hour of the day. Look at it in the dungeon’s status bar."),
            item_row("boat", "Raft", "An inflatable raft. You will need it once, and only for the river."),
            item_row("slot", "The five stones", "Hidden in the jungle. The temple door has five slots, and the stones fit them."),
            item_row("idol", "The Kismet Stone", "The idol you are here to find. Be sure you want it before you take it.")]
    t = Table(rows, colWidths=[40, W - 2 * M - 40])
    t.setStyle(TableStyle([("VALIGN", (0, 0), (-1, -1), "TOP"), ("LINEBELOW", (0, 0), (-1, -1), 0.4, HexColor("#CDBB90")),
                           ("TOPPADDING", (0, 0), (-1, -1), 3), ("BOTTOMPADDING", (0, 0), (-1, -1), 3), ("LEFTPADDING", (0, 0), (-1, -1), 2)]))
    weapons = table([[th(""), th("Whip"), th("Revolver")],
                     [P("<b>Range</b>", CELL), P("Short. Goes out and comes back, like a boomerang.", CELL), P("Long. Flies until it hits something.", CELL)],
                     [P("<b>Direction</b>", CELL), P("Left or right only.", CELL), P("The way you last walked, diagonals too.", CELL)],
                     [P("<b>Also</b>", CELL), P("Breaks brittle walls.", CELL), P("One shot in the air at a time.", CELL)]],
                    [52, (W - 2 * M - 52) / 2, (W - 2 * M - 52) / 2])
    return ([Mark("items", ["player", "stand"])] + head("What you will carry", "YOUR POCKETS: THE ITEMS") + [
        P("You can carry <b>four items</b> at a time. Walk over an item to pick it up; drop one (hold fire, push down) when your pockets are full. "
          "Some items are found, some bought, some earned. This is what they do:", SMALL), t,
        P("The two weapons", H2), weapons,
        P("Pocket tips", H2),
        B("Four pockets are not many. Drop what you do not need, and walk away from it: it stays where you left it."),
        B("The chosen item is the one the cursor is under. Check it before you tap fire."),
        B("Some items are used up, or run out. The game tells you with a different sound.")])

def hearts():
    return ([Mark("hearts", ["snake", "rat"])] + head("Staying alive", "HEARTS, DANGER AND SAVING") + [
        P("Hearts", H2),
        P("Where there is danger — the jungle, the temple, the dungeon, the mine — you have <b>three hearts</b>. Snakes, rats, "
          "ghosts and the like take one when they touch you. A mistake in a puzzle can cost one too."),
        P("When the last heart goes you see <b>GAME OVER</b>. Press fire and the game restarts the <b>zone</b> you were in, from its "
          "start, but <b>rooms you have already solved stay solved</b>. Only a few things are lost, and the game will tell you."),
        P("Enemies", H2),
        B("<b>Snakes</b> slide down the screen from top to bottom."),
        B("<b>Rats</b> run along the floor and try to touch you."),
        B("Most enemies fall to the <b>whip</b> or the <b>revolver</b>. Some places have no enemies at all: the people of Karmapore are friends."),
        P("Saving", H2),
        P("With a SaveKey or AtariVox the game saves by itself at its checkpoints and shows <b>GAME SAVED</b>. Items you drop stay where you dropped them. "
          "Without one, write down the password you are shown (see <i>Getting started</i>)."),
        P("Doors and walls", H2),
        P("Rooms are joined by gaps in their walls. A gap on the left leads to the room on the left, and so on. Some doors close behind you "
          "until you have done what the room asks of you. Some, once you have taken a big step, never open again.")])

def journey():
    rows = [[th("Where"), th("What it plays like")],
            [P("<b>1. The nightclub</b>", CELL), P("A conversation. Find the right person to talk to.", CELL)],
            [P("<b>2. The plane</b>", CELL), P("A search through corridors, with a guard on patrol.", CELL)],
            [P("<b>3. The river</b>", CELL), P("A raft ride: steer between the hazards.", CELL)],
            [P("<b>4. The landing</b>", CELL), P("A maze of clearings with one way on.", CELL)],
            [P("<b>5. Karmapore</b>", CELL), P("A village of eight rooms: talk, shop, explore.", CELL)],
            [P("<b>6. The jungle</b>", CELL), P("Eight rooms of bushes, snakes and secrets.", CELL)],
            [P("<b>7. The temple</b>", CELL), P("Six rooms of puzzles, from dinner to the idol.", CELL)],
            [P("<b>8. The dungeon</b>", CELL), P("The temple’s underworld: monsters, walls, the sun.", CELL)],
            [P("<b>9. The mine cart</b>", CELL), P("A wild ride down the track, guns blazing.", CELL)],
            [P("<b>10. The bridge</b>", CELL), P("Cut the rope before they catch you.", CELL)]]
    return ([Mark("journey", ["player2", "stand"])] + head("The big picture", "THE JOURNEY AT A GLANCE") + [
        P("The adventure is a straight line from the nightclub to the bridge, but every stop is a different kind of game. "
          "Each one is explained in the next pages: how it <i>plays</i>, not how to <i>win</i> it. That, as in all the best adventures, is for you to find out.", SMALL),
        table(rows, [86, W - 2 * M - 86]),
        Spacer(1, 6),
        box("A word on difficulty", ["There is no clock on the whole adventure — only on the mini-games, which tell you so. Walk around, "
                                      "talk to people, try things. Nothing in the quiet places can hurt you."])])

def plane():
    return ([Mark("plane", ["guard", "stand"])] + head("Part I · The journey", "THE NIGHTCLUB<br/>AND THE PLANE") + [
        P("The nightclub", H2),
        P("Your adventure begins at a table in a crowded nightclub. <b>Walk up to people and touch them</b> to speak. Some talk, one of them "
          "has something you need, and not everybody is happy to be interrupted. Choose with care: if you pick the wrong person, "
          "the evening ends early — and so does your game. Press fire and try again."),
        P("The plane", H2),
        P("The aisle of the plane is a grid of narrow corridors, about as tall as you are. At the ends of the corridors there are "
          "<b>compartments</b>, shown by small markers. <b>Walk into one to open it</b>. Somewhere in the plane is something you will "
          "need to leave it in a hurry."),
        P("A <b>guard</b> walks the plane tile by tile, in any direction. If he touches you, your flight is over. Stay out of his way, "
          "and search quickly and quietly."),
        box("How it plays", ["You cannot be hurt by the nightclub itself — only by a bad choice.",
                              "In the plane, the compartments are all you need to touch. There is no other way to look inside.",
                              "A guard is only dangerous when he is touching you."])])

def river():
    return ([Mark("river", ["boat", "player"])] + head("Part I · The journey", "THE RIVER<br/>AND THE LANDING") + [
        P("The river", H2),
        P("You leave the mountains on a raft. The screen scrolls toward you: your <b>raft stays near the top</b> and moves <b>left and right</b> "
          "as you push the stick. Tree stumps, bushes and rocks come down the river; steer between them."),
        B("<b>Three hits</b> and the river starts again from the beginning."),
        B("A <b>fish</b> leaping out of the water gives one hit back."),
        B("Survive for <b>about two minutes</b> and you reach the end of the river."),
        P("The landing", H2),
        P("The raft puts you ashore in a tangle of jungle clearings. Each room has several exits and <b>only one is the right one</b>. "
          "Take an exit: a bright <b>beep</b> means you chose well and you are one room closer. A dull <b>bump</b> means you chose "
          "wrongly: you are sent back to where you started. The way out is a short sequence of correct choices. Listen to the game."),
        Spacer(1, 4), P("What floats down the river", H2),
        Legend([("stump", "STUMP"), ("bush", "BUSH"), ("rock", "ROCK"), ("fish", "FISH (GOOD)")])])

def village():
    rows = [("The entrance", "Where you arrive. Trees line the way."),
            ("The bar", "Karmapore’s tavern: people at the tables, and someone behind the bar."),
            ("The temple", "A priest walks the aisle, and the faithful sit on the benches."),
            ("The common house", "A bonfire, and the villagers around it."),
            ("The mayor’s house", "The mayor and a few citizens."),
            ("The store", "Two wares, one on each side of the room."),
            ("The cemetery", "Rows of tombs. Not everything under them sleeps."),
            ("The main square", "A fountain with a statue, benches and the town’s talkers.")]
    return ([Mark("village", ["stand", "ghost"])] + head("Part II · Karmapore", "KARMAPORE,<br/>THE VILLAGE") + [
        P("Karmapore has <b>eight rooms</b>, in two rows of four, joined by small gaps in the walls. Nothing here is dangerous except the dead. "
          "It is a place to <b>explore, talk and shop</b>.", SMALL),
        rooms_table(rows),
        P("Talking and shopping", H2),
        P("Walk into a person to hear what they have to say; people repeat themselves, and some are more useful than they sound. "
          "In the store each ware is shown big on its own side of the room: stand over the one you want and <b>use a coin</b>. "
          "The coin becomes the goods, with a beep."),
        P("The cemetery", H2),
        P("Walk into a tomb to check it. Some are empty. Some are not: a <b>ghost</b> blinks for a moment, then chases you. "
          "It cannot be hurt, but it can be outrun.")])

def jungle():
    return ([Mark("jungle", ["snake", "player2"])] + head("Part III · The wild", "THE JUNGLE") + [
        P("Beyond the village lies a jungle of <b>eight rooms</b>, in a grid. Each room has four bushes (mirrored left and right) and "
          "<b>you can walk underneath them</b>: your figure disappears behind the leaves. Every room has its bushes in different places, "
          "and some of them hide a surprise."),
        P("A man in a clearing will tell you what he knows. The bottom-right room is different from the rest: it is the "
          "<b>entrance to the temple</b>, a great stone door with <b>five slots</b>. When all five are filled, the door opens."),
        P("Snakes", H2),
        P("Snakes slide from the top of the screen to the bottom, swaying as they go. One touch costs a heart. You have <b>three</b>; "
          "lose them all and the jungle starts again from the village. The stones you found are lost, <b>unless the door has already been opened</b>."),
        P("The grid of the jungle", H2),
        Grid([["Entrance", "", "", ""], ["", "", "", "The great|door"]], hi=("The great|door",), h=26),
        Spacer(1, 6),
        box("How it plays", ["Explore every room, and every bush in it.",
                              "The game saves when you open the great door, so you can go back and forth.",
                              "The whip and the revolver both deal with snakes."])])

def temple():
    rows = [("The dinner room", "The doors shut behind you. A table of <b>six covered dishes</b>. Walk into a dish to lift its lid: it may be "
                                 "empty, it may hold a snake (<b>a heart</b>), it may hold something else. The doors open when you find what "
                                 "they need."),
            ("The library", "<b>Six shelves</b>, six chances. Walk into a shelf to search it. Some have nothing. Some bite."),
            ("The bell room", "<b>Four bells</b>, one in each corner, each with its own colour and note. The room <b>plays a sequence</b>; "
                              "repeat it by touching the bells in the same order. There are three rounds, of three, four and five notes. A wrong bell "
                              "costs a heart and plays the round again."),
            ("The hall of idols", "<b>Four statues</b> that must all end up looking at the altar. Touch a statue and it turns — and "
                                  "perhaps something else with it."),
            ("The dark gallery", "A room as black as pitch with <b>pits</b> in the floor. Use the <b>camera</b>: the flash shows the room for "
                                 "half a second. You have <b>five flashes</b>. A fall sends you back to the door.")]
    return ([Mark("temple", ["player", "snake", "stand"])] + head("Part III · The temple", "THE TEMPLE") + [
        P("The great door leads into the <b>temple</b>: six rooms, each a riddle. They are linked like this, and you can always walk back through "
          "rooms you have solved:", SMALL),
        rooms_table(rows)])

def temple2():
    rows = [("The ritual room", "The idol rests on its altar. Taking it moves the altar aside and shows a <b>ladder</b> going down. "
                                  "<b>The temple will not forgive</b>: after taking the idol you cannot return to the village. The altar will not let you "
                                  "have the idol until you carry what you will need below.")]
    return ([PageBreak(), Mark(None, ["player2", "ghost"])] + [rooms_table(rows), Spacer(1, 8), KeepTogether([P("The temple at a glance", H2), TempleMap()]), Spacer(1, 4),
        P("Solving and saving", H2),
        P("Each room you solve stays solved, even if you lose your hearts and have to start the temple again. The game keeps the number "
          "of rooms you have finished, so the doors you opened stay open and the puzzles you beat stay beaten."),
        P("The temple is not about fighting. It is about <b>looking, listening and remembering</b>. Touch things \u2014 dishes, shelves, bells, "
          "statues \u2014 that is how you act. A wrong guess usually costs a heart, never a door, so you may try again. The camera is found "
          "here, and its film does not come back.")])

def dungeon():
    rows = [("The ladder room", "Where you land. The ladder goes both ways."),
            ("The combat rooms", "Four rooms with <b>blocks</b> to walk around while enemies appear: <b>snakes</b> from the top, <b>rats</b> on the floor. "
                                 "Only one enemy is on the screen at a time."),
            ("The wall room", "Walls stand between you and the room’s treasure, a clock. The <b>whip</b> breaks them, from either side."),
            ("The sun room", "A big window where the <b>sun</b> rises, climbs, and sets, again and again. On the floor, eight tiles: the "
                              "rooms of the dungeon, and a <b>clock</b> that shows the hour."),
            ("The insect room", "A <b>side view</b>: you only walk along the floor. The <b>roof comes down</b>, in four steps. "
                                 "When it is all the way down it costs you a heart and goes back up. Along the wall are <b>four lamps</b>: "
                                 "stand under one and press fire to press it. A wrong lamp goes dark and costs a heart.")]
    return ([Mark("dungeon", ["rat", "snake", "player"])] + head("Part IV · The dungeon", "THE DUNGEON") + [
        P("Under the temple, a ladder leads to <b>eight rooms</b> in two rows of four, with its own monsters. You have <b>three hearts</b>: "
          "when they are gone you start again <b>at the foot of the ladder</b>, keeping the rooms you solved. "
          "The dungeon has one exit, and it is not on any door.", SMALL),
        rooms_table(rows),
        P("The dungeon\u2019s floor plan", H2),
        Grid([["Ladder|room", "Combat A", "Insect|room", "Combat B"], ["Wall|room", "Combat C", "Sun|room", "Combat D"]], h=30),
        ])

def cart():
    return ([Mark("cart", ["cart", "crab", "bat"])] + head("Part V · The escape", "THE MINE CART") + [
        P("The way out of the dungeon is a <b>mine cart</b> and a very long track. The track scrolls down the screen while "
          "you steer your cart near the bottom. Dodge the rock walls and the enemies who ride at you in their own carts."),
        table([[th("To..."), th("Do this")],
               [P("Steer", CELL), P("Stick <b>left</b> / <b>right</b>.", CELL)],
               [P("Shoot", CELL), P("<b>Fire</b>: one shot at a time, straight up the track.", CELL)],
               [P("Go faster", CELL), P("Stick <b>up</b>: the track runs <b>20% faster</b>, with a “chunk-chunk” of rail gaps.", CELL)],
               [P("Slow down", CELL), P("Stick <b>down</b>: <b>20% slower</b>. More speed, less time to react.", CELL)]],
              [70, W - 2 * M - 70]),
        Legend([("cart", "YOUR CART"), ("crab", "THE ZIG-ZAGGER"), ("bat", "THE WAITER")], scale=3),
        P("The ride", H2),
        B("The walls are made of rock. <b>Touch one and you lose all three hearts</b>, and the ride starts over."),
        B("Enemies <b>zig-zag</b> across the track. Touching one costs one heart. <b>Shoot them</b> before they reach you."),
        B("Some enemies stand still until you get close, then start to move."),
        B("The track speeds up as you go. <b>Survive 90 seconds</b> — a bar in the status area shows how much is left — and you escape."),
        B("You can speed up or slow down to dodge, but every second you slow down is a second more to survive.")])

def bridge():
    return ([Mark("bridge", ["player2", "stand"])] + head("Part V · The escape", "THE ROPE BRIDGE") + [
        P("You reach a gorge, and a rope bridge. <b>Behind you, they follow</b>. You stand at the far end with a machete, which the game "
          "puts in your hand when you arrive. The only way to stop the pack is to <b>cut the ropes</b>."),
        table([[th("The bars"), th("What they show")],
               [P("<b>Time</b> (top)", CELL), P("How close the pack is. It shrinks as they run toward you. About <b>30 seconds</b> in all.", CELL)],
               [P("<b>Power</b> (below it)", CELL), P("How hard you are hitting. <b>Press fire</b>, as fast as you can: every press swings the machete "
                                                      "and fills the bar. It drains by itself, so keep pressing.", CELL)]],
              [90, W - 2 * M - 90]),
        P("The higher you keep the power, the faster the ropes fray. Cut them and the bridge falls, with whatever is on it. If the pack reaches you first, it is "
          "<b>game over</b>, and you start the bridge again. The game is saved when you reach it, so you can try as many times as you like."),
        P("Then...", H2),
        P("What happens after the bridge is the reward for finishing the game. There is no spoiler here: you will have to see it for yourself.", BODY),
        box("How it plays", ["No steering, no shooting — only one button, and a steady rhythm.",
                              "Hit the button as fast as is comfortable: a rhythm you can keep up beats a burst you cannot."])])

def hints():
    h = lambda t: P(t, H2)
    return ([Mark("hints", ["player", "rat", "stand"])] + head("The Explorers’ Club", "HINTS") + [
        P("<i>These are hints, not solutions. Read only as many as you need.</i>", SMALL),
        h("The nightclub and the plane"),
        B("The person who serves the drinks sees everything that happens in the room."),
        B("The compartments are small. Count them before you start."),
        h("The river and the landing"),
        B("Fish are friends. Stumps are not."),
        B("The jungle likes to answer: listen for the difference between “yes” and “no”."),
        h("Karmapore"),
        B("<b>Talk to everyone in Karmapore.</b> Every person, in every room, and do it again if you are not sure."),
        B("A visit to every corner of the village is worth the walk, including the places you would rather not go."),
        B("The market’s goods are not free. Have your pockets ready before you go shopping."),
        B("Something is buried near the fountain. It may not be what you think."),
        h("The jungle"),
        B("The bushes can be crossed. Cross them all."),
        B("Five is the number to remember. The man in the clearing will tell you why."),
        B("If a snake worries you, a tune might help.")]
    )

def hints2():
    h = lambda t: P(t, H2)
    return [Mark(None, ["snake", "player2", "crab"]),
        h("The temple"),
        B("Dinner is served: six dishes, and fortune favours those who count."),
        B("Library shelves are less friendly than they look. Not every book is a book."),
        B("The bells have a good memory, and so should you. A small instrument can help you remember."),
        B("Statues like company. One may not want to turn alone."),
        B("In the dark, trust your feet only after you have trusted your eyes. Film is precious: take a good look first, then walk."),
        B("Think twice before you take the idol, and make sure the right tool is in your pocket. You will need it down below."),
        h("The dungeon"),
        B("Walls are for breaking, if you have the right tool. The treasure inside is worth the visit."),
        B("The sun is the best clock in the dungeon. It rises and sets on its own, and it is worth watching it do so. "
          "Compare what you carry with what hangs in the sky."),
        B("A glowing tile is worth remembering. It does not stay lit for long."),
        B("In the side view, only the floor is yours. Do not stand still for long. A green friend from the temple’s dinner room might "
          "help you pick the right lamp, but it is not a must."),
        h("The mine cart"),
        B("<b>Speed is control.</b> Push up or down, and give yourself time to react."),
        B("The ones that wait for you are the ones that surprise you."),
        B("Walls are final. Enemies are not."),
        h("The bridge"),
        B("Press, press, press. A steady rhythm beats a frantic burst."),
        B("If it goes wrong, try again: the game remembers where you were.")]

def credits():
    return ([Mark("credits", ["stand", "player"])] + head("The small print", "CARE, CREDITS AND NOTES") + [
        P("Taking care of your cartridge", H2),
        B("Keep it away from heat, water and curses of all kinds."),
        B("Do not touch the contacts or clean them with anything but a soft, dry cloth."),
        B("Switch the console <b>off</b> before taking the cartridge out or putting it in."),
        P("If something goes wrong", H2),
        B("<b>Blank screen:</b> check that the cartridge is pushed all the way in and that the joystick is in the <b>left</b> port."),
        B("<b>The game does not save:</b> check that the SaveKey or AtariVox is in the <b>right</b> port, and wait for GAME SAVED before switching off."),
        B("<b>A password is rejected:</b> check every character, and that you did not mix up 0 and O."),
        B("<b>You are stuck:</b> there is always another room to try, someone to talk to again, something to look at more closely."),
        P("Credits", H2),
        P("<b>Temple of Fate</b>: design, graphics, music and programming by <b>Iuri Fiedoruk</b>. A new adventure for an old console, "
          "written in 6502 assembly for the Atari 2600 (32 KB, F4 bankswitching, NTSC)."),
        P("The game is free software, released under the GNU General Public License, version 2. The source, and more about it, are at "
          "<b>github.com/protoman/TempleOfFateAtari</b>."),
        P("Atari and Atari 2600 are trademarks of their respective owners. Temple of Fate is an independent homebrew game and is not made, "
          "sold or endorsed by them.", SMALL),
        Spacer(1, 2), P("<b>You made it to the end of the manual. Now go and find the idol.</b>", ParagraphStyle("end", parent=BODY, textColor=RED))])

def plate_levers():
    return [NextPageTemplate("levers"), PageBreak(), Spacer(1, 1), NextPageTemplate("text"), PageBreak()]

def plate_cart():
    return [NextPageTemplate("cart"), PageBreak(), Spacer(1, 1), NextPageTemplate("text"), PageBreak()]

def back():
    return [NextPageTemplate("back"), PageBreak(), Spacer(1, 1)]

def build(path):
    doc = Doc(path)
    story_ = []
    story_ += story()                                # page 1 cover, page 2 prologue
    story_ += contents()
    story_ += getting_started() + [PageBreak()]
    story_ += controls() + [PageBreak()]
    story_ += items() + [PageBreak()]
    story_ += hearts() + [PageBreak()]
    story_ += journey() + [PageBreak()]
    story_ += plane() + [PageBreak()]
    story_ += river() + [PageBreak()]
    story_ += village() + [PageBreak()]
    story_ += jungle()
    story_ += plate_levers()
    story_ += temple() + temple2() + [PageBreak()]
    story_ += dungeon()
    story_ += plate_cart()
    story_ += cart() + [PageBreak()]
    story_ += bridge() + [PageBreak()]
    story_ += hints() + hints2() + [PageBreak()]
    story_ += credits()
    story_ += back()
    doc.build(story_)
    return doc

if __name__ == "__main__":
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    build(io.BytesIO())                              # first pass: where each section lands
    Book.n = 0; Book.sprites = ["stand"]
    toc = dict(Book.toc)
    build(OUT)                                       # second: the contents with the page numbers
    assert toc == Book.toc, "the contents moved between passes: run again"
    from subprocess import run
    info = run(["pdfinfo", OUT], capture_output=True, text=True).stdout
    pages = int(re.search(r"Pages:\s+(\d+)", info)[1])
    print(OUT, pages, "pages", "(a multiple of 4)" if pages % 4 == 0 else "(NOT a multiple of 4)", os.path.getsize(OUT) // 1024, "KB")
