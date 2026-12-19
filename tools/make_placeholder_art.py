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
    """Roadside marker post, bottom-anchored, centred. 16 wide; tall posts 16x32."""
    im = Image.new('P', (16, size), 0)
    d = ImageDraw.Draw(im)
    w = max(1, round(h / 6))
    x0 = 8 - w // 2
    top = size - h
    d.rectangle((x0, top, x0 + w - 1, size - 1), fill=3)
    band = max(1, h // 6)
    d.rectangle((x0, top, x0 + w - 1, top + band - 1), fill=1)
    ry = top + band + max(1, h // 10)
    d.rectangle((x0, ry, x0 + w - 1, ry + band - 1), fill=5)
    return im


def shadow_end():
    im = Image.new('P', (32, 32), 0)
    d = ImageDraw.Draw(im)
    d.ellipse((2, 24, 62, 31), fill=2)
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
    """Tyre smoke puff."""
    im = Image.new('P', (16, 16), 0)
    d = ImageDraw.Draw(im)
    r = 4 + 2 * k
    d.ellipse((8 - r, 10 - r, 8 + r, 10 + r // 2 + 2), fill=4)
    d.ellipse((8 - r + 2, 10 - r + 1, 8 + r - 3, 10), fill=3)
    d.ellipse((3, 9, 7, 13), fill=14)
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
MTN_PAL = [(255, 0, 255)] + [hx(c) for c in (
    '6a5a8c', '574878', '8a7aa8', '3c3a5c', '2c2a48', '24243a', '3a4058', 'd8d0e8')]


def mountains():
    Wm, Hm = 512, 64
    im = Image.new('P', (Wm, Hm), 0)
    px = im.load()
    tau = 2 * math.pi
    for x in range(Wm):
        t = x / Wm
        far = 30 + 12 * math.sin(tau * t * 2 + 0.6) + 7 * math.sin(tau * t * 5 + 1.3) + 3 * math.sin(tau * t * 11)
        near = 46 + 5 * math.sin(tau * t * 3 + 2.0) + 3 * math.sin(tau * t * 7 + 0.4)
        far_top = int(Hm - far)
        near_top = int(Hm - (Hm - near))
        for y in range(Hm):
            if y >= near_top:
                px[x, y] = 4 if (x + y) % 7 else 5
            elif y >= far_top:
                c = 1
                if y < far_top + 3 and far > 38:
                    c = 8
                elif (x // 3 + y // 5) % 4 == 0:
                    c = 2
                elif y < far_top + 6:
                    c = 3
                px[x, y] = c
    # small city skyline on the near hills, with windows that light up at night
    rnd = 1234
    x = 300
    while x < 420:
        rnd = (rnd * 1103515245 + 12345) & 0x7fffffff
        bw = 6 + rnd % 8
        bh = 8 + (rnd >> 8) % 16
        base = 50
        for xx in range(x, min(x + bw, 420)):
            for yy in range(base - bh, base + 4):
                if 0 <= yy < Hm:
                    px[xx, yy] = 6
        for yy in range(base - bh + 2, base, 3):
            for xx in range(x + 1, min(x + bw, 420) - 1, 2):
                rnd = (rnd * 1103515245 + 12345) & 0x7fffffff
                if rnd % 3:
                    px[xx, yy] = 7
        x += bw + 1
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
    save_indexed(font(), BG3_PAL, f'{ROOT}/bg/font.png')
    print('placeholder art written to', os.path.abspath(ROOT))


if __name__ == '__main__':
    main()
