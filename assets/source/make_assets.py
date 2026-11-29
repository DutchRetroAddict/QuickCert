"""QuickCert v1.0 - logo and icon sources. Copyright (c) 2026 DutchRetroAddict

Writes every logo asset as SVG into ../svg. The lettering is turned into outlines from
../fonts/ChakraPetch-BoldItalic.ttf, so the SVGs look the same without the font installed.
Change a colour or a measurement below and run it again, then run render.mjs for the PNGs and
the .ico.   python make_assets.py      (needs: pip install fonttools)
"""
import os
from fontTools.ttLib import TTFont
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "svg")
FONT = os.path.join(HERE, "..", "fonts", "ChakraPetch-BoldItalic.ttf")
os.makedirs(OUT, exist_ok=True)

# ---- colours (the house style)
RED, RED_DARK, RED_MID, RED_LIGHT = "#ff4a3d", "#c9302a", "#f56960", "#ff9b93"
NAVY, NAVY_DEEP, INK = "#0e172a", "#0b1220", "#05080f"

# ---- the seal. The rosette has 12 teeth; the tri-band is the three speed lines at its lower
# left, with a 1-unit transparent gap where they cross the seal.
ROSETTE = ("0,-50 10.6,-42.6 23.9,-43.9 28.1,-31.1 40,-25 37.6,-11.8 47.2,-1.9 38.9,8.6 "
           "41.2,21.8 29.2,27.6 24.6,40.2 11.3,39.3 0,46.6 -11.3,39.3 -24.6,40.2 -29.2,27.6 "
           "-41.2,21.8 -38.9,8.6 -47.2,-1.9 -37.6,-11.8 -40,-25 -28.1,-31.1 -23.9,-43.9 -10.6,-42.6")
BARS = [("-6,11.5 14.956,11.5 17.75,7 -3.206,7", RED_DARK),
        ("-0.412,20.5 17.75,20.5 20.544,16 2.382,16", RED_MID),
        ("3.779,29.5 19.147,29.5 21.941,25 6.574,25", RED_LIGHT)]
CHECK = "-18,-8 -11,-1 2,-16"

GRADIENTS = f"""
 <linearGradient id="gRed" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#ff7a6e"/><stop offset="0.5" stop-color="{RED}"/><stop offset="1" stop-color="{RED_DARK}"/></linearGradient>
 <radialGradient id="gNavy" cx="0.5" cy="0.4" r="0.6"><stop offset="0" stop-color="#1e2c48"/><stop offset="1" stop-color="#0a101d"/></radialGradient>
 <linearGradient id="tSilver" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#ffffff"/><stop offset="0.45" stop-color="#eef1f6"/><stop offset="0.55" stop-color="#c5cdd9"/><stop offset="1" stop-color="#8e9aae"/></linearGradient>
 <linearGradient id="tGun" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#7d8ca6"/><stop offset="0.45" stop-color="#4a5b7a"/><stop offset="0.55" stop-color="#1f2c45"/><stop offset="1" stop-color="#070c16"/></linearGradient>
 <linearGradient id="tRed" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#ff8f85"/><stop offset="0.45" stop-color="{RED}"/><stop offset="0.55" stop-color="#e83a2f"/><stop offset="1" stop-color="#a82620"/></linearGradient>"""


def masks(uid):
    bars = "".join(f'<polygon points="{p}"/>' for p, _ in BARS)
    return f"""
 <mask id="cut{uid}" maskUnits="userSpaceOnUse" x="-60" y="-60" width="120" height="120">
  <rect x="-60" y="-60" width="120" height="120" fill="#fff"/>
  <g fill="#000" stroke="#000" stroke-width="2" stroke-linejoin="miter">{bars}</g></mask>
 <mask id="ring{uid}" maskUnits="userSpaceOnUse" x="-60" y="-60" width="120" height="120">
  <rect x="-60" y="-60" width="120" height="120" fill="#fff"/><circle cx="-8" cy="-8" r="19" fill="#000"/>
  <g fill="#000" stroke="#000" stroke-width="2" stroke-linejoin="miter">{bars}</g></mask>"""


def seal(kind, uid="", gradient=True):
    """kind: dark (navy centre, white check), light (open centre, navy check, thin outline),
    white / navy (one colour). Centred on 0,0."""
    red = "url(#gRed)" if gradient else RED
    if kind == "dark":
        centre = "url(#gNavy)" if gradient else NAVY
        body = (f'<g mask="url(#cut{uid})"><polygon points="{ROSETTE}" fill="{red}" transform="translate(-8,-8) scale(0.6)"/>'
                f'<circle cx="-8" cy="-8" r="19" fill="{centre}"/>'
                f'<polyline points="{CHECK}" fill="none" stroke="#fff" stroke-width="5" stroke-linecap="round" stroke-linejoin="round"/></g>'
                + "".join(f'<polygon points="{p}" fill="{c}"/>' for p, c in BARS))
    elif kind == "light":
        body = (f'<g mask="url(#ring{uid})"><polygon points="{ROSETTE}" fill="{red}" stroke="{NAVY}" stroke-width="1.7" stroke-linejoin="round" transform="translate(-8,-8) scale(0.6)"/>'
                f'<circle cx="-8" cy="-8" r="19" fill="none" stroke="{NAVY}" stroke-width="2"/></g>'
                f'<polyline points="{CHECK}" fill="none" stroke="{NAVY}" stroke-width="5" stroke-linecap="round" stroke-linejoin="round"/>'
                + "".join(f'<polygon points="{p}" fill="{c}" stroke="{NAVY}" stroke-width="0.8"/>' for p, c in BARS))
    else:
        col = "#ffffff" if kind == "white" else NAVY
        body = (f'<g mask="url(#ring{uid})"><polygon points="{ROSETTE}" fill="{col}" transform="translate(-8,-8) scale(0.6)"/></g>'
                f'<polyline points="{CHECK}" fill="none" stroke="{col}" stroke-width="5" stroke-linecap="round" stroke-linejoin="round"/>'
                + "".join(f'<polygon points="{p}" fill="{col}"/>' for p, _ in BARS))
    return f'<g transform="translate(7,3)">{body}</g>'


