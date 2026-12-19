#!/usr/bin/env python3
"""Pre-render the placeholder cars with tools/carrender (SDF raymarcher, C)
and quantize them into the sprite palette slot layout, DKC-style.

Writes assets/cars/p1|p2/frame_00..10.png and door_0|1.png (indexed PNGs).
Run once after changing the renderer; outputs are committed, CI never runs this.

  python3 tools/render_cars.py
"""
import os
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


PALS = [palette(['00262c', '00474b', '007373', '2aa29c', 'a8e8e0'], '5d005d'),    # '63 Stingray, Deep Lagoon
        palette(['1a001e', '3c003e', '5d005d', '8e3492', 'dca4dc'], '007373')]    # Testarossa, Obsidian Plum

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


def render(car, roll=0, yaw=0, brake=0, lifted=0, door=-1, front=0, shift=0):
    """shift: horizontal crop offset (px) for yawed frames rendered on a wider canvas."""
    W = 160 if front else 96
    out = f'/tmp/car_{car}_{roll}_{yaw}_{brake}_{lifted}_{door}_{front}.bin'
    subprocess.run([BIN, str(car), str(roll), str(yaw), str(brake), str(lifted), str(door), out,
                    str(W), str(front)], check=True)
    a = np.fromfile(out, np.uint8).reshape(96, W, 3)
    if W != 96:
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


def save(idx, pal, path):
    im = Image.fromarray(idx, 'P')
    flat = [c for rgb in pal for c in rgb]
    im.putpalette(flat + [0] * (768 - len(flat)))
    os.makedirs(os.path.dirname(path), exist_ok=True)
    im.save(path, transparency=0)


def main():
    subprocess.run(['gcc', '-O3', '-march=native', '-ffast-math', '-o', BIN, SRC, '-lm'], check=True)
    S, pitch = 42.0, np.radians(8)
    up = np.array([0, np.cos(pitch), np.sin(pitch)])
    vg = np.dot([0, 0, -1.25], up)
    for car, name in ((0, 'p1'), (1, 'p2')):
        pal = PALS[car]
        # frame order is a contract with src/defs.i FR_*
        specs = [dict(), dict(brake=1), dict(roll=-8, yaw=-2), dict(roll=5, yaw=3)] + \
                [dict(roll=-45 * k, lifted=1) for k in range(1, 8)] + \
                ([dict(yaw=-6, roll=2, front=1, shift=6), dict(yaw=-11, roll=4, front=1, shift=11)] if car == 0 else
                 [dict(yaw=-5, roll=2, front=1, shift=6), dict(yaw=-8, roll=4, front=1, shift=10)])   # 11-12 handbrake whip
        for f, sp in enumerate(specs):
            mat, sh = render(car, **sp)
            idx = outline(quantize(mat, sh))
            plate_text(idx, mat)
            if not sp.get('lifted'):
                ground_shadow(idx, 42 if car else 38)
            save(idx, pal, f'{OUT}/{name}/frame_{f:02d}.png')
        # doors: hinge at x=2, crop rows so the door sits where the game draws it
        for d, angle in enumerate((40, 72)):
            mat, sh = render(car, door=angle)
            idx = outline(quantize(mat, sh))
            rows = np.where((idx[:, :32] > 0).any(1))[0]
            top = int(rows.min()) - 1
            crop = idx[top:top + 32, :32]
            save(np.ascontiguousarray(crop), pal, f'{OUT}/{name}/door_{d}.png')
        hinge = 0.84 if car == 0 else 0.96
        # tailpipes (for nitro flame placement)
        pipes = (0.50,) if car == 0 else (0.54,)
        pv = np.dot([0, 0.27 if car == 0 else 0.24, -2.3], up)
        py = 87 - (pv - vg) * S
        print(f'{name}: door x {round(hinge * S) - 2}, door y {top}, '
              f'flame x {[round(48 - p * S) - 8 for p in pipes] + [round(48 + p * S) - 8 for p in pipes]}, '
              f'flame y {round(py) - 2}')


if __name__ == '__main__':
    main()
