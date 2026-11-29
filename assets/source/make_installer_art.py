"""QuickCert v1.0 - the installer's pictures. Copyright (c) 2026 DutchRetroAddict

Makes installer/art from the logo assets, in the look of the TurboClad Installer Kit:
  sidebar.bmp               164 x 314, 24-bit: the welcome and finish pages
  small-100/150/200/250.bmp the seal top right, 55/83/110/138 px, 32-bit with a transparent edge

installer-sidebar-base.png is the kit's sidebar background (navy, scanlines, the three red lines,
the copyright) without a product on it. Run from this folder:  python make_installer_art.py
(needs Pillow: pip install pillow).
"""
import os, struct
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ASSETS = os.path.dirname(HERE)
OUT = os.path.join(os.path.dirname(ASSETS), 'installer', 'art')
os.makedirs(OUT, exist_ok=True)

SEAL = os.path.join(ASSETS, 'png', 'quickcert-seal-dark.png')
LOGO = os.path.join(ASSETS, 'png', 'quickcert-logo-horizontal-dark.png')
FONT = os.path.join(ASSETS, 'fonts', 'ChakraPetch-BoldItalic.ttf')
TAGLINE = 'CERTIFIED IN A SNAP'


def bbox_alpha(im):
    return im.getchannel('A').point(lambda v: 255 if v > 8 else 0).getbbox()


def fit(im, w=None, h=None):
    if w: h = round(im.height * w / im.width)
    else: w = round(im.width * h / im.height)
    return im.resize((w, h), Image.LANCZOS)


def save_bmp32(im, path):
    """32-bit BMP, BI_RGB, straight alpha (Inno Setup: WizardImageAlphaFormat=defined)."""
    im = im.convert('RGBA')
    w, h = im.size
    rows = []
    px = im.load()
    for y in range(h - 1, -1, -1):
        rows.append(b''.join(struct.pack('BBBB', px[x, y][2], px[x, y][1], px[x, y][0], px[x, y][3]) for x in range(w)))
    data = b''.join(rows)
    header = struct.pack('<2sIHHI', b'BM', 54 + len(data), 0, 0, 54)
    info = struct.pack('<IiiHHIIiiII', 40, w, h, 1, 32, 0, len(data), 2835, 2835, 0, 0)
    with open(path, 'wb') as f:
        f.write(header + info + data)


# ---- the sidebar
side = Image.open(os.path.join(HERE, 'installer-sidebar-base.png')).convert('RGBA')

seal = Image.open(SEAL).convert('RGBA')
seal = seal.crop(bbox_alpha(seal))
seal = fit(seal, h=104)
side.alpha_composite(seal, ((side.width - seal.width) // 2, 52))

logo = Image.open(LOGO).convert('RGBA')
x0, y0, x1, y1 = bbox_alpha(logo)
# the wordmark only: everything right of the gap after the seal
alpha = logo.getchannel('A')
cols = [x for x in range(x0, x1) if alpha.crop((x, 0, x + 1, logo.height)).getbbox()]
gap = next(cols[i + 1] for i in range(len(cols) - 1) if cols[i + 1] - cols[i] > 8)
word = logo.crop((gap, 0, x1, logo.height))
word = word.crop(bbox_alpha(word))
word = fit(word, w=124)
side.alpha_composite(word, (14, 180))

# the tagline, letter-spaced, drawn 4x and scaled down for clean small letters
S = 4
font = ImageFont.truetype(FONT, 7 * S)
spacing = 2.2 * S
width = sum(font.getlength(c) for c in TAGLINE) + spacing * (len(TAGLINE) - 1)
big = Image.new('RGBA', (int(width) + 4 * S, 12 * S), (0, 0, 0, 0))
d = ImageDraw.Draw(big)
x = 0
for c in TAGLINE:
    d.text((x, 0), c, font=font, fill=(125, 140, 168, 255))
    x += font.getlength(c) + spacing
big = big.crop(bbox_alpha(big))
tag = big.resize((round(big.width / S), round(big.height / S)), Image.LANCZOS)
side.alpha_composite(tag, (17, 180 + word.height + 6))

side.convert('RGB').save(os.path.join(OUT, 'sidebar.bmp'))

# ---- the seal top right
for scale, size in ((100, 55), (150, 83), (200, 110), (250, 138)):
    s = Image.open(SEAL).convert('RGBA')
    s = s.crop(bbox_alpha(s))
    inner = size - max(2, size // 22) * 2
    s = fit(s, h=inner) if s.height >= s.width else fit(s, w=inner)
    canvas = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    canvas.alpha_composite(s, ((size - s.width) // 2, (size - s.height) // 2))
    save_bmp32(canvas, os.path.join(OUT, f'small-{scale}.bmp'))

print('installer art ->', OUT)
