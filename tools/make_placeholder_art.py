#!/usr/bin/env python3
"""Generates placeholder art as indexed PNGs under assets/.

Every PNG written here is a stand-in: replace it with your own render
(same size, same palette slot layout, indexed/'P' mode) and rebuild.
Run once; the outputs are committed so CI does not need this script.
"""
import os
import math
from PIL import Image, ImageDraw

ROOT = os.path.join(os.path.dirname(__file__), '..', 'assets')


def save_indexed(img, palette, path):
    flat = []
    for c in palette:
        flat += list(c)
    flat += [0] * (768 - len(flat))
    img.putpalette(flat)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.save(path, transparency=0)


def hx(s):
    s = s.lstrip('#')
    return tuple(int(s[i:i + 2], 16) for i in (0, 2, 4))


# ---------------------------------------------------------------- car palettes
# Slot layout (shared by both cars, see assets/README.md):
# 0 transparent, 1 outline, 2 tire, 3 tire hi, 4 glass dark, 5 glass hi,
# 6-10 body ramp (dark->light), 11 chrome, 12 chrome hi, 13 tail dark,
# 14 tail bright, 15 accent stripe
def car_palette(ramp, accent):
    return [(255, 0, 255), hx('0c0e12'), hx('24262a'), hx('44464c'), hx('16222a'), hx('5c8494')] + \
        [hx(c) for c in ramp] + [hx('8c969c'), hx('f0ffff'), hx('801010'), hx('e83020'), hx(accent)]


P1_PAL = car_palette(['002a30', '00494c', '007373', '2a9a96', '8cd2cc'], '5d005d')   # Deep Lagoon, plum stripe
P2_PAL = car_palette(['1c0020', '3a003c', '5d005d', '87308a', 'c890c8'], '007373')   # Obsidian Plum, teal stripe

W = H = 96
CX = 48


def inner_outline(img, skip=(0,)):
    px = img.load()
    out = img.copy()
    po = out.load()
    for y in range(H):
        for x in range(W):
            if px[x, y] in skip:
                continue
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = x + dx, y + dy
                if not (0 <= nx < W and 0 <= ny < H) or px[nx, ny] == 0:
                    po[x, y] = 1
                    break
    return out


def side_shade(img, x0, x1):
    """Darken body ramp pixels toward the sides to fake roundness."""
    px = img.load()
    for y in range(H):
        for x in range(W):
            v = px[x, y]
            if 7 <= v <= 10:
                if x < x0 or x > x1:
                    px[x, y] = v - 1
                if x < x0 - 4 or x > x1 + 4:
                    px[x, y] = max(6, v - 2)


def mirror_poly(pts):
    return [(2 * CX - 1 - x, y) for x, y in pts]


def corvette_body():
    im = Image.new('P', (W, H), 0)
    d = ImageDraw.Draw(im)
    # tires
    d.rectangle((13, 70, 25, 87), fill=2)
    d.rectangle((70, 70, 82, 87), fill=2)
    d.line((14, 71, 24, 71), fill=3)
    d.line((71, 71, 81, 71), fill=3)
    # lower body
    d.rounded_rectangle((10, 55, 85, 79), radius=6, fill=8)
    d.rectangle((12, 74, 83, 79), fill=7)
    # rear deck
    d.polygon([(15, 43), (80, 43), (85, 57), (10, 57)], fill=9)
    d.line((15, 43, 80, 43), fill=10)
    # cabin + split window
    d.polygon([(31, 22), (64, 22), (73, 45), (22, 45)], fill=8)
    d.line((32, 22, 63, 22), fill=10)
    d.polygon([(33, 26), (46, 26), (46, 42), (27, 42)], fill=4)
    d.polygon(mirror_poly([(33, 26), (46, 26), (46, 42), (27, 42)]), fill=4)
    d.line((34, 27, 30, 38), fill=5)
    d.line((52, 27, 50, 33), fill=5)
    # stripe
    d.rectangle((46, 44, 49, 56), fill=15)
    # taillights (quad round)
    for cx in (19, 29, 66, 76):
        d.ellipse((cx - 4, 58, cx + 4, 66), fill=13)
        d.ellipse((cx - 2, 60, cx + 2, 64), fill=14)
    # bumper blades + plate
    d.rectangle((11, 68, 40, 71), fill=11)
    d.line((11, 68, 40, 68), fill=12)
    d.rectangle((55, 68, 84, 71), fill=11)
    d.line((55, 68, 84, 68), fill=12)
    d.rectangle((41, 66, 54, 74), fill=12)
    d.rectangle((41, 66, 54, 74), outline=11)
    for x in range(43, 53, 2):
        d.point((x, 70), fill=1)
    # exhausts
    d.rectangle((30, 79, 35, 82), fill=11)
    d.rectangle((60, 79, 65, 82), fill=11)
    d.point((32, 81), fill=1)
    d.point((62, 81), fill=1)
    side_shade(im, 20, 75)
    return inner_outline(im)


