"""QuickCert v1.0 - the GitHub social preview (1280 x 640). Copyright (c) 2026 DutchRetroAddict

Navy with scanlines (as the installer's sidebar), the logo, the tagline and one line about what
QuickCert does on the left, the window (assets/screenshots/quickcert-window.png) on the right.
Run from this folder:  python make_social_preview.py  (needs Pillow). The text uses Segoe UI from
Windows (C:\\Windows\\Fonts); elsewhere pass a similar font:  python make_social_preview.py font.ttf
"""
import os, sys
from PIL import Image, ImageDraw, ImageFont, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
ASSETS = os.path.dirname(HERE)
W, H = 1280, 640

ui_font = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.environ.get('WINDIR', r'C:\Windows'), 'Fonts', 'segoeui.ttf')
chakra = os.path.join(ASSETS, 'fonts', 'ChakraPetch-BoldItalic.ttf')

# background: navy, a soft glow top left, a scanline every third row
img = Image.new('RGB', (W, H), (11, 18, 32))
glow = Image.new('L', (W, H), 0)
ImageDraw.Draw(glow).ellipse((-260, -320, 760, 560), fill=255)
glow = glow.filter(ImageFilter.GaussianBlur(160))
img = Image.composite(Image.new('RGB', (W, H), (28, 44, 74)), img, glow)
scan = Image.new('RGBA', (W, H), (0, 0, 0, 0))
sd = ImageDraw.Draw(scan)
for y in range(0, H, 3):
    sd.line((0, y, W, y), fill=(255, 255, 255, 9))
img = img.convert('RGBA')
img.alpha_composite(scan)

# the window on the right, a little smaller, its shadow included
win = Image.open(os.path.join(ASSETS, 'screenshots', 'quickcert-window.png')).convert('RGBA')
s = 0.64
win = win.resize((round(win.width * s), round(win.height * s)), Image.LANCZOS)
img.alpha_composite(win, (W - win.width - 34, (H - win.height) // 2 + 4))

# the logo, the tagline and a line about it on the left
logo = Image.open(os.path.join(ASSETS, 'png', 'quickcert-logo-horizontal-dark.png')).convert('RGBA')
logo = logo.crop(logo.getchannel('A').getbbox())
lw = 560
logo = logo.resize((lw, round(logo.height * lw / logo.width)), Image.LANCZOS)
x0, y0 = 64, 170
img.alpha_composite(logo, (x0, y0))

d = ImageDraw.Draw(img)
tag = 'CERTIFIED IN A SNAP'
f = ImageFont.truetype(chakra, 26)
x, y = x0 + 6, y0 + logo.height + 26
for c in tag:
    d.text((x, y), c, font=f, fill=(150, 165, 192))
    x += f.getlength(c) + 6

body = ImageFont.truetype(ui_font, 25)
y += 58
for line in ('Trusted HTTPS names for the devices', 'on your network. No more warnings.'):
    d.text((x0 + 6, y), line, font=body, fill=(203, 213, 225))
    y += 36

# the three red lines of the house style, and the credit
ly = y + 26
for i, (dx, ln, col) in enumerate(((0, 170, (232, 69, 58)), (36, 150, (150, 44, 38)), (66, 132, (110, 34, 32)))):
    d.rectangle((x0 + 6 + dx, ly + i * 14, x0 + 6 + dx + ln, ly + i * 14 + 4), fill=col)
small = ImageFont.truetype(ui_font, 17)
d.text((x0 + 6, H - 54), '\u00a9 2026 DutchRetroAddict  \u00b7  github.com/DutchRetroAddict/QuickCert', font=small, fill=(110, 124, 150))

out = os.path.join(ASSETS, 'social', 'quickcert-social-preview.png')
os.makedirs(os.path.dirname(out), exist_ok=True)
img.convert('RGB').save(out, optimize=True)
print('->', out)
