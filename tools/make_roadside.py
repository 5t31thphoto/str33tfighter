#!/usr/bin/env python3
"""Roadside sprites: billboards (Mantis Motors, Basalt SoftWorks, Str33t Fighter
ads) at every size step, street lamps and curve-warning signs.

Everything is drawn at 4x and box-filtered down, then snapped to one shared
15-colour OBJ palette (OBJ palette 5, tinted by time of day in build_assets).
Writes indexed PNGs to assets/roadside/. Run after changing the designs.
"""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..'))
OUT = os.path.join(ROOT, 'assets', 'roadside')
FONT = os.path.join(ROOT, 'assets', 'fonts', 'ArchivoBlack-Regular.ttf')
os.makedirs(OUT, exist_ok=True)

# Shared palette (index 0 transparent). Brand colours for the ads, steel for
# frames and poles, lamp glow (emissive at night), sign yellow.
PAL = [(255, 0, 255),
       (18, 18, 18),      # 1 void
       (44, 44, 48),      # 2 stone
       (74, 78, 88),      # 3 steel dark
       (122, 128, 140),   # 4 steel
       (184, 190, 200),   # 5 steel light
       (240, 255, 255),   # 6 ice
       (0, 230, 40),      # 7 mantis
       (0, 120, 34),      # 8 mantis dark
       (0, 115, 115),     # 9 teal
       (70, 196, 196),    # 10 teal light
       (93, 0, 93),       # 11 plum
       (168, 44, 168),    # 12 plum light
       (250, 200, 30),    # 13 sign yellow
       (255, 244, 196)]   # 14 lamp glow
VOID, STONE, STEEL_D, STEEL, STEEL_L, ICE, MANTIS, MANTIS_D, TEAL, TEAL_L, PLUM, PLUM_L, YELLOW, GLOW = range(1, 15)
SS = 4


