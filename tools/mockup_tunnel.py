#!/usr/bin/env python3
"""Mockups (not game code): tunnel entry / interior and the overhead sign gantry,
drawn with the same road geometry the engine uses (z = 32768 / (s + 2),
half-width = 1.1538 * (s + 2)), then cut down to the SNES 15-bit colour grid.

How the engine would draw the tunnel:
  floor   BG1 road rows (per-line HDMA, as now), concrete verge instead of grass
  ceiling BG1 rows above the horizon (TM split moved up), per-line like the floor
  walls   a column pattern (depth depends only on x), lamps stream by palette cycling
  mouth   window 1 masks BG1 to the mouth rectangle while it approaches; window 2
          darkens a frame around it; the facade is BG2 rows below the horizon
Usage: python3 tools/mockup_tunnel.py  ->  /tmp/mock_tunnel.png, /tmp/mock_gantry.png
"""
import os
import subprocess
import numpy as np
from PIL import Image, ImageDraw, ImageFont

W, H = 256, 224
ZNUM = 32768.0
KX = 1.1538            # lateral px per (s+2) for road half-width 1
Y0 = 94                # vanishing line (horizon line 96 is s = 0 -> s + 2 = 2)
WALL_X = 1.45          # walls, in road half-widths
CEIL = 1.7             # ceiling, in camera heights
LAMP_P = 700           # lamp spacing (z)
FONT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'assets', 'fonts', 'ArchivoBlack-Regular.ttf')


def base(kf=10, cars=True, **kw):
    args = ['python3', 'tools/preview_frame.py', '--kf', str(kf), '--curve', '0', '--text', '',
            '--scale', '1', '--out', '/tmp/_b.png', '--car1', '0', '--car2', '1']
    if not cars:
        args += ['--p1x', '900', '--p2x', '900']
    for k, v in kw.items():
        args += [f'--{k}', str(v)]
    subprocess.run(args, check=True, capture_output=True)
    return np.asarray(Image.open('/tmp/_b.png').convert('RGB')).astype(float)


def q5(img):
    return (np.round(np.clip(img, 0, 255) / 255 * 31) * (255 / 31)).astype(np.uint8)


def lerp(a, b, t):
    return a + (b - a) * t


def surface(x, y):
    """Nearest box surface at pixel: ('floor'|'ceil'|'wall', z, X, Y)."""
    dx, dy = x - 128 + 0.5, y - Y0 + 0.5
    best = None
    if dy > 0:
        z = ZNUM / dy
        X = dx / (KX * dy)
        if abs(X) <= WALL_X:
            best = ('floor', z, X, 0)
    if dy < 0:
        z = ZNUM * CEIL / -dy
        X = dx / (KX * ZNUM / z)
        if abs(X) <= WALL_X:
            c = ('ceil', z, X, CEIL)
            best = c if best is None or c[1] < best[1] else best
    if abs(dx) > 0.01:
        z = WALL_X * KX * ZNUM / abs(dx)
        Y = -dy * z / ZNUM
        if -1 <= Y <= CEIL:
            c = ('wall', z, np.sign(dx), Y)
            best = c if best is None or c[1] < best[1] else best
    return best


def lamp(z, camz, width=110):
    p = (z + camz) % LAMP_P
    return max(0.0, 1 - abs(p - LAMP_P / 2) / width)