def testarossa_body():
    im = Image.new('P', (W, H), 0)
    d = ImageDraw.Draw(im)
    # wide rear tires
    d.rectangle((8, 68, 24, 87), fill=2)
    d.rectangle((71, 68, 87, 87), fill=2)
    d.line((9, 69, 23, 69), fill=3)
    d.line((72, 69, 86, 69), fill=3)
    # wide low body
    d.rounded_rectangle((5, 50, 90, 79), radius=5, fill=8)
    # engine deck (wide hips)
    d.polygon([(13, 39), (82, 39), (90, 52), (5, 52)], fill=9)
    d.line((13, 39, 82, 39), fill=10)
    d.line((6, 52, 89, 52), fill=15)
    # small cabin, buttressed rear glass
    d.polygon([(35, 25), (60, 25), (68, 41), (27, 41)], fill=8)
    d.line((36, 25, 59, 25), fill=10)
    d.polygon([(38, 28), (57, 28), (61, 39), (34, 39)], fill=4)
    d.line((40, 29, 37, 37), fill=5)
    # full-width rear grille with taillights behind the slats
    d.rectangle((9, 55, 86, 69), fill=1)
    for y in range(56, 69, 2):
        d.line((10, y, 85, y), fill=7)
    for y in range(57, 69, 2):
        d.line((12, y, 30, y), fill=13)
        d.line((65, y, 83, y), fill=13)
    for y in (59, 63):
        d.line((15, y, 27, y), fill=14)
        d.line((68, y, 80, y), fill=14)
    # diffuser / plate / exhausts
    d.rectangle((8, 72, 87, 78), fill=6)
    d.rectangle((40, 71, 55, 78), fill=12)
    d.rectangle((40, 71, 55, 78), outline=11)
    for x in (24, 31, 64, 71):
        d.rectangle((x, 78, x + 4, 81), fill=11)
        d.point((x + 2, 80), fill=1)
    side_shade(im, 16, 79)
    return inner_outline(im)


def with_shadow(body):
    im = Image.new('P', (W, H), 0)
    d = ImageDraw.Draw(im)
    d.ellipse((6, 82, 89, 92), fill=1)
    src, dst = body.load(), im.load()
    for y in range(H):
        for x in range(W):
            if src[x, y]:
                dst[x, y] = src[x, y]
    return im


def brake(body):
    im = body.copy()
    px = im.load()
    for y in range(H):
        for x in range(W):
            if px[x, y] == 13:
                px[x, y] = 14
    return im


