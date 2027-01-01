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
         'hammer', 'wrench', 'key-round', 'scroll-text', 'gavel', 'star', 'arrow-left', 'plus', 'bug', 'pencil', 'chevron-down', 'chevron-up', 'refresh-cw', 'map-pin', 'thumbs-up', 'thumbs-down']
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

# map pins, in colour: four by eight cells of 64, the last three rows still free. A dark diamond in a double gold edge, like the
# emblem, with the picture of a service. The order is PINS in MapPins.lua. The light behind a pin is in the sixteenth cell.
PINS = [('wand-sparkles', (150, 110, 235)), ('scissors', (225, 130, 175)), ('key-round', (205, 190, 120)), ('anvil', (150, 165, 185)),
        ('backpack', (190, 130, 80)), ('flask-conical', (95, 195, 125)), ('cog', (215, 165, 80)), ('flame', (240, 125, 65)),
        ('cooking-pot', (220, 105, 90)), ('bandage', (235, 215, 190)), ('door-open', (85, 165, 240)), ('footprints', (90, 205, 225)),
        ('users', (165, 95, 205)), ('glass-water', (110, 205, 240)), ('store', (240, 200, 105))]
def pin(name, tint):
    k = 8; W = 64 * k; c = W / 2; yy, xx = np.mgrid[0:W, 0:W].astype(float)
    far = (np.abs(xx - c) + np.abs(yy - c)) / k                # how far out, in the shape of a diamond
    def inside(r): return np.clip((r - far) * k / 1.5 + .5, 0, 1)[..., None]
    up = (yy / W)[..., None]
    gold = np.array([255, 226, 150.]) * (1 - up) + np.array([188, 132, 56.]) * up
    fill = np.array([34, 27, 20.]) + np.array(tint, float) * (.9 * np.clip(1 - far / 30, 0, 1)[..., None] ** 1.1)
    rgb = np.zeros((W, W, 3)); a = inside(31) * .95            # a dark line around it, for light maps
    for r, colour in ((29.5, gold), (26.7, np.array([20, 15, 11.])), (25.4, gold * .72), (24.4, fill)):
        m = inside(r); rgb = rgb * (1 - m) + colour * m
    svg = open(f'{HERE}/svg/{name}.svg').read().replace('currentColor', '#fff').replace('stroke-width="2"', 'stroke-width="2.4"')
    g = 25 * k; mask = Image.new('L', (W, W), 0)
    mask.paste(Image.open(io.BytesIO(cairosvg.svg2png(svg.encode(), output_width=g, output_height=g))).split()[3], (int(c - g / 2), int(c - g / 2)))
    dark = np.asarray(mask.filter(ImageFilter.GaussianBlur(1.6 * k)), float)[..., None] / 255
    rgb = rgb * (1 - .75 * np.clip(dark * 1.6, 0, 1))
    m = np.asarray(mask, float)[..., None] / 255
    rgb = rgb * (1 - m) + np.array([255, 246, 226.]) * m
    out = np.concatenate([rgb, a * 255], -1).clip(0, 255).astype('uint8')
    return Image.fromarray(out).resize((64, 64), Image.LANCZOS)
