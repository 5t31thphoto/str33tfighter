#!/usr/bin/env python3
"""Software preview of one game frame from the built data/ binaries.

Decodes the same tiles, maps, palettes and HDMA tables the ROM uses and
composites them like the PPU would (Mode 1 layer order, per-line road
scroll, sky gradient, sprites). It checks the asset pipeline and lets you
preview art without an emulator; it does not run the 65816 code.

  python3 tools/preview_frame.py --kf 16 --curve 80 --out preview.png
"""
import argparse
import os
import re
import numpy as np
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..'))
DATA = os.path.join(ROOT, 'data')


def rd(name):
    with open(os.path.join(DATA, name), 'rb') as f:
        return f.read()


def gen_tables():
    tabs, cur = {}, None
    consts = {}
    for path in ('gen.inc', 'gen_const.inc'):
        for line in open(os.path.join(DATA, path)):
            line = line.strip()
            m = re.match(r'^(\w+):$', line)
            if m:
                cur = tabs.setdefault(m.group(1), [])
                continue
            m = re.match(r'^(\w+) = (-?\d+)$', line)
            if m:
                consts[m.group(1)] = int(m.group(2))
                cur = None
                continue
            m = re.match(r'^\.(word|byte) (.*)$', line)
            if m and cur is not None:
                for v in m.group(2).split(','):
                    v = v.strip()
                    cur.append(int(v) if re.match(r'^-?\d+$', v) else v)
    return tabs, consts


def decode_tiles(data, bpp):
    n = len(data) // (8 * bpp)
    out = np.zeros((n, 8, 8), np.uint8)
    for t in range(n):
        base = t * 8 * bpp
        for y in range(8):
            for plane in range(bpp):
                pair, sub = divmod(plane, 2)
                b = data[base + pair * 16 + y * 2 + sub]
                for x in range(8):
                    if b & (0x80 >> x):
                        out[t, y, x] |= 1 << plane
    return out


def color(v):
    return ((v & 31) << 3, ((v >> 5) & 31) << 3, ((v >> 10) & 31) << 3)


def map_entry(mapdata, cols, tx, ty):
    """64x32 maps are two 32x32 screens side by side."""
    if cols == 64:
        screen, x = divmod(tx % 64, 32)
        off = (screen * 1024 + (ty % 32) * 32 + x) * 2
    else:
        off = ((ty % 32) * 32 + tx % 32) * 2
    return mapdata[off] | (mapdata[off + 1] << 8)


