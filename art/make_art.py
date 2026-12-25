# Makes every texture in Handyman/Media. Needs pillow, numpy and cairosvg.
# Shapes are drawn here; the small glyphs are Lucide icons (ISC), the wordmark is set in Cinzel (OFL).
import io, os, sys
import numpy as np, cairosvg
from PIL import Image, ImageDraw, ImageFont, ImageFilter
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = sys.argv[1]
SS = 8

def save(alpha, name):                       # white picture, tinted in game
    im = Image.new('RGBA', alpha.size, (255, 255, 255, 0)); im.putalpha(alpha)
    im.save(f'{OUT}/{name}.tga')

def draw(w, h, fn):
    m = Image.new('L', (w * SS, h * SS), 0); fn(ImageDraw.Draw(m), SS)
    return m.resize((w, h), Image.LANCZOS)

# two texels are one unit on screen; corners are cut at 16 texels
R = 12
save(draw(64, 64, lambda d, s: d.rounded_rectangle((0, 0, 64*s-1, 64*s-1), R*s, fill=255)), 'round')
save(draw(64, 64, lambda d, s: (d.rounded_rectangle((0, 0, 64*s-1, 64*s-1), R*s, fill=255),
     d.rounded_rectangle((2*s, 2*s, 62*s-1, 62*s-1), (R-2)*s, fill=0))), 'edge')
save(draw(64, 32, lambda d, s: d.rounded_rectangle((0, 0, 64*s-1, 32*s-1), 16*s, fill=255)), 'pill')
save(draw(32, 32, lambda d, s: d.ellipse((0, 0, 32*s-1, 32*s-1), fill=255)), 'circle')

y, x = np.mgrid[0:64, 0:64].astype(float)     # soft shadow, nine pieces
dx = np.maximum(np.abs(x - 31.5) - 2, 0) / 29.5; dy = np.maximum(np.abs(y - 31.5) - 2, 0) / 29.5
k = np.clip(1 - np.hypot(dx, dy), 0, 1)
save(Image.fromarray((255 * k * k * (3 - 2 * k)).astype('uint8')), 'shadow')
y, x = np.mgrid[0:64, 0:256].astype(float)    # light that lies on the header line
k = np.clip(1 - np.hypot((x - 127.5) / 127.5, (y - 63) / 63), 0, 1)
save(Image.fromarray((255 * k ** 2).astype('uint8')), 'glow')

rng = np.random.default_rng(7)                # brushed metal, tiles both ways
n = rng.normal(0, 1, (256, 256)); f = np.fft.fft2(n)
fy, fx = np.meshgrid(np.fft.fftfreq(256), np.fft.fftfreq(256), indexing='ij')
g = np.real(np.fft.ifft2(f * np.exp(-(fx / .02) ** 2 - (fy / .16) ** 2))); g /= g.std()
c = np.real(np.fft.ifft2(f * np.exp(-(fx / .012) ** 2 - (fy / .012) ** 2))); c /= c.std()
save(Image.fromarray(np.clip(80 + 30 * g + 12 * c, 0, 255).astype('uint8')), 'grain')

def corner(d, s):                             # stepped corner with a rivet, top left
    L = 60
    d.rectangle((0, 0, L*s, 3*s-1), fill=255); d.rectangle((0, 0, 3*s-1, L*s), fill=255)
    d.line([(8*s, 40*s), (8*s, 20*s), (20*s, 8*s), (40*s, 8*s)], fill=170, width=2*s)
    p = 10; d.polygon([(p*s, (p-5)*s), ((p+5)*s, p*s), (p*s, (p+5)*s), ((p-5)*s, p*s)], fill=255)
a = np.asarray(draw(64, 64, corner)).astype(float); y, x = np.mgrid[0:64, 0:64]
save(Image.fromarray((a * np.clip(1.25 - np.maximum(x, y) / 50, 0, 1)).astype('uint8')), 'corner')

def glyph(name, px, width=2):
    svg = open(f'{HERE}/svg/{name}.svg').read().replace('currentColor', '#fff').replace('stroke-width="2"', f'stroke-width="{width}"')
    return Image.open(io.BytesIO(cairosvg.svg2png(svg.encode(), output_width=px * 4, output_height=px * 4))).split()[3].resize((px, px), Image.LANCZOS)

