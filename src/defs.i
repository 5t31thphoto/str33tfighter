; Str33t Fighter - shared constants
; Byte addresses unless noted. VRAM layout (64 KB):
;   $0000-$3FFF  BG1 tiles (road, 4bpp; menus use up to $5FFF)
;   $4000-$7FFF  BG2 tiles (horizon scenery + clouds, 4bpp, up to 512 tiles)
;   $8000-$8FFF  BG1 map 64x32
;   $9000-$9FFF  BG2 map 64x32
;   $A000-$B7FF  BG3 tiles (HUD/font/stars, 2bpp)
;   $B800-$BFFF  BG3 map 32x32
;   $C000-$FFFF  OBJ tiles (512 tiles; car slots streamed, rest resident)

VRAM_BG1_TILES  = $0000
VRAM_BG2_TILES  = $4000
VRAM_BG1_MAP    = $8000
VRAM_BG2_MAP    = $9000
VRAM_BG3_TILES  = $A000
VRAM_BG3_MAP    = $B800
VRAM_OBJ        = $C000

VRAMW_BG3_MAP   = VRAM_BG3_MAP >> 1     ; word addresses (for VMADD)
VRAMW_OBJ       = VRAM_OBJ >> 1

; DMA channel 6 is used for streaming (channel 7 by libSFX macros, 0-3 by HDMA)

; HDMA road table layout (per buffer, 262 bytes):
;   [0]=96 [1..2]=dummy  [3]=$C0 [4..131]=64 words  [132]=$C0 [133..260]=64 words  [261]=0
ROAD_BUF_SIZE   = 296             ; = HILL_ROW: up to 144 road lines on a climb
; HDMA color-window table (headlights), 4 bytes per line (WH0..WH3):
;   [0]=96 [1..4]=empty  [5]=$C0 [6..261]=64x4  [262]=$C0 [263..518]=64x4  [519]=0
WIN_BUF_SIZE    = 520
BAND_MASK       = $0040                 ; z band length 64 units

; Time of day: time += TIME_STEP per frame, keyframe = time >> 10 (64 keyframes)
TIME_STEP       = 4
TIME_STEP_FAST  = 64                    ; while SELECT is held
TIME_START      = 8 << 10               ; boot in late afternoon

ROAD_SPEED      = 16                    ; z units per frame
POST_SPACING    = 1024
POST_COUNT      = 6                     ; roadside object slots (z ring)
POST_ZMIN       = 260

SUN_X           = 176
MOON_X          = 72

; Menu screens (tools/make_screens.py)
SEL_GRID_X      = 24                    ; first portrait (tile aligned), 64x48
SEL_GRID_Y      = 64
SEL_CELL_W      = 72
SEL_CELL_H      = 64
TITLE_TEXT_ROW  = 24
SEL_TEXT_ROW    = 24
VS_TEXT_ROW     = 19
VS_FRAMES       = 160

; Car sprite frames (contract with tools/render_cars.py)
FR_IDLE         = 0
FR_BRAKE        = 1
FR_HIT          = 2
FR_LEAN         = 3
FR_ROLL0        = 4                     ; 7 frames, 45 deg steps
ROLL_STEPS      = 7
FR_WHIP1        = 11                    ; handbrake: tail swinging out
FR_WHIP2        = 12                    ; handbrake: tail fully out (hit)
FR_AIR          = 13                    ; idle pose without the ground shadow (airborne)

DOOR_NONE       = $FFFF
DOOR_HALF       = 0                     ; tile offsets between the two door slots
DOOR_OPEN       = 64

; Upload scheduler kinds (one big transfer per vblank besides OAM)
UPL_NONE        = 0
UPL_CGRAM       = 2
UPL_STARS_ON    = 4
UPL_STARS_OFF   = 6
UPL_HUD         = 8
UPL_CAR         = 10
UPL_SKY         = 12                    ; sun or moon into the shared sky slot
UPL_DOOR        = 14                    ; a player's door pose into its door slot
UPL_BB          = 16                    ; nearest billboard at its size
UPL_ZONE        = 18                    ; 1 KB of the next zone's horizon tiles / map
ZONE_FRAMES     = 2100                  ; frames between zone changes (~35 s)
ZONE_SINK       = 64                    ; lines the horizon sinks behind the crest

