#!/usr/bin/env python3
"""Compose the splash/title screen, the car-select screen and the VS layouts,
then quantize them for SNES Mode 1 BG1 (7 palettes x 15 colours, per-tile
palette, colour 0 = shared backdrop). Outputs are committed:

  assets/screens/title_{tiles,map,pal}.bin   + title_preview.png
  assets/screens/select_{tiles,map,pal}.bin  + select_preview.png
  assets/screens/vs_maps.bin                 (36 x 2 KB, one per pairing)

  python3 tools/make_screens.py
"""
import os
import sys
import math
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter

sys.path.insert(0, os.path.dirname(__file__))
from snesgfx import encode_tile, bgr555  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..'))
CARS = os.path.join(ROOT, 'assets', 'cars')
OUT = os.path.join(ROOT, 'assets', 'screens')
os.makedirs(OUT, exist_ok=True)
W, H = 256, 224
rng = np.random.RandomState(1993)

VOID, STONE, ICE = (18, 18, 18), (35, 35, 35), (240, 255, 255)
MANTIS, TEAL, PLUM = (0, 255, 0), (0, 115, 115), (93, 0, 93)
CAR_ORDER = ['stingray', 'testarossa', 'countach', 'charger', 'delorean', 'porsche930']
FONT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'assets', 'fonts', 'ArchivoBlack-Regular.ttf')


def lerp(a, b, t):
    t = min(1.0, max(0.0, t))
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(3))


def sprite(path):
    return Image.open(path).convert('RGBA')


# ------------------------------------------------------------------ pieces
def sky(img, top, bottom, y0, y1):
    d = ImageDraw.Draw(img)
    for y in range(y0, y1):
        d.line((0, y, W, y), fill=lerp(top, bottom, (y - y0) / max(1, y1 - y0 - 1)))