def tunnel(img_day, road_dark, mouth_z=None, exit_z=None, camz=0, cars_from=None):
    out = img_day.copy()
    road = road_dark
    for y in range(H):
        for x in range(W):
            s = surface(x, y)
            if s is None:
                continue
            kind, z, X, Y = s
            if mouth_z is not None and z < mouth_z:
                continue                                  # still outside: daylight scene
            if exit_z is not None and z > exit_z:          # the exit: bright opening
                t = min(1, (z - exit_z) / 3000)
                out[y, x] = lerp(np.array([255, 236, 196]), np.array([236, 210, 150]), t)
                continue
            glow = lamp(z, camz)
            fog = min(1.0, z / 9000)                      # far end falls into darkness
            if kind == 'floor':
                c = road[y, x]
                if abs(X) > 1.06:                         # concrete verge, not grass
                    c = np.array([120, 116, 110]) if abs(X) < 1.32 else np.array([84, 82, 84])
                c = c * (0.38 + 0.55 * glow)
                c = c * np.array([1.12, 0.96, 0.74])     # sodium light
            elif kind == 'ceil':
                c = np.array([46, 44, 50]) * (0.6 + 0.4 * glow)
                if 0.35 < abs(X) < 0.62 and ((z + camz) % LAMP_P) < 140:
                    c = np.array([255, 200, 96])          # the lamps themselves
                elif abs(abs(X) - 0.5) < 0.18:
                    c = c + np.array([40, 26, 6]) * glow
            else:
                c = np.array([150, 144, 132]) * (0.36 + 0.5 * glow)
                if 0.1 < Y < 0.22:
                    c = np.array([200, 120, 30]) * (0.45 + 0.55 * glow)   # safety stripe
                if Y < -0.82:
                    c = np.array([70, 70, 74]) * (0.5 + 0.5 * glow)       # kerb
                if ((z + camz) % (LAMP_P / 2)) < 18:
                    c = c * 0.55                                       # panel joints
                c = c * np.array([1.08, 0.97, 0.82])
            out[y, x] = lerp(c, np.array([8, 7, 10]), fog * 0.85)
    if cars_from is not None:                              # cars take on the tunnel light
        m = cars_from[1]
        lit = cars_from[0] * np.array([0.82, 0.62, 0.42])
        if mouth_z is None:
            out[m] = lit[m]
    return out


def facade(out, mouth_z):
    """Cliff face the road dives into (BG2 rows below the horizon in the engine),
    concrete portal frame around the mouth (window 2)."""
    hw = WALL_X * KX * ZNUM / mouth_z
    fy = Y0 + ZNUM / mouth_z
    cy = Y0 - CEIL * ZNUM / mouth_z
    mh = fy - cy
    top = cy - 0.55 * mh                                   # cliff top scales with the mouth
    fr = max(2, mh * 0.10)
    hdr = mh * 0.22                                        # portal header above the mouth
    rng = np.random.RandomState(4)
    strata = rng.rand(400)
    for y in range(max(0, int(top)), min(H, int(fy) + 1)):
        for x in range(W):
            dx = abs(x - 128 + 0.5)
            if dx < hw and cy <= y <= fy:
                continue                                   # the mouth (tunnel shows through)
            if dx < hw + fr and y >= cy - fr - hdr:        # concrete portal
                edge = dx > hw + fr - 1.5 or y < cy - fr - hdr + 1.5
                inner = dx < hw + 1.2 or (y < cy and y > cy - 1.5)
                c = np.array([176, 172, 164])
                if y < cy - fr:                            # header band
                    c = np.array([156, 152, 146])
                if inner:
                    c = np.array([70, 68, 72])
                if edge:
                    c = np.array([206, 202, 194])
                out[y, x] = c
                continue
            # rock: layered strata, darker toward the road, scrub along the top
            v = (y - top) / max(1, fy - top)
            band = strata[int((y - top) * 40 / max(1, mh) + x * 0.07) % 400]
            c = lerp(np.array([132, 120, 104]), np.array([86, 78, 70]), v * 0.7 + band * 0.3)
            if ((x * 5 + int(y * 1.7)) % 11) == 0:
                c = c * 0.8
            if y - top < max(2, mh * 0.05):
                c = np.array([62, 96, 60]) if (x + int(y)) % 3 else np.array([46, 74, 48])
            out[y, x] = c
    return out


def pixel_text(d, text, x, y, scale):
    import sys
    sys.path.insert(0, 'tools')
    from make_placeholder_art import FONT_5x7
    for i, ch in enumerate(text):
        if ch == ' ':
            continue
        for ry, row in enumerate(FONT_5x7[ch].split()):
            for rx, bit in enumerate(row):
                if bit == '1':
                    x0 = x + (i * 6 + rx) * scale
                    y0 = y + ry * scale
                    d.rectangle((x0, y0, x0 + scale - 1, y0 + scale - 1), fill=(240, 248, 240))


def label(img, text):
    im = Image.fromarray(img)
    d = ImageDraw.Draw(im)
    d.rectangle((0, 0, len(text) * 6 + 6, 10), fill=(10, 10, 12))
    d.text((3, 0), text, fill=(240, 255, 255))
    return np.asarray(im)


