#!/usr/bin/env python3
"""Generates the OpenStore banner for Skies (SVG, text as outlines).
usage: make_banner.py OUT.svg  (needs fontTools and the Ubuntu font)"""
import math, sys
sys.path.insert(0, __import__("os").path.dirname(__file__))
from fontTools.ttLib import TTFont
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen

FONTS = "/usr/share/fonts/truetype/ubuntu/"
W, H = 1200, 600


def text_path(text, font_file, size, x, y, letter_spacing=0.0):
    """SVG path data for text, baseline at y, starting at x. Returns (d, width)."""
    font = TTFont(FONTS + font_file)
    gs = font.getGlyphSet()
    cmap = font.getBestCmap()
    upm = font["head"].unitsPerEm
    s = size / upm
    pen = SVGPathPen(gs)
    cx = 0
    for ch in text:
        g = cmap.get(ord(ch))
        if g is None:
            continue
        tp = TransformPen(pen, (s, 0, 0, -s, x + cx, y))
        gs[g].draw(tp)
        cx += gs[g].width * s + letter_spacing
    return pen.getCommands(), cx - letter_spacing


def width_of(text, font_file, size, letter_spacing=0.0):
    return text_path(text, font_file, size, 0, 0, letter_spacing)[1]


def cloud(x, y, s, fill):
    d = "M20 46 H46 A9 9 0 0 0 47.5 28.1 A13 13 0 0 0 23.4 25.3 A10.5 10.5 0 0 0 20 46 Z"
    return ('<path transform="translate(%g %g) scale(%g)" fill="#0b2a55" opacity="0.16" d="%s"/>'
            '<path transform="translate(%g %g) scale(%g)" fill="%s" d="%s"/>'
            % (x + s, y + 1.6 * s, s, d, x, y, s, fill, d))


def sun(cx, cy, r):
    out = []
    for i in range(12):
        a = i * 2 * math.pi / 12 - math.pi / 2
        out.append('<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="#FFC83D" stroke-width="%.1f" '
                   'stroke-linecap="round"/>' % (cx + math.cos(a) * r * 1.3, cy + math.sin(a) * r * 1.3,
                                                 cx + math.cos(a) * r * 1.62, cy + math.sin(a) * r * 1.62,
                                                 r * 0.19))
    out.append('<circle cx="%g" cy="%g" r="%g" fill="url(#sun)"/>' % (cx, cy, r))
    return "".join(out)


# Artwork (sun behind cloud) on the left, wordmark on the right; the pair is
# centred so a crop to a narrower ratio keeps both.
art_w = 360
title_size, tag_size = 150, 40
title_w = width_of("Skies", "Ubuntu-M.ttf", title_size, -2)
tag_w = width_of("Beautiful weather, at a glance", "Ubuntu-L.ttf", tag_size)
gap = 56
block_w = art_w + gap + max(title_w, tag_w)
x0 = (W - block_w) / 2
tx = x0 + art_w + gap
title_d, _ = text_path("Skies", "Ubuntu-M.ttf", title_size, tx, 300, -2)
tag_d, _ = text_path("Beautiful weather, at a glance", "Ubuntu-L.ttf", tag_size, tx + 4, 370)

svg = f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}" width="{W}" height="{H}">
<defs>
  <linearGradient id="sky" x1="0" y1="0" x2="0.35" y2="1">
    <stop offset="0" stop-color="#2a72c9"/><stop offset="1" stop-color="#7ab8ef"/></linearGradient>
  <radialGradient id="sun" cx="0.38" cy="0.34" r="0.75">
    <stop offset="0" stop-color="#FFE68A"/><stop offset="0.6" stop-color="#FFC83D"/>
    <stop offset="1" stop-color="#FFAD1F"/></radialGradient>
  <linearGradient id="cl" x1="0" y1="0" x2="0" y2="1">
    <stop offset="0" stop-color="#FFFFFF"/><stop offset="1" stop-color="#DCE7F3"/></linearGradient>
</defs>
<rect width="{W}" height="{H}" fill="url(#sky)"/>
<path fill="#fff" opacity="0.08" d="M0 0V{H}H260L520 0Z"/>
<path fill="#fff" opacity="0.10" d="M640 {H}L{W} 330V{H}Z"/>
<g opacity="0.35">{cloud(870, 360, 4.2, "#ffffff")}</g>
<g opacity="0.25">{cloud(-60, -40, 3.4, "#ffffff")}</g>
{sun(x0 + 238, 238, 78)}
{cloud(x0 - 12, 160, 5.4, "url(#cl)")}
<path fill="#ffffff" d="{title_d}"/>
<path fill="#ffffff" fill-opacity="0.88" d="{tag_d}"/>
</svg>
'''
open(sys.argv[1], "w").write(svg)
print("banner %dx%d, text block %.0f px" % (W, H, block_w))