def rotated(body, deg, dx=0, dy=0):
    """Rotate body about its visual centre (48,62) and recentre in the box."""
    big = Image.new('P', (W * 2, H * 2), 0)
    big.paste(body, (W // 2, H // 2))
    # body centre in big coords
    bx, by = CX + W // 2, 62 + H // 2
    r = big.rotate(deg, resample=Image.NEAREST, center=(bx, by))
    # place centre at (48 + dx, 60 + dy) in the output box
    left = bx - (CX + dx)
    top = by - (60 + dy)
    return r.crop((left, top, left + W, top + H))


def car_frames(body):
    """Frame order is a contract with src/data.s (CAR_FR_* constants)."""
    lean = rotated(body, 4, 0, 2)
    hit = rotated(body, -7, -2, 2)
    frames = [
        with_shadow(body),                      # 0 idle
        with_shadow(brake(body)),               # 1 brake / block
        with_shadow(hit),                       # 2 hit
        with_shadow(lean),                      # 3 swerve lean (body check)
    ]
    for k in range(1, 8):                       # 4..10 barrel roll, clockwise from behind
        frames.append(rotated(body, -45 * k, 0, -10))
    return frames


def door_frames(pal_body):
    """Open door seen from behind, hinged on its left edge (car's right side)."""
    out = []
    for k, (w, slope) in enumerate(((12, 6), (22, 3))):
        im = Image.new('P', (32, 32), 0)
        d = ImageDraw.Draw(im)
        x0, y0 = 1, 4
        poly = [(x0, y0 + 4), (x0 + w, y0 + slope), (x0 + w, y0 + 24), (x0, y0 + 26)]
        d.polygon(poly, fill=7)
        d.polygon([(x0 + 1, y0 + 5), (x0 + w - 1, y0 + slope + 1), (x0 + w - 1, y0 + 11), (x0 + 1, y0 + 12)], fill=4)
        d.line((x0 + 2, y0 + 6, x0 + w - 2, y0 + slope + 2), fill=5)
        d.line((x0 + 1, y0 + 17, x0 + w - 1, y0 + 16), fill=11)
        d.line((x0, y0 + 4, x0, y0 + 26), fill=9)
        out.append(inner_outline32(im))
    return out


def inner_outline32(im):
    px = im.load()
    o = im.copy()
    po = o.load()
    w, h = im.size
    for y in range(h):
        for x in range(w):
            if px[x, y] == 0:
                continue
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = x + dx, y + dy
                if not (0 <= nx < w and 0 <= ny < h) or px[nx, ny] == 0:
                    po[x, y] = 1
                    break
    return o


# ---------------------------------------------------------------- misc sprites
MISC_PAL = [(255, 0, 255)] + [hx(c) for c in (
    '0c0c10', '2a2a30', 'f0ffff', 'a8b0b4', 'ff8a1c', 'fff4c0', 'ffc040', 'ff7a30',
    'e8eef8', 'a0aab8', '00ff00', '00a000', 'f0ffff', '707880', 'c02020')]


def sun():
    im = Image.new('P', (32, 32), 0)
    d = ImageDraw.Draw(im)
    d.ellipse((1, 1, 30, 30), fill=8)
    d.ellipse((4, 4, 27, 27), fill=7)
    d.ellipse((8, 8, 23, 23), fill=6)
    return im


def moon():
    im = Image.new('P', (32, 32), 0)
    d = ImageDraw.Draw(im)
    d.ellipse((6, 6, 25, 25), fill=9)
    d.ellipse((10, 12, 14, 16), fill=10)
    d.ellipse((17, 9, 20, 12), fill=10)
    d.ellipse((16, 18, 21, 22), fill=10)
    return im


def post(h, size):
    """Twin-arm highway streetlight, bottom-anchored, centred, 16 wide (tall ones 16x32)."""
    im = Image.new('P', (16, size), 0)
    d = ImageDraw.Draw(im)
    top = size - h
    w = 1 if h < 12 else 2
    x0 = 8 - w // 2
    d.rectangle((x0, top, x0 + w - 1, size - 1), fill=14)          # pole
    if w > 1:
        d.line((x0 + w - 1, top, x0 + w - 1, size - 1), fill=2)    # shaded side
    arm = max(2, min(7, h // 4))
    d.line((8 - arm, top, 8 + arm - 1, top), fill=14)                # arms
    if h >= 8:
        d.point((8 - arm, top + 1), fill=6)                          # lamp heads
        d.point((8 + arm - 1, top + 1), fill=6)
        if h >= 20:
            d.line((8 - arm, top + 1, 8 - arm + 2, top + 1), fill=6)
            d.line((8 + arm - 3, top + 1, 8 + arm - 1, top + 1), fill=6)
            d.line((8 - arm, top, 8 - arm + 2, top), fill=4)
            d.line((8 + arm - 3, top, 8 + arm - 1, top), fill=4)
    return im


def shadow_end():
    im = Image.new('P', (32, 32), 0)
    d = ImageDraw.Draw(im)
    d.ellipse((2, 24, 62, 31), fill=2)
    return im


def pshadow():
    """Small ground shadow under fireballs."""
    im = Image.new('P', (16, 16), 0)
    ImageDraw.Draw(im).ellipse((2, 10, 13, 14), fill=2)
    return im


def shadow_mid():
    im = Image.new('P', (32, 32), 0)
    d = ImageDraw.Draw(im)
    d.rectangle((0, 24, 31, 31), fill=2)
    d.line((0, 24, 31, 24), fill=0)
    d.line((0, 31, 31, 31), fill=0)
    return im


def spark(k):
    im = Image.new('P', (16, 16), 0)
    d = ImageDraw.Draw(im)
    r = 2 + k * 2
    for a in range(0, 360, 45):
        x = 8 + r * math.cos(math.radians(a + k * 20))
        y = 8 + r * math.sin(math.radians(a + k * 20))
        d.line((8, 8, x, y), fill=11 if k < 2 else 12)
    d.point((8, 8), fill=13)
    if k < 2:
        d.ellipse((6, 6, 10, 10), fill=13)
    return im


def smoke(k):
    """Billowing smoke puff: lumpy, lit from the top left, ragged dithered rim.
    k=0 young and tight, k=1 grown and broken up."""
    import random
    r = random.Random(40 + k)
    im = Image.new('P', (16, 16), 0)
    px = im.load()
    lumps = [(8, 9, 4 + k)] + [(8 + r.uniform(-3.5, 3.5) * (1 + k * 0.4), 9 + r.uniform(-3.5, 2) * (1 + k * 0.3),
                                 r.uniform(2.2, 3.4) + k) for _ in range(4 + k * 2)]
    for y in range(16):
        for x in range(16):
            best = None
            for cx, cy, rr in lumps:
                d = ((x - cx) ** 2 + (y - cy) ** 2) ** 0.5 / rr
                if d <= 1 and (best is None or d < best[0]):
                    best = (d, cx, cy, rr)
            if best is None:
                continue
            d, cx, cy, rr = best
            if d > 0.8 and (x + y + k) % 2:          # ragged rim
                continue
            if k and d > 0.55 and r.random() < 0.18:   # broken up as it thins
                continue
            light = (cx - x) + (cy - y)                # lit from the top left
            px[x, y] = 3 if light > rr * 0.6 else (4 if light > -rr * 0.3 else 14)
    return im


def fireball(k):
    """Exhaust blast projectile, travelling right (mirrored in game for left)."""
    im = Image.new('P', (16, 16), 0)
    d = ImageDraw.Draw(im)
    wob = (0, 1, 0, -1)[k]
    d.ellipse((1, 4 + wob, 9, 12 - wob), fill=12)          # trailing glow
    d.ellipse((4, 3, 15, 13), fill=12)
    d.ellipse((6, 4, 14, 12), fill=11)
    d.ellipse((9, 6, 13, 10), fill=13)
    for i in range(3):                                      # flicker sparks behind
        x = (k * 3 + i * 5) % 6
        d.point((x, 3 + (k + i * 4) % 10), fill=11)
    return im


def nitro(k):
    """Exhaust flame blasting back toward the camera: ragged plume, hot core."""
    im = Image.new('P', (16, 16), 0)
    d = ImageDraw.Draw(im)
    h = 11 + 3 * k
    outer = [(6, 0), (10, 0), (12, 4), (14, 7), (12, 9), (13, h - 2), (10, h - 4), (8, h),
             (6, h - 4), (3, h - 2), (4, 9), (2, 7), (4, 4)]
    if k:
        outer = [(x + (1 if i % 3 == 0 else 0), y) for i, (x, y) in enumerate(outer)]
    d.polygon(outer, fill=12)
    d.polygon([(7, 0), (9, 0), (11, 5), (10, h - 5), (8, h - 3), (6, h - 5), (5, 5)], fill=11)
    d.ellipse((6, 0, 9, 4 + k), fill=13)
    return im


# ---------------------------------------------------------------- mountains BG2
# 512 x 96: rows 0-31 clouds (shown on screen lines 0-31 via BG2 map rows
# 28-31), rows 32-95 the horizon (map rows 0-7). One 15-colour palette, tinted
# by time of day; index 7 = city windows (glow at night).
MTN_PAL = [(255, 0, 255)] + [hx(c) for c in (
    '9a98c4', '7674a8', '5a5886', 'eef0fa', 'b4bad8', '4a6a5e', 'ffd070',
    '35503f', '27402f', '1b2c22', '3c4256', '2a2e3e', 'f6f6fb', 'd2d6e8', 'a6acc8')]
FAR_L, FAR_M, FAR_D, SNOW, SNOW_S, HILL_L, WIN, HILL_D, TREE, TREE_D, CITY, CITY_D, CL_W, CL_M, CL_S = range(1, 16)


def _noise1d(n, octaves, seed):
    import random
    r = random.Random(seed)
    out = [0.0] * n
    amp = 1.0
    for o in range(octaves):
        period = max(2, n >> (o + 2))
        pts = [r.uniform(-1, 1) for _ in range(n // period + 2)]
        for x in range(n):
            i, f = divmod(x, period)
            f /= period
            f = f * f * (3 - 2 * f)
            out[x] += amp * (pts[i % (n // period)] * (1 - f) + pts[(i + 1) % (n // period)] * f)
        amp *= 0.5
    return out


def mountains():
    import random
    Wm, Hm = 512, 96
    im = Image.new('P', (Wm, Hm), 0)
    px = im.load()
    r = random.Random(7)
    hill = _noise1d(Wm, 5, 23)
    trees = _noise1d(Wm, 7, 37)

    def ridge_range(peaks, lit, shade, snow_min):
        # height field = max of jagged triangles; light comes from the left
        top = [Hm] * Wm
        owner = [None] * Wm
        for pk in peaks:
            pxc, ph, sl = pk
            for dx in range(-90, 91):
                x = (pxc + dx) % Wm
                jag = ((x * 37) % 7) * 0.25
                y = int(ph + abs(dx) * sl + jag)
                if y < top[x]:
                    top[x] = y
                    owner[x] = pk
        for x in range(Wm):
            if top[x] >= Hm:
                continue
            pxc, ph, sl = owner[x]
            dx = (x - pxc + Wm // 2) % Wm - Wm // 2
            for y in range(top[x], Hm):
                d = y - top[x]
                # ridge line drifts right going down, with gullies
                ridge = (y - ph) * 0.35 + ((y * 13 + pxc) % 9) - 4
                c = lit if dx < ridge else shade
                if (y - ph) < snow_min and (y - ph) < (8 + ((x * 5) % 4)) and d < 10:
                    c = SNOW if dx < ridge else SNOW_S
                px[x, y] = c

    rc = random.Random(3)
    # clouds: a few flat-bottomed cumulus banks, kept inside rows 0-31 (that band
    # scrolls on its own, slower than the mountains: a raster split at line 33)
    for cx, cy, w in ((40, 30, 70), (150, 22, 44), (232, 29, 90), (360, 25, 60), (452, 30, 50)):
        for k in range(int(w / 9)):
            bx = cx + k * 9 + rc.randint(-3, 3)
            br = rc.randint(5, 9)
            by = cy - rc.randint(0, 5)
            for yy in range(by - br, cy + 1):
                for xx in range(bx - br, bx + br + 1):
                    if (xx - bx) ** 2 + (yy - by) ** 2 <= br * br and 0 <= yy < 60:
                        X = xx % Wm
                        top = (xx - bx) ** 2 + (yy - by + 2) ** 2 <= (br - 2) ** 2 and yy < by - 1
                        c = CL_W if top else CL_M
                        if yy >= cy - 1:
                            c = CL_S
                        if px[X, yy] == 0 or c == CL_W or px[X, yy] == CL_S:
                            px[X, yy] = c
    far = [(r.randint(0, Wm - 1), r.randint(34, 46), r.uniform(0.45, 0.8)) for _ in range(9)]
    ridge_range(far, FAR_L, FAR_M, 14)
    mid = [(r.randint(0, Wm - 1), r.randint(50, 60), r.uniform(0.35, 0.6)) for _ in range(11)]
    ridge_range(mid, FAR_M, FAR_D, 0)
    for x in range(Wm):
        ht = int(32 + 50 - 6 * (hill[x] + 1))              # near hills
        for y in range(ht, Hm):
            px[x, y] = HILL_L if y < ht + 2 else HILL_D
        tt = int(32 + 58 - 3 * (trees[x] + 1) - (2 if x % 5 == 0 else 0))
        for y in range(tt, Hm):                            # tree line at the road's edge
            px[x, y] = TREE if (y < tt + 2 and x % 3) else TREE_D
    # city skyline on the hills, windows glow at night
    r = random.Random(5)
    x = 290
    while x < 430:
        bw = r.randint(6, 13)
        bh = r.randint(10, 26)
        base = 32 + 58
        for xx in range(x, min(x + bw, 430)):
            for yy in range(base - bh, base + 2):
                px[xx, yy] = CITY if xx < x + bw - 2 else CITY_D
        for yy in range(base - bh + 2, base - 1, 3):
            for xx in range(x + 1, min(x + bw, 430) - 2, 2):
                if r.random() < 0.6:
                    px[xx, yy] = WIN
        if r.random() < 0.3:                               # antenna
            for yy in range(base - bh - 4, base - bh):
                px[x + bw // 2, yy] = CITY_D
        x += bw + r.randint(0, 2)
    return im


# ---------------------------------------------------------------- zones (BG2)
# Same layout as mountains(): rows 0-31 clouds (kept inside the band), rows
# 32-95 horizon. Same palette roles: 1-3 far, 4-5 highlight, 6/8 near land,
# 7 lit windows (glow at night), 9-10 near detail, 11-12 structures, 13-15 clouds.
DESERT_PAL = [(255, 0, 255)] + [hx(c) for c in (
    'd89060', 'b86a44', '8c4c34', 'f4c890', 'e0a870', 'c8a060', 'ffd070',
    'a88048', '6a7a3a', '4a5a2a', '7a4030', '5a2c22', 'fbf2e4', 'eadcc8', 'c8b8a4')]
CITY_PAL = [(255, 0, 255)] + [hx(c) for c in (
    '7c84a4', '5e6688', '444a68', 'c4ccdc', '9aa2bc', '3c5a4c', 'ffd070',
    '2c4438', '1e3028', '141e1a', '303448', '20222e', 'f6f6fb', 'd2d6e8', 'a6acc8')]


def _clouds(px, rc, Wm, banks):
    for cx, cy, w in banks:
        for k in range(int(w / 9)):
            bx = cx + k * 9 + rc.randint(-3, 3)
            br = rc.randint(5, 9)
            by = cy - rc.randint(0, 5)
            for yy in range(by - br, cy + 1):
                for xx in range(bx - br, bx + br + 1):
                    if (xx - bx) ** 2 + (yy - by) ** 2 <= br * br and 0 <= yy < 32:
                        X = xx % Wm
                        top = (xx - bx) ** 2 + (yy - by + 2) ** 2 <= (br - 2) ** 2 and yy < by - 1
                        c = CL_W if top else CL_M
                        if yy >= cy - 1:
                            c = CL_S
                        if px[X, yy] == 0 or c == CL_W or px[X, yy] == CL_S:
                            px[X, yy] = c


def desert():
    """Canyon country: flat-topped mesas and buttes with strata, dunes, scrub."""
    import random
    Wm, Hm = 512, 96
    im = Image.new('P', (Wm, Hm), 0)
    px = im.load()
    r = random.Random(11)
    _clouds(px, random.Random(12), Wm, ((80, 26, 50), (300, 22, 40), (430, 28, 60)))
    dunes = _noise1d(Wm, 5, 41)
    # far mesas: plateaus with steep sides, layered strata, lit from the left
    for layer, (y0, lit, shade, n) in enumerate(((44, FAR_L, FAR_M, 6), (58, FAR_M, FAR_D, 7))):
        for _ in range(n):
            cx, w = r.randint(0, Wm - 1), r.randint(30, 80)
            top = y0 + r.randint(-6, 6)
            for dx in range(-w // 2 - 8, w // 2 + 9):
                x = (cx + dx) % Wm
                edge = abs(dx) - w // 2
                t = top + (max(0, edge) * 3 if edge > 0 else 0) + ((x * 7) % 3 == 0)
                for y in range(max(t, 0), Hm):
                    c = lit if dx < w // 6 else shade
                    if (y - top) % 7 == 3:
                        c = SNOW_S if c == lit else shade      # pale stratum
                    if y - t < 2:
                        c = SNOW if c != shade else SNOW_S     # sunlit rim
                    if px[x, y] in (0, CL_W, CL_M, CL_S) or layer:
                        px[x, y] = c
    for x in range(Wm):
        ht = int(32 + 52 - 5 * (dunes[x] + 1))                 # dunes
        for y in range(ht, Hm):
            px[x, y] = HILL_L if y < ht + 2 else HILL_D
        if x % 23 in (0, 1) and r.random() < 0.7:              # saguaros on the dunes
            for y in range(ht - 7, ht):
                px[x, y] = TREE
            if x % 23 == 0:
                for y in range(ht - 5, ht - 2):
                    px[(x - 2) % Wm, y] = TREE
                px[(x - 1) % Wm, ht - 3] = TREE
        tt = int(32 + 60 - 2 * (dunes[(x * 3) % Wm] + 1))       # scrub at the road edge
        for y in range(tt, Hm):
            px[x, y] = TREE_D if (y < tt + 1 and x % 4) else CITY_D
    return im


def city():
    """Downtown: layered towers with lit windows (they glow at night), bridges."""
    import random
    Wm, Hm = 512, 96
    im = Image.new('P', (Wm, Hm), 0)
    px = im.load()
    r = random.Random(21)
    _clouds(px, random.Random(22), Wm, ((40, 24, 60), (250, 28, 50), (400, 22, 70)))
    for base, lit, shade, hmin, hmax, wins in ((86, FAR_M, FAR_D, 16, 44, False),
                                              (90, CITY, CITY_D, 10, 34, True)):
        x = 0
        while x < Wm:
            bw = r.randint(10, 22)
            bh = r.randint(hmin, hmax)
            if r.random() < 0.15:
                bh += 14                                        # a landmark tower
            top = base - bh
            for xx in range(x, x + bw):
                X = xx % Wm
                for yy in range(top, Hm):
                    px[X, yy] = lit if xx < x + bw - 3 else shade
            if not wins:
                for xx in range(x + 1, x + bw - 1, 3):
                    px[xx % Wm, top] = SNOW_S
            else:
                for yy in range(top + 2, base - 1, 3):
                    for xx in range(x + 1, x + bw - 2, 2):
                        if r.random() < 0.55:
                            px[xx % Wm, yy] = WIN
            if r.random() < 0.35:                               # antenna
                for yy in range(top - 6, top):
                    px[(x + bw // 2) % Wm, yy] = SNOW if yy == top - 6 else shade
            x += bw + r.randint(0, 3)
    for x in range(Wm):                                         # elevated road + trees
        for y in range(90, Hm):
            px[x, y] = TREE_D if y > 91 else HILL_L
        if x % 9 < 5:
            for y in range(87, 90):
                if abs(x % 9 - 2) + (y - 87) < 3:
                    px[x, y] = TREE
    return im


# ---------------------------------------------------------------- font (2bpp)
FONT_CHARS = " 0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ!.-"
FONT_5x7 = {
    '0': "01110 10001 10011 10101 11001 10001 01110", '1': "00100 01100 00100 00100 00100 00100 01110",
    '2': "01110 10001 00001 00010 00100 01000 11111", '3': "11110 00001 00001 01110 00001 00001 11110",
    '4': "00010 00110 01010 10010 11111 00010 00010", '5': "11111 10000 11110 00001 00001 10001 01110",
    '6': "00110 01000 10000 11110 10001 10001 01110", '7': "11111 00001 00010 00100 01000 01000 01000",
    '8': "01110 10001 10001 01110 10001 10001 01110", '9': "01110 10001 10001 01111 00001 00010 01100",
    'A': "01110 10001 10001 11111 10001 10001 10001", 'B': "11110 10001 10001 11110 10001 10001 11110",
    'C': "01110 10001 10000 10000 10000 10001 01110", 'D': "11100 10010 10001 10001 10001 10010 11100",
    'E': "11111 10000 10000 11110 10000 10000 11111", 'F': "11111 10000 10000 11110 10000 10000 10000",
    'G': "01110 10001 10000 10111 10001 10001 01111", 'H': "10001 10001 10001 11111 10001 10001 10001",
    'I': "01110 00100 00100 00100 00100 00100 01110", 'J': "00111 00010 00010 00010 00010 10010 01100",
    'K': "10001 10010 10100 11000 10100 10010 10001", 'L': "10000 10000 10000 10000 10000 10000 11111",
    'M': "10001 11011 10101 10101 10001 10001 10001", 'N': "10001 10001 11001 10101 10011 10001 10001",
    'O': "01110 10001 10001 10001 10001 10001 01110", 'P': "11110 10001 10001 11110 10000 10000 10000",
    'Q': "01110 10001 10001 10001 10101 10010 01101", 'R': "11110 10001 10001 11110 10100 10010 10001",
    'S': "01111 10000 10000 01110 00001 00001 11110", 'T': "11111 00100 00100 00100 00100 00100 00100",
    'U': "10001 10001 10001 10001 10001 10001 01110", 'V': "10001 10001 10001 10001 10001 01010 00100",
    'W': "10001 10001 10001 10101 10101 10101 01010", 'X': "10001 10001 01010 00100 01010 10001 10001",
    'Y': "10001 10001 01010 00100 00100 00100 00100", 'Z': "11111 00001 00010 00100 01000 10000 11111",
    '!': "00100 00100 00100 00100 00100 00000 00100", '.': "00000 00000 00000 00000 00000 01100 01100",
    '-': "00000 00000 00000 11111 00000 00000 00000", ' ': "00000 00000 00000 00000 00000 00000 00000",
}
BG3_PAL = [(255, 0, 255), hx('f0ffff'), hx('101014'), hx('00ff00')]


def font():
    """1 = glyph, 2 = drop shadow. One row of 8x8 glyphs."""
    im = Image.new('P', (8 * len(FONT_CHARS), 8), 0)
    px = im.load()
    for i, ch in enumerate(FONT_CHARS):
        rows = FONT_5x7[ch].split()
        for y, row in enumerate(rows):
            for x, bit in enumerate(row):
                if bit == '1':
                    gx, gy = i * 8 + 1 + x, y
                    px[gx, gy] = 1
                    if px[gx + 1, gy + 1] == 0 and x + 2 < 8 and y + 1 < 8:
                        px[gx + 1, gy + 1] = 2
    return im


def main():
    # Cars are pre-rendered by tools/render_cars.py (SDF raymarcher); this script
    # only makes the remaining 2D placeholders.
    import sys
    if '--smoke' in sys.argv:
        for k in range(2):
            save_indexed(smoke(k), MISC_PAL, f'{ROOT}/sprites/smoke_{k}.png')
        return
    if '--env' in sys.argv:                    # environment only: posts + horizon
        for i, h in enumerate((5, 8, 11, 15)):
            save_indexed(post(h, 16), MISC_PAL, f'{ROOT}/sprites/post_s{i}.png')
        for i, h in enumerate((22, 31)):
            save_indexed(post(h, 32), MISC_PAL, f'{ROOT}/sprites/post_l{i}.png')
        save_indexed(mountains(), MTN_PAL, f'{ROOT}/bg/mountains.png')
        return
    save_indexed(sun(), MISC_PAL, f'{ROOT}/sprites/sun.png')
    save_indexed(moon(), MISC_PAL, f'{ROOT}/sprites/moon.png')
    for i, h in enumerate((5, 8, 11, 15)):
        save_indexed(post(h, 16), MISC_PAL, f'{ROOT}/sprites/post_s{i}.png')
    for i, h in enumerate((22, 31)):
        save_indexed(post(h, 32), MISC_PAL, f'{ROOT}/sprites/post_l{i}.png')
    save_indexed(shadow_end(), MISC_PAL, f'{ROOT}/sprites/shadow_end.png')
    save_indexed(shadow_mid(), MISC_PAL, f'{ROOT}/sprites/shadow_mid.png')
    for k in range(4):
        save_indexed(spark(k), MISC_PAL, f'{ROOT}/sprites/spark_{k}.png')
        save_indexed(fireball(k), MISC_PAL, f'{ROOT}/sprites/fireball_{k}.png')
    for k in range(2):
        save_indexed(nitro(k), MISC_PAL, f'{ROOT}/sprites/nitro_{k}.png')
        save_indexed(smoke(k), MISC_PAL, f'{ROOT}/sprites/smoke_{k}.png')
    save_indexed(mountains(), MTN_PAL, f'{ROOT}/bg/mountains.png')
    save_indexed(desert(), DESERT_PAL, f'{ROOT}/bg/zone_desert.png')
    save_indexed(city(), CITY_PAL, f'{ROOT}/bg/zone_city.png')
    print('placeholder art written to', os.path.abspath(ROOT))


if __name__ == '__main__':
    main()