def snap(rgba, allowed=None):
    """RGBA (supersampled) -> indexed at 1/SS, nearest allowed palette colour."""
    w, h = rgba.size
    small = rgba.resize((w // SS, h // SS), Image.BOX)
    a = np.array(small).astype(int)
    idx = np.zeros(a.shape[:2], np.uint8)
    cand = allowed or range(1, 15)
    pal = np.array([PAL[i] for i in cand])
    d = ((a[:, :, None, :3] - pal[None, None]) ** 2).sum(-1)
    pick = np.array(list(cand))[d.argmin(-1)]
    idx[a[:, :, 3] >= 128] = pick[a[:, :, 3] >= 128]
    return idx


def save(idx, name):
    im = Image.fromarray(idx, 'P')
    flat = [v for c in PAL for v in c] + [0] * (768 - 3 * len(PAL))
    im.putpalette(flat)
    im.save(os.path.join(OUT, name + '.png'), transparency=0)


def font(px):
    return ImageFont.truetype(FONT, max(4, int(px)))


def fit_text(d, box, text, fill, italic=False, layer=None):
    """Largest Archivo Black that fits box (x0, y0, x1, y1), centred."""
    x0, y0, x1, y1 = box
    bw, bh = x1 - x0, y1 - y0
    size = bh * 1.3
    while size > 4:
        f = font(size)
        l, t, r, b = d.textbbox((0, 0), text, font=f)
        if r - l <= bw and b - t <= bh:
            break
        size -= 1
    l, t, r, b = d.textbbox((0, 0), text, font=f)
    x = x0 + (bw - (r - l)) / 2 - l
    y = y0 + (bh - (b - t)) / 2 - t
    if italic and layer is not None:
        m = Image.new('L', layer.size, 0)
        ImageDraw.Draw(m).text((x, y), text, font=f, fill=255)
        sh = 0.22
        m = m.transform(m.size, Image.AFFINE, (1, sh, -sh * (y0 + bh / 2), 0, 1, 0), Image.BICUBIC)
        layer.paste(Image.new('RGBA', layer.size, PAL[fill] + (255,)), (0, 0), m)
    else:
        d.text((x, y), text, font=f, fill=PAL[fill] + (255,))


# ----------------------------------------------------------------- billboards
# Face aspect ~2.4:1 with a steel frame. Each ad is drawn at the exact target
# size (x4) so the smallest boards keep their colour identity and the largest
# stay readable.
def ad_face(ad, w, h):
    W, H = w * SS, h * SS
    im = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    fr = max(SS, int(H * 0.07))                          # frame
    d.rectangle((0, 0, W - 1, H - 1), fill=PAL[STEEL_D] + (255,))
    d.rectangle((0, 0, W - 1, fr - 1), fill=PAL[STEEL_L] + (255,))
    inner = (fr, fr, W - 1 - fr, H - 1 - fr)
    ix0, iy0, ix1, iy1 = inner
    iw, ih = ix1 - ix0, iy1 - iy0
    if ad == 0:            # MANTIS MOTORS: void board, mantis mark, ice + green type
        d.rectangle(inner, fill=PAL[VOID] + (255,))
        if w >= 16:
            d.rectangle((ix0, iy1 - max(SS, ih * 0.1), ix1, iy1), fill=PAL[MANTIS] + (255,))
        mk = ih * 0.8                                    # chevron mantis head
        cx, cy = ix0 + ih * 0.55, iy0 + ih * 0.47
        d.polygon([(cx - mk * 0.45, cy - mk * 0.42), (cx + mk * 0.45, cy - mk * 0.42), (cx, cy + mk * 0.45)],
                  fill=PAL[MANTIS] + (255,))
        d.polygon([(cx - mk * 0.22, cy - mk * 0.28), (cx + mk * 0.22, cy - mk * 0.28), (cx, cy + mk * 0.05)],
                  fill=PAL[VOID] + (255,))
        tx = ix0 + ih * 1.15
        if w >= 24:
            fit_text(d, (tx, iy0 + ih * 0.06, ix1 - ih * 0.12, iy0 + ih * 0.56), 'MANTIS', ICE)
            fit_text(d, (tx, iy0 + ih * 0.58, ix1 - ih * 0.12, iy0 + ih * 0.86), 'MOTORS', MANTIS)
        else:
            d.rectangle((tx, iy0 + ih * 0.2, ix1 - ih * 0.2, iy0 + ih * 0.45), fill=PAL[ICE] + (255,))
            d.rectangle((tx, iy0 + ih * 0.55, ix1 - ih * 0.3, iy0 + ih * 0.75), fill=PAL[MANTIS] + (255,))
    elif ad == 1:          # BASALT SOFTWORKS: stone board, basalt columns, ice + teal type
        d.rectangle(inner, fill=PAL[STONE] + (255,))
        cw = ih * 0.2                                    # three hex columns
        for k, (hgt, col) in enumerate(((0.78, TEAL_L), (0.95, TEAL), (0.62, TEAL_L))):
            x = ix0 + ih * 0.18 + k * cw * 1.1
            top = iy1 - ih * hgt
            d.polygon([(x, top + cw * 0.3), (x + cw / 2, top), (x + cw, top + cw * 0.3),
                       (x + cw, iy1 - ih * 0.08), (x, iy1 - ih * 0.08)], fill=PAL[col] + (255,))
        tx = ix0 + ih * 1.05
        if w >= 24:
            fit_text(d, (tx, iy0 + ih * 0.06, ix1 - ih * 0.12, iy0 + ih * 0.56), 'BASALT', ICE)
            fit_text(d, (tx, iy0 + ih * 0.6, ix1 - ih * 0.12, iy0 + ih * 0.86), 'SOFTWORKS', TEAL_L)
        else:
            d.rectangle((tx, iy0 + ih * 0.2, ix1 - ih * 0.2, iy0 + ih * 0.45), fill=PAL[ICE] + (255,))
            d.rectangle((tx, iy0 + ih * 0.55, ix1 - ih * 0.25, iy0 + ih * 0.72), fill=PAL[TEAL_L] + (255,))
    else:                  # STR33T FIGHTER: plum board, chrome italic type, mantis rule
        d.rectangle(inner, fill=PAL[PLUM] + (255,))
        for k in range(0, int(iw), max(SS * 2, int(ih * 0.18))):    # speed streaks
            d.line((ix0 + k, iy1, ix0 + k + ih * 0.6, iy0), fill=PAL[PLUM_L] + (255,), width=max(1, SS // 2))
        d.rectangle((ix0, iy0 + ih * 0.46, ix1, iy0 + ih * 0.52), fill=PAL[MANTIS] + (255,))
        if w >= 24:
            fit_text(d, (ix0 + ih * 0.15, iy0 + ih * 0.04, ix1 - ih * 0.15, iy0 + ih * 0.44), 'STR33T', ICE, True, im)
            fit_text(d, (ix0 + ih * 0.15, iy0 + ih * 0.54, ix1 - ih * 0.15, iy0 + ih * 0.95), 'FIGHTER', TEAL_L, True, im)
        else:
            d.rectangle((ix0 + iw * 0.15, iy0 + ih * 0.15, ix1 - iw * 0.15, iy0 + ih * 0.38), fill=PAL[ICE] + (255,))
            d.rectangle((ix0 + iw * 0.2, iy0 + ih * 0.6, ix1 - iw * 0.1, iy0 + ih * 0.82), fill=PAL[TEAL_L] + (255,))
    # catwalk lip under the board
    d.rectangle((0, H - fr, W - 1, H - 1), fill=PAL[STEEL] + (255,))
    return snap(im)


# (class, face width, face height, region width) - region is the sprite area
BB_SIZES = [(0, 8, 4, 16), (1, 16, 7, 16), (2, 24, 10, 32), (3, 32, 13, 32), (4, 48, 20, 64), (5, 64, 27, 64)]


def billboard(ad, cls):
    _, w, h, rw = BB_SIZES[cls]
    rh = 16 if rw == 16 else 32
    out = np.zeros((rh, rw), np.uint8)
    if cls == 0:           # 8 px: the ads are indistinguishable, a lit board
        face = np.full((h, w), STEEL_L, np.uint8)
        face[0, :] = ICE
        face[-1, :] = STEEL_D
        face[1:-1, 1:-1] = [MANTIS, TEAL, PLUM_L][ad]
    else:
        face = ad_face(ad, w, h)
    x = (rw - w) // 2
    out[rh - h:, x:x + w] = face
    return out


# --------------------------------------------------------------- lamps, signs
POLE_COLS = {1: [STEEL_L], 2: [STEEL_L, STEEL_D], 4: [STEEL_L, STEEL, STEEL, STEEL_D]}


def pole(w):
    out = np.zeros((16, 16), np.uint8)
    x0 = 8 - w // 2
    for i, c in enumerate(POLE_COLS[w]):
        out[:, x0 + i] = c
    return out


def lamp_head(big):
    """Pole top + arm reaching right (toward the road for a left-side lamp)."""
    out = np.zeros((16, 16), np.uint8)
    w = 4 if big else 1
    x0 = 8 - w // 2
    top = 3 if big else 9
    for i, c in enumerate(POLE_COLS[w]):
        out[top:, x0 + i] = c
    if big:
        out[3, 9:14] = STEEL_L                    # arm
        out[4, 9:14] = STEEL_D
        out[2, 10:15] = STEEL_L                   # housing
        out[3:5, 13:16] = STEEL_L
        out[5, 12:16] = GLOW                      # lit underside
        out[6, 13:15] = GLOW
        out[2:4, 7:9] = STEEL_L                   # cap
    else:
        out[9, 8:12] = STEEL_L
        out[10, 10:13] = GLOW
    return out


def sign(size):
    """Curve chevron board (arrow points right; hflip for left curves),
    bottom-centred in a 16x16 or 32x32 sprite."""
    if size == 8:
        rw, bw, bh = 16, 6, 5
    elif size == 16:
        rw, bw, bh = 16, 12, 9
    else:
        rw, bw, bh = 32, 26, 19
    W, H = bw * SS, bh * SS
    im = Image.new('RGBA', (W, H), PAL[YELLOW] + (255,))
    d = ImageDraw.Draw(im)
    d.rectangle((0, 0, W - 1, H - 1), outline=PAL[VOID] + (255,), width=SS)
    n = 1 if size == 8 else 2
    for k in range(n):
        x = W * (0.22 + 0.36 * k) if n == 2 else W * 0.3
        t = W * (0.18 if n == 2 else 0.3)
        d.polygon([(x, H * 0.18), (x + t, H * 0.18), (x + t * 2.0, H * 0.5), (x + t, H * 0.82),
                   (x, H * 0.82), (x + t, H * 0.5)], fill=PAL[VOID] + (255,))
    face = snap(im, [VOID, YELLOW, STEEL_D])
    out = np.zeros((rw, rw), np.uint8)
    x = (rw - bw) // 2
    out[rw - bh:, x:x + bw] = face
    return out


def main():
    for ad in range(3):
        for cls in range(6):
            if ad and cls == 0:
                continue
            save(billboard(ad, cls), f'bb_{cls}' if cls == 0 else f'bb_{ad}_{cls}')
    for w in (1, 2, 4):
        save(pole(w), f'pole_{w}')
    save(lamp_head(False), 'lamp_s')
    save(lamp_head(True), 'lamp_l')
    for size in (8, 16, 32):
        save(sign(size), f'sign_{size}')
    # contact sheet for eyeballing
    names = sorted(f for f in os.listdir(OUT) if f.endswith('.png') and not f.startswith('_'))
    sheet = Image.new('RGB', (8 + 72 * 6, 8 + 40 * ((len(names) + 5) // 6)), (40, 120, 60))
    for i, n in enumerate(names):
        im = Image.open(os.path.join(OUT, n)).convert('RGBA')
        sheet.paste(im, (8 + 72 * (i % 6), 8 + 40 * (i // 6)), im)
    sheet.resize((sheet.width * 3, sheet.height * 3), Image.NEAREST).save('/tmp/roadside_sheet.png')
    print('roadside sprites ->', OUT)


if __name__ == '__main__':
    main()
