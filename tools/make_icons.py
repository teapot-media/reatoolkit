# @noindex
"""
Draws the Teapot ReaToolkit toolbar icons.

REAPER toolbar icons are three frames side by side: normal, mouse-over, and
pressed / toggled on. Sizes: 30 px (100%), 45 px (150%), 60 px (200%).

Usage:  python3 tools/make_icons.py path/to/teapot_logo.png
Writes: Recording/Teapot ReaToolkit/icons/{,150/,200/}teapot_rt_*.png
"""
import os
import sys
from PIL import Image, ImageDraw

# Teapot Media palette
NAVY = (0x39, 0x40, 0x53, 255)
SLATE = (0x84, 0x8F, 0xA5, 255)
WHITE = (0xFB, 0xFB, 0xFF, 255)
PINK = (0xF4, 0xD4, 0xE9, 255)
MAGENTA = (0xF5, 0x1A, 0xA4, 255)

# tile, foreground, accent for each frame
STATES = [
    (NAVY, WHITE, MAGENTA),      # normal
    (SLATE, WHITE, MAGENTA),     # mouse-over
    (MAGENTA, WHITE, NAVY),      # pressed / on
]
SS = 8          # supersampling factor
GRID = 30.0     # icons are designed on a 30-unit grid

OUT = os.path.join(os.path.dirname(__file__), "..", "Recording", "Teapot ReaToolkit", "icons")


class Pen:
    def __init__(self, draw, px):
        self.d, self.k = draw, px * SS / GRID

    def p(self, *xy):
        return [v * self.k for v in xy]

    def rect(self, x0, y0, x1, y1, fill=None, outline=None, width=0, r=0):
        w = int(round(width * self.k)) if width else 0
        if r:
            self.d.rounded_rectangle(self.p(x0, y0, x1, y1), radius=r * self.k, fill=fill, outline=outline, width=w)
        else:
            self.d.rectangle(self.p(x0, y0, x1, y1), fill=fill, outline=outline, width=w)

    def line(self, pts, fill, width):
        flat = [v for pt in pts for v in pt]
        self.d.line(self.p(*flat), fill=fill, width=int(round(width * self.k)), joint="curve")
        r = width / 2  # round caps
        for x, y in (pts[0], pts[-1]):
            self.d.ellipse(self.p(x - r, y - r, x + r, y + r), fill=fill)

    def poly(self, pts, fill):
        self.d.polygon([v * self.k for pt in pts for v in pt], fill=fill)

    def circle(self, cx, cy, r, fill=None, outline=None, width=0):
        self.d.ellipse(self.p(cx - r, cy - r, cx + r, cy + r), fill=fill, outline=outline,
                       width=int(round(width * self.k)) if width else 0)

    def arc(self, cx, cy, r, a0, a1, fill, width):
        self.d.arc(self.p(cx - r, cy - r, cx + r, cy + r), a0, a1, fill=fill, width=int(round(width * self.k)))


def arrow(pen, x0, y0, x1, y1, c, w=2.0, head=4.0):
    import math
    ang = math.atan2(y1 - y0, x1 - x0)
    bx, by = x1 - head * math.cos(ang), y1 - head * math.sin(ang)
    pen.line([(x0, y0), (bx, by)], c, w)
    nx, ny = -math.sin(ang), math.cos(ang)
    pen.poly([(x1, y1), (bx + nx * head * 0.8, by + ny * head * 0.8), (bx - nx * head * 0.8, by - ny * head * 0.8)], c)


def doc(pen, x0, y0, x1, y1, c, tile):
    pen.rect(x0, y0, x1, y1, outline=c, width=1.8, r=1.5)
    for y in (y0 + 4.5, y0 + 8, y0 + 11.5):
        if y < y1 - 2:
            pen.line([(x0 + 3, y), (x1 - 3, y)], c, 1.4)


# ---------------------------------------------------------------- glyphs
def g_send(pen, fg, ac, tile):
    # paper plane
    pen.poly([(4.5, 14.5), (25.5, 5.5), (13.5, 17.5)], fg)
    pen.poly([(13.5, 17.5), (25.5, 5.5), (19.5, 24.5)], fg)
    pen.poly([(13.5, 17.5), (14.5, 24), (17.5, 20.5)], ac)
    pen.line([(13.5, 17.5), (25.5, 5.5)], tile, 1.0)


def g_preflight(pen, fg, ac, tile):
    pen.rect(8, 7.5, 22, 24, outline=fg, width=1.8, r=2)
    pen.rect(11.5, 5.5, 18.5, 9.5, fill=fg, r=1.2)
    pen.line([(11, 16.5), (14, 19.5), (19.5, 13)], ac, 2.4)


def g_record_both(pen, fg, ac, tile):
    pen.circle(11, 15, 6, fill=ac)
    pen.circle(19.5, 15, 7, fill=tile)
    pen.circle(19.5, 15, 6, fill=ac)


def g_record_backup(pen, fg, ac, tile):
    pen.circle(10.5, 15, 5, outline=fg, width=1.6)
    pen.circle(19.5, 15, 6.5, fill=ac)


def g_open_from_main(pen, fg, ac, tile):
    pen.poly([(6, 11), (12, 11), (14, 13), (24, 13), (24, 24), (6, 24)], fg)
    pen.rect(8, 15.5, 22, 22, fill=tile)
    arrow(pen, 15, 3.5, 15, 20.5, ac, 2.6, 4.4)


