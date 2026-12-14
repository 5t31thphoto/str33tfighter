"""Small SNES graphics helpers: color conversion, planar tile encoding, tilemap dedupe."""
import numpy as np


def bgr555(rgb):
    r, g, b = (max(0, min(255, int(round(v)))) for v in rgb[:3])
    return ((b >> 3) << 10) | ((g >> 3) << 5) | (r >> 3)


def hexrgb(s):
    s = s.lstrip('#')
    return tuple(int(s[i:i + 2], 16) for i in (0, 2, 4))


def encode_tile(tile, bpp):
    """tile: 8x8 array of palette indices -> planar SNES tile bytes."""
    out = bytearray(8 * bpp)
    for y in range(8):
        for plane in range(bpp):
            byte = 0
            for x in range(8):
                if (int(tile[y][x]) >> plane) & 1:
                    byte |= 0x80 >> x
            # planes are stored in pairs: (0,1) rows 0-7, then (2,3) rows 0-7, ...
            pair, sub = divmod(plane, 2)
            out[pair * 16 + y * 2 + sub] = byte
    return bytes(out)


def tiles_and_map(img, bpp, palette_of_tile, tile_base=0, dedupe=True, flip=True, prio=None):
    """img: 2D array of indices (h,w multiple of 8).
    palette_of_tile: function (ty, tx) -> palette number.
    Returns (tile_bytes, map_words as 2D list)."""
    h, w = img.shape
    tiles = []
    lookup = {}
    tmap = [[0] * (w // 8) for _ in range(h // 8)]
    for ty in range(h // 8):
        for tx in range(w // 8):
            t = img[ty * 8:ty * 8 + 8, tx * 8:tx * 8 + 8]
            entry = None
            if dedupe:
                variants = [(t, 0, 0)]
                if flip:
                    variants += [(t[:, ::-1], 1, 0), (t[::-1, :], 0, 1), (t[::-1, ::-1], 1, 1)]
                for v, hf, vf in variants:
                    key = v.tobytes()
                    if key in lookup:
                        entry = (lookup[key], hf, vf)
                        break
            if entry is None:
                idx = len(tiles)
                tiles.append(encode_tile(t, bpp))
                lookup[t.tobytes()] = idx
                entry = (idx, 0, 0)
            idx, hf, vf = entry
            pal = palette_of_tile(ty, tx)
            p = prio(ty, tx) if prio else 0
            tmap[ty][tx] = ((idx + tile_base) & 0x3ff) | (pal << 10) | (p << 13) | (hf << 14) | (vf << 15)
    return b''.join(tiles), tmap


def map_bytes_64x32(tmap):
    """Tilemap (rows x 64 cols) -> SNES 64x32 layout: two 32x32 screens side by side."""
    rows = len(tmap)
    out = bytearray()
    for screen in range(2):
        for y in range(32):
            for x in range(32):
                v = tmap[y][screen * 32 + x] if y < rows else 0
                out += bytes((v & 0xff, v >> 8))
    return bytes(out)


def map_bytes_32x32(tmap):
    out = bytearray()
    for y in range(32):
        for x in range(32):
            v = tmap[y][x] if y < len(tmap) and x < len(tmap[y]) else 0
            out += bytes((v & 0xff, v >> 8))
    return bytes(out)


def to_indexed(path_or_img, palette_rgb):
    """Map an RGBA image onto a fixed palette (index 0 = transparent). Exact or nearest match."""
    from PIL import Image
    im = path_or_img if hasattr(path_or_img, 'convert') else Image.open(path_or_img)
    if im.mode == 'P':
        return np.array(im, dtype=np.uint8)
    a = np.array(im.convert('RGBA'), dtype=np.int32)
    pal = np.array([c[:3] for c in palette_rgb], dtype=np.int32)
    rgb = a[..., :3]
    d = ((rgb[..., None, :] - pal[None, None, 1:, :]) ** 2).sum(-1)
    idx = d.argmin(-1) + 1
    idx[a[..., 3] < 128] = 0
    return idx.astype(np.uint8)