; Scenes (word values, jump table offsets)
SC_TITLE        = 0
SC_SELECT       = 2
SC_VS           = 4
SC_FIGHT        = 6
SC_NONE         = $FFFF

; Game states within the fight scene (word values, used as jump table offsets)
GS_TITLE        = 0                     ; unused
GS_INTRO        = 2
GS_FIGHT        = 4
GS_KO           = 6
GS_MATCHEND     = 8
GS_FINISH       = 10                    ; DEMOLISH IT!: winner may wreck the dazed loser
GS_FATAL        = 12                    ; a wreck playing out

; Player states
PS_IDLE         = 0
PS_ATTACK       = 2
PS_HIT          = 4
PS_BLOCK        = 6
PS_KO           = 8
PS_WIN          = 10
PS_THROWN       = 12
PS_AIR          = 14                    ; jumping
PS_LAND         = 16                    ; landing lag
PS_DAZED        = 18                    ; lost the match, waiting to be wrecked
PS_CINE         = 20                    ; driven by a wreck script

; Fighter tuning (x is 12.4 fixed point)
MAX_HP          = 96
WALK_SPEED      = 24
X_MIN           = 20 << 4                ; cars can drive out onto the verges
X_MAX           = 236 << 4
MIN_SEP         = 84 << 4
P1_START_X      = 84 << 4
P2_START_X      = 172 << 4
WINS_NEEDED     = 2
DMG1_HP         = 58                    ; below: dented (palette wear, light smoke)
DMG2_HP         = 30                    ; below: wrecked (dark smoke, sparks)
SEL_SECONDS     = 10                    ; car select countdown; idle players become CPU

; Move kinds (what a ground move's active frames do); move ids live in fighter.s
K_MELEE         = 0
K_AIR           = 2                     ; ground-started airborne attack (LiftTab arc)
K_BLAST         = 4
K_NITRO         = 6
K_THROW         = 8
K_TELE          = 10                    ; vanish, reappear behind, then a melee hit

; Move flags (MvFlags, tools/moves.py)
F_JUGGLE        = 1                     ; can hit a tumbling / airborne car
F_LAUNCH        = 2                     ; sends a grounded car up into a tumble
F_UNBLOCK       = 4
F_FINISH        = 8                     ; chain finisher: full push, big freeze
F_COUNTER       = 16                    ; active frames are a counter stance

AIRBORNE_LIFT   = 16                    ; lift above which ground hits whiff
PROJ_SPEED      = 5
PROJ_DAMAGE     = 9
PROJ_STUN       = 18
PROJ_KNOCK      = 40
PROJ_HIT_RANGE  = 30
PROJ_Y          = CAR_GROUND - 14         ; fireballs roll along at bumper height
PROJ_PIPE_X     = 18                      ; spawn at the tailpipe on the opponent's side

; OAM attribute bits
OBJ_PRIO0       = $00
OBJ_PRIO2       = $20
OBJ_PRIO3       = $30
OBJ_HFLIP       = $40
OBJ_VFLIP       = $80
OBJ_PAL_P1      = 0 << 1
OBJ_PAL_P2      = 1 << 1
OBJ_PAL_MISC    = 2 << 1
OBJ_PAL_FLASH   = 3 << 1
OBJ_PAL_SMOKE   = 4 << 1                ; misc palette with dark smoke
OBJ_PAL_RS      = 5 << 1                ; roadside objects

; Sound effect ids (match Audio/Driver.s700 Sfx tables; higher = higher priority)
SFX_BLIP        = 1
SFX_JUMP        = 2
SFX_WHOOSH      = 3
SFX_CLANK       = 4
SFX_HIT         = 5
SFX_CRASH       = 6
