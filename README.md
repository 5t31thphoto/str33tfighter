# STR33T FIGHTER

A two-player SNES fighting game that looks like a racing game. Two cars run side by side down an endless road, seen from behind. The race runs on its own, like a Smash Bros stage, and the players only fight.

Written in 65816 assembly with [libSFX](https://github.com/Optiroc/libSFX) (ca65). It builds a real LoROM `.sfc`: 4 Mbit, FastROM, no enhancement chips. That runs in emulators and on flash carts like the FXPak Pro or EverDrive.

## Build

**GitHub Actions:** every push builds the ROM. Download it from the run's *Artifacts* (`str33tfighter-<sha>`). If you push a tag like `v0.1`, the `.sfc` is attached to a GitHub release.

**Locally (Linux/macOS/WSL):**
```sh
pip install pillow numpy
./tools/setup_libsfx.sh      # clones + builds pinned libSFX/ca65 into ./libSFX (once)
make                          # -> str33tfighter.sfc (+ .cpu.sym for the debugger)
```
`make` regenerates `data/` from `assets/` whenever a PNG or tool script changes.

**Run:** Mesen 2 / MesenCE is recommended because its debugger loads `str33tfighter.cpu.sym`. bsnes and snes9x also work.

## Controls (both pads)

| Input | Action |
|---|---|
| Left / Right | Move sideways |
| Hold away from the opponent | Block (brake lights) |
| Y | **Door Slap**: fast and short range |
| B | **Body Check**: lunging side ram |
| A | **Barrel Roll Chop**: car rolls into the air, big damage, long recovery |
| Start | Start a match (best of 3) |
| Select (hold) | Fast-forward the day/night cycle |

## How it works

**Frame loop.** During active display, the main loop does: input → game state → world (time, curves, posts) → road tables → upload scheduling → OAM → HUD. Then it raises `nmi_ready`. In vblank, `VBL` sends OAM, the HDMA table pointers, the BG2 scroll, and **one** large transfer. If the main loop runs late, vblank does nothing and the previous frame repeats cleanly.

**Screen (Mode 1).**
| Layer | Use |
|---|---|
| BG1 | Road: 512×128 image, two copies (light/dark band palettes) sharing 80 tiles |
| BG2 | Horizon scenery, scrolls against the curve |
| BG3 | HUD/text (priority tiles on top) and stars at night |
| OBJ | Cars (3×3 grid of 32×32), doors, posts, sun/moon, sparks |

**HDMA.**
| Ch | Target | Purpose |
|---|---|---|
| 0 | `TM` | BG1 only below the horizon (line 96) |
| 1 | `BG1HOFS` | Per-line curve: `128 - curve*K[s]>>8` (PPU multiplier) |
| 2 | `BG1VOFS` | Per-line band: picks road copy A or B from `(Z[s]+camz) & 64` |
| 3 | `CGADD/CGDATA` | Sky gradient into color 0, every 2 lines |

Channels 1 and 2 are double-buffered in WRAM and rebuilt every frame. DMA uses channels 6 (ours) and 7 (libSFX).

**Vblank upload scheduler** (`ScheduleUpload`): one transfer per frame, in this priority order: palette keyframe (512 B) > stars on/off > HUD rows > car frame (up to 4.6 KB, the two cars take turns). Car frames are streamed into a fixed VRAM slot per player, one 12-tile row per DMA. The OAM builder always uses the frame that will be in VRAM after this vblank, so tiles and layout never mismatch.

**Day/night.** There are 64 precomputed keyframes, each a full CGRAM set plus a sky gradient table. Colors are tinted by time of day. Emissive slots (taillights, city windows, sun, sparks) blend toward a glow color instead of darkening. A full cycle takes about 4.5 minutes.

**VRAM map.** See `src/defs.i`. **ROM banks** are packed automatically by `tools/build_assets.py`, so no DMA or HDMA source crosses a 32 KB bank.

## Replacing the art

Everything in `assets/` is placeholder art made by `tools/make_placeholder_art.py`. Replace any PNG with your own render at the **same size, as an indexed (P-mode) PNG with index 0 transparent**, then run `make`.

| File | Size | Notes |
|---|---|---|
| `cars/p1/frame_00..10.png`, `cars/p2/...` | 96×96 | Rear view, tyres touching y≈87. The palette is read from the PNG. |
| `cars/p*/door_0.png`, `door_1.png` | 32×32 | Door half open / fully open, hinge on the left edge (the car's right side) |
| `sprites/*.png` | 32×32 / 16×16 | Sun, moon, posts (by distance), roll shadow, hit sparks (misc palette) |
| `bg/mountains.png` | 512×64 | ≤15 colors, must tile horizontally, ≤256 unique 8×8 tiles |
| `bg/font.png` | 8 px tall | 2bpp: 1 = glyph, 2 = shadow. Character order is in `build_assets.py` |

**Car frame order** (matches `FR_*` in `src/defs.i`): 0 idle, 1 brake/block, 2 hit, 3 swerve lean, 4–10 barrel roll at 45° steps, clockwise seen from behind. The game mirrors frames when a car faces left.

**Car palette slots**: 1 outline, 2–3 tyres, 4–5 glass, 6–10 body ramp, 11–12 chrome, **13–14 taillights (emissive)**, 15 accent. P1 is Deep Lagoon with a plum stripe; P2 is Obsidian Plum with a teal stripe.

**Blender workflow:** render a turntable or roll sequence at 96×96 with an orthographic or long-lens camera behind the car. Quantize to 15 colors in the slot order above (for example with Aseprite, or a small PIL script). Save as indexed PNG.

**Preview without an emulator:**
```sh
python3 tools/preview_frame.py --kf 18 --curve -90 --p1 3 --p2 1 --text "FIGHT!" --out preview.png
```
This decodes the built `data/` exactly as the ROM uses it: tiles, maps, palettes, HDMA tables and sprites.

## Layout

```
src/main.s      boot, PPU/HDMA setup, frame loop, vblank + upload scheduler
src/world.s     time of day, curve script, speed, posts, per-line road tables
src/oam.s       sprite list: cars (metasprites + doors), shadows, posts, sun/moon, sparks
src/fighter.s   match/round flow, player state machine, moves, hit/block, push boxes
src/hud.s       health bars, win pips
src/data.s      generated tables + bank-packed blobs + small static tables
src/defs.i      constants: VRAM map, tuning, states
tools/          asset builder, placeholder art, preview renderer, libSFX setup
```

Move tuning (startup, active and recovery frames, damage, reach, dash, stun, knockback) is in the table at the top of `src/fighter.s`. The road curve script and the day/night color anchors are in `tools/build_assets.py`.
