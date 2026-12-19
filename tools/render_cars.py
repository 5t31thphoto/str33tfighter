#!/usr/bin/env python3
"""Pre-render the placeholder cars with tools/carrender (SDF raymarcher, C)
and quantize them into the sprite palette slot layout, DKC-style.

Writes assets/cars/p1|p2/frame_00..10.png and door_0|1.png (indexed PNGs).
Run once after changing the renderer; outputs are committed, CI never runs this.

  python3 tools/render_cars.py
"""
import os
import sys
import subprocess
import numpy as np
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..'))
SRC = os.path.join(ROOT, 'tools', 'carrender', 'carrender.c')
BIN = '/tmp/carrender'
OUT = os.path.join(ROOT, 'assets', 'cars')

M_NONE, M_BODY, M_GLASS, M_CHROME, M_TIRE, M_TRIM, M_LIGHT, M_PLATE, M_ACCENT, M_INTERIOR, M_TRIM2 = range(11)


def hx(s):
    return tuple(int(s[i:i + 2], 16) for i in (0, 2, 4))


# Slot layout (contract with the game, see README): 0 transparent, 1 outline,
# 2-3 tyres/dark chrome, 4-5 glass, 6-10 body ramp, 11-12 chrome, 13-14 lamps, 15 accent
def palette(ramp, accent):
    return [(255, 0, 255), hx('0a0c10'), hx('202328'), hx('454a54'), hx('101c24'), hx('7aa6b8')] + \
        [hx(c) for c in ramp] + [hx('93a6b2'), hx('f0ffff'), hx('6e0a0e'), hx('ff3a24'), hx(accent)]


TEAL = ['00262c', '00474b', '007373', '2aa29c', 'a8e8e0']      # Deep Lagoon
PLUM = ['1a001e', '3c003e', '5d005d', '8e3492', 'dca4dc']      # Obsidian Plum
MANTIS = ['062a08', '0b5a12', '12a01c', '4ae84a', 'c8ffc0']    # Mantis Strike
GLACIER = ['5a6a70', '93a6ac', 'c4d4d6', 'e4f4f4', 'f0ffff']   # Glacier Ice
BASALT = ['060608', '121212', '232323', '3c4046', '8c98a2']    # Basalt Void / Stone
STEEL = ['30363c', '565e64', '848c92', 'b4bec2', 'f0ffff']     # Basalt -> Glacier (brushed stainless)

# Car order is a contract with the game (src/fighter.s car ids, select screen grid).
# Each car: folder, (main ramp, accent), (alternate ramp, accent) for mirror matches.
CARS = [
    ('stingray',   (TEAL, '5d005d'),    (PLUM, '007373')),
    ('testarossa', (PLUM, '007373'),    (TEAL, '5d005d')),
    ('countach',   (MANTIS, '007373'),  (GLACIER, '00ff00')),
    ('charger',    (BASALT, '00ff00'),  (PLUM, '00ff00')),
    ('delorean',   (STEEL, '5d005d'),   (BASALT, '007373')),
    ('porsche930', (GLACIER, '007373'), (TEAL, '5d005d')),
]
PALS = [palette(*m) for _, m, _ in CARS]
ALTS = [palette(*a) for _, _, a in CARS]

BAYER = (np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) + 0.5) / 16 - 0.5

RAMPS = {
    M_BODY: [6, 7, 8, 9, 10],
    M_INTERIOR: [6, 7, 8],
    M_GLASS: [4, 4, 5],
    M_CHROME: [2, 3, 11, 12],
    M_TIRE: [1, 2, 3],
    M_TRIM: [1, 1, 2],
    M_TRIM2: [2],
    M_LIGHT: [13, 14],
    M_PLATE: [12],
    M_ACCENT: [15],
}
DITHER = {M_BODY: 0.22, M_INTERIOR: 0.2, M_CHROME: 0.25, M_GLASS: 0.15, M_TIRE: 0.2, M_TRIM: 0.15, M_LIGHT: 0.1}


