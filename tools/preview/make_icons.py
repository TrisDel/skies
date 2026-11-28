#!/usr/bin/env python3
"""Generates assets/icons/*.svg for Skies. usage: make_icons.py OUT_DIR"""
import os, sys

out = sys.argv[1]
os.makedirs(out, exist_ok=True)

SUN = "#FFC93C"
SUN_EDGE = "#FFB300"
MOON = "#F4EFD8"
DROP = "#6CC7FF"
BOLT = "#FFD23F"
CLOUD_TOP = "#FFFFFF"
CLOUD_BOTTOM = "#D9E3EF"
DARK_TOP = "#C9D3DF"
DARK_BOTTOM = "#98A6B8"


def svg(body, defs=""):
    return ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64" width="64" height="64">'
            '<defs>%s</defs>%s</svg>' % (defs, body))


GRADS = (
    '<linearGradient id="cl" x1="0" y1="0" x2="0" y2="1">'
    '<stop offset="0" stop-color="%s"/><stop offset="1" stop-color="%s"/></linearGradient>'
    '<linearGradient id="cd" x1="0" y1="0" x2="0" y2="1">'
    '<stop offset="0" stop-color="%s"/><stop offset="1" stop-color="%s"/></linearGradient>'
    '<radialGradient id="sn" cx="0.4" cy="0.35" r="0.7">'
    '<stop offset="0" stop-color="#FFE27A"/><stop offset="1" stop-color="%s"/></radialGradient>'
    % (CLOUD_TOP, CLOUD_BOTTOM, DARK_TOP, DARK_BOTTOM, SUN))


def cloud(dx=0, dy=0, s=1.0, fill="url(#cl)"):
    return ('<path transform="translate(%g %g) scale(%g)" fill="%s" '
            'd="M20 46 H46 A9 9 0 0 0 47.5 28.1 A13 13 0 0 0 23.4 25.3 A10.5 10.5 0 0 0 20 46 Z"/>'
            % (dx, dy, s, fill))


def sun(cx, cy, r, rays=True):
    parts = []
    if rays:
        import math
        for i in range(8):
            a = i * math.pi / 4
            x1, y1 = cx + math.cos(a) * (r + 4), cy + math.sin(a) * (r + 4)
            x2, y2 = cx + math.cos(a) * (r + 9), cy + math.sin(a) * (r + 9)
            parts.append('<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="%s" '
                         'stroke-width="3.6" stroke-linecap="round"/>' % (x1, y1, x2, y2, SUN))
    parts.append('<circle cx="%g" cy="%g" r="%g" fill="url(#sn)"/>' % (cx, cy, r))
    return "".join(parts)


def moon(cx, cy, r):
    # crescent: circle minus offset circle, drawn as a path with two arcs
    return ('<path fill="%s" d="M%g %g A%g %g 0 1 0 %g %g A%g %g 0 0 1 %g %g Z"/>'
            % (MOON, cx + r * 0.35, cy - r * 0.94, r, r, cx + r * 0.94, cy + r * 0.35,
               r * 0.78, r * 0.78, cx + r * 0.35, cy - r * 0.94))


def drops(n=3, y=48, heavy=False):
    xs = {1: [32], 2: [26, 38], 3: [22, 32, 42]}[n]
    w = 3.6 if heavy else 3.0
    ln = 9 if heavy else 6
    return "".join('<line x1="%g" y1="%g" x2="%g" y2="%g" stroke="%s" stroke-width="%g" '
                   'stroke-linecap="round"/>' % (x, y, x - 3, y + ln, DROP, w) for x in xs)


def flakes(n=3, y=52):
    xs = {2: [26, 38], 3: [22, 32, 42]}[n]
    out = []
    for i, x in enumerate(xs):
        yy = y + (4 if i % 2 else 0)
        for a in (0, 60, 120):
            out.append('<line x1="%g" y1="%g" x2="%g" y2="%g" stroke="#FFFFFF" stroke-width="2.2" '
                       'stroke-linecap="round" transform="rotate(%d %g %g)"/>'
                       % (x, yy - 4, x, yy + 4, a, x, yy))
    return "".join(out)


def bolt():
    return ('<path fill="%s" stroke="#F2A900" stroke-width="1" stroke-linejoin="round" '
            'd="M35 35 L24 51 H31 L27 63 L42 45 H35 L39 35 Z"/>' % BOLT)