def mock_tunnel():
    day = base(10)
    clean = base(10, cars=False)
    road_dark = clean
    carmask = np.abs(day - clean).sum(2) > 0
    f1 = facade(tunnel(day, road_dark, mouth_z=2800), 2800)
    f1[carmask] = day[carmask]
    f2 = facade(tunnel(day, road_dark, mouth_z=760, camz=300), 760)
    f2[carmask] = day[carmask]
    f3 = tunnel(day, road_dark, exit_z=5200, camz=520, cars_from=(day, carmask))
    frames = [label(q5(f), t) for f, t in ((f1, 'APPROACH'), (f2, 'ENTERING'), (f3, 'INSIDE - EXIT AHEAD'))]
    sheet = np.concatenate(frames, 1)
    Image.fromarray(sheet).resize((sheet.shape[1] * 2, sheet.shape[0] * 2), Image.NEAREST).save('/tmp/mock_tunnel.png')


def mock_gantry():
    def frame(zg, kf):
        img = base(kf)
        clean = base(kf, cars=False)
        carmask = np.abs(img - clean).sum(2) > 0
        out = img.copy()
        k = ZNUM / zg
        # shadow band on the road just before the gantry (light from behind)
        for y in range(96, H):
            z = ZNUM / (y - Y0 + 0.5)
            if zg - 260 < z < zg - 120:
                hwp = 1.7 * KX * (y - Y0)
                x0, x1 = int(max(0, 128 - hwp)), int(min(W, 128 + hwp))
                out[y, x0:x1] = out[y, x0:x1] * 0.62
        # posts at X = +-1.6, beam from 1.9 to 2.15 camera heights
        px = 1.6 * KX * k
        gy = Y0 + k
        by0, by1 = Y0 - 2.15 * k, Y0 - 1.9 * k
        pw = max(1, 0.09 * KX * k)
        im = Image.fromarray(q5(out))
        d = ImageDraw.Draw(im)
        for sx in (-1, 1):
            x0 = 128 + sx * px
            d.ellipse((x0 - pw * 3, gy - pw * 0.8, x0 + pw * 3, gy + pw * 0.8), fill=(40, 44, 40))   # contact shadow
            d.rectangle((x0 - pw * 1.8, gy - pw * 1.2, x0 + pw * 1.8, gy), fill=(150, 150, 146))   # footing
            d.rectangle((x0 - pw, by0, x0 + pw, gy - pw), fill=(132, 136, 142))
            d.line((x0 + pw, by0, x0 + pw, gy - pw), fill=(78, 80, 88))
            d.line((x0 - pw, by0, x0 - pw, gy - pw), fill=(176, 180, 186))
        d.rectangle((128 - px - pw, by0, 128 + px + pw, by1), fill=(128, 132, 138))
        steps = max(4, int(px / 6))
        for i in range(-steps, steps):                    # truss
            xa = 128 + i * px / steps
            xb = 128 + (i + 1) * px / steps
            d.line((xa, by0, xb, by1), fill=(84, 88, 96))
        d.line((128 - px, by1, 128 + px, by1), fill=(70, 72, 80))
        # two green signs hung under the beam
        for sx, text in ((-1, 'EXIT 33'), (1, 'CITY 33')):
            cx = 128 + sx * 0.8 * KX * k
            sw, sh = 0.7 * KX * k, 0.55 * k
            box = (cx - sw, by1, cx + sw, by1 + 2 * sh)
            d.rectangle(box, fill=(0, 104, 64), outline=(230, 240, 232))
            scale = max(1, int(sh / 11))
            tw = len(text) * 6 * scale
            if tw < 2 * sw - 2:
                pixel_text(d, text, cx - tw / 2, by1 + sh - 3.5 * scale, scale)
            else:
                d.line((cx - sw * 0.6, by1 + sh, cx + sw * 0.6, by1 + sh), fill=(200, 230, 210))
        res = np.asarray(im).copy()
        res[carmask] = q5(img)[carmask]
        return res
    a = label(frame(3200, 10), 'GANTRY AHEAD')
    b = label(frame(1100, 10), 'PASSING UNDER')
    c = label(frame(1300, 36), 'AT NIGHT')
    sheet = np.concatenate([a, b, c], 1)
    Image.fromarray(sheet).resize((sheet.shape[1] * 2, sheet.shape[0] * 2), Image.NEAREST).save('/tmp/mock_gantry.png')


if __name__ == '__main__':
    mock_tunnel()
    mock_gantry()