def render(car, roll=0, yaw=0, brake=0, lifted=0, door=-1, front=0, shift=0,
           W=None, H=96, S=42, pitch=-1, yanchor=-1, crop=True):
    """shift: horizontal crop offset (px) for yawed frames rendered on a wider canvas."""
    if W is None:
        W = 160 if front else 96
    out = f'/tmp/car_{car}_{roll}_{yaw}_{brake}_{lifted}_{door}_{front}_{W}_{H}_{S}.bin'
    subprocess.run([BIN, str(car), str(roll), str(yaw), str(brake), str(lifted), str(door), out,
                    str(W), str(front), str(S), str(H), str(pitch), str(yanchor)], check=True)
    a = np.fromfile(out, np.uint8).reshape(H, W, 3)
    if crop and W != 96 and H == 96:
        x0 = (W - 96) // 2 + shift
        a = a[:, x0:x0 + 96]
    return np.ascontiguousarray(a[..., 0]).astype(int), np.ascontiguousarray(a[..., 1]) / 255.0


def quantize(mat, shade):
    h, w = mat.shape
    idx = np.zeros((h, w), np.uint8)
    for y in range(h):
        for x in range(w):
            m = mat[y, x]
            if m == M_NONE:
                continue
            ramp = RAMPS[m]
            n = len(ramp)
            v = shade[y, x] * n + BAYER[y & 3, x & 3] * DITHER.get(m, 0) * 2
            idx[y, x] = ramp[int(np.clip(v, 0, n - 1e-6))]
    return idx


def outline(idx):
    """Darken the silhouette edge for crisp pixel-art separation."""
    o = idx.copy()
    h, w = idx.shape
    for y in range(h):
        for x in range(w):
            if idx[y, x] == 0:
                continue
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = x + dx, y + dy
                if not (0 <= nx < w and 0 <= ny < h) or idx[ny, nx] == 0:
                    o[y, x] = 1
                    break
    return o


def plate_text(idx, mat):
    ys, xs = np.where(mat == M_PLATE)
    if len(xs) < 6:
        return
    cy = (ys.min() + ys.max()) // 2
    for x in range(xs.min() + 2, xs.max() - 1, 2):
        if mat[cy, x] == M_PLATE:
            idx[cy, x] = 1


def ground_shadow(idx, half_w):
    """Opaque contact shadow under grounded frames (slot 1)."""
    h, w = idx.shape
    for y in range(h):
        for x in range(w):
            if idx[y, x] == 0 and ((x - 47.5) / half_w) ** 2 + ((y - 88.5) / 4.2) ** 2 <= 1:
                idx[y, x] = 1


def footprint_shadow(a):
    """Contact shadow (slot 1) under the whole footprint: from the rear tyres up
    to the front wheels' ground line, a couple of px wider than the body."""
    body = a > 0
    Y0, Y1 = 60, 92
    for y in range(Y0, Y1 + 1):
        cols = np.where(body[max(0, y - 3):min(96, y + 4)].any(0))[0]
        if len(cols) == 0:
            continue
        x0, x1 = cols.min() - 2, cols.max() + 2
        if y > 88:
            x0 += y - 88
            x1 -= y - 88
        for x in range(max(0, x0), min(96, x1 + 1)):
            if a[y, x]:
                continue
            if ((y < Y0 + 3) or x - x0 < 1 or x1 - x < 1) and (x + y) % 2:
                continue
            a[y, x] = 1


def save(idx, pal, path):
    im = Image.fromarray(idx, 'P')
    flat = [c for rgb in pal for c in rgb]
    im.putpalette(flat + [0] * (768 - len(flat)))
    os.makedirs(os.path.dirname(path), exist_ok=True)
    im.save(path, transparency=0)