sheet = Image.new('RGBA', (256, 512), (0, 0, 0, 0))
for i, (n, tint) in enumerate(PINS): sheet.paste(pin(n, tint), (i % 4 * 64, i // 4 * 64))
sheet.paste(pin('tent', (235, 150, 75)), (0, 256))          # camp stations, after the light
yy, xx = np.mgrid[0:64, 0:64].astype(float); far = np.abs(xx - 31.5) + np.abs(yy - 31.5)
k = np.where(far < 20, 1, np.clip(1 - (far - 20) / 11.5, 0, 1)) ** 1.5
halo = Image.new('RGBA', (64, 64), (255, 255, 255, 0)); halo.putalpha(Image.fromarray((255 * k).astype('uint8')))
sheet.paste(halo, (192, 192)); sheet.save(f'{OUT}/pins.tga')

# The badges, from Marcin's pictures in art/badges: cut to the diamond, so all four are
# the same size, and shrunk with the colour weighted by alpha, so no grey edge stays
BADGES = {'t1_verified': 1024, 't2_trusted': 800, 't3_certified': 962, 't4_master': 782}      # half the width of the art
os.makedirs(f'{OUT}/Badges', exist_ok=True)
FACES = []                                   # the cut badges, for the pins of customers below
for n, half in BADGES.items():
    im = Image.open(f'{HERE}/badges/{n}.png').convert('RGBA'); k = im.width / 2048; c = im.width / 2
    im = im.crop([round(v) for v in (c - half * k, c - half * k, c + half * k, c + half * k)])
    FACES.append(im)
    a = np.asarray(im).astype('float32'); w = a[..., 3:] / 255
    f = lambda ch: np.asarray(Image.fromarray(ch).resize((64, 64), Image.LANCZOS))
    al = np.clip(f(w[..., 0]), 0, 1)
    rgb = np.stack([f(a[..., i] * w[..., 0]) for i in range(3)], -1) / np.maximum(al, 1 / 255)[..., None]
    al[al < 0.02] = 0
    Image.fromarray(np.clip(np.dstack([rgb, al * 255]) + .5, 0, 255).astype('uint8')).save(f'{OUT}/Badges/badge_{n}.tga')

# The Patron badges, also from Marcin's pictures. 128 wide. Both pictures have loose specks and
# round blots of light outside the gold edge, so only what lies inside the shape stays.
half = {'patron': 924, 'gilded_patron': 924}      # half the width of the diamond, in a picture 2048 wide
for n, h in half.items():
    im = Image.open(f'{HERE}/badges/{n}.png').convert('RGBA'); k = im.width / 2048
    a = np.asarray(im).astype('float32'); yy, xx = np.mgrid[0:im.height, 0:im.width].astype('float32')
    dx, dy = np.abs(xx - (im.width - 1) / 2) / k, np.abs(yy - (im.height - 1) / 2) / k
    far, out = dx + dy, np.maximum(dx, dy)
    shape = far <= h
    if n == 'gilded_patron': shape |= (out <= 541) | ((out <= 694) & (far <= 984))        # the plates behind the diamond
    a[..., 3] *= shape
    c, r = im.width / 2, round(h * k)
    a = a[round(c - r):round(c + r), round(c - r):round(c + r)]
    FACES.append(Image.fromarray(a.clip(0, 255).astype('uint8')))
    w = a[..., 3] / 255
    f = lambda ch: np.asarray(Image.fromarray(ch).resize((128, 128), Image.LANCZOS))
    al = np.clip(f(w), 0, 1)
    rgb = np.stack([f(a[..., i] * w) for i in range(3)], -1) / np.maximum(al, 1 / 255)[..., None]
    al[al < 0.02] = 0
    Image.fromarray(np.clip(np.dstack([rgb, al * 255]) + .5, 0, 255).astype('uint8')).save(f'{OUT}/Badges/badge_{n}.tga')

# their sparkle, a star with four points, and the light around the edge of the gilded one
y, x = np.mgrid[0:32 * SS, 0:32 * SS].astype(float); dx, dy = np.abs((x + .5) / SS - 16) / 15, np.abs((y + .5) / SS - 16) / 15
k = np.clip(1 - np.sqrt(dx) - np.sqrt(dy), 0, 1) * 3 + .55 * np.clip(1 - np.hypot(dx, dy) / .45, 0, 1) ** 2
save(Image.fromarray((255 * np.clip(k, 0, 1)).astype('uint8')).resize((32, 32), Image.LANCZOS), 'sparkle')
y, x = np.mgrid[0:64, 0:64].astype(float); far = np.abs(x - 31.5) + np.abs(y - 31.5)
k = np.where(far > 18, np.clip(1 - (far - 18) / 13, 0, 1) ** 1.6, np.clip(1 - (18 - far) / 7, 0, 1) ** 2)
save(Image.fromarray((255 * k).astype('uint8')), 'halo')

# The pins of customers in my party: four by two cells of 128, in FACE order of MapPins.lua. A drop
# whose tip stands on the spot, its edge in the colour of their badge (Badges.lua) and the badge in it.
# The first one is for players without a badge, with the hammer of the emblem. The last one is the light behind a pin.
DROPS = [((255, 214, 122), None)] + list(zip([(212, 135, 72), (194, 204, 214), (240, 195, 94), (181, 123, 255), (255, 204, 92), (255, 230, 140)], FACES))
def drop(colour, face):
    k = 4; W = 128 * k; yy, xx = (np.mgrid[0:W, 0:W].astype(float) + .5) / k
    cx, cy, R, tip = 64, 52, 45, 124
    # how far inside the edge: a circle, and below it the two lines that touch it and meet in the tip
    sn = R / (tip - cy); cs = (1 - sn * sn) ** .5
    side = (tip - yy) * sn - np.abs(xx - cx) * cs
    ring = R - np.hypot(xx - cx, yy - cy)
    inside_ = np.where(yy > cy + R * sn, side, ring)
    def cut(d): return np.clip((inside_ - d) * k / 1.5 + .5, 0, 1)[..., None]
    up = np.clip(yy / tip, 0, 1)[..., None]; c = np.array(colour, float)
    light, deep = c + (255 - c) * .45, c * .62
    a = cut(-2.5) * .95; rgb = np.zeros((W, W, 3))
    for d, col in ((0, light * (1 - up) + deep * up), (6, np.array([18, 14, 10.])), (8, c * .7), (9.5, None)):
        if col is None: col = np.array([30, 24, 18.]) + c * .32 * np.clip(1 - np.hypot(xx - cx, yy - cy) / R, 0, 1)[..., None]
        m = cut(d); rgb = rgb * (1 - m) + col * m
    im = Image.fromarray(np.concatenate([rgb, a * 255], -1).clip(0, 255).astype('uint8'))
    if face is None:
        n = 46 * k; g = glyph('hammer', n, 2.4); mask = Image.new('L', (W, W), 0); mask.paste(g, (int(cx * k - n / 2), int(cy * k - n / 2)))
        pic = Image.new('RGBA', (W, W), tuple(int(v) for v in light) + (0,)); pic.putalpha(mask)
    else:
        n = 82 * k; pic = Image.new('RGBA', (W, W), (0, 0, 0, 0)); pic.paste(face.resize((n, n), Image.LANCZOS), (int(cx * k - n / 2), int(cy * k - n / 2)))
    sh = Image.new('RGBA', (W, W), (0, 0, 0, 0)); sh.putalpha(pic.getchannel('A').filter(ImageFilter.GaussianBlur(2 * k)).point(lambda v: int(v * .7)))
    im = Image.alpha_composite(Image.alpha_composite(im, sh), pic)
    return im.resize((128, 128), Image.LANCZOS)
sheet = Image.new('RGBA', (512, 256), (0, 0, 0, 0))
for i, (c, f) in enumerate(DROPS): sheet.paste(drop(c, f), (i % 4 * 128, i // 4 * 128))
# the light is drawn 1.35 times the size of the pin, see newDrop
yy, xx = np.mgrid[0:128, 0:128].astype(float); d = np.hypot(xx - 63.5, np.maximum(np.abs(yy - 57) - 6, 0))
k = np.clip(1 - np.maximum(d - 34, 0) / 23, 0, 1) ** 1.6
halo = Image.new('RGBA', (128, 128), (255, 255, 255, 0)); halo.putalpha(Image.fromarray((255 * k).astype('uint8')))
sheet.paste(halo, (384, 128)); sheet.save(f'{OUT}/customers.tga')
