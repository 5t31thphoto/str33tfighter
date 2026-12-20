#!/usr/bin/env python3
"""Asset + table builder for Str33t Fighter.

Reads indexed PNGs from assets/, generates the procedural road, sky gradients,
day/night palettes and lookup tables, and writes:
  data/*.bin      binary blobs (tiles, maps, palettes, HDMA tables, car frames)
  data/gen.inc    constants and small ROM tables (ca65 syntax)
  data/banks.inc  bank-packed .incbin directives for the large blobs
Run from the repo root:  python3 tools/build_assets.py
"""
import os
import sys
import math
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import moves  # noqa: E402
from PIL import Image

sys.path.insert(0, os.path.dirname(__file__))
from snesgfx import bgr555, hexrgb, encode_tile, tiles_and_map, map_bytes_64x32, map_bytes_32x32  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..'))
ASSETS = os.path.join(ROOT, 'assets')
OUT = os.path.join(ROOT, 'data')
os.makedirs(OUT, exist_ok=True)
moves.write_moves(os.path.join(OUT, 'moves.inc'))
os.makedirs(OUT, exist_ok=True)

inc = []          # lines for gen.inc (tables)
consts = []       # lines for gen_const.inc (constants, included first)
blobs = []        # (label, filename, size) for banks.inc


def const(name, value):
    consts.append(f'{name} = {value}')


def table(label, kind, values, per_line=16):
    inc.append(f'{label}:')
    for i in range(0, len(values), per_line):
        inc.append(f'  {kind} ' + ', '.join(str(v) for v in values[i:i + per_line]))


def blob(label, name, data):
    path = os.path.join(OUT, name)
    with open(path, 'wb') as f:
        f.write(data)
    blobs.append((label, name, len(data)))
    const(f'{label}_SIZE', len(data))


def load_indexed(path):
    im = Image.open(path)
    assert im.mode == 'P', f'{path} must be an indexed (P mode) PNG'
    pal = im.getpalette()[:48]
    return np.array(im, dtype=np.uint8), [tuple(pal[i * 3:i * 3 + 3]) for i in range(16)]


# =============================================================================
# Screen / road geometry  (contract with src/*.s)
# =============================================================================
HORIZON = 96            # first road scanline
ROAD_LINES = 128        # scanlines 96..223
ZNUM = 32768            # z(s) = ZNUM / (s + 2)
ROAD_HW_NEAR = 152      # road half width numerator: hw(s) = 152*(s+2)/130
CAR_GROUND = 200        # screen y of car tyre contact (s = 104)
const('HORIZON', HORIZON)
const('ROAD_LINES', ROAD_LINES)
const('CAR_GROUND', CAR_GROUND)

ZTab = [round(ZNUM / (s + 2)) for s in range(ROAD_LINES)]
KTab = [round(((127 - s) / 127) ** 2 * 222) for s in range(ROAD_LINES)]
HWTab = [round(ROAD_HW_NEAR * (s + 2) / 130) for s in range(ROAD_LINES)]
SofZ = []
for i in range(256):
    z = i * 32
    if z == 0:
        SofZ.append(0xFE)
        continue
    s = ZNUM / z - 2
    SofZ.append(0xFE if s > 127 else max(0, int(round(s))))

# =============================================================================
# Road image: 512 x 128, palette A (band light) and B (band dark) share tiles
# idx: 1 grass, 3 rumble, 4 asphalt, 5 lane dash, 6 edge line
# =============================================================================
road = np.zeros((ROAD_LINES, 512), np.uint8)
for s in range(ROAD_LINES):
    hw = ROAD_HW_NEAR * (s + 2) / 130
    for x in range(512):
        u = abs(x + 0.5 - 256) / hw
        if u <= 0.94:
            c = 5 if (s >= 20 and abs(u - 1 / 3) < max(0.022, 0.55 / hw)) else 4
        elif u <= 1.0:
            c = 6
        elif u <= 1.12:
            c = 3
        elif u <= 1.19:
            c = 2
        else:
            c = 1
        road[s, x] = c
# Copy A (rows 0-15) uses BG palette 2, copy B (rows 16-31) BG palette 3.
road_tiles, road_map_a = tiles_and_map(road, 4, lambda ty, tx: 2)
road_map = road_map_a + [[(v & ~(7 << 10)) | (3 << 10) for v in row] for row in road_map_a]
blob('RoadTiles', 'road_tiles.bin', road_tiles)
blob('RoadMap', 'road_map.bin', map_bytes_64x32(road_map))

ROAD_PAL_A = {1: '4a8a34', 2: '8c8068', 3: 'c82820', 4: '5c5c66', 5: 'eceff0', 6: 'e4e6e8'}
ROAD_PAL_B = {1: '3e7a2c', 2: '7e735c', 3: 'eceff0', 4: '575761', 5: '575761', 6: 'e4e6e8'}

# =============================================================================
# Mountains (BG2): 512 x 64, map rows 0-7, tile 0 forced blank
# =============================================================================
# Zones: each has its own horizon (BG2 tiles + map, streamed in while the
# scenery is sunk behind a crest) and its own palette set (verge colours).
# Map layout: horizon -> rows 0-7 (screen lines 33-96, BG2VOFS -33 below the
# line-32 split), clouds -> rows 20-23 (lines 1-32, BG2VOFS 159 above it);
# rows 24-31 stay blank so the horizon can sink 64 lines without showing clouds.
ZONES = [('mountains.png', {1: '4a8a34', 2: '8c8068'}, {1: '3e7a2c', 2: '7e735c'}),
         ('zone_desert.png', {1: 'c8a464', 2: 'a08458'}, {1: 'b8945a', 2: '927850'}),
         ('zone_city.png', {1: '5a6068', 2: '8a8a90'}, {1: '50565e', 2: '7c7c84'})]