def bg_pixel(tiles, mapdata, cols, px, py, bpp):
    e = map_entry(mapdata, cols, px // 8, py // 8)
    t = tiles[e & 0x3ff] if (e & 0x3ff) < len(tiles) else np.zeros((8, 8), np.uint8)
    x, y = px % 8, py % 8
    if e & 0x4000:
        x = 7 - x
    if e & 0x8000:
        y = 7 - y
    c = int(t[y, x])
    pal = (e >> 10) & 7
    return c, pal, (e >> 13) & 1


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--kf', type=int, default=8, help='time-of-day keyframe 0..63')
    ap.add_argument('--curve', type=int, default=60, help='road curvature -127..127')
    ap.add_argument('--camz', type=int, default=0)
    ap.add_argument('--p1', type=int, default=0, help='P1 car frame')
    ap.add_argument('--p2', type=int, default=0, help='P2 car frame')
    ap.add_argument('--text', default='ROUND 1')
    ap.add_argument('--out', default='preview.png')
    a = ap.parse_args()
    tabs, k = gen_tables()

    cg = rd('cgram_keys.bin')[a.kf * 512:(a.kf + 1) * 512]
    pal = [color(cg[i * 2] | (cg[i * 2 + 1] << 8)) for i in range(256)]
    sky = rd('sky_tables.bin')[a.kf * k['SKY_TABLE_SIZE']:]
    road_t, road_m = decode_tiles(rd('road_tiles.bin'), 4), rd('road_map.bin')
    mtn_t, mtn_m = decode_tiles(rd('mtn_tiles.bin'), 4), rd('mtn_map.bin')
    bg3_t = decode_tiles(rd('bg3_tiles.bin'), 2)
    obj_t = decode_tiles(rd('obj_vram.bin'), 4)
    W, H = 256, 224
    img = np.zeros((H, W, 3), np.uint8)

    # BG3 rows: bars, labels, text (mirrors src/hud.s + MsgTable)
    bg3 = {}
    row1 = [0] * 32
    for i in range(12):
        row1[2 + i] = (k['BG3_BAR'] + 8) | k['ATTR_BAR']
        row1[29 - i] = (k['BG3_BAR'] + 8) | k['ATTR_BAR'] | 0x4000
    bg3[1] = row1
    bg3[2] = tabs['HudRow2Base']
    msgs = tabs['MsgTable']
    names = ['', 'STR33T FIGHTER', 'PRESS START', 'ROUND 1', 'ROUND 2', 'ROUND 3', 'FIGHT!', 'K.O.',
             'P1 WINS', 'P2 WINS', 'DOUBLE K.O.']
    mi = names.index(a.text) if a.text in names else 0
    bg3[11] = msgs[mi * 32:(mi + 1) * 32]
    stars = rd('star_rows.bin') if tabs['KfStars'][a.kf] else bytes(512)
    for r in range(8):
        bg3[k['STAR_ROW0'] + r] = [stars[(r * 32 + c) * 2] | (stars[(r * 32 + c) * 2 + 1] << 8) for c in range(32)]

    # sky gradient (HDMA ch3), every 2 lines
    sky_rows = []
    p = 0
    while sky[p]:
        cnt = sky[p]
        v = sky[p + 3] | (sky[p + 4] << 8)
        sky_rows += [color(v)] * cnt
        p += 5

    ZT, KT = tabs['ZTab'], tabs['KTab']
    hz = k['HORIZON']
    layers = {}   # per pixel: list of (priority rank, rgb)
    for y in range(H):
        img[y, :] = sky_rows[y] if y < len(sky_rows) else sky_rows[-1]

    def obj_block(tile, size):
        n = size // 8
        out = np.zeros((size, size), np.uint8)
        for r in range(n):
            for c in range(n):
                out[r * 8:r * 8 + 8, c * 8:c * 8 + 8] = obj_t[tile + r * 16 + c]
        return out

    # sun/moon: OBJ priority 0 sits behind BG2 scenery and the road
    t8 = (a.kf * 4) % 256
    for key, tile, sx in (('SunY', 'TILE_SUN', 176), ('MoonY', 'TILE_MOON', 72)):
        sy = tabs[key][t8]
        if sy == 0xFF:
            continue
        blk = obj_block(k[tile], 32)
        for yy in range(32):
            for xx in range(32):
                Y, X = sy - 16 + yy, sx - 16 + xx
                if blk[yy, xx] and 0 <= Y < H and 0 <= X < W:
                    img[Y, X] = pal[128 + 2 * 16 + blk[yy, xx]]

    for y in range(H):
        if y >= hz:
            s = y - hz
            off = (a.curve * KT[s]) >> 8
            hofs = (128 - off) & 0x3ff
            band = (ZT[s] + a.camz) & 0x40
            row = s + (128 if band else 0)
            for x in range(W):
                c, bp, _ = bg_pixel(road_t, road_m, 64, (x + hofs) % 512, row, 4)
                if c:
                    img[y, x] = pal[bp * 16 + c]
        else:
            for x in range(W):
                if 0 <= y - 33 < 256:
                    c, bp, _ = bg_pixel(mtn_t, mtn_m, 64, x % 512, (y - 33) % 256, 4)
                    if c:
                        img[y, x] = pal[bp * 16 + c]

    def put_sprite(tile_img, sx, sy, palno, hflip=False):
        h, w = tile_img.shape
        for yy in range(h):
            for xx in range(w):
                c = tile_img[yy, w - 1 - xx if hflip else xx]
                X, Y = sx + xx, sy + yy
                if c and 0 <= X < W and 0 <= Y < H and (Y < hz or True):
                    img[Y, X] = pal[128 + palno * 16 + c]

    # posts at a few depths
    HW = tabs['HWTab']
    for z in (1100, 2100, 3100, 4100):
        s = tabs['SofZ'][z >> 5]
        if s >= 128 or tabs['PostOfS'][s] == 0xFF:
            continue
        kind = tabs['PostOfS'][s]
        size = tabs['PostSize'][kind]
        blk = obj_block(tabs['PostTile'][kind], size)
        cx = 128 + ((a.curve * KT[s]) >> 8)
        dx = HW[s] + HW[s] // 4
        for side in (-1, 1):
            put_sprite(blk, cx + side * dx - size // 2, hz + s + 1 - size, 2)

    # cars (frame data straight from the streamed blobs)
    for pl, (cx, fr, flip) in enumerate(((84, a.p1, False), (172, a.p2, True))):
        blob = rd(f"car_p{pl + 1}_{fr:02d}.bin")
        t = decode_tiles(blob, 4)
        car = np.zeros((96, 96), np.uint8)
        for i in range(144):
            r, c = divmod(i, 12)
            car[r * 8:r * 8 + 8, c * 8:c * 8 + 8] = t[i]
        put_sprite(car, cx - 48, k['CAR_GROUND'] - 87, pl, hflip=flip)

    # BG3 on top (priority tiles)
    for r, row in bg3.items():
        for c, e in enumerate(row):
            if not e:
                continue
            tile = bg3_t[e & 0x3ff]
            bp = (e >> 10) & 7
            for yy in range(8):
                for xx in range(8):
                    v = tile[yy, 7 - xx if e & 0x4000 else xx]
                    if v:
                        img[r * 8 + yy, c * 8 + xx] = pal[bp * 4 + v]

    Image.fromarray(img).resize((W * 3, H * 3), Image.NEAREST).save(a.out)
    print('wrote', a.out)


if __name__ == '__main__':
    main()