ICONS = ['briefcase', 'store', 'coins', 'settings', 'x', 'check', 'user-plus', 'chevrons-up-down',
         'megaphone', 'clock', 'handshake', 'tag', 'inbox', 'arrow-left-right', 'message-circle', 'hourglass',
         'hammer', 'wrench', 'key-round', 'scroll-text', 'gavel', 'star', 'arrow-left', 'plus', 'bug', 'pencil', 'chevron-down', 'chevron-up', 'refresh-cw']
sheet = Image.new('L', (256, 256), 0)
for i, n in enumerate(ICONS): sheet.paste(glyph(n, 28), (i % 8 * 32 + 2, i // 8 * 32 + 2))
save(sheet, 'icons')

def emblem(px, thick=1.0, fillhole=False):    # a hammer inside a riveted diamond
    s = 4; W = px * s; m = Image.new('L', (W, W), 0); d = ImageDraw.Draw(m); c = W / 2
    def dia(r, w):
        d.polygon([(c, c-r), (c+r, c), (c, c+r), (c-r, c)], fill=255)
        r -= w * 1.414; d.polygon([(c, c-r), (c+r, c), (c, c+r), (c-r, c)], fill=0)
    dia(W * .49, W * .030 * thick); dia(W * .405, W * .014 * thick)
    for a, b in ((0, -1), (1, 0), (0, 1), (-1, 0)):
        q = W * .045; X, Y = c + a * W * .43, c + b * W * .43
        d.polygon([(X, Y-q), (X+q, Y), (X, Y+q), (X-q, Y)], fill=255)
    g = glyph('hammer', int(W * .44), 2.3 * thick)
    m.paste(255, (int(c - g.width / 2), int(c - g.height / 2)), g)
    return m.resize((px, px), Image.LANCZOS)
save(emblem(64, 1.25), 'emblem'); save(emblem(256, .8), 'watermark')

F = ImageFont.truetype(f'{HERE}/Cinzel-SemiBold.ttf', 30 * 4)
word, track = 'HANDYMAN', 14
w = sum(F.getlength(ch) for ch in word) + track * 7
m = Image.new('L', (256 * 4, 32 * 4), 0); d = ImageDraw.Draw(m); X = 4
sc = min(1, (1016) / w)
if sc < 1: F = ImageFont.truetype(f'{HERE}/Cinzel-SemiBold.ttf', int(120 * sc)); track *= sc
for ch in word: d.text((X, 64), ch, font=F, fill=255, anchor='lm'); X += F.getlength(ch) + track
save(m.resize((256, 32), Image.LANCZOS), 'wordmark'); print('wordmark width', X / 4)

# the two coloured icons
def coloured(round_):
    N = 256; yy, xx = np.mgrid[0:N, 0:N] / N
    base = np.stack([30 + 26 * (1 - yy), 23 + 19 * (1 - yy), 16 + 11 * (1 - yy)], -1)
    glow = np.clip(1 - np.hypot(xx - .5, yy - .42) / .55, 0, 1)[..., None] ** 2
    base = np.clip(base + glow * np.array([70, 48, 20]), 0, 255).astype('uint8')
    im = Image.fromarray(base).convert('RGBA')
    e = emblem(N if not round_ else 200, 1.9)
    gold = Image.fromarray(np.stack([np.linspace(255, 206, e.height)[:, None].repeat(e.width, 1),
        np.linspace(222, 150, e.height)[:, None].repeat(e.width, 1), np.linspace(140, 62, e.height)[:, None].repeat(e.width, 1)], -1).astype('uint8'))
    o = (N - e.width) // 2
    sh = Image.new('L', (N, N), 0); sh.paste(e, (o, o + 5)); im.paste((0, 0, 0), (0, 0), sh.filter(ImageFilter.GaussianBlur(4)))
    im.paste(gold, (o, o), e)
    d = ImageDraw.Draw(im)
    if round_:
        a = Image.new('L', (N, N), 0); ImageDraw.Draw(a).ellipse((2, 2, N-3, N-3), fill=255); d.ellipse((4, 4, N-5, N-5), outline=(214, 160, 74), width=10); im.putalpha(a)
    else: d.rectangle((0, 0, N-1, N-1), outline=(12, 9, 6), width=8); d.rectangle((8, 8, N-9, N-9), outline=(196, 146, 70), width=6)
    return im.resize((64, 64), Image.LANCZOS)
coloured(False).save(f'{OUT}/Icon.tga'); coloured(True).save(f'{OUT}/Minimap.tga')