zone_pals = []
zone_chunks = []
zone_sizes = []
for zi, (png, ga, gb) in enumerate(ZONES):
    zimg, zpal = load_indexed(f'{ASSETS}/bg/{png}')
    assert zimg.shape == (96, 512), f'{png} must be 512x96 (32 rows of clouds, then 64 of horizon)'
    zt, zm = tiles_and_map(np.vstack([np.zeros((8, 512), np.uint8), zimg]), 4, lambda ty, tx: 4)
    blank_row = [zm[0][0]] * 64                    # stack row 0 is blank -> tile 0 blank
    zm = zm[5:13] + [blank_row] * 12 + zm[1:5] + [blank_row] * 8
    assert len(zt) // 32 <= 512, f'{png} uses {len(zt)//32} tiles (max 512)'
    sfx = '' if zi == 0 else str(zi)
    blob(f'MtnTiles{sfx}', f'mtn_tiles{sfx}.bin', zt)
    blob(f'MtnMap{sfx}', f'mtn_map{sfx}.bin', map_bytes_64x32(zm))
    zone_pals.append((zpal, ga, gb))
    zone_chunks.append((len(zt) + 1023) // 1024)
    zone_sizes.append(len(zt))
mtn_pal = zone_pals[0][0]
const('NZONES', len(ZONES))
MTN_GLOW = {7: 'ffd070'}       # city windows light up at night

# =============================================================================
# BG3 (2bpp): font, health bar, win pips, stars
# =============================================================================
FONT_CHARS = " 0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ!.-"
font_img, _ = load_indexed(f'{ASSETS}/bg/font.png')
bg3 = [np.zeros((8, 8), np.uint8)]                       # tile 0 blank
FONT_BASE = len(bg3)
for i in range(len(FONT_CHARS)):
    bg3.append(font_img[:, i * 8:i * 8 + 8])
BAR_BASE = len(bg3)                                       # 81 tiles: y px health, then r px damage trail
for y in range(9):
    for r in range(9):
        t = np.full((8, 8), 1, np.uint8)                  # 1 = dark (frame / empty)
        rr = min(r, 8 - y)
        t[1:7, :y] = 2                                    # 2 = health
        t[1:7, y:y + rr] = 3                              # 3 = damage trail
        t[0, :] = 1
        t[7, :] = 1
        bg3.append(t)
PIP_BASE = len(bg3)                                       # empty, full
for full in (0, 1):
    t = np.zeros((8, 8), np.uint8)
    for y in range(1, 7):
        for x in range(1, 7):
            if (x - 3.5) ** 2 + (y - 3.5) ** 2 <= 7.5:
                t[y, x] = 2 if full else 3
    bg3.append(t)
STAR_BASE = len(bg3)
rng = np.random.RandomState(7)
for k in range(4):
    t = np.zeros((8, 8), np.uint8)
    x, y = rng.randint(1, 7, 2)
    t[y, x] = 1 if k < 2 else 2
    if k == 0:
        t[y, x - 1] = t[y, x + 1] = t[y - 1, x] = t[y + 1, x] = 3
    bg3.append(t)
# Big chrome lettering (16x16 per character) for the fight calls: top tile row
# uses BG3 palette 4 (white / ice), bottom row palette 5 (teal / plum), both
# with a Mantis-green outline: the title wordmark in miniature.
from PIL import ImageFont, ImageDraw
BIG_CHARS = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789!.'
BIG_BASE = len(bg3)
_bf = ImageFont.truetype(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'assets', 'fonts', 'ArchivoBlack-Regular.ttf'), 52)
for ch in BIG_CHARS:
    im = Image.new('L', (96, 80), 0)                      # 4x, then area-downsample
    ImageDraw.Draw(im).text((16, 4), ch, font=_bf, fill=255)
    a4 = np.array(im, float) / 255
    ys, xs = np.where(a4 > 0.5)
    sub = a4[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
    hh = 52 if ch not in '.' else int(sub.shape[0] * 52 / 37)   # cap height 13 px
    ww = max(4, int(round(sub.shape[1] * hh / sub.shape[0])))
    ww = min(ww, 56)
    sub = np.array(Image.fromarray((sub * 255).astype(np.uint8)).resize((ww, min(hh, 52)), Image.LANCZOS), float) / 255
    pad = np.zeros((64, 64))
    x0 = (64 - sub.shape[1]) // 2
    pad[60 - sub.shape[0]:60, x0:x0 + sub.shape[1]] = sub
    g = pad.reshape(16, 4, 16, 4).mean((1, 3)) > 0.45
    out = np.zeros((16, 16), np.uint8)
    sh = np.roll(np.roll(g, 1, 0), 1, 1) & ~g             # Mantis-green drop shadow
    out[sh] = 1
    for y in range(16):
        out[y][g[y]] = 2 if (y % 8) < 4 else 3            # 4-step chrome sweep
    for ty in range(2):
        for tx in range(2):
            bg3.append(out[ty * 8:ty * 8 + 8, tx * 8:tx * 8 + 8])
bg3_bytes = b''.join(encode_tile(t, 2) for t in bg3)
assert len(bg3) <= 384, len(bg3)
blob('Bg3Tiles', 'bg3_tiles.bin', bg3_bytes)
const('BG3_FONT', FONT_BASE)
const('BG3_BAR', BAR_BASE)
const('BG3_PIP', PIP_BASE)

BG3_PRIO = 1 << 13
ATTR_TEXT = BG3_PRIO | (0 << 10)
ATTR_BAR = BG3_PRIO | (1 << 10)
ATTR_BARFLASH = BG3_PRIO | (3 << 10)                      # bar flashes white when hit
ATTR_STAR = (2 << 10)
const('ATTR_BAR', ATTR_BAR)
const('ATTR_BARFLASH', ATTR_BARFLASH)
const('ATTR_TEXT', ATTR_TEXT)

STAR_ROW0, STAR_ROWS = 3, 7                     # rows 3-9 (row 10 is big lettering)
stars = []
for r in range(STAR_ROWS):
    for c in range(32):
        v = 0
        if rng.rand() < 0.22:
            v = (STAR_BASE + rng.randint(0, 4)) | ATTR_STAR
        stars.append(v)
blob('StarRows', 'star_rows.bin', b''.join(bytes((v & 0xff, v >> 8)) for v in stars))
const('STAR_ROW0', STAR_ROW0)
const('STAR_ROWS_SIZE', STAR_ROWS * 64)


def text_row(msg):
    row = [0] * 32
    start = (32 - len(msg)) // 2
    for i, ch in enumerate(msg):
        if ch != ' ':
            row[start + i] = (FONT_BASE + FONT_CHARS.index(ch)) | ATTR_TEXT
    return row


MESSAGES = ['', 'STR33T FIGHTER', 'PRESS START', 'ROUND 1', 'ROUND 2', 'ROUND 3',
            'FIGHT!', 'K.O.', 'P1 WINS', 'P2 WINS', 'DOUBLE K.O.'] + \
           [f'{n} HIT COMBO' for n in range(2, 10)] + ['PRESS ANY BUTTON'] + moves.COMBO_NAMES + \
           ['PAUSED', 'SELECT TO CHANGE CARS']
inc.append('.segment "RODATA"')
for i, m in enumerate(MESSAGES):
    name = 'MSG_' + (m.replace(' ', '_').replace('!', '').replace('.', '') or 'BLANK')
    const(name, i)
msg_words = []
for m in MESSAGES:
    msg_words += text_row(m)
blob('MsgTable', 'msgtable.bin', b''.join((w & 0xFFFF).to_bytes(2, 'little') for w in msg_words))   # outside bank 0: read with f:
# big versions (rows 10 + 11) of the short fight calls
BIG_MSGS = ['ROUND 1', 'ROUND 2', 'ROUND 3', 'FIGHT!', 'K.O.', 'P1 WINS', 'P2 WINS', 'DOUBLE K.O.',
            'COUNTER!', 'DEMOLISH IT!', 'TOTALED!', 'PAUSED']
BIG_TOP = BG3_PRIO | (4 << 10)
BIG_BOT = BG3_PRIO | (5 << 10)
big_words, big_idx = [], []
for m in MESSAGES:
    if m not in BIG_MSGS:
        big_idx.append(0xFFFF)
        continue
    big_idx.append(len(big_words) * 2)
    top, bot = [0] * 32, [0] * 32
    start = 16 - len(m)
    for i, ch in enumerate(m):
        if ch == ' ':
            continue
        t = BIG_BASE + BIG_CHARS.index(ch) * 4
        c = start + i * 2
        top[c], top[c + 1] = t | BIG_TOP, (t + 1) | BIG_TOP
        bot[c], bot[c + 1] = (t + 2) | BIG_BOT, (t + 3) | BIG_BOT
    big_words += top + bot
table('BigMsgIdx', '.word', big_idx, 16)
blob('BigMsgTable', 'bigmsgtable.bin', b''.join((w & 0xFFFF).to_bytes(2, 'little') for w in big_words))   # outside bank 0: read with f:
# static HUD row 2: "P1" left, "P2" right
hud2 = [0] * 32
for i, ch in enumerate('P1'):
    hud2[1 + i] = (FONT_BASE + FONT_CHARS.index(ch)) | ATTR_TEXT
for i, ch in enumerate('P2'):
    hud2[29 + i] = (FONT_BASE + FONT_CHARS.index(ch)) | ATTR_TEXT
table('HudRow2Base', '.word', hud2, 16)

# =============================================================================
# OBJ VRAM image (16 KB): car slots + resident misc sprites
# =============================================================================
obj = np.zeros((32 * 8, 16 * 8), np.uint8)      # 512 tiles as a 128x256 pixel sheet


def place(img, trow, tcol):
    h, w = img.shape
    obj[trow * 8:trow * 8 + h, tcol * 8:tcol * 8 + w] = img


def tile_no(trow, tcol):
    return trow * 16 + tcol


misc_imgs = {}
misc_pal = None
for name in ('sun', 'moon', 'shadow_end', 'shadow_mid', 'spark_0', 'spark_1', 'spark_2', 'spark_3',
             'fireball_0', 'fireball_1', 'fireball_2', 'fireball_3', 'nitro_0', 'nitro_1', 'smoke_0', 'smoke_1',
             'pshadow'):
    misc_imgs[name], pal = load_indexed(f'{ASSETS}/sprites/{name}.png')
    misc_pal = misc_pal or pal

# Streamed slots (uploaded during the fight when needed): the sky slot holds the
# sun or the moon, each player's door slot holds the door pose in use, and the
# two billboard blocks hold the nearest billboard at its current size.
SLOTS = {'sun': (0, 12), 'p1door0': (8, 12), 'bbA': (12, 12),
         'shadow_end': (12, 0), 'shadow_mid': (12, 4), 'pshadow': (12, 10),
         'p2door0': (16, 12), 'bbB': (20, 12),
         'sign_32': (24, 12), 'bb_0': (4, 12), 'bb_0_1': (4, 14), 'bb_1_1': (6, 12), 'bb_2_1': (6, 14),
         'pole_1': (28, 12), 'pole_1h': (28, 14), 'pole_4': (30, 12), 'lamp_s': (30, 14),
         'lamp_l': (12, 8), 'sign_8': (14, 8), 'sign_16': (14, 10),
         'spark_0': (28, 0), 'spark_1': (28, 2), 'spark_2': (30, 0), 'spark_3': (30, 2),
         'fireball_0': (28, 4), 'fireball_1': (28, 6), 'fireball_2': (30, 4), 'fireball_3': (30, 6),
         'nitro_0': (28, 8), 'nitro_1': (28, 10), 'smoke_0': (30, 8), 'smoke_1': (30, 10)}
for name, img in misc_imgs.items():
    if name != 'moon':                   # moon shares the sky slot (streamed)
        place(img, *SLOTS[name])

# Roadside objects (tools/make_roadside.py): OBJ palette 5
RS = f'{ASSETS}/roadside'
rs_pal = None
for name in ('sign_32', 'bb_0', 'bb_0_1', 'bb_1_1', 'bb_2_1', 'pole_1', 'pole_4', 'lamp_s', 'lamp_l',
             'sign_8', 'sign_16'):
    img, rs_pal = load_indexed(f'{RS}/{name}.png')
    place(img, *SLOTS[name])
_p1, _ = load_indexed(f'{RS}/pole_1.png')
_p1h = _p1.copy()
_p1h[:8] = 0                             # short pole: bottom 8 rows only
place(_p1h, *SLOTS['pole_1h'])


def block_rows(img32):
    """32x32 indexed image -> 4 rows of 4 tiles (the layout of a big sprite)."""
    out = bytearray()
    for ty in range(4):
        for tx in range(4):
            out += encode_tile(img32[ty * 8:ty * 8 + 8, tx * 8:tx * 8 + 8], 4)
    return out


# Billboards at sizes 24/32/48/64 for the stream slot: (ad * 4 + cls - 2) * 1 KB,
# block A (left 32 px) then block B (right 32 px)
bb_stream = bytearray()
for ad in range(3):
    for cls in range(2, 6):
        img, _ = load_indexed(f'{RS}/bb_{ad}_{cls}.png')
        reg = np.zeros((32, 64), np.uint8)
        if img.shape[1] == 32:
            reg[:, 0:32] = img
        else:
            reg[:, :] = img
        bb_stream += block_rows(reg[:, 0:32]) + block_rows(reg[:, 32:64])
blob('BBTiles', 'bb_tiles.bin', bytes(bb_stream))
sky_obj = block_rows(misc_imgs['sun']) + block_rows(misc_imgs['moon'])
blob('SkyObjTiles', 'sky_obj_tiles.bin', bytes(sky_obj))

CAR_SLOT = [0, 256]
CAR_FRAMES = 14
CAR_NAMES = ['stingray', 'testarossa', 'countach', 'charger', 'delorean', 'porsche930']
CAR_TITLES = ['63 STINGRAY', 'TESTAROSSA', 'COUNTACH', '69 CHARGER', 'DELOREAN', '930 TURBO']
NCARS = len(CAR_NAMES)
car_meta = {'row': [], 'mask': []}
car_frame_blobs = []
door_bytes = bytearray()             # per car: 2 doors x 4 rows x 4 tiles
for c, name in enumerate(CAR_NAMES):
    for d in range(2):
        img, _ = load_indexed(f'{ASSETS}/cars/{name}/door_{d}.png')
        img = np.pad(img, ((0, 32 - img.shape[0]), (0, 32 - img.shape[1])))
        for ty in range(4):
            for tx in range(4):
                door_bytes += encode_tile(img[ty * 8:ty * 8 + 8, tx * 8:tx * 8 + 8], 4)
    for f in range(CAR_FRAMES):
        img, _ = load_indexed(f'{ASSETS}/cars/{name}/frame_{f:02d}.png')
        assert img.shape == (96, 96), f'{name} frame {f} must be 96x96'
        mask = 0
        first = 3
        for cr in range(3):
            for cc in range(3):
                if img[cr * 32:cr * 32 + 32, cc * 32:cc * 32 + 32].any():
                    mask |= 1 << (cr * 3 + cc)
                    first = min(first, cr)
        car_meta['row'].append(first * 4)
        car_meta['mask'].append(mask)
        data = b''.join(encode_tile(img[ty * 8:ty * 8 + 8, tx * 8:tx * 8 + 8], 4)
                        for ty in range(12) for tx in range(12))
        car_frame_blobs.append((f'Car{c}F{f}', f'car_{name}_{f:02d}.bin', data))

# car palettes: main + alt per car, parsed from assets/cars/palettes.txt
car_pal_lines = {}
for line in open(f'{ASSETS}/cars/palettes.txt'):
    parts = line.split()
    if parts:
        car_pal_lines[parts[0]] = [hexrgb(h) for h in parts[1:17]]
car_pals = []                        # index = car*2 + alt
for name in CAR_NAMES:
    car_pals.append(car_pal_lines[name])
    car_pals.append(car_pal_lines[name + '_alt'])

obj_bytes = bytearray()
for ty in range(32):
    for tx in range(16):
        obj_bytes += encode_tile(obj[ty * 8:ty * 8 + 8, tx * 8:tx * 8 + 8], 4)
blob('ObjVram', 'obj_vram.bin', bytes(obj_bytes))

const('CAR_FRAMES', CAR_FRAMES)
const('CAR_SLOT_P2', CAR_SLOT[1])
const('TILE_SUN', tile_no(*SLOTS['sun']))
const('TILE_MOON', tile_no(*SLOTS['sun']))
for _n in ('bbA', 'bbB', 'sign_32', 'bb_0', 'bb_0_1', 'bb_1_1', 'bb_2_1', 'pole_1', 'pole_1h', 'pole_4',
           'lamp_s', 'lamp_l', 'sign_8', 'sign_16'):
    const('TILE_' + _n.upper(), tile_no(*SLOTS[_n]))
# word addresses of the 4 tile rows of a 32x32 slot
def slot_rows(n):
    r0, c0 = SLOTS[n]
    return [0x6000 + ((r0 + ty) * 16 + c0) * 16 for ty in range(4)]
table('BBRowVram', '.word', slot_rows('bbA') + slot_rows('bbB'), 8)
table('SkyRowVram', '.word', slot_rows('sun'), 8)
const('TILE_DOOR_P1', tile_no(*SLOTS['p1door0']))
const('TILE_DOOR_P2', tile_no(*SLOTS['p2door0']))
const('NCARS', NCARS)
blob('DoorTiles', 'door_tiles.bin', bytes(door_bytes))
# door slots in OBJ VRAM (word addresses of each 4-tile row), per player: door0 rows, door1 rows
door_rows = slot_rows('p1door0') + slot_rows('p2door0')
table('DoorRowVram', '.word', door_rows, 8)
# car names for BG3 (left aligned, 12 tiles each) and their lengths
names = []
for t in CAR_TITLES:
    row = [(FONT_BASE + FONT_CHARS.index(ch)) | ATTR_TEXT if ch != ' ' else 0 for ch in t]
    names += row + [0] * (12 - len(row))
table('CarNameTiles', '.word', names, 12)
table('CarNameLen', '.word', [len(t) for t in CAR_TITLES])
const('TILE_SHADOW_END', tile_no(*SLOTS['shadow_end']))
const('TILE_PSHADOW', tile_no(*SLOTS['pshadow']))
const('TILE_SHADOW_MID', tile_no(*SLOTS['shadow_mid']))
const('TILE_SPARK', tile_no(*SLOTS['spark_0']))
table('SparkTiles', '.word', [tile_no(*SLOTS[f'spark_{k}']) for k in range(4)])
table('FireballTiles', '.word', [tile_no(*SLOTS[f'fireball_{k}']) for k in range(4)])
table('NitroTiles', '.word', [tile_no(*SLOTS[f'nitro_{k}']) for k in range(2)])
table('SmokeTiles', '.word', [tile_no(*SLOTS[f'smoke_{k}']) for k in range(2)])
table('CarFrameRow', '.byte', car_meta['row'])
table('CarFrameMask', '.word', car_meta['mask'])

# Roadside objects by road line s (sizes in screen px at that distance).
# hw(s) = road half width. Lamps stand just off the road edge, signs on the
# verge, billboards further out; every object has its pole(s) from the ground
# line up to height P, then a top piece (lamp head, sign board, billboard face).
def hw_of(s):
    return ROAD_HW_NEAR * (s + 2) / 130


BB_W = [8, 16, 24, 32, 48, 64]           # billboard face width per size class
BB_FACE_H = [4, 7, 10, 13, 20, 27]
SIGN_W = [6, 12, 26]
lamp_x, lamp_p, lamp_big, bb_x, bb_p, bb_cls, sign_x, sign_p, sign_cls = ([] for _ in range(9))
for s in range(ROAD_LINES):
    hw = hw_of(s)
    lamp_x.append(min(255, round(1.32 * hw)))
    lamp_p.append(min(255, max(4, round(1.05 * hw))))
    lamp_big.append(1 if s >= 50 else 0)
    bb_x.append(min(255, round(1.8 * hw)))
    bb_p.append(max(3, round(0.40 * hw)))
    fw = 0.62 * hw
    bb_cls.append(0xFF if fw < 5 else min(range(6), key=lambda c: abs(math.log(fw / BB_W[c]))))
    sign_x.append(min(255, round(1.15 * hw)))
    sign_p.append(max(3, round(0.32 * hw)))
    bw = 0.26 * hw
    sign_cls.append(0xFF if bw < 3.5 else min(range(3), key=lambda c: abs(math.log(bw / SIGN_W[c]))))
table('LampX', '.byte', lamp_x)
table('LampP', '.byte', lamp_p)
table('LampBig', '.byte', lamp_big)
table('BBX', '.byte', bb_x)
table('BBP', '.byte', bb_p)
table('BBCls', '.byte', bb_cls)
table('SignX', '.byte', sign_x)
table('SignP', '.byte', sign_p)
table('SignCls', '.byte', sign_cls)
table('BBLegDX', '.word', [0, 4, 7, 10, 15, 20])
# Roadside pattern, one entry per object as it appears on the horizon:
# 0 lamps (both sides), 1 billboard (ad and side alternate), 2 curve sign
# (outside of the coming curve; lamps when the road is straight)
ROADSIDE = [0, 0, 1, 0, 2, 0, 0, 1, 0, 0, 2, 0, 1, 0, 0, 2]
table('RoadsidePattern', '.byte', ROADSIDE)
const('ROADSIDE_LEN', len(ROADSIDE))

# =============================================================================
# Day / night: 64 keyframes of CGRAM (512 B each) + sky gradient HDMA tables
# =============================================================================
KF = 64
ANCHORS = [  # k, zenith, horizon, tint, night
    (0, '3b6fd0', 'a9d3f2', (1.00, 1.00, 1.00), 0.0),
    (8, '4568c0', 'd8d0b0', (1.00, 0.95, 0.85), 0.0),
    (14, '4a4f9a', 'f8a860', (1.00, 0.80, 0.62), 0.0),
    (19, '2e2a70', 'ff6a3a', (0.92, 0.62, 0.50), 0.15),
    (23, '181640', 'a03a5a', (0.55, 0.42, 0.60), 0.5),
    (28, '05050f', '161c3c', (0.26, 0.28, 0.45), 1.0),
    (44, '05050f', '161c3c', (0.26, 0.28, 0.45), 1.0),
    (49, '222a60', 'c87a7a', (0.55, 0.50, 0.62), 0.5),
    (53, '3a5aa8', 'f0b890', (0.85, 0.80, 0.80), 0.1),
    (58, '3b6fd0', 'b8daf0', (1.00, 1.00, 1.00), 0.0),
    (64, '3b6fd0', 'a9d3f2', (1.00, 1.00, 1.00), 0.0),
]


def lerp(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(len(a)))


def anchor_at(k):
    for i in range(len(ANCHORS) - 1):
        k0, z0, h0, t0, n0 = ANCHORS[i]
        k1, z1, h1, t1, n1 = ANCHORS[i + 1]
        if k0 <= k <= k1:
            t = (k - k0) / (k1 - k0)
            return (lerp(hexrgb(z0), hexrgb(z1), t), lerp(hexrgb(h0), hexrgb(h1), t),
                    lerp(t0, t1, t), n0 + (n1 - n0) * t)
    raise ValueError(k)


def shade(rgb, tint, night, glow=None):
    c = tuple(rgb[i] * tint[i] for i in range(3))
    if glow is not None:
        c = lerp(c, hexrgb(glow) if isinstance(glow, str) else glow, night)
    return c


CAR_GLOW = {13: 'c02018', 14: 'ff5030'}
MISC_EMISSIVE = {5, 6, 7, 8, 9, 10, 11, 12, 13}
DARK_SMOKE = {3: '58565a', 4: '38363a', 14: '201e22'}
HUD = {1: 'f0ffff', 2: '101014', 3: '00ff00', 5: '181820', 6: 'ffd020', 7: 'e03018',
       13: '181820', 14: 'ffffff', 15: 'ff8060',
       9: 'f0ffff', 10: '8090b0', 11: '404868',
       17: '00e020', 18: 'ffffff', 19: 'b8e8f0',             # big lettering, top half
       21: '00e020', 22: '00a8a0', 23: '6a1a70'}             # big lettering, bottom half

cgram_zone = [bytearray() for _ in ZONES]
sky_all = bytearray()
stars_on = []
SKY_STEP = 2
SKY_TABLE_SIZE = (HORIZON // SKY_STEP) * 5 + 1
for k in range(KF):
    zen, hor, tint, night = anchor_at(k)
    cg = [0] * 256
    for i, c in HUD.items():
        cg[i] = bgr555(hexrgb(c))
    for i, c in ROAD_PAL_A.items():
        cg[32 + i] = bgr555(shade(hexrgb(c), tint, night))
    for i, c in ROAD_PAL_B.items():
        cg[48 + i] = bgr555(shade(hexrgb(c), tint, night))
    for i in range(1, 16):
        cg[64 + i] = bgr555(shade(mtn_pal[i], tint, night, MTN_GLOW.get(i)))
    for i in range(1, 16):
        col = misc_pal[i] if i in MISC_EMISSIVE else shade(misc_pal[i], tint, night)
        cg[160 + i] = bgr555(col)
    for i in range(1, 16):
        cg[176 + i] = bgr555(hexrgb('f0ffff'))
    for i in range(1, 15):                     # OBJ palette 5: roadside (lamps glow at
        c = rs_pal[i]                          # night, billboards stay half lit)
        if i == 14:
            col = c
        elif i >= 6:
            col = shade(c, tuple(1 - (1 - t) * 0.55 for t in tint), 0)
        else:
            col = shade(c, tint, night)
        cg[208 + i] = bgr555(col)
    for i in range(1, 16):                     # OBJ palette 4: misc with dark smoke
        col = misc_pal[i] if i in MISC_EMISSIVE else shade(misc_pal[i], tint, night)
        col = DARK_SMOKE.get(i, col)
        if i in DARK_SMOKE:
            col = shade(hexrgb(DARK_SMOKE[i]), tint, night)
        cg[192 + i] = bgr555(col)
    cg[0] = bgr555(zen)
    for zi, (zpal, ga, gb) in enumerate(zone_pals):
        for i in range(1, 16):
            cg[64 + i] = bgr555(shade(zpal[i], tint, night, MTN_GLOW.get(i)))
        for i, c in ga.items():
            cg[32 + i] = bgr555(shade(hexrgb(c), tint, night))
        for i, c in gb.items():
            cg[48 + i] = bgr555(shade(hexrgb(c), tint, night))
        for v in cg:
            cgram_zone[zi] += bytes((v & 0xff, v >> 8))
    # sky gradient: CGRAM color 0 every 2 lines from line 0 to the horizon
    for i in range(HORIZON // SKY_STEP):
        t = (i * SKY_STEP / (HORIZON - 1)) ** 1.6
        v = bgr555(lerp(zen, hor, t))
        sky_all += bytes((SKY_STEP, 0, 0, v & 0xff, v >> 8))
    sky_all += b'\x00'
    stars_on.append(1 if night >= 0.6 else 0)
for zi in range(len(ZONES)):                 # 32 KB each: a whole bank, so the
    sfx = '' if zi == 0 else str(zi)         # keyframe offsets are the same in all
    blob(f'CgramKeys{sfx}', f'cgram_keys{sfx}.bin', bytes(cgram_zone[zi]))
# per-car tinted palettes, one set per damage level:
# CarKf<d>: ((car*2 + alt) * 64 + k) * 32 bytes


def damaged(pal, lvl):
    if lvl == 0:
        return pal
    out = list(pal)
    if lvl == 3:                                        # burnt out by a wreck
        ash = [(14, 12, 12), (22, 19, 18), (34, 28, 25), (48, 40, 34), (66, 54, 44)]
        for i in range(6, 11):
            out[i] = ash[i - 6]
        out[15] = (40, 30, 26)
        out[4], out[5] = (16, 14, 14), (60, 44, 30)     # glass gone, embers glow
        out[11], out[12] = (58, 52, 48), (90, 80, 72)
        out[13], out[14] = (40, 16, 8), (70, 26, 10)
        out[2], out[3] = (12, 10, 10), (24, 20, 18)
        return out
    dirt = (104, 90, 72)

    def wear(c, desat, dark, mix):
        g = 0.3 * c[0] + 0.59 * c[1] + 0.11 * c[2]
        c = tuple(c[i] + (g - c[i]) * desat for i in range(3))
        c = tuple(c[i] * dark for i in range(3))
        return tuple(c[i] + (dirt[i] - c[i]) * mix for i in range(3))
    k = (0.3, 0.9, 0.1) if lvl == 1 else (0.55, 0.74, 0.22)
    for i in range(6, 11):
        out[i] = wear(pal[i], *k)
    out[15] = wear(pal[15], k[0], k[1], k[2] * 0.5)
    for i in (11, 12):
        out[i] = wear(pal[i], 0.3 * lvl, 1 - 0.12 * lvl, 0.1 * lvl)
    if lvl == 2:
        out[4] = lerp(pal[4], (70, 74, 80), 0.5)       # glass clouded over
        out[5] = (206, 210, 214)                        # crazed cracks catching light
        out[14] = tuple(v * 0.55 for v in pal[14])      # a busted taillight
    else:
        out[5] = lerp(pal[5], (160, 160, 164), 0.35)
    return out


CarKfAddr, CarKfBank = [], []
for lvl in range(4):
    car_kf = bytearray()
    for pal in car_pals:
        dpal = damaged(pal, lvl)
        for k in range(KF):
            zen, hor, tint, night = anchor_at(k)
            car_kf += b'\0\0'
            for i in range(1, 16):
                v = bgr555(shade(dpal[i], tint, night, CAR_GLOW.get(i)))
                car_kf += bytes((v & 0xff, v >> 8))
    blob(f'CarKf{lvl}', f'car_kf{lvl}.bin', bytes(car_kf))
blob('SkyTables', 'sky_tables.bin', bytes(sky_all))
const('SKY_TABLE_SIZE', SKY_TABLE_SIZE)
table('KfStars', '.byte', stars_on)

# sun / moon height by (time >> 6), 256 entries; $FF = hidden
sun_y, moon_y = [], []
for i in range(256):
    k = i / 4
    ks = (k - 48) % 64
    e = math.sin(math.pi * ks / 36) if ks < 36 else -1
    sun_y.append(int(round(96 - e * 70)) if e > -0.05 else 0xFF)
    km = k - 20
    e = math.sin(math.pi * km / 28) if 0 <= km <= 28 else -1
    moon_y.append(int(round(96 - e * 62)) if e > -0.05 else 0xFF)
table('SunY', '.byte', sun_y)

# =============================================================================
# Headlights: each car throws a cone of light on the road ahead (color window
# per line via HDMA + additive fixed color, see src/world.s BuildBeams).
# =============================================================================
BEAM_S0, BEAM_S1 = 8, 46                 # road lines lit (far .. just below the car roofs)
const('BEAM_S0', BEAM_S0)
const('BEAM_S1', BEAM_S1)
CAR_S = CAR_GROUND - HORIZON            # road line under the cars (104)
table('BeamScale', '.word', [round(256 * (s + 2) / (CAR_S + 2)) for s in range(ROAD_LINES)])
table('BeamHW', '.word', [round(58 * (s + 2) / (CAR_S + 2)) + 3 for s in range(ROAD_LINES)])
# COLDATA per line (HDMA mode 2: R+G write, then B write), 8 intensity levels
LIGHT_LEVELS = 8
LIGHT_TABLE_SIZE = 3 + (1 + 128) + (1 + 128) + 1
light_all = bytearray()
for lvl in range(LIGHT_LEVELS):
    t = bytearray([HORIZON, 0xE0, 0xE0, 0xC0])
    for s in range(ROAD_LINES):
        if s == 64:
            t.append(0xC0)
        f = 0.0
        if BEAM_S0 <= s <= BEAM_S1:
            f = min(1.0, (s - BEAM_S0) / 30) ** 0.7
        i = round(lvl * 1.7 * f)                       # max ~12/31
        t += bytes((0x60 | min(31, i), 0x80 | min(31, round(i * 0.55))))
    t.append(0)
    assert len(t) == LIGHT_TABLE_SIZE
    light_all += t
const('LIGHT_TABLE_SIZE', LIGHT_TABLE_SIZE)
kf_light = [min(LIGHT_LEVELS - 1, round(anchor_at(k)[3] * (LIGHT_LEVELS - 1))) for k in range(KF)]
table('KfLight', '.byte', kf_light)
table('MoonY', '.byte', moon_y)

# =============================================================================
# Road tables
# =============================================================================
table('ZTab', '.word', ZTab)
# Band length per line (a single z bit): bands double in length with distance so
# no band is thinner than ~3 scanlines. Without this the mid-ground aliases into
# flickering horizontal stripes.
band_mask = []
for s_ in range(ROAD_LINES):
    dzds = ZNUM / (s_ + 2) ** 2
    L = 64
    while L < 3 * dzds and L < 0x8000:
        L *= 2
    band_mask.append(0 if s_ < 16 else L)   # far rows: one shade, no flicker
table('BandMask', '.word', band_mask)
table('KTab', '.word', KTab)
table('HWTab', '.word', HWTab)
table('SofZ', '.byte', SofZ)

# Barrel roll lift arc (pixels) over startup+active frames, see src/fighter.s
ROLL_FRAMES = 27
table('LiftTab', '.word', [round(36 * math.sin(math.pi * t / ROLL_FRAMES)) for t in range(ROLL_FRAMES + 1)])
# Jump arc (src/fighter.s JUMP_LEN = 32)
JUMP_LEN = 32
table('JumpLift', '.word', [round(46 * math.sin(math.pi * t / JUMP_LEN)) for t in range(JUMP_LEN + 1)])

# Curve script: (target curvature -127..127, frames)
CURVES = [(0, 180), (60, 240), (90, 120), (0, 160), (-70, 220), (-110, 140), (-30, 120),
          (0, 200), (40, 160), (-40, 160), (100, 200), (0, 180)]
table('CurveTarget', '.byte', [c & 0xff for c, _ in CURVES])
table('CurveLength', '.word', [n for _, n in CURVES])
const('CURVE_COUNT', len(CURVES))

# Hill script: (target hill -12..12, frames). hill > 0 = a crest ahead (the road
# drops away, horizon lower), hill < 0 = climbing (road rises, horizon higher).
HILLS = [(0, 260), (-10, 210), (-5, 150), (8, 170), (12, 110), (0, 230), (-12, 190),
         (4, 130), (10, 160), (0, 280), (-8, 200), (6, 140)]
table('HillTarget', '.byte', [h & 0xff for h, _ in HILLS])
table('HillLength', '.word', [n for _, n in HILLS])
const('HILL_COUNT', len(HILLS))

# Hill geometry. Screen line y (from the shifted horizon H = 96 + h down to 223)
# shows road line s(y) = (y - 96) - h * t^2, t = (223 - y) / (223 - H): near
# lines (cars) never move, the far road bends up or down. Tables are laid out
# like the road HDMA buffers ([count][2][$C0][64 words][$80|n][n words][0]) so
# RoadBuild reads them with the same offset it writes: HillX = s*2, HillD =
# BG1VOFS for copy A (s - y). HillY[h][s] = first screen line showing s.
HILL_MAX = 16
HILL_ROW = 296
const('HILL_MAX', HILL_MAX)
const('HILL_ROW', HILL_ROW)
hx_all, hd_all, hy_all = bytearray(), bytearray(), bytearray()
for h in range(-HILL_MAX, HILL_MAX + 1):
    H = 96 + h
    L = 224 - H
    X, D = bytearray(HILL_ROW), bytearray(HILL_ROW)
    sofy = []
    for j in range(L):
        y = H + j
        t = (223 - y) / (223 - H)
        sv = min(127, max(0, round((y - 96) - h * t * t)))
        sofy.append(sv)
        o = 4 + 2 * j + (1 if j >= 64 else 0)
        X[o:o + 2] = (sv * 2).to_bytes(2, 'little')
        D[o:o + 2] = ((sv - y) & 0x3FF).to_bytes(2, 'little')
    assert all(a <= b for a, b in zip(sofy, sofy[1:])), h
    assert 5 + 2 * L <= HILL_ROW
    hx_all += X
    hd_all += D
    for sv in range(ROAD_LINES):
        hy_all.append(next(H + j for j, v in enumerate(sofy) if v >= sv))
blob('HillTabs', 'hill_tabs.bin', bytes(hx_all + hd_all))
blob('HillY', 'hill_y.bin', bytes(hy_all))

# =============================================================================
# Title / select / VS screens (tools/make_screens.py output, committed)
# =============================================================================
SCR = f'{ASSETS}/screens'
for label, fn in (('TitleTiles', 'title_tiles.bin'), ('TitleMap', 'title_map.bin'), ('TitlePal', 'title_pal.bin'),
                  ('SelectTiles', 'select_tiles.bin'), ('SelectMap', 'select_map.bin'), ('SelectPal', 'select_pal.bin'),
                  ('MenuObj', 'menu_obj.bin')):
    blob(label, fn, open(f'{SCR}/{fn}', 'rb').read())
vs_all = open(f'{SCR}/vs_maps.bin', 'rb').read()
for a in range(NCARS):
    blob(f'VsMaps{a}', f'vs_maps_{a}.bin', vs_all[a * NCARS * 2048:(a + 1) * NCARS * 2048])

# =============================================================================
# Bank packing for big blobs (each blob must not cross a 32 KB LoROM bank)
# =============================================================================
blob('LightTables', 'light_tables.bin', bytes(light_all))
for label, name, data in car_frame_blobs:
    blob(label, name, data)

# Title sheen: per-frame HDMA tables for windows 1+2 (WH0-WH3) that cover only
# the wordmark's letters inside a slanted band sweeping left to right.
gm = Image.open(f'{ASSETS}/screens/title_glint_mask.png').convert('L')
GW, GH = gm.size
gpx = gm.load()
GLINT_LINES = max(y for y in range(GH) for x in range(GW) if gpx[x, y]) + 1
GLINT_BAND = 14
glint, glint_offs = bytearray(), []
for gx in range(-40, 300, 6):
    glint_offs.append(len(glint))
    rows = []
    for y in range(GLINT_LINES):
        l = gx - y // 2
        cols = [x for x in range(max(0, l), min(GW, l + GLINT_BAND)) if gpx[x, y]]
        runs = []
        for x in cols:
            if runs and runs[-1][1] == x - 1:
                runs[-1][1] = x
            else:
                runs.append([x, x])
        if len(runs) > 2:
            runs = [runs[0], [runs[1][0], runs[-1][1]]]
        w = [255, 0, 255, 0]
        for i, (a, b) in enumerate(runs):
            w[i * 2:i * 2 + 2] = [a, b]
        rows.append(w)
    glint.append(0x80 | GLINT_LINES)
    for w in rows:
        glint += bytes(w)
    glint += bytes([1, 255, 0, 255, 0, 0])
GLINT_EMPTY = len(glint)
glint += bytes([1, 255, 0, 255, 0, 0])
assert GLINT_LINES < 128
blob('GlintTables', 'glint_tables.bin', bytes(glint))
const('GLINT_STEPS', len(glint_offs))

BANK_SIZE = 0x8000
FIRST_BANK, LAST_BANK = 1, 30          # bank 31 holds the SPC700 program
banks = {b: 0 for b in range(FIRST_BANK, LAST_BANK + 1)}
placement = {}
for label, name, size in sorted(blobs, key=lambda b: -b[2]):
    for b in banks:
        if banks[b] + size <= BANK_SIZE:
            placement[label] = b
            banks[b] += size
            break
    else:
        raise SystemExit(f'out of ROM banks placing {label}')
lines = ['; generated by tools/build_assets.py - do not edit']
for b in range(FIRST_BANK, LAST_BANK + 1):
    items = [(l, n, s) for l, n, s in blobs if placement.get(l) == b]
    if not items:
        continue
    lines.append(f'.segment "ROM{b}"')
    for label, name, size in items:
        lines.append(f'{label}: .incbin "data/{name}"')
with open(os.path.join(OUT, 'banks.inc'), 'w') as f:
    f.write('\n'.join(lines) + '\n')

# car frame pointer tables (index = car*CAR_FRAMES + frame)
inc.append('.segment "RODATA"')
labels = [l for l, _, _ in car_frame_blobs]
table('CarFrameAddr', '.word', [f'.loword({l})' for l in labels], 8)
table('CarFrameBank', '.byte', [f'^{l}' for l in labels], 8)
table('CarKfAddr', '.word', [f'.loword(CarKf{d})' for d in range(4)])
table('CarKfBank', '.word', [f'^CarKf{d}' for d in range(4)])
table('VsMapAddr', '.word', [f'.loword(VsMaps{a})' for a in range(NCARS)], 8)
table('VsMapBank', '.word', [f'^VsMaps{a}' for a in range(NCARS)], 8)
table('SkyPtr', '.word', [f'.loword(SkyTables + {k * SKY_TABLE_SIZE})' for k in range(KF)], 8)
table('CgramPtr', '.word', [f'.loword(CgramKeys + {k * 512})' for k in range(KF)], 8)
table('GlintPtr', '.word', [f'.loword(GlintTables + {o})' for o in glint_offs + [GLINT_EMPTY]], 8)
table('ZoneCgBank', '.word', ['^CgramKeys', '^CgramKeys1', '^CgramKeys2'])
table('ZoneTileAddr', '.word', ['.loword(MtnTiles)', '.loword(MtnTiles1)', '.loword(MtnTiles2)'])
table('ZoneTileBank', '.word', ['^MtnTiles', '^MtnTiles1', '^MtnTiles2'])
table('ZoneMapAddr', '.word', ['.loword(MtnMap)', '.loword(MtnMap1)', '.loword(MtnMap2)'])
table('ZoneMapBank', '.word', ['^MtnMap', '^MtnMap1', '^MtnMap2'])
table('ZoneTileChunks', '.word', zone_chunks)
table('ZoneTileSize', '.word', zone_sizes)
table('LightPtr', '.word', [f'.loword(LightTables + {k * LIGHT_TABLE_SIZE})' for k in range(LIGHT_LEVELS)], 8)

with open(os.path.join(OUT, 'gen_const.inc'), 'w') as f:
    f.write('; generated by tools/build_assets.py - do not edit\n')
    f.write('\n'.join(consts) + '\n')
with open(os.path.join(OUT, 'gen.inc'), 'w') as f:
    f.write('; generated by tools/build_assets.py - do not edit\n')
    f.write('\n'.join(inc) + '\n')

used = sum(banks.values())
print(f'road tiles {len(road_tiles)//32}, zone tile chunks {zone_chunks}, bg3 tiles {len(bg3)}')
print(f'blobs {len(blobs)}, ROM data {used/1024:.1f} KB in banks', {b: f'{v/1024:.1f}K' for b, v in banks.items() if v})
