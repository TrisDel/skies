#!/usr/bin/env python3
"""Generates the Skies app icon variants (512x512, full bleed:
Lomiri crops app icons into its rounded shape). usage: make_logo.py OUT_DIR"""
import os, sys, math

out = sys.argv[1]
os.makedirs(out, exist_ok=True)

# Suru-style light facets, as in the stock Ubuntu Touch icon template.
FACETS = ('<path fill="#fff" opacity="0.10" d="M0 0v512h108.2L256 256 108.2 0z"/>'
          '<path fill="#fff" opacity="0.12" d="M256 256 108.2 512H512V256z"/>')


def cloud(x, y, s, fill, shadow=True):
    # base cloud in a 64-unit box (same outline as the in-app icons)
    d = "M20 46 H46 A9 9 0 0 0 47.5 28.1 A13 13 0 0 0 23.4 25.3 A10.5 10.5 0 0 0 20 46 Z"
    sh = ('<path transform="translate(%g %g) scale(%g)" fill="#0b2a55" opacity="0.18" d="%s"/>'
          % (x + 6, y + 10, s, d)) if shadow else ""
    return sh + '<path transform="translate(%g %g) scale(%g)" fill="%s" d="%s"/>' % (x, y, s, fill, d)


def sun(cx, cy, r, rays=12, ray_in=1.28, ray_out=1.62, width=None, color="#FFC83D"):
    parts = []
    if rays:
        w = width or r * 0.2
        for i in range(rays):
            a = i * 2 * math.pi / rays - math.pi / 2
            parts.append('<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="%s" stroke-width="%.1f" '
                         'stroke-linecap="round"/>' % (cx + math.cos(a) * r * ray_in, cy + math.sin(a) * r * ray_in,
                                                       cx + math.cos(a) * r * ray_out, cy + math.sin(a) * r * ray_out,
                                                       color, w))
    parts.append('<circle cx="%g" cy="%g" r="%g" fill="url(#sun)"/>' % (cx, cy, r))
    return "".join(parts)


DEFS = '''
<linearGradient id="sky" x1="0" y1="0" x2="0" y2="1">
  <stop offset="0" stop-color="%s"/><stop offset="1" stop-color="%s"/></linearGradient>
<radialGradient id="sun" cx="0.38" cy="0.34" r="0.75">
  <stop offset="0" stop-color="#FFE68A"/><stop offset="0.6" stop-color="#FFC83D"/>
  <stop offset="1" stop-color="#FFAD1F"/></radialGradient>
<linearGradient id="cl" x1="0" y1="0" x2="0" y2="1">
  <stop offset="0" stop-color="#FFFFFF"/><stop offset="1" stop-color="#DCE7F3"/></linearGradient>
'''


def icon(sky_top, sky_bottom, body, facets=True):
    return ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512" width="512" height="512">'
            '<defs>%s</defs><rect width="512" height="512" fill="url(#sky)"/>%s%s</svg>'
            % (DEFS % (sky_top, sky_bottom), FACETS if facets else "", body))


variants = {
    # A: the app's clear-day sky, sun behind a big cloud (Apple's "partly sunny")
    "a-sky": icon("#2a72c9", "#6cb0ee", sun(302, 238, 92) + cloud(6, 104, 6.6, "url(#cl)")),
    # B: warm sunset sky, same composition, stands out among the blue icons
    "b-sunset": icon("#ff8a3d", "#ffc15e",
                     sun(302, 238, 92, color="#FFF1B8").replace("url(#sun)", "#FFF6D6")
                     + cloud(6, 104, 6.6, "#FFFFFF")),
    # C: deep blue, flat white-and-yellow glyph, no rays: quiet and bold
    "c-night-blue": icon("#14306b", "#2d63b8", sun(304, 234, 100, rays=0) + cloud(6, 104, 6.6, "#FFFFFF")),
}
for name, svg in variants.items():
    with open(os.path.join(out, "logo-%s.svg" % name), "w") as f:
        f.write(svg)
print(", ".join(variants))