def _old_bolt():
    return ('<path fill="%s" stroke="#F2A900" stroke-width="1" stroke-linejoin="round" '
            'd="M34 40 L26 52 H32 L29 62 L40 47 H34 L37 40 Z"/>' % BOLT)


def fog_lines():
    return "".join('<line x1="%g" y1="%g" x2="%g" y2="%g" stroke="#E6ECF3" stroke-width="3.4" '
                   'stroke-linecap="round"/>' % (x1, y, x2, y)
                   for x1, x2, y in ((14, 46, 50), (20, 52, 57)))


up = -7  # cloud raised when something falls from it
icons = {
    "clear-day": sun(32, 32, 12),
    "clear-night": moon(32, 32, 16),
    "partly-day": sun(23, 24, 9.5) + cloud(4, 6, 0.95),
    "partly-night": moon(24, 23, 11) + cloud(4, 6, 0.95),
    "cloudy": cloud(-12, -6, 0.9, "url(#cd)") + cloud(2, 2, 0.95),
    "fog": cloud(0, -10) + fog_lines(),
    "drizzle": cloud(0, up) + drops(2, 47),
    "rain": cloud(0, up) + drops(3, 47),
    "heavy-rain": cloud(0, up, 1.0, "url(#cd)") + drops(3, 46, True),
    "showers-day": sun(22, 20, 8.5) + cloud(4, up + 2, 0.95) + drops(2, 48),
    "showers-night": moon(23, 19, 10) + cloud(4, up + 2, 0.95) + drops(2, 48),
    "freezing": cloud(0, up) + drops(2, 47) +
        '<circle cx="32" cy="55" r="2.4" fill="#FFFFFF"/>',
    "snow": cloud(0, up) + flakes(3, 50),
    "thunder": cloud(0, -9, 1.0, "url(#cd)") + bolt(),
}
for name, body in icons.items():
    with open(os.path.join(out, name + ".svg"), "w") as f:
        f.write(svg(body, GRADS))


# ------------------------------------------------------------- UI glyphs
def ui(body, stroke="#FFFFFF", w=2):
    return ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="48" height="48" '
            'fill="none" stroke="%s" stroke-width="%g" stroke-linecap="round" stroke-linejoin="round">'
            '%s</svg>' % (stroke, w, body))


glyphs = {
    "plus": '<path d="M12 5v14M5 12h14"/>',
    "search": '<circle cx="11" cy="11" r="6.5"/><path d="M16 16l4.5 4.5"/>',
    "list": '<path d="M9 6h11M9 12h11M9 18h11"/><circle cx="4.5" cy="6" r="1" fill="#FFFFFF"/>'
            '<circle cx="4.5" cy="12" r="1" fill="#FFFFFF"/><circle cx="4.5" cy="18" r="1" fill="#FFFFFF"/>',
    "trash": '<path d="M4 7h16M9.5 7V4.5h5V7M6.5 7l1 13h9l1-13M10 11v5.5M14 11v5.5"/>',
    "chevron-down": '<path d="M7 10l5 5 5-5"/>',
    "chevron-right": '<path d="M10 6l6 6-6 6"/>',
    "close": '<path d="M6 6l12 12M18 6L6 18"/>',
    "pin": '<path d="M12 21s-6.5-6.2-6.5-11.2a6.5 6.5 0 0 1 13 0C18.5 14.8 12 21 12 21z"/>'
           '<circle cx="12" cy="9.8" r="2.3"/>',
    "drop": '<path d="M12 3.5s6 6.6 6 11a6 6 0 0 1-12 0c0-4.4 6-11 6-11z"/>',
    "wind": '<path d="M3 8.5h11a3 3 0 1 0-3-3M3 12.5h16a3 3 0 1 1-3 3M3 16.5h8"/>',
    "thermometer": '<path d="M10 4.5a2 2 0 0 1 4 0v9.3a4 4 0 1 1-4 0z"/><path d="M12 10v6"/>',
    "umbrella": '<path d="M3 12a9 9 0 0 1 18 0zM12 12v6.5a2 2 0 0 1-4 0M12 3v0"/>',
    "alert": '<path d="M12 4l9 16H3z"/><path d="M12 10v4.5M12 17.3v.2"/>',
    "refresh": '<path d="M20 12a8 8 0 1 1-2.4-5.7M20 4.5v4.5h-4.5"/>',
}
for name, body in glyphs.items():
    with open(os.path.join(out, "ui-" + name + ".svg"), "w") as f:
        f.write(ui(body))
print(len(icons), "weather icons,", len(glyphs), "ui glyphs")
