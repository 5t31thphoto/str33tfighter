# STR33T FIGHTER

A two-player SNES fighting game that looks like a racing game. Two cars run side by side down an endless road, seen from behind. The race runs on its own, like a Smash Bros stage, and the players only fight.

Written in 65816 assembly with [libSFX](https://github.com/Optiroc/libSFX) (ca65). It builds a real LoROM `.sfc`: 8 Mbit, FastROM, no enhancement chips. That runs in emulators and on flash carts like the FXPak Pro or EverDrive.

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

## Flow

Title screen → **car select** (both players pick from a 3×2 grid at the same time: d-pad moves, any face button or Start locks in) → **VS** screen → best-of-3 fight → back to car select, like the arcade. If both players pick the same car, P2 gets that car's alternate paint. A slot nobody picks is driven by the CPU in a different car every match, so a solo player works through the whole garage. **Start** pauses a round; **Select** while paused goes back to car select.

**CPU players:** the select screen counts down from 10. Anyone who hasn't locked in by zero gets their default car (P1 Stingray, P2 Testarossa) driven by the CPU (`src/bot.s`). So one person can play alone from either pad, and with nobody there two CPUs fight, back to select, and so on. After the match a human winner presses any button to go back to select; a CPU winner moves on by itself after a couple of seconds.

**Damage:** as a car's health drops its paint gets dirtier and duller, the chrome loses its shine, and light smoke billows off the deck. Badly damaged, the glass is cracked, a taillight is out, thick dark smoke pours off it and sparks fly off the rear corners.

**Cars:** '63 Stingray (Deep Lagoon, plum accent), Testarossa (Obsidian Plum, teal accent), Countach, '69 Charger, DeLorean, 930 Turbo.

## Controls (both pads)

**Ground**
| Input | Move |
|---|---|
| A | Jump |
| Y | Door Slap (light) |
| B | Handbrake Whip: yank the handbrake and swing the tail into the opponent |
| X | Exhaust Blast (projectile, one per car on screen) |
| L / R toward the opponent | Brake-Check Throw if touching (unblockable), otherwise Nitro Ram (fast lunge with exhaust flames) |
| L / R away from the opponent | Nitro dash that way (it hits anything there) |
| Hold away from the opponent | Block |

**Air** (one air move per jump; hold Left/Right to drift)
| Input | Move |
|---|---|
| L / R | Barrel Roll left / right: dodge one way, hit the other |
| Y | Air Door Chop |
| B | Dive Slam (shockwave on landing) |
| X | Air Blast (angles down to the road) |

**Two kinds of special technique, kept separate:**
- **Motion specials** (Mortal Kombat style): two d-pad taps relative to facing, then a button, within a few frames. Every car has five of its own; ↓ ↑ + Y Hydro Slam is shared.
- **Chain combos** (Street Fighter / Killer Instinct style): a button sequence. The first press is the normal (Y, B or R). Each next press, made while the last hit is landing, cancels straight into the next chain hit. The opponent never leaves hitstun, so a chain entered in rhythm can't be blocked or broken. Presses are buffered two deep. The hit that completes a chain lands like a finisher, and the chain's name flashes up. Chains never use a special's input.

| Car | Motion specials | Chain combos |
|---|---|---|
| '63 Stingray | → → + B Big Block Charge<br>← ← + Y Split-Window Slam (3 hits)<br>↓ ↓ + X Side-Pipe Shotgun<br>↓ → + Y Sting Back (counter stance)<br>→ ← + B Fuel-Injected Flip (launcher) | Y Y B Stinger<br>Y B X B Split Decision<br>B Y Y X R Side Pipe Symphony |
| Testarossa | → → + B Flat-12 Tornado (2 hits)<br>← → + Y Strake Razor (2 hits)<br>↓ ↓ + X Rosso Inferno (beats projectiles)<br>↓ → + B Prancing Leap (crosses over)<br>← ← + X Rosso Rush (3 hits) | B B Y Flat Twelve<br>Y X Y R Prancing Horse<br>R Y B Y X Maranello Mauler |
| Countach | → → + B Wedge Rush (2 hits)<br>← → + Y Scissor Guillotine (3 hits)<br>↓ ↓ + X Toro Flame<br>↓ → + B Bull Lift (launcher)<br>← ↓ + Y V12 Howl (unblockable) | Y Y Y Wedge Work<br>B Y X R Scissor Lift<br>Y B Y B R Raging Bull |
| '69 Charger | → → + B Hemi Ram<br>← ← + Y Burnout (4 hits)<br>↓ ↓ + X Ramp Jump<br>↓ ← + Y Bulldog Counter (counter stance)<br>↓ → + X Blower Bomb (beats projectiles) | B Y B Hemi Hook<br>Y Y X R Burnout Blitz<br>R B Y X B Big Block Beatdown |
| DeLorean | → → + B 88 MPH (reappears behind)<br>← ← + Y Gullwing Slam (2 hits)<br>↓ ↓ + X Plutonium Bolt<br>↓ → + X 1.21 Gigawatts (unblockable)<br>→ ← + B Gullwing Glide (crosses over) | Y B B Gullwing Grind<br>B X Y R Flux Capacitor<br>Y Y B X R Time Circuit |
| 930 Turbo | → → + B Turbo Lag<br>← → + Y Whale Tail (2 hits)<br>↓ ↓ + X Wastegate (beats projectiles)<br>↓ → + B Lift-Off Oversteer (launcher)<br>← ← + X Flat-Six Flurry (4 hits) | Y B Y Whale Slap<br>B B X R Flat Six Fury<br>R Y Y B X Widowmaker |

New mechanics in the specials: **counter stances** (a melee hit during the stance is turned straight back), **launchers** (send the opponent up so a chain can juggle them), **unblockable** moves, and **cross-ups** that sail over the opponent. Every hit has a freeze on impact that scales with its weight, and the car that's hit rattles. Heavy hits throw a three-spark burst; knockdowns bounce once.

**Wrecks** (our fatalities): win the deciding round and the loser is left dazed and smoking while **DEMOLISH IT!** flashes. You have five seconds to enter your car's wreck (two taps relative to facing + a button, from any distance). A plain hit just knocks the wreck away, and if time runs out it rolls off. A CPU winner always goes for it. Afterwards: **TOTALED!**

| Car | Input | Range | Wreck |
|---|---|---|---|
| '63 Stingray | ↓, → + B | any | Side Pipe Inferno: backs up, revs and nitro-rams the wreck into a rolling, exploding fireball |
| Testarossa | ↓, → + Y | any | Flat Twelve Furnace: spins into the wreck like a grinder until it burns and blows |
| Countach | ←, → + B | any | Sky High Stampede: gores the wreck so high it leaves the screen, then it comes down in flames |
| '69 Charger | ←, → + X | any | Hood Hop Crush: hops onto the roof, crushes it flat, and the blast throws it clear |
| DeLorean | →, → + B | any | Outatime: hits 88 MPH: three lightning strikes and the wreck is gone, leaving two fire trails |
| 930 Turbo | ↓, ← + X | any | Oversteer Oblivion: whips the tail out, sends the wreck cartwheeling off the road; boom, off camera |

Wrecks are short scripts in `src/fatality.s`: moves, launches with gravity, barrel rolls, roof landings, burnt-out paint, vanishing, explosions, flung door panels, lightning, fire trails, screen flash and shake.

Hits that land while the opponent is still reeling count toward the **N HIT COMBO** counter. The full move data, specials and chains live in `tools/moves.py`. It generates `data/moves.inc` for the engine and the move lists for these docs.

**Other:** cars can jump over each other and switch sides. Ground attacks pass under a car that's airborne. Throws beat block, and jumping beats throws and projectiles.

Hold Select during a fight to fast-forward the day/night cycle.

The move tables at the top of `src/fighter.s` hold frame data for every move: startup, active, recovery, damage, reach, dash, stun, knockback, hits, cancels and projectile settings. `tools/moves.py` holds every move (one line each), each car's specials and chains. Adding a special or a chain takes one line there.

## Sound

The SPC700 runs a custom driver (`Audio/Driver.s700`) that composes a synthwave/lofi track live, so it never repeats exactly:
- **Song form:** 8-bar sections (intro, groove, half-time, drive, break) that switch layers on and off. Each section draws a new A-minor chord progression and a new saw-lead riff. The riff mutates one note per bar, and the key moves after each full cycle.
- **Intensity** (APU port 2) follows the lower health bar. As it drops, the tempo goes from about 99 to 142 BPM, and the kick, bass and hats are forced in. At the lowest health the DRIVE layer takes over: 16th-note octave bass, offbeat saw stabs, four on the floor, snare rolls and turbo blow-offs.
- **Diegetic hits:** car sounds stand in for drums now and then: a door slam on the backbeat, a body-slam thud for the kick, a tyre chirp for a hat, a whoosh into the next section.
- **Engine:** a looped engine drone (APU port 3 = rev). It idles under the fight, revs on dashes and roars with nitro.
- The echo unit adds a soft low-pass FIR.

Voice 7 plays sound effects. The game queues them with `PlaySfx`, which writes the id to APU port 0 and a new sequence number to port 1. The instruments and effects are synthesized and BRR-encoded by `tools/make_audio.py` (outputs are committed).

## How it works

**Scenes.** `scene` picks the per-frame routine (title, select, VS, fight). Changing scene goes through an `Enter*` routine: force blank, stop HDMA, load that screen's VRAM/CGRAM, set up the PPU, display on at the next vblank. The menu screens are one full-screen BG1 image each (≤1024 tiles, 7 palettes × 15 colors, chosen per tile) made by `tools/make_screens.py`, with BG3 text on top. The VS screen is a precomputed map per car pairing (36 × 2 KB) that reuses the select screen's tiles, with P2's portrait mirrored by tile flips.

**Per-car data.** Each player has `p_car`; frame blobs are indexed `car*13 + frame`. Palettes come from `CarKf`: every car's main and alternate paint pre-tinted for all 64 times of day, uploaded to OBJ palettes 0/1 right after each keyframe. The car's door sprites are copied into the player's slots when the fight starts.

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
| 4 | `WH0-WH3` | Headlight cones: one color window per car, narrowing with perspective |
| 5 | `COLDATA` | Headlight intensity per line, fading with distance. The level comes from the time of day |

At night, color math adds the fixed color to BG1 inside either window. That lights the road ahead of each car and turns off while a car is airborne.

Channels 1 and 2 are double-buffered in WRAM and rebuilt every frame. DMA uses channels 6 (ours) and 7 (libSFX).

**Vblank upload scheduler** (`ScheduleUpload`): one transfer per frame, in this priority order: palette keyframe (512 B) > stars on/off > HUD rows > car frame (up to 4.6 KB, the two cars take turns). Car frames are streamed into a fixed VRAM slot per player, one 12-tile row per DMA. The OAM builder always uses the frame that will be in VRAM after this vblank, so tiles and layout never mismatch.

**Day/night.** There are 64 precomputed keyframes, each a full CGRAM set plus a sky gradient table. Colors are tinted by time of day. Emissive slots (taillights, city windows, sun, sparks) blend toward a glow color instead of darkening. A full cycle takes about 4.5 minutes.

**VRAM map.** See `src/defs.i`. **ROM banks** are packed automatically by `tools/build_assets.py`, so no DMA or HDMA source crosses a 32 KB bank.

## Replacing the art

Everything in `assets/` is placeholder art. The cars are pre-rendered by `tools/render_cars.py`, which drives a small C SDF raymarcher (`tools/carrender/`) with paint, chrome, glass, rubber and lamp materials and quantizes into the palette slots with ordered dithering. The rest comes from `tools/make_placeholder_art.py`. Replace any PNG with your own render at the **same size, as an indexed (P-mode) PNG with index 0 transparent**, then run `make`.

| File | Size | Notes |
|---|---|---|
| `cars/<car>/frame_00..12.png` | 96×96 | Rear view, tyres touching y≈87 |
| `cars/<car>/door_0.png`, `door_1.png` | 32×32 | Door half open / fully open, hinge on the left edge (the car's right side) |
| `cars/<car>/portrait.png`, `hero_l/r.png` | 64×48, 184×112 | Select-screen portrait, title-screen art |
| `cars/palettes.txt` | | Main and alt palette per car (written by `render_cars.py`) |
| `screens/*` | | Title/select/VS screens, built by `tools/make_screens.py` (wordmark, skyline, lightning, quantizer) |
| `sprites/*.png` | 32×32 / 16×16 | Sun, moon, posts (by distance), roll shadow, hit sparks (misc palette) |
| `bg/mountains.png` | 512×64 | ≤15 colors, must tile horizontally, ≤256 unique 8×8 tiles |
| `bg/font.png` | 8 px tall | 2bpp: 1 = glyph, 2 = shadow. Character order is in `build_assets.py` |

**Car frame order** (matches `FR_*` in `src/defs.i`): 0 idle, 1 brake/block, 2 hit, 3 swerve lean, 4–10 barrel roll at 45° steps, clockwise seen from behind, 11–12 handbrake whip (tail swinging out), 13 idle pose without the ground shadow (used whenever the car is off the ground). Grounded frames carry a contact shadow under the whole footprint. The game mirrors frames when a car faces left.

**Car palette slots**: 1 outline, 2–3 tyres, 4–5 glass, 6–10 body ramp, 11–12 chrome, **13–14 taillights (emissive)**, 15 accent. The Stingray is Deep Lagoon with a plum accent; the Testarossa is Obsidian Plum with a teal accent.

**Blender workflow:** render a turntable or roll sequence at 96×96 with an orthographic or long-lens camera behind the car. Quantize to 15 colors in the slot order above (for example with Aseprite, or a small PIL script). Save as indexed PNG.

**Website:** every push to `main` runs `tools/make_site.sh`, which renders the screenshots from game data and zips the ROM, then deploys to GitHub Pages. In repo settings, set **Pages → Source** to *GitHub Actions* once.

**Preview without an emulator:**
```sh
python3 tools/preview_frame.py --kf 18 --curve -90 --car1 3 --car2 4 --p1 3 --p2 1 --text "FIGHT!" --out preview.png
```
This decodes the built `data/` exactly as the ROM uses it: tiles, maps, palettes, HDMA tables and sprites.

## Layout

```
src/main.s      boot, scene loop, fight setup, vblank + upload scheduler
src/scenes.s    title, car select, VS screens
src/world.s     time of day, curve script, speed, posts, per-line road tables
src/oam.s       sprite list: cars (metasprites + doors), shadows, posts, sun/moon, sparks
src/fighter.s   match/round flow, player state machine, moves, hit/block, push boxes
src/hud.s       health bars, win pips
src/data.s      generated tables + bank-packed blobs + small static tables
src/defs.i      constants: VRAM map, tuning, states
tools/          asset builder, placeholder art, preview renderer, libSFX setup
```

Move tuning (startup, active and recovery frames, damage, reach, dash, stun, knockback) is in the table at the top of `src/fighter.s`. The road curve script and the day/night color anchors are in `tools/build_assets.py`.