def skyline(img, base_y, seed):
    r = np.random.RandomState(seed)
    d = ImageDraw.Draw(img)
    x = -4
    while x < W:
        bw = int(r.randint(10, 24))
        bh = int(r.randint(18, 58))
        if 96 < x < 150:
            bh = int(bh * 0.55)                         # keep the centre lower behind the crash
        col = (24, 24, 30) if r.rand() < 0.5 else (32, 30, 40)
        d.rectangle((x, base_y - bh, x + bw, base_y), fill=col)
        if r.rand() < 0.3:                              # antenna / spire
            d.line((x + bw // 2, base_y - bh - 6, x + bw // 2, base_y - bh), fill=col)
        for wy in range(base_y - bh + 3, base_y - 2, 4):
            for wx in range(x + 2, x + bw - 1, 3):
                if r.rand() < 0.35:
                    c = [TEAL, (0, 170, 160), PLUM, (150, 60, 150), (40, 200, 60)][r.randint(5)]
                    d.point((wx, wy), fill=c)
        x += bw + int(r.randint(0, 3))


def road(img, horizon):
    d = ImageDraw.Draw(img)
    d.rectangle((0, horizon, W, H), fill=(26, 26, 30))
    vx = W // 2
    for i in range(-6, 7):                              # perspective lane lines
        x_far = vx + i * 6
        x_near = vx + i * 70
        col = (60, 64, 70) if i % 3 else (110, 120, 124)
        d.line((x_far, horizon, x_near, H), fill=col)
    for y in range(horizon + 4, H, 9):                  # cross seams
        t = (y - horizon) / (H - horizon)
        d.line((0, y, W, y), fill=(32, 32, 36) if t < 0.5 else (36, 36, 40))
    # guard rails
    for side in (-1, 1):
        x0 = vx + side * 40
        x1 = vx + side * 200
        d.line((x0, horizon - 2, x1, horizon + 28), fill=(140, 150, 156), width=2)
        d.line((x0, horizon + 1, x1, horizon + 34), fill=(70, 76, 82), width=1)
    d.line((0, horizon, W, horizon), fill=TEAL)         # horizon glow
    # mantis speed streaks
    for k in range(10):
        ang = rng.uniform(-1.0, 1.0)
        L = rng.uniform(40, 90)
        x0 = vx + ang * 30
        y0 = horizon + rng.uniform(6, 20)
        x1 = vx + ang * (30 + L * 3)
        y1 = y0 + L
        d.line((x0, y0, x1, y1), fill=(0, 200, 60) if k % 2 else MANTIS, width=1)


def lightning(img, start, end, seed, width=2):
    r = np.random.RandomState(seed)
    pts = [start]
    n = 9
    for i in range(1, n):
        t = i / n
        x = start[0] + (end[0] - start[0]) * t + r.uniform(-10, 10)
        y = start[1] + (end[1] - start[1]) * t + r.uniform(-7, 7)
        pts.append((x, y))
    pts.append(end)
    d = ImageDraw.Draw(img)
    d.line(pts, fill=(0, 190, 70), width=width + 2)
    d.line(pts, fill=MANTIS, width=width)
    d.line(pts, fill=ICE, width=1)
    for i in range(2, n - 1, 3):                        # forks
        fx, fy = pts[i]
        fe = (fx + r.uniform(-30, 30), fy + r.uniform(8, 26))
        d.line([pts[i], fe], fill=MANTIS, width=1)


def sparkle(d, x, y, s):
    d.line((x - s, y, x + s, y), fill=ICE)
    d.line((x, y - s, x, y + s), fill=ICE)
    d.point((x, y), fill=(255, 255, 255))
    d.line((x - s // 2, y - s // 2, x + s // 2, y + s // 2), fill=(180, 255, 220))
    d.line((x - s // 2, y + s // 2, x + s // 2, y - s // 2), fill=(180, 255, 220))


def wordmark(text, size, width_px):
    """Chrome italic wordmark: glacier -> teal -> plum sweep, mantis outline, plum extrude."""
    font = ImageFont.truetype(FONT, size)
    tw = int(font.getlength(text)) + 40
    th = size + 30
    mask = Image.new('L', (tw, th), 0)
    ImageDraw.Draw(mask).text((20, 8), text, font=font, fill=255)
    shear = 0.28                                        # italic
    mask = mask.transform((tw + int(th * shear), th), Image.AFFINE, (1, shear, -th * shear, 0, 1, 0), Image.BICUBIC)
    scale = width_px / mask.width
    mask = mask.resize((width_px, int(mask.height * scale * 1.15)), Image.LANCZOS)
    m = np.array(mask) > 110
    h, w = m.shape
    ys = np.where(m.any(1))[0]
    top, bot = ys.min(), ys.max()
    rgba = np.zeros((h + 8, w + 8, 4), np.uint8)
    def dil(a, r):
        o = a.copy()
        for dy in range(-r, r + 1):
            for dx in range(-r, r + 1):
                if dx * dx + dy * dy <= r * r:
                    o |= np.roll(np.roll(a, dy, 0), dx, 1)
        return o
    pad = np.zeros((h + 8, w + 8), bool)
    pad[4:4 + h, 4:4 + w] = m
    # extrude/shadow down-right in deep plum
    for k in range(4, 0, -1):
        sh = np.roll(np.roll(pad, k, 0), k, 1)
        rgba[sh] = (40, 0, 46, 255)
    outer = dil(pad, 2)
    rgba[outer & ~pad] = (8, 10, 12, 255)
    green = dil(pad, 1)
    rgba[green & ~pad] = (0, 230, 40, 255)
    # chrome fill by height inside the letters
    for y in range(h + 8):
        t = (y - 4 - top) / max(1, (bot - top))
        if t < 0.08:
            c = (255, 255, 255)
        elif t < 0.42:
            c = lerp(ICE, (150, 230, 235), (t - 0.08) / 0.34)
        elif t < 0.50:
            c = (40, 70, 80)                            # chrome horizon line
        elif t < 0.75:
            c = lerp((0, 150, 150), TEAL, (t - 0.5) / 0.25)
        else:
            c = lerp((130, 40, 140), PLUM, (t - 0.75) / 0.25)
        row = pad[y]
        rgba[y, row] = (*c, 255)
    return Image.fromarray(rgba, 'RGBA')


def burst(img, cx, cy):
    d = ImageDraw.Draw(img)
    for k in range(18):                                 # spark rays
        a = k * (2 * math.pi / 18) + rng.uniform(-0.12, 0.12)
        L = rng.uniform(14, 48)
        d.line((cx, cy, cx + math.cos(a) * L, cy + math.sin(a) * L * 0.8),
               fill=MANTIS if k % 3 else (180, 255, 120), width=2 if k % 4 == 0 else 1)
    d.ellipse((cx - 9, cy - 7, cx + 9, cy + 7), fill=(180, 255, 160))
    d.ellipse((cx - 5, cy - 4, cx + 5, cy + 4), fill=(255, 255, 255))
    for k in range(14):                                 # debris shards
        x = cx + rng.uniform(-60, 60)
        y = cy + rng.uniform(-50, 30)
        s = rng.uniform(2, 5)
        a = rng.uniform(0, math.pi)
        pts = [(x + math.cos(a) * s, y + math.sin(a) * s), (x + math.cos(a + 2.3) * s * 0.6, y + math.sin(a + 2.3) * s * 0.6),
               (x + math.cos(a + 4) * s, y + math.sin(a + 4) * s)]
        d.polygon(pts, fill=[(150, 170, 176), ICE, TEAL, (130, 40, 140)][k % 4])


def title_image():
    img = Image.new('RGB', (W, H), VOID)
    sky(img, VOID, (70, 10, 72), 0, 122)
    sky(img, (70, 10, 72), (120, 30, 90), 104, 132)
    for _ in range(30):
        x, y = rng.randint(0, W), rng.randint(0, 80)
        img.putpixel((x, y), (120, 130, 150))
    skyline(img, 132, 7)
    road(img, 132)
    lightning(img, (14, 46), (0, 4), 1)
    lightning(img, (244, 40), (255, 2), 2)
    lightning(img, (30, 100), (2, 126), 5, 1)
    lightning(img, (226, 100), (254, 128), 6, 1)
    # cars colliding, noses meeting in the middle
    left = sprite(f'{CARS}/testarossa/hero_l.png')
    right = sprite(f'{CARS}/stingray/hero_r.png')
    img.paste(left, (-34, 98), left)
    img.paste(right, (106, 98), right)
    burst(img, 128, 138)
    wm = wordmark('STR33T', 120, 214)
    img.paste(wm, ((W - wm.width) // 2 - 8, 2), wm)
    wm2 = wordmark('FIGHTER', 120, 240)
    img.paste(wm2, ((W - wm2.width) // 2 + 6, 48), wm2)
    # letter mask for the sheen that sweeps over the wordmark (build_assets)
    mask = Image.new('L', (W, H), 0)
    mask.paste(wm.getchannel('A'), ((W - wm.width) // 2 - 8, 2))
    mask.paste(Image.new('L', wm2.size, 255), ((W - wm2.width) // 2 + 6, 48), wm2.getchannel('A'))
    mask.point(lambda v: 255 if v >= 128 else 0).save(f'{OUT}/title_glint_mask.png')
    d = ImageDraw.Draw(img)
    for x, y, s in ((30, 10, 4), (236, 54, 4), (150, 46, 3), (60, 98, 3)):
        sparkle(d, x, y, s)
    # copyright strip (PRESS START blinks on BG3 above it, row 24)
    for y in range(206, H):
        a = min(1.0, (y - 206) / 5)
        for x in range(W):
            r, g, b = img.getpixel((x, y))
            img.putpixel((x, y), lerp((r, g, b), VOID, a))
    pixel_text(img, '@ 1993 BASALTSOFTWORKS', 214, (200, 214, 214))
    return img


def pixel_text(img, text, y, col, x=None):
    """5x7 game font, 6 px advance, '@' draws a copyright sign."""
    from make_placeholder_art import FONT_5x7
    d = ImageDraw.Draw(img)
    w = len(text) * 6
    x0 = (W - w) // 2 if x is None else x
    for i, ch in enumerate(text):
        gx = x0 + i * 6
        if ch == '@':
            d.ellipse((gx, y, gx + 6, y + 6), outline=col)
            d.line((gx + 2, y + 2, gx + 2, y + 4), fill=col)
            d.line((gx + 3, y + 2, gx + 4, y + 2), fill=col)
            d.line((gx + 3, y + 4, gx + 4, y + 4), fill=col)
            continue
        for ry, row in enumerate(FONT_5x7[ch].split()):
            for rx, bit in enumerate(row):
                if bit == '1':
                    d.point((gx + rx, y + ry), fill=col)


# ------------------------------------------------------------------ select / VS
GRID_X, GRID_Y, CELL_W, CELL_H = 20, 60, 72, 64      # portrait cells (inner 64x48 at +4,+4)


def frame_box(d, x, y, w, h, col_a, col_b):
    for i in range(3):
        d.rectangle((x - i - 1, y - i - 1, x + w + i, y + h + i), outline=lerp(col_a, col_b, i / 2))


def select_background():
    img = Image.new('RGB', (W, H), VOID)
    d = ImageDraw.Draw(img)
    for y in range(H):                                  # subtle diagonal brand bands
        for x in range(0, W, 1):
            v = (x + y * 2) % 64
            if v < 2:
                img.putpixel((x, y), (28, 12, 32))
            elif 32 <= v < 33:
                img.putpixel((x, y), (8, 30, 32))
    d.rectangle((0, 14, W, 15), fill=TEAL)
    d.rectangle((0, 17, W, 17), fill=PLUM)
    d.rectangle((0, 196, W, 196), fill=PLUM)
    d.rectangle((0, 198, W, 199), fill=TEAL)
    return img


def select_image():
    img = select_background()
    wm = wordmark('CHOOSE YOUR RIDE', 60, 200)
    img.paste(wm, ((W - wm.width) // 2, 22), wm)
    d = ImageDraw.Draw(img)
    for i, name in enumerate(CAR_ORDER):
        cx, cy = GRID_X + (i % 3) * CELL_W, GRID_Y + (i // 3) * CELL_H
        frame_box(d, cx + 4, cy + 4, 64, 48, (60, 64, 70), (20, 22, 26))
        d.rectangle((cx + 4, cy + 4, cx + 67, cy + 51), fill=(20, 22, 28))
        p = sprite(f'{CARS}/{name}/portrait.png')
        img.paste(p, (cx + 4, cy + 4), p)
    return img


def vs_base():
    img = select_background()
    wm = wordmark('VS', 120, 76)
    img.paste(wm, ((W - wm.width) // 2, 84), wm)
    d = ImageDraw.Draw(img)
    for x0 in (16, 176):                                # portrait frames, left and right
        frame_box(d, x0, 96, 64, 48, (60, 64, 70), (20, 22, 26))
        d.rectangle((x0, 96, x0 + 63, 143), fill=(20, 22, 28))
    lightning(img, (100, 90), (60, 60), 11, 1)
    lightning(img, (156, 90), (196, 60), 12, 1)
    return img


VS_SLOTS = ((16, 96), (176, 96))                       # tile-aligned portrait positions


# ------------------------------------------------------------------ SNES quantizer
def q5(c):
    return np.round(np.asarray(c, float) / 255 * 31) * (255 / 31)


def quantize_screens(images, npal=7, ncol=15, backdrop=VOID, iters=6):
    """images: list of RGB images (256x224). Shared palettes and tiles.
    Returns (pal_list[npal][ncol] rgb, list of (indices HxW, tile_pal map))."""
    arrs = [np.asarray(im, float) for im in images]
    tiles = []                                          # (img idx, ty, tx, pixels 64x3)
    for k, a in enumerate(arrs):
        for ty in range(H // 8):
            for tx in range(W // 8):
                tiles.append((k, ty, tx, a[ty * 8:ty * 8 + 8, tx * 8:tx * 8 + 8].reshape(64, 3)))
    bd = np.array(backdrop, float)
    feats = np.array([t[3].mean(0) for t in tiles])
    # init: k-means on tile mean colours
    cent = feats[rng.choice(len(feats), npal, replace=False)]
    for _ in range(10):
        lab = ((feats[:, None] - cent[None]) ** 2).sum(-1).argmin(1)
        for p in range(npal):
            if (lab == p).any():
                cent[p] = feats[lab == p].mean(0)
    pals = np.zeros((npal, ncol, 3))
    for it in range(iters):
        for p in range(npal):
            px = np.concatenate([tiles[i][3] for i in np.where(lab == p)[0]] or [np.zeros((1, 3))])
            px = px[((px - bd) ** 2).sum(1) > 300]      # near-backdrop pixels use colour 0
            if len(px) < ncol:
                px = np.vstack([px, np.zeros((ncol, 3)) + 128])
            c = px[rng.choice(len(px), ncol, replace=False)]
            for _ in range(8):                          # k-means for this palette
                a = ((px[:, None] - c[None]) ** 2).sum(-1).argmin(1)
                for j in range(ncol):
                    if (a == j).any():
                        c[j] = px[a == j].mean(0)
            pals[p] = q5(c)
        # reassign tiles to their best palette
        errs = np.zeros((len(tiles), npal))
        for p in range(npal):
            cand = np.vstack([bd[None], pals[p]])
            for i, t in enumerate(tiles):
                errs[i, p] = ((t[3][:, None] - cand[None]) ** 2).sum(-1).min(1).sum()
        lab = errs.argmin(1)
    out = []
    for k in range(len(images)):
        idx = np.zeros((H, W), np.uint8)
        tpal = np.zeros((H // 8, W // 8), np.uint8)
        out.append((idx, tpal))
    for i, (k, ty, tx, px) in enumerate(tiles):
        p = lab[i]
        cand = np.vstack([bd[None], pals[p]])
        ix = ((px[:, None] - cand[None]) ** 2).sum(-1).argmin(1)
        out[k][0][ty * 8:ty * 8 + 8, tx * 8:tx * 8 + 8] = ix.reshape(8, 8)
        out[k][1][ty, tx] = p
    return pals, out


def build_tiles(screens, pal_base=1):
    """screens: list of (idx, tpal). Shared deduped tile set (with flips).
    Returns tile bytes, list of 32x32 map word arrays."""
    tiles, lookup, maps = [], {}, []
    for idx, tpal in screens:
        m = np.zeros((32, 32), np.uint16)
        for ty in range(H // 8):
            for tx in range(W // 8):
                t = idx[ty * 8:ty * 8 + 8, tx * 8:tx * 8 + 8]
                pal = int(tpal[ty, tx]) + pal_base
                found = None
                for v, hf, vf in ((t, 0, 0), (t[:, ::-1], 1, 0), (t[::-1, :], 0, 1), (t[::-1, ::-1], 1, 1)):
                    key = v.tobytes()
                    if key in lookup:
                        found = (lookup[key], hf, vf)
                        break
                if found is None:
                    lookup[t.tobytes()] = len(tiles)
                    tiles.append(encode_tile(t, 4))
                    found = (len(tiles) - 1, 0, 0)
                n, hf, vf = found
                m[ty, tx] = n | (pal << 10) | (hf << 14) | (vf << 15)
        maps.append(m)
    assert len(tiles) <= 1024, f'{len(tiles)} tiles'
    return b''.join(tiles), maps


def map_bytes(m):
    return m.astype('<u2').tobytes()


TEXT_COLS = {1: ICE, 2: (16, 16, 20), 3: MANTIS}
CURSOR_PALS = [  # outline, main, highlight (OBJ palettes 0 / 1)
    [(8, 10, 12), MANTIS, (200, 255, 200)],
    [(8, 10, 12), (220, 164, 220), ICE],
]


def cursor_tiles():
    """Top-left corner bracket, 16x16 at OBJ tiles 0,1,16,17 (rest blank)."""
    c = np.zeros((16, 16), np.uint8)
    for y in range(16):
        for x in range(16):
            arm = (y < 4 and x < 12) or (x < 4 and y < 12)
            core = (1 <= y <= 2 and 1 <= x <= 10) or (1 <= x <= 2 and 1 <= y <= 10)
            if arm:
                c[y, x] = 1
            if core:
                c[y, x] = 2
    c[1, 1:4] = 3
    c[1:4, 1] = 3
    sheet = np.zeros((16, 128), np.uint8)
    sheet[:, :16] = c
    return b''.join(encode_tile(sheet[ty * 8:ty * 8 + 8, tx * 8:tx * 8 + 8], 4)
                    for ty in range(2) for tx in range(16))


def pal_bytes(pals, pal_base=1, backdrop=VOID):
    cg = [0] * 256
    cg[0] = bgr555(backdrop)
    for i, c in TEXT_COLS.items():
        cg[i] = bgr555(c)
    for p, cp in enumerate(CURSOR_PALS):
        for j, c in enumerate(cp):
            cg[128 + p * 16 + 1 + j] = bgr555(c)
    for p, pal in enumerate(pals):
        for j, c in enumerate(pal):
            cg[(p + pal_base) * 16 + 1 + j] = bgr555(c)
    return b''.join(bytes((v & 0xff, v >> 8)) for v in cg)


def preview(pals, idx, tpal, path, pal_base=1):
    rgb = np.zeros((H, W, 3), np.uint8)
    for ty in range(H // 8):
        for tx in range(W // 8):
            cand = np.vstack([np.array(VOID)[None], pals[tpal[ty, tx]]]).astype(np.uint8)
            rgb[ty * 8:ty * 8 + 8, tx * 8:tx * 8 + 8] = cand[idx[ty * 8:ty * 8 + 8, tx * 8:tx * 8 + 8]]
    Image.fromarray(rgb).resize((W * 2, H * 2), Image.NEAREST).save(path)


def shots(outdir):
    """1x screenshots of the title, select and a VS screen from the committed binaries."""
    os.makedirs(outdir, exist_ok=True)

    def dec(t):
        o = np.zeros((8, 8), np.uint8)
        for y in range(8):
            for b in range(4):
                byte = t[(b // 2) * 16 + y * 2 + (b % 2)]
                for x in range(8):
                    o[y, x] |= ((byte >> (7 - x)) & 1) << b
        return o

    def rgb(v):
        return ((v & 31) * 255 // 31, ((v >> 5) & 31) * 255 // 31, ((v >> 10) & 31) * 255 // 31)

    def render(m, tiles, pal):
        img = np.zeros((H, W, 3), np.uint8)
        cache = {}
        for ty in range(28):
            for tx in range(32):
                v = int(m[ty * 32 + tx])
                n = v & 1023
                if n not in cache:
                    cache[n] = dec(tiles[n * 32:n * 32 + 32])
                t = cache[n]
                if v & 0x4000:
                    t = t[:, ::-1]
                if v & 0x8000:
                    t = t[::-1]
                p = (v >> 10) & 7
                cols = np.array([rgb(pal[0])] + [rgb(pal[p * 16 + c]) for c in range(1, 16)], np.uint8)
                img[ty * 8:ty * 8 + 8, tx * 8:tx * 8 + 8] = cols[t]
        return img

    def rd(n):
        return open(f'{OUT}/{n}', 'rb').read()

    tp = np.frombuffer(rd('title_pal.bin'), '<u2')
    im = Image.fromarray(render(np.frombuffer(rd('title_map.bin'), '<u2'), rd('title_tiles.bin'), tp))
    pixel_text(im, 'PRESS START', 24 * 8, ICE)
    im.save(f'{outdir}/title.png')
    sp = np.frombuffer(rd('select_pal.bin'), '<u2')
    st = rd('select_tiles.bin')
    sel = Image.fromarray(render(np.frombuffer(rd('select_map.bin'), '<u2'), st, sp))
    d = ImageDraw.Draw(sel)
    for car, col, o in ((0, MANTIS, -5), (1, (220, 164, 220), 2)):
        px, py = GRID_X + 4 + (car % 3) * CELL_W, GRID_Y + 4 + (car // 3) * CELL_H
        for cx, cy, sx, sy in ((px + o, py + o, 1, 1), (px + 63 - o, py + o, -1, 1),
                               (px + o, py + 47 - o, 1, -1), (px + 63 - o, py + 47 - o, -1, -1)):
            d.line((cx, cy, cx + sx * 10, cy), fill=col, width=3)
            d.line((cx, cy, cx, cy + sy * 10), fill=col, width=3)
    pixel_text(sel, 'P1', 23 * 8, ICE, 8)
    pixel_text(sel, 'P2', 23 * 8, ICE, 29 * 8)
    pixel_text(sel, '63 STINGRAY', 24 * 8, ICE, 8)
    pixel_text(sel, 'TESTAROSSA', 24 * 8, ICE, 31 * 8 - 10 * 6)
    sel.save(f'{outdir}/select.png')
    vs = np.frombuffer(rd('vs_maps.bin'), '<u2')
    k = 3 * 6 + 4
    v = Image.fromarray(render(vs[k * 1024:(k + 1) * 1024], st, sp))
    pixel_text(v, '69 CHARGER', 19 * 8, ICE, 8)
    pixel_text(v, 'DELOREAN', 19 * 8, ICE, 31 * 8 - 8 * 6)
    v.save(f'{outdir}/vs.png')


def main():
    if '--shots' in sys.argv:
        shots(sys.argv[sys.argv.index('--shots') + 1])
        return
    # ---- title
    t = title_image()
    t.save(f'{OUT}/title_source.png')
    pals, [(idx, tpal)] = quantize_screens([t])
    tiles, [m] = build_tiles([(idx, tpal)])
    open(f'{OUT}/title_tiles.bin', 'wb').write(tiles)
    open(f'{OUT}/title_map.bin', 'wb').write(map_bytes(m))
    open(f'{OUT}/title_pal.bin', 'wb').write(pal_bytes(pals))
    preview(pals, idx, tpal, f'{OUT}/title_preview.png')
    print('title tiles', len(tiles) // 32)

    # ---- select + VS (shared palettes and tiles)
    sel, vs = select_image(), vs_base()
    sel.save(f'{OUT}/select_source.png')
    pals, [(si, sp), (vi, vp)] = quantize_screens([sel, vs])
    tiles, [sm, vm] = build_tiles([(si, sp), (vi, vp)])
    open(f'{OUT}/select_tiles.bin', 'wb').write(tiles)
    open(f'{OUT}/select_map.bin', 'wb').write(map_bytes(sm))
    open(f'{OUT}/select_pal.bin', 'wb').write(pal_bytes(pals))
    preview(pals, si, sp, f'{OUT}/select_preview.png')
    # VS maps: the VS base with the two chosen portraits' tile entries pasted in
    vs_maps = bytearray()
    prev = None
    for a in range(6):
        for b in range(6):
            m = vm.copy()
            for slot, car in enumerate((a, b)):
                cx, cy = GRID_X + (car % 3) * CELL_W + 4, GRID_Y + (car // 3) * CELL_H + 4
                sx, sy = VS_SLOTS[slot]
                block = sm[cy // 8:cy // 8 + 6, cx // 8:cx // 8 + 8]
                if slot == 1:                           # P2 faces P1: mirror via tile h-flip
                    block = block[:, ::-1] ^ 0x4000
                m[sy // 8:sy // 8 + 6, sx // 8:sx // 8 + 8] = block
            vs_maps += map_bytes(m)
            if (a, b) == (1, 0):
                prev = m
    open(f'{OUT}/vs_maps.bin', 'wb').write(bytes(vs_maps))
    open(f'{OUT}/menu_obj.bin', 'wb').write(cursor_tiles())
    print('select+vs tiles', len(tiles) // 32)


if __name__ == '__main__':
    main()