# ---- lettering as outlines
font = TTFont(FONT)
GS, CMAP, HMTX = font.getGlyphSet(), font.getBestCmap(), font["hmtx"]
UPM = font["head"].unitsPerEm


def word(text, size, x, y):
    """Outline path of text at font size `size`, baseline at x,y. Returns (path, advance)."""
    pen = SVGPathPen(GS)
    s = size / UPM
    cx = 0.0
    for ch in text:
        g = CMAP[ord(ch)]
        GS[g].draw(TransformPen(pen, (s, 0, 0, -s, x + cx, y)))
        cx += HMTX[g][0] * s
    return pen.getCommands(), cx


def lettering(style, size, x, y, anchor="start"):
    quick_w = word("Quick", size, 0, 0)[1]
    cert_w = word("Cert", size, 0, 0)[1]
    total = quick_w + cert_w
    if anchor == "middle":
        x -= total / 2
    q, _ = word("Quick", size, x, y)
    c, _ = word("Cert", size, x + quick_w, y)
    if style == "dark":
        attrs, fq, fc = f'stroke="{INK}" stroke-width="{size * 0.052:.2f}" stroke-linejoin="round" paint-order="stroke"', "url(#tSilver)", "url(#tRed)"
    elif style == "light":
        attrs, fq, fc = f'stroke="{NAVY}" stroke-width="{size * 0.033:.2f}" stroke-linejoin="round" paint-order="stroke"', "url(#tGun)", "url(#tRed)"
    else:
        col = "#ffffff" if style == "white" else NAVY
        attrs, fq, fc = "", col, col
    return f'<g {attrs}><path d="{q}" fill="{fq}"/><path d="{c}" fill="{fc}"/></g>', total


def write(name, vb, body, w):
    x, y, vw, vh = vb
    h = round(w * vh / vw)
    svg = (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{x:g} {y:g} {vw:g} {vh:g}" width="{w}" height="{h}">\n'
           f'<!-- QuickCert v1.0 - (c) 2026 DutchRetroAddict - made by make_assets.py -->\n'
           f'<defs>{GRADIENTS}{masks("")}\n</defs>\n{body}\n</svg>\n')
    with open(os.path.join(OUT, name), "w", encoding="utf-8") as f:
        f.write(svg)
    print("  ", name)


SEAL_BOX = (-38, -38, 76, 76)
print("Seals")
for kind in ("dark", "light", "white", "navy"):
    write(f"quickcert-seal-{kind}.svg", SEAL_BOX, seal(kind), 512)
for kind in ("dark", "light"):
    write(f"quickcert-seal-{kind}-flat.svg", SEAL_BOX, seal(kind, gradient=False), 512)

# ---- app icon: navy tile, red border; the border gets relatively thicker at small sizes so it
# stays at least 1 pixel wide. Gradient at 48 px and up, flat below.
print("Icon")
TILES = {"large": (3.0, 1.16, True), "32": (3.2, 1.16, False), "24": (4.2, 1.14, False), "16": (6.25, 1.10, False)}
for name, (bw, ms, grad) in TILES.items():
    inset = bw / 2
    border = "url(#gRed)" if grad else RED
    body = (f'<rect x="{-50 + inset:g}" y="{-50 + inset:g}" width="{100 - bw:g}" height="{100 - bw:g}" rx="21" fill="{NAVY}" stroke="{border}" stroke-width="{bw:g}"/>'
            f'<g transform="scale({ms:g})">{seal("dark", gradient=grad)}</g>')
    write(f"quickcert-icon-{name}.svg", (-50, -50, 100, 100), body, 256 if name == "large" else int(name))

# ---- logos
print("Logos")
for style, seal_kind in (("dark", "dark"), ("light", "light"), ("white", "white"), ("navy", "navy")):
    size = 51
    text, tw = lettering(style, size, 40, 18)
    pad = size * 0.06
    write(f"quickcert-logo-horizontal-{style}.svg", (-36, -38, 40 + tw + pad + 40, 76),
          seal(seal_kind) + text, 1200)
    size = 38
    text, tw = lettering(style, size, 0, 90, anchor="middle")
    half = max(tw / 2 + 4, 38)
    write(f"quickcert-logo-stacked-{style}.svg", (-half, -38, 2 * half, 142),
          seal(seal_kind) + text, 800)
print("Done ->", os.path.normpath(OUT))