def g_agent(pen, fg, ac, tile):
    pen.circle(15, 19, 2.8, fill=ac)
    pen.arc(15, 19, 7, 220, 320, fg, 2.0)
    pen.arc(15, 19, 11.5, 222, 318, fg, 2.0)
    pen.line([(15, 21), (15, 25)], fg, 2.0)


def g_add_takes(pen, fg, ac, tile):
    pen.rect(5, 7, 19, 12, fill=fg, r=1.2)
    pen.rect(5, 15, 19, 20, fill=ac, r=1.2)
    pen.line([(23, 17.5), (23, 25.5)], fg, 2.2)
    pen.line([(19, 21.5), (27, 21.5)], fg, 2.2)


def g_align(pen, fg, ac, tile):
    pen.line([(8, 5.5), (8, 24.5)], fg, 1.8)
    pen.rect(8, 8.5, 24, 13.5, fill=fg, r=1.2)
    pen.rect(8, 16.5, 21, 21.5, fill=ac, r=1.2)


def g_main_takes(pen, fg, ac, tile):
    pen.rect(5, 7.5, 25, 13.5, fill=fg, r=1.4)
    pen.rect(5, 16.5, 25, 22.5, outline=fg, width=1.4, r=1.4)


def g_backup_takes(pen, fg, ac, tile):
    pen.rect(5, 7.5, 25, 13.5, outline=fg, width=1.4, r=1.4)
    pen.rect(5, 16.5, 25, 22.5, fill=ac, r=1.4)


def g_take_lanes(pen, fg, ac, tile):
    # eye: show / hide inactive takes
    def almond(cx, cy, hw, hh, n=40):
        top = [(cx + hw * t, cy - hh * (1 - t * t)) for t in [i / n * 2 - 1 for i in range(n + 1)]]
        bot = [(cx + hw * t, cy + hh * (1 - t * t)) for t in [1 - i / n * 2 for i in range(n + 1)]]
        return top + bot
    pen.poly(almond(15, 15, 11.5, 7.5), fg)
    pen.poly(almond(15, 15, 9.3, 5.6), tile)
    pen.circle(15, 15, 4.3, fill=ac)
    pen.circle(15, 15, 1.7, fill=tile)
    if not pen.on:
        # off: inactive takes hidden, so the eye is struck through
        pen.line([(6.5, 23.5), (23.5, 6.5)], tile, 5.0)
        pen.line([(6.5, 23.5), (23.5, 6.5)], fg, 2.2)


def g_import_edl(pen, fg, ac, tile):
    doc(pen, 13, 6.5, 24, 23.5, fg, tile)
    arrow(pen, 3.5, 15, 16, 15, ac, 2.6, 4.6)


def g_export_edl(pen, fg, ac, tile):
    doc(pen, 6, 6.5, 17, 23.5, fg, tile)
    arrow(pen, 14, 15, 26.5, 15, ac, 2.6, 4.6)


GLYPHS = {
    "send": g_send, "preflight": g_preflight, "record_both": g_record_both,
    "record_backup": g_record_backup, "open_from_main": g_open_from_main, "agent": g_agent,
    "add_takes": g_add_takes, "align": g_align, "main_takes": g_main_takes,
    "backup_takes": g_backup_takes, "take_lanes": g_take_lanes, "import_edl": g_import_edl, "export_edl": g_export_edl,
}


def tile_frame(px, glyph, state):
    tile, fg, ac = STATES[state]
    big = Image.new("RGBA", (px * SS, px * SS), (0, 0, 0, 0))
    pen = Pen(ImageDraw.Draw(big), px)
    pen.on = (state == 2)
    pen.rect(1, 1, 29, 29, fill=tile, r=6.5)
    glyph(pen, fg, ac, tile)
    return big.resize((px, px), Image.LANCZOS)


def logo_frame(px, logo, state):
    big = Image.new("RGBA", (px * SS, px * SS), (0, 0, 0, 0))
    pen = Pen(ImageDraw.Draw(big), px)
    if state == 1:
        pen.rect(1, 1, 29, 29, fill=PINK[:3] + (70,), r=6.5)
    w = int(27.5 * pen.k)
    h = int(w * logo.height / logo.width)
    lg = logo.resize((w, h), Image.LANCZOS)
    big.alpha_composite(lg, (int(1.25 * pen.k), int((GRID - h / pen.k) / 2 * pen.k) - int(1.5 * pen.k)))
    # status light, bottom right: unlit ring when off, lit when on
    if state == 2:
        pen.circle(25, 25, 4.2, fill=NAVY)
        pen.circle(25, 25, 3.0, fill=WHITE)
    else:
        pen.circle(25, 25, 4.2, fill=NAVY)
        pen.circle(25, 25, 2.6, outline=SLATE, width=1.2)
    return big.resize((px, px), Image.LANCZOS)


def strip(frames):
    px = frames[0].width
    out = Image.new("RGBA", (px * 3, px), (0, 0, 0, 0))
    for i, f in enumerate(frames):
        out.alpha_composite(f, (i * px, 0))
    return out


def main():
    logo = Image.open(sys.argv[1]).convert("RGBA")
    for px, sub in ((30, ""), (45, "150"), (60, "200")):
        d = os.path.join(OUT, sub)
        os.makedirs(d, exist_ok=True)
        strip([logo_frame(px, logo, s) for s in range(3)]).save(os.path.join(d, "teapot_rt_panel.png"))
        for name, g in GLYPHS.items():
            strip([tile_frame(px, g, s) for s in range(3)]).save(os.path.join(d, "teapot_rt_%s.png" % name))
    print("icons written to", os.path.normpath(OUT))


if __name__ == "__main__":
    main()