def render_extras(car, name, pal):
    # select-screen portrait: rear three-quarter, 64x48
    mat, sh = render(car, yaw=25, lifted=1, W=64, H=48, S=17, pitch=12, yanchor=25)
    save(outline(quantize(mat, sh)), pal, f'{OUT}/{name}/portrait.png')
    # splash art: big rear three-quarter views facing left and right
    for side, yaw in (('l', 36), ('r', -36)):
        mat, sh = render(car, yaw=yaw, lifted=1, W=184, H=112, S=35, pitch=13, yanchor=60)
        save(outline(quantize(mat, sh)), pal, f'{OUT}/{name}/hero_{side}.png')


def main():
    subprocess.run(['gcc', '-O3', '-march=native', '-ffast-math', '-o', BIN, SRC, '-lm'], check=True)
    S, pitch = 42.0, np.radians(8)
    up = np.array([0, np.cos(pitch), np.sin(pitch)])
    vg = np.dot([0, 0, -1.25], up)
    HINGE = [0.84, 0.96, 0.93, 0.96, 0.98, 0.81]
    PIPES = [(0.50, 0.27), (0.54, 0.24), (0.16, 0.22), (0.55, 0.24), (0.18, 0.22), (0.45, 0.25)]
    REARZ = [-2.235, -2.255, -2.09, -2.66, -2.14, -2.16]
    SHADOW = [38, 42, 42, 41, 42, 38]
    report = []
    extras_only = '--extras' in sys.argv
    for car, (name, _, _) in enumerate(CARS):
        pal = PALS[car]
        if extras_only:
            render_extras(car, name, pal)
            continue
        wide = car in (1, 2, 4)            # the wider cars swing a little less
        whip = ([dict(yaw=-5, roll=2, front=1, shift=6), dict(yaw=-8, roll=4, front=1, shift=10)] if wide else
                [dict(yaw=-6, roll=2, front=1, shift=6), dict(yaw=-11, roll=4, front=1, shift=11)])
        # frame order is a contract with src/defs.i FR_*
        specs = [dict(), dict(brake=1), dict(roll=-8, yaw=-2), dict(roll=5, yaw=3)] + \
                [dict(roll=-45 * k, lifted=1) for k in range(1, 8)] + whip + [dict(air=1)]
        for f, sp in enumerate(specs):
            air = sp.pop('air', 0)             # frame 13: idle pose in the air, no shadow
            mat, sh = render(car, **sp)
            idx = outline(quantize(mat, sh))
            plate_text(idx, mat)
            if not sp.get('lifted') and not air:
                footprint_shadow(idx)
            save(idx, pal, f'{OUT}/{name}/frame_{f:02d}.png')
        for d, angle in enumerate((40, 72)):
            mat, sh = render(car, door=angle)
            idx = outline(quantize(mat, sh))
            rows = np.where((idx[:, :32] > 0).any(1))[0]
            top = int(rows.min()) - 1
            save(np.ascontiguousarray(idx[top:top + 32, :32]), pal, f'{OUT}/{name}/door_{d}.png')
        render_extras(car, name, pal)
        px, py = PIPES[car]
        pv = np.dot([0, py, REARZ[car]], up)
        fy = round(87 - (pv - vg) * S) - 2
        report.append((name, round(HINGE[car] * S) - 2, top, round(48 - px * S) - 8, round(48 + px * S) - 8, fy))
    if extras_only:
        return
    print('car       doorX doorY flameX1 flameX2 flameY')
    for r in report:
        print('%-10s %5d %5d %7d %7d %6d' % r)
    # palettes for the asset builder (main + alternate per car)
    with open(f'{OUT}/palettes.txt', 'w') as f:
        for car, (name, _, _) in enumerate(CARS):
            f.write(name + ' ' + ' '.join('%02x%02x%02x' % c for c in PALS[car]) + '\n')
            f.write(name + '_alt ' + ' '.join('%02x%02x%02x' % c for c in ALTS[car]) + '\n')


if __name__ == '__main__':
    main()
