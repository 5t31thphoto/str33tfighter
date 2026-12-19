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
    for name in ('MsgTable', 'BigMsgTable'):          # these live in ROM blobs
        raw = open(os.path.join(DATA, name.lower() + '.bin'), 'rb').read()
        tabs[name] = [int.from_bytes(raw[i:i + 2], 'little') for i in range(0, len(raw), 2)]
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
    ap.add_argument('--car1', type=int, default=0, help='P1 car 0..5')
    ap.add_argument('--car2', type=int, default=1, help='P2 car 0..5')
    ap.add_argument('--dmg1', type=int, default=0, help='P1 damage level 0..2')
    ap.add_argument('--dmg2', type=int, default=0, help='P2 damage level 0..2')
    ap.add_argument('--text', default='ROUND 1')
    ap.add_argument('--p1lift', type=int, default=0)
    ap.add_argument('--p2lift', type=int, default=0)
    ap.add_argument('--p1x', type=int, default=84)
    ap.add_argument('--p2x', type=int, default=172)
    ap.add_argument('--flames', default='', help='p1, p2 or p1p2: nitro flames')
    ap.add_argument('--proj', type=int, default=0, help='fireball x (0 = none)')
    ap.add_argument('--projdir', type=int, default=1)
    ap.add_argument('--combo', default='', help='row 13 text, e.g. "3 HIT COMBO"')
    ap.add_argument('--zone', type=int, default=0, help='0 mountains, 1 desert, 2 city')
    ap.add_argument('--hill', type=int, default=0, help='-16..16: + crest ahead, - climb')
    ap.add_argument('--objz', default='700:1,1724:0,2748:2,3772:0,4796:0',
                    help='roadside objects as z:kind (0 lamps, 1 billboard, 2 sign), kind may add +4 right, +16*ad')
    ap.add_argument('--out', default='preview.png')
    ap.add_argument('--scale', type=int, default=3, help='integer upscale (1 = native 256x224)')
    a = ap.parse_args()
    tabs, k = gen_tables()

    zs = '' if a.zone == 0 else str(a.zone)
    cg = rd(f'cgram_keys{zs}.bin')[a.kf * 512:(a.kf + 1) * 512]
    pal = [color(cg[i * 2] | (cg[i * 2 + 1] << 8)) for i in range(256)]
    for pl, car in enumerate((a.car1, a.car2)):
        carkf = rd(f'car_kf{(a.dmg1, a.dmg2)[pl]}.bin')
        alt = 1 if (pl == 1 and a.car1 == a.car2) else 0
        o = ((car * 2 + alt) * 64 + a.kf) * 32
        for i in range(1, 16):
            pal[128 + pl * 16 + i] = color(carkf[o + i * 2] | (carkf[o + i * 2 + 1] << 8))
    sky = rd('sky_tables.bin')[a.kf * k['SKY_TABLE_SIZE']:]
    road_t, road_m = decode_tiles(rd('road_tiles.bin'), 4), rd('road_map.bin')
    mtn_t, mtn_m = decode_tiles(rd(f'mtn_tiles{zs}.bin'), 4), rd(f'mtn_map{zs}.bin')
    bg3_t = decode_tiles(rd('bg3_tiles.bin'), 2)
    obj_t = decode_tiles(rd('obj_vram.bin'), 4)
    W, H = 256, 224
    img = np.zeros((H, W, 3), np.uint8)

    # BG3 rows: bars, labels, text (mirrors src/hud.s + MsgTable)
    bg3 = {}
    row1 = [0] * 32
    for i in range(12):
        row1[2 + i] = (k['BG3_BAR'] + 8 * 9) | k['ATTR_BAR']
        row1[29 - i] = (k['BG3_BAR'] + 8 * 9) | k['ATTR_BAR'] | 0x4000
    bg3[1] = row1
    bg3[2] = tabs['HudRow2Base']
    msgs = tabs['MsgTable']
    names = ['', 'STR33T FIGHTER', 'PRESS START', 'ROUND 1', 'ROUND 2', 'ROUND 3', 'FIGHT!', 'K.O.',
             'P1 WINS', 'P2 WINS', 'DOUBLE K.O.'] + [f'{n} HIT COMBO' for n in range(2, 10)]
    import sys as _s
    _s.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import moves as _m
    names += ['PRESS ANY BUTTON'] + _m.COMBO_NAMES
    mi = names.index(a.text) if a.text in names else 0
    bg3[11] = msgs[mi * 32:(mi + 1) * 32]
    bi = tabs['BigMsgIdx'][mi]
    if bi != 0xFFFF:                       # big chrome version on rows 10-11
        bm = tabs['BigMsgTable']
        bg3[10] = bm[bi // 2:bi // 2 + 32]
        bg3[11] = bm[bi // 2 + 32:bi // 2 + 64]
    stars = rd('star_rows.bin') if tabs['KfStars'][a.kf] else bytes(k['STAR_ROWS_SIZE'])
    for r in range(len(stars) // 64):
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
        if key == 'MoonY':                 # the moon streams into the shared sky slot
            so = decode_tiles(rd('sky_obj_tiles.bin'), 4)
            for r in range(4):
                for c in range(4):
                    blk[r * 8:r * 8 + 8, c * 8:c * 8 + 8] = so[16 + r * 4 + c]
        for yy in range(32):
            for xx in range(32):
                Y, X = sy - 16 + a.hill + yy, sx - 16 + xx
                if blk[yy, xx] and 0 <= Y < H and 0 <= X < W:
                    img[Y, X] = pal[128 + 2 * 16 + blk[yy, xx]]

    HM = k['HILL_MAX']
    HR = k['HILL_ROW']
    hill_tabs = rd('hill_tabs.bin')
    hx = hill_tabs[(a.hill + HM) * HR:]
    hzl = hz + a.hill

    def s_of_line(y):
        j = y - hzl
        o = 4 + 2 * j + (1 if j >= 64 else 0)
        return (hx[o] | (hx[o + 1] << 8)) // 2

    for y in range(H):
        if y >= hzl:
            s = s_of_line(y)
            off = (a.curve * KT[s]) >> 8
            hofs = (128 - off) & 0x3ff
            band = (ZT[s] + a.camz) & tabs['BandMask'][s]
            row = s + (128 if band else 0)
            for x in range(W):
                c, bp, _ = bg_pixel(road_t, road_m, 64, (x + hofs) % 512, row, 4)
                if c:
                    img[y, x] = pal[bp * 16 + c]
        else:
            for x in range(W):
                my = (y + 159 - a.hill) if y <= 32 + a.hill else (y - 33 - a.hill)
                c, bp, _ = bg_pixel(mtn_t, mtn_m, 64, x % 512, my % 256, 4)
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

    # headlights: additive fixed color inside each car's per-line window (BG1 only)
    lvl = tabs['KfLight'][a.kf]
    if lvl:
        lt = rd('light_tables.bin')[lvl * k['LIGHT_TABLE_SIZE']:]
        BS, BH = tabs['BeamScale'], tabs['BeamHW']
        for cx_car, lift in ((a.p1x, a.p1lift), (a.p2x, a.p2lift)):
            if lift:
                continue
            off = cx_car - 128
            for li in range(k['BEAM_S0'], k['BEAM_S1'] + 1):
                o = 4 + 2 * li + (1 if li >= 64 else 0)
                i, ib = lt[o] & 31, lt[o + 1] & 31
                y = hz + li
                if y < hzl:
                    continue
                s = s_of_line(y)
                c = 128 + ((a.curve * KT[s]) >> 8) + ((off * BS[s]) >> 8)
                l, r = max(0, c - BH[s]), min(255, c + BH[s])
                for x in range(l, r + 1):
                    px = img[y, x].astype(int)
                    img[y, x] = np.minimum(255, px + np.array([i << 3, i << 3, ib << 3]))

    # roadside objects (mirror of src/oam.s DrawRoadside), drawn far to near
    HY = rd('hill_y.bin')[(a.hill + HM) * 128:]
    bbt = decode_tiles(rd('bb_tiles.bin'), 4)
    RSP = 5

    def block32(tiles, first):
        out = np.zeros((32, 32), np.uint8)
        for r in range(4):
            for c in range(4):
                out[r * 8:r * 8 + 8, c * 8:c * 8 + 8] = tiles[first + r * 4 + c]
        return out

    def pole(x, yg, p, tile):
        if p >= 16:
            top = yg - p
            y = yg - 16
            blk = obj_block(tile, 16)
            while y - top > 0:
                put_sprite(blk, x - 8, y, RSP)
                y -= 16
            put_sprite(blk, x - 8, top, RSP)
        else:
            blk = obj_block(k['TILE_POLE_1H'], 16)
            put_sprite(blk, x - 8, yg - p - 8, RSP)
            if p > 8:
                put_sprite(blk, x - 8, yg - 16, RSP)

    objs = sorted(((int(z), int(kd)) for z, kd in (e.split(':') for e in a.objz.split(',') if e)), reverse=True)
    for z, kind in objs:
        if (z >> 5) >= 256:
            continue
        s = tabs['SofZ'][z >> 5]
        if s >= 128:
            continue
        yg = HY[s]
        cx = 128 + ((a.curve * KT[s]) >> 8)
        typ, right, ad = kind & 3, bool(kind & 4), (kind >> 4) & 3
        if typ == 0:
            p, big, dx = tabs['LampP'][s], tabs['LampBig'][s], tabs['LampX'][s]
            for side, flip in ((-1, False), (1, True)):
                x = cx + side * dx
                pt = k['TILE_POLE_4'] if big else k['TILE_POLE_1']
                if p >= 16:
                    top = yg - p
                    y = yg - 16
                    blk = obj_block(pt, 16)
                    while y - top > 0:
                        put_sprite(blk, x - 8, y, RSP, hflip=flip)
                        y -= 16
                    put_sprite(blk, x - 8, top, RSP, hflip=flip)
                else:
                    pole(x, yg, p, pt)
                head = obj_block(k['TILE_LAMP_L'] if big else k['TILE_LAMP_S'], 16)
                put_sprite(head, x - 8, yg - p - 16, RSP, hflip=flip)
        elif typ == 1:
            cls = tabs['BBCls'][s]
            if cls == 0xFF:
                continue
            p, dx = tabs['BBP'][s], tabs['BBX'][s]
            x = cx + (dx if right else -dx)
            top = yg - p
            ldx = tabs['BBLegDX'][cls]
            pt = k['TILE_POLE_4'] if cls >= 4 else k['TILE_POLE_1']
            for lx in ((x,) if ldx == 0 else (x - ldx, x + ldx)):
                pole(lx, yg, p, pt)
            if cls == 0:
                put_sprite(obj_block(k['TILE_BB_0'], 16), x - 8, top - 16, RSP)
            elif cls == 1:
                put_sprite(obj_block(k[f'TILE_BB_{ad}_1'], 16), x - 8, top - 16, RSP)
            else:
                base = (ad * 4 + cls - 2) * 32
                A, B = block32(bbt, base), block32(bbt, base + 16)
                if cls < 4:
                    put_sprite(A, x - 16, top - 32, RSP)
                else:
                    put_sprite(A, x - 32, top - 32, RSP)
                    put_sprite(B, x, top - 32, RSP)
        else:
            cls = tabs['SignCls'][s]
            if cls == 0xFF:
                continue
            p, dx = tabs['SignP'][s], tabs['SignX'][s]
            x = cx + (dx if right else -dx)
            pole(x, yg, p, k['TILE_POLE_1'])
            if cls < 2:
                put_sprite(obj_block(k['TILE_SIGN_8'] if cls == 0 else k['TILE_SIGN_16'], 16), x - 8, yg - p - 16, RSP, hflip=right)
            else:
                put_sprite(obj_block(k['TILE_SIGN_32'], 32), x - 16, yg - p - 32, RSP, hflip=right)

    # cars (frame data straight from the streamed blobs)
    flame = [obj_block(tabs['NitroTiles'][i], 16) for i in range(2)]
    NAMES = ['stingray', 'testarossa', 'countach', 'charger', 'delorean', 'porsche930']
    FX1, FX2, FY = (19, 17, 33, 17, 32, 21), (61, 63, 47, 63, 48, 59), (80, 81, 81, 83, 81, 80)
    cars = (a.car1, a.car2)
    for pl, (cx, fr, flip, lift) in enumerate(((a.p1x, a.p1, False, a.p1lift), (a.p2x, a.p2, True, a.p2lift))):
        blob = rd(f"car_{NAMES[cars[pl]]}_{fr:02d}.bin")
        t = decode_tiles(blob, 4)
        car = np.zeros((96, 96), np.uint8)
        for i in range(144):
            r, c = divmod(i, 12)
            car[r * 8:r * 8 + 8, c * 8:c * 8 + 8] = t[i]
        top = k['CAR_GROUND'] - 87 - lift
        if lift:   # ground shadow pieces, as DrawRollShadow
            end, mid = obj_block(k['TILE_SHADOW_END'], 32), obj_block(k['TILE_SHADOW_MID'], 32)
            put_sprite(end, cx - 48, k['CAR_GROUND'] - 28, 2)
            put_sprite(mid, cx - 16, k['CAR_GROUND'] - 28, 2)
            put_sprite(end, cx + 16, k['CAR_GROUND'] - 28, 2, hflip=True)
        put_sprite(car, cx - 48, top, pl, hflip=flip)
        if f'p{pl + 1}' in a.flames:
            for fx in (FX1[cars[pl]], FX2[cars[pl]]):
                x = (80 - fx) if flip else fx
                put_sprite(flame[pl % 2], cx - 48 + x, top + FY[cars[pl]], 2)

    if a.proj:
        fb = obj_block(tabs['FireballTiles'][1], 16)
        put_sprite(fb, a.proj - 8, k['CAR_GROUND'] - 14 - 8, 2, hflip=a.projdir < 0)
    if a.combo in names:
        ci = names.index(a.combo)
        bg3[13] = msgs[ci * 32:(ci + 1) * 32]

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

    Image.fromarray(img).resize((W * a.scale, H * a.scale), Image.NEAREST).save(a.out)
    print('wrote', a.out)


if __name__ == '__main__':
    main()
