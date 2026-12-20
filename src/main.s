; Str33t Fighter - main: boot, frame loop, vblank handler
; Everything is one translation unit; subsystems live in the included files.
;
; Frame flow
;   main loop (active display): input -> game -> world -> road tables ->
;     upload scheduling -> OAM -> HUD, then sets nmi_ready and spins.
;   VBL (vblank): if nmi_ready, push OAM, HDMA table pointers, scroll and
;     at most ONE large transfer (palette / stars / HUD / car frame), then
;     clears nmi_ready. If main ran late, VBL does nothing (lag frame).

.include "libSFX.i"
.include "src/defs.i"
.include "data/gen_const.inc"

;-------------------------------------------------------------------------------
.segment "ZEROPAGE"
zp_h:           .res 2          ; road table pointers (dp indirect)
zp_v:           .res 2
zp_w:           .res 2          ; headlight window table pointer
zp_t:           .res 2          ; TM split table being built
zp_hx:          .res 3          ; this frame's hill rows (long pointers)
zp_hd:          .res 3
zp_s:           .res 2          ; special-move list pointer
tmp0:           .res 2
tmp1:           .res 2
tmp2:           .res 2
tmp3:           .res 2

.segment "LORAM"
shadow_oam:     .res 512+32
hofs_buf0:      .res ROAD_BUF_SIZE
hofs_buf1:      .res ROAD_BUF_SIZE
vofs_buf0:      .res ROAD_BUF_SIZE
vofs_buf1:      .res ROAD_BUF_SIZE
win_buf0:       .res WIN_BUF_SIZE   ; headlight color-window HDMA tables
win_buf1:       .res WIN_BUF_SIZE
hud_row1:       .res 64             ; BG3 map rows mirrored in RAM
hud_row2:       .res 64
txt_row10:      .res 64          ; upper half of big lettering (row above txt_row11)
txt_row11:      .res 64
txt_row13:      .res 64

nmi_ready:      .res 2
buf_sel:        .res 2          ; 0/2: which road buffer main builds into
hofs_pub:       .res 2          ; buffers published to HDMA by VBL
vofs_pub:       .res 2
sky_ptr:        .res 2
win_pub:        .res 2
light_ptr:      .res 2
light_level:    .res 2
beam_off:       .res 4          ; per car: lateral offset from screen centre
beam_dis:       .res 4          ; per car: nonzero = no beam (airborne / KO)
hill:           .res 2          ; signed: + crest ahead (horizon lower), - climb
hill_target:    .res 2
hill_timer:     .res 2
hill_idx:       .res 2
road_end:       .res 2          ; RoadBuild: offset past the last line
tm_buf0:        .res 6          ; TM split tables (the split follows the hill)
tm_buf1:        .res 6
tm_pub:         .res 2
bi:             .res 2          ; BuildBeams scratch
bwy:            .res 2
bcx:            .res 2          ; BuildBeams scratch
bcc_:           .res 2
bhw:            .res 2
bl:             .res 2
cgram_ptr:      .res 2

upl_kind:       .res 2
upl_player:     .res 2
upl_rr:         .res 2
cgram_dirty:    .res 2
stars_dirty:    .res 2
hud_dirty:      .res 2
car_vram:       .res 4          ; frame resident in VRAM per player
dma_dst:        .res 2

time:           .res 2
kf_prev:        .res 2
stars_state:    .res 2
camz:           .res 2
curve:          .res 2
curve_target:   .res 2
curve_idx:      .res 2
curve_timer:    .res 2
bg2_fp:         .res 2
bg2_scroll:     .res 2
cloud_scroll:   .res 2          ; cloud band (screen lines 0-31) scroll
mtn_latch:      .res 2          ; mountain scroll for the line-32 IRQ
mtn_vofs:       .res 2          ; ... and its vertical scroll (hill, sink, shake)
stuck_t:        .res 4          ; per player: frames lost off screen mid-round
bot_seq:        .res 4          ; per slot: CPU car rotation (kept across matches)
paused:         .res 2
pause_m11:      .res 2
pause_m13:      .res 2
zone:           .res 2          ; current zone (horizon art + verge colours)
zone_t:         .res 2          ; frames until the next zone change
zone_phase:     .res 2          ; 0 cruising, 1 sinking, 2 streaming, 3 rising
zone_chunk:     .res 2          ; next 1 KB chunk to stream
sink:           .res 2          ; lines the horizon is sunk behind the crest
cgram_bank:     .res 2          ; bank of this zone's palette keyframes
post_z:         .res POST_COUNT*2
obj_kind:       .res POST_COUNT*2   ; bits 0-1 type (0 lamps, 1 billboard, 2 sign), bit 2 right side, bits 4-5 ad, bit 15 smashed
obj_seq:        .res 2          ; position in RoadsidePattern
obj_near:       .res 2          ; slot*2 of the nearest object (ring order)
bb_ad:          .res 2          ; next billboard's ad (0-2)
bb_side:        .res 2          ; next billboard's side (0 / 4)
bb_want:        .res 2          ; streamed billboard wanted: ad*4 + cls-2 ($FFFF none)
bb_vram:        .res 2          ; ... and the one in VRAM
bb_set:         .res 2          ; this frame's nearest big billboard claimed the slot
sky_want:       .res 2          ; 0 sun / 1 moon in the shared sky slot
sky_vram:       .res 2
door_vram:      .res 4          ; per player: door pose in its slot (DOOR_NONE = none)
rs_i:           .res 2          ; DrawRoadside scratch
rs_n:           .res 2
rs_s:           .res 2
rs_yg:          .res 2
rs_cx:          .res 2
rs_kind:        .res 2
rs_p:           .res 2
rs_dx:          .res 2
rs_x:           .res 2
rs_big:         .res 2
rs_cls:         .res 2
rs_flip:        .res 2
rs_top:         .res 2

joy_cont:       .res 4
joy_trig:       .res 4
joy_prev:       .res 4

oam_idx:        .res 2
oam_x:          .res 2
oam_y:          .res 2
oam_attr:       .res 2
oam_big:        .res 2
oam_ess:        .res 2          ; 1 = gameplay sprite (always drawn)
ob_first:       .res 2          ; OamAdd budget scratch
ob_last:        .res 2
ob_w:           .res 2
ob_y:           .res 2          ; OamAdd: y after the shake offset
line_tiles:     .res 28*2
post_two:       .res 2       ; sprite tiles per 8-line band this frame

game_state:     .res 2
game_timer:     .res 2
round_no:       .res 2
msg11:          .res 2
msg13:          .res 2
winner:         .res 2

; players (index 0 / 2)
p_x:            .res 4
p_vx:           .res 4
p_state:        .res 4
p_timer:        .res 4
p_move:         .res 4
p_hp:           .res 4
p_hp_shown:     .res 4
p_trail:        .res 4          ; health bar: red damage trail
p_trail_t:      .res 4          ; ... frames before it drains
p_barflash:     .res 4          ; bar flashes white when hit
p_facing:       .res 4          ; 0 = opponent to the right, 1 = to the left
p_block:        .res 4
p_stun:         .res 4
p_hitdone:      .res 4
p_lift:         .res 4
p_yoff:         .res 4
p_flash:        .res 4
p_frame:        .res 4
p_door:         .res 4
p_wins:         .res 4
p_wins_shown:   .res 4
p_vflip:        .res 4          ; sprite mirror (usually = facing)
p_hits:         .res 4          ; hits/attempts landed by the current move
p_nexthit:      .res 4
p_flames:       .res 4          ; exhaust flames this frame
p_smoke:        .res 4          ; tyre smoke this frame
p_combo:        .res 4
p_d0:           .res 4          ; oldest tap (wrecks use three)
p_t0:           .res 4
p_d1:           .res 4          ; motion input history (older / newer tap)
p_d2:           .res 4
p_t1:           .res 4
p_t2:           .res 4
p_air:          .res 4          ; jump frame (0 = grounded)
p_airmove:      .res 4
p_airused:      .res 4
p_atimer:       .res 4
p_proj_on:      .res 4
p_proj_x:       .res 4
p_proj_t:       .res 4
p_proj_speed:   .res 4
p_proj_life:    .res 4
p_proj_dmg:     .res 4
p_proj_stun:    .res 4
p_proj_knock:   .res 4
p_proj_big:     .res 4
p_proj_lift:    .res 4
p_proj_x0:      .res 4          ; spawn point (muzzle flare)
frame_count:    .res 2
sfx_req:        .res 2
sfx_seq:        .res 2
combo_timer:    .res 2

car_left:       .res 2          ; DrawCar scratch
car_top:        .res 2
car_attr:       .res 2
car_player:     .res 2
car_row:        .res 2
car_mask:       .res 2
car_r:          .res 2
car_c:          .res 2

input_on:       .res 2          ; fighter scratch
f_opp:          .res 2
f_cont:         .res 2
f_trig:         .res 2
f_phase:        .res 2
f_end1:         .res 2
f_end2:         .res 2
f_end3:         .res 2
f_knock:        .res 2
f_stun:         .res 2
f_dmg:          .res 2
f_tmp:          .res 2
f_kind:         .res 2
f_mode:         .res 2
f_was:          .res 2
f_face:         .res 2
f_reach:        .res 2

spark_x:        .res 2
spark_y:        .res 2
spark_t:        .res 2

scene:          .res 2          ; SC_* (jump table offset)
scene_req:      .res 2          ; SC_NONE or the scene to enter next frame
menu_timer:     .res 2
sel_cur:        .res 4          ; car under each player's cursor (0..5)
sel_lock:       .res 4          ; 1 = choice locked in
txt_v11:        .res 2          ; VRAM word address of the txt_row11 / txt_row13 rows
txt_v13:        .res 2
p_car:          .res 4          ; chosen car per player
p_cari:         .res 4          ; car * 2 (word table index)
p_carbase:      .res 4          ; car * CAR_FRAMES (frame blob index base)
p_alt:          .res 4          ; 1 = alternate paint (mirror match)
p_palsrc:       .res 4          ; .loword of this car's tinted palette set in CarKf
p_hide:         .res 4          ; 88 MPH flicker this frame
car_dx:         .res 2          ; DrawCar per-car scratch
car_dy:         .res 2
car_fx1:        .res 2
car_fx2:        .res 2
car_fy:         .res 2
p_bot:          .res 4          ; 1 = CPU drives this car
fade_lvl:       .res 2          ; fade-in brightness 0..15
mosaic_v:       .res 2          ; MOSAIC value for the next vblank
vs_off:         .res 2          ; VS card halves: slide offset (px)
menu_flash:     .res 2          ; menus: white flash frames
glint_x:        .res 2          ; title: sheen position
p_dip:          .res 4          ; nose dip after a walk stops
brake_on:       .res 4          ; brake lamps lit (last frame)
p_cseq:         .res 4          ; chain buttons so far (3 bits per press)
p_cstep:        .res 4          ; presses in the current chain (0 = not chaining)
p_cname:        .res 4          ; name message once the chain is complete
p_conf:         .res 4          ; current move has hit (chain may continue)
p_buf:          .res 4          ; last attack button code pressed
p_buf_t:        .res 4          ; ... and when
p_buf2:         .res 4          ; one more queued press
p_buf2_t:       .res 4
p_counter:      .res 4          ; in a counter stance this frame
p_shake:        .res 4          ; hit-shake frames left (victim)
p_proj_ub:      .res 4          ; projectile is unblockable
hitstop:        .res 2          ; impact freeze frames
name_timer:     .res 2          ; combo name / COUNTER! on row 11
spark_big:      .res 2
f_flags:        .res 2
f_unblock:      .res 2
f_melee:        .res 2
f_hitpos:       .res 2          ; spark_x/y already set by the caller
; wrecks
fat_ptr:        .res 2          ; script position (0 = finished)
fat_wait:       .res 2
fat_until:      .res 2          ; waiting for a charge to connect
fat_name:       .res 2
fat_a:          .res 2
fat_b:          .res 2
f_op:           .res 2
f_jmp:          .res 2
f_cnt:          .res 2
f_cx:           .res 2
f_cy:           .res 2
flash_t:        .res 2          ; screen flash frames
quake_t:        .res 2          ; screen shake frames
oam_dy:         .res 2          ; shake offset added to every sprite
c_vx:           .res 4          ; scripted car motion
c_vy:           .res 4
c_l16:          .res 4          ; height in 1/16 px
c_on:           .res 4          ; flying (gravity on)
c_roll:         .res 4
c_floor:        .res 4
c_boom:         .res 4
c_fire:         .res 4
p_gone:         .res 4          ; car not drawn at all
pt_life:        .res 24         ; particles (12)
pt_type:        .res 24
pt_x:           .res 24
pt_y:           .res 24
pt_vx:          .res 24
pt_vy:          .res 24
pt_g:           .res 24
pt_who:         .res 24
p_dmg:          .res 4          ; damage level 0..2
p_palbank:      .res 4          ; bank of p_palsrc
bot_hold:       .res 4          ; frames left on the bot's current input
bot_in:         .res 4          ; abstract input (RIGHT = toward the opponent)
bot_mp:         .res 4          ; input macro pointer (0 = none)
bot_prev:       .res 4
b_dist:         .res 2
rng:            .res 2
sel_timer:      .res 2          ; car select countdown (frames)
aud_int:        .res 2          ; music intensity 0..3 -> APUIO2
aud_rev:        .res 2          ; engine rev 0..255 -> APUIO3

;-------------------------------------------------------------------------------
.segment "CODE"

;-------------------------------------------------------------------------------
; Boot: start the sound driver, then hand over to the scene loop.
; Scenes: title -> car select -> VS -> fight -> (match over) car select ...
; Every Enter* routine force-blanks the screen, loads its VRAM/CGRAM, sets up
; the PPU and turns the display back on at the next vblank.
Main:
        RW_assume a8i16
        ; ---- sound: upload the SPC700 driver + samples and start it
        SMP_ready
        SMP_exec $0200, AudioBin, sizeof_AudioBin, $0200

        VRAM_memcpy VRAM_BG3_TILES, Bg3Tiles, Bg3Tiles_SIZE   ; font, shared by all scenes
        RW a16
        stz     sel_cur                 ; default cursors: Stingray vs Testarossa
        lda     #1
        sta     sel_cur+2
        stz     frame_count
        lda     #$ACE1
        sta     rng
        stz     aud_rev
        stz     p_bot
        stz     p_bot+2
        stz     sfx_req
        stz     nmi_ready
        lda     #SC_NONE
        sta     scene_req
        RW a8
        VBL_set VBL
        VBL_on
        jsr     EnterTitle

MainLoop:
        RW_assume a8i16
        ldx     scene_req
        cpx     #SC_NONE
        beq     @run
        ldy     #SC_NONE
        sty     scene_req
        phx
        jsr     FadeOut
        plx
        jsr     (EnterJump,x)
@run:   jsr     ReadInput
        ldx     scene
        jsr     (UpdateJump,x)
        jsr     SendSfx
        jsr     SendAudio
        jsr     FadeIn
        lda     #1
        sta     nmi_ready
:       lda     nmi_ready               ; busy-wait: VBL clears the flag
        bne     :-
        ldx     scene
        cpx     #SC_FIGHT
        bne     MainLoop
        jsr     FlipRoadBuffers
        bra     MainLoop

EnterJump:  .addr   EnterTitle, EnterSelect, EnterVs, EnterFight
UpdateJump: .addr   TitleUpdate, SelectUpdate, VsUpdate, FightUpdate

;-------------------------------------------------------------------------------
; Fight scene
EnterFight:
        RW_assume a8i16
        jsr     ScreenOff

        ; ---- static VRAM content
        VRAM_memcpy VRAM_BG1_TILES, RoadTiles, RoadTiles_SIZE
        VRAM_memcpy VRAM_BG1_MAP,   RoadMap,   RoadMap_SIZE
        VRAM_memcpy VRAM_BG2_TILES, MtnTiles,  MtnTiles_SIZE
        VRAM_memcpy VRAM_BG2_MAP,   MtnMap,    MtnMap_SIZE
        VRAM_memcpy VRAM_BG3_TILES, Bg3Tiles,  Bg3Tiles_SIZE
        VRAM_memset VRAM_BG3_MAP, 2048, 0
        VRAM_memcpy VRAM_OBJ,       ObjVram,   ObjVram_SIZE
        jsr     SetupCars               ; per-car indices, palettes, door tiles

        ; ---- PPU setup
        lda     #$09                    ; mode 1, BG3 priority tiles on top
        sta     BGMODE
        lda     #(((VRAM_BG1_MAP >> 1) >> 10) << 2) | 1     ; 64x32
        sta     BG1SC
        lda     #(((VRAM_BG2_MAP >> 1) >> 10) << 2) | 1     ; 64x32
        sta     BG2SC
        lda     #(((VRAM_BG3_MAP >> 1) >> 10) << 2) | 0     ; 32x32
        sta     BG3SC
        lda     #((VRAM_BG2_TILES >> 1) >> 12) << 4 | ((VRAM_BG1_TILES >> 1) >> 12)
        sta     BG12NBA
        lda     #((VRAM_BG3_TILES >> 1) >> 12)
        sta     BG34NBA
        lda     #$60 | ((VRAM_OBJ >> 1) >> 13)                ; 16x16 / 32x32 sprites
        sta     OBJSEL

        ; BG2 scenery: map row 0 appears at screen line 32
        lda     #<(-33)
        sta     BG2VOFS
        lda     #>(-33) & 3
        sta     BG2VOFS
        ; BG3 HUD: 1 line up so tile rows align with screen rows
        lda     #$ff
        sta     BG3VOFS
        lda     #$03
        sta     BG3VOFS
        stz     BG3HOFS
        stz     BG3HOFS
        stz     TS
        ; headlights: add fixed color to BG1 inside color windows 1|2 only
        lda     #$10                    ; prevent color math outside the color window
        sta     CGSWSEL
        lda     #$01                    ; add, BG1
        sta     CGADSUB
        lda     #$A0                    ; color window uses W1 and W2 (OR)
        sta     WOBJSEL
        stz     WOBJLOG
        stz     W12SEL                  ; the VS screen windows BG1/BG2: undo that
        stz     TMW
        lda     #$E0                    ; fixed color black until HDMA sets it
        sta     COLDATA
        lda     #$17
        sta     TM

        ; ---- RAM state
        RW a16
        lda     #VRAMW_BG3_MAP + 11*32
        sta     txt_v11
        lda     #VRAMW_BG3_MAP + 13*32
        sta     txt_v13
        RW a8
        jsr     InitRoadBuffers
        jsr     InitWinBuffers
        jsr     WorldInit
        jsr     GameInit

        RW a16
        lda     #.loword(SkyTables)
        sta     sky_ptr
        lda     LightPtr
        sta     light_ptr
        RW a8
        jsr     WorldUpdate             ; pick the keyframe, then load its palettes now
        jsr     UplCgram
        RW a16
        stz     cgram_dirty
        ldx     #0                      ; both cars' idle frame into their slots
        jsr     @car
        ldx     #2
        jsr     @car
        RW a8
        jsr     RoadBuild               ; fill both buffers once so HDMA
        jsr     FlipRoadBuffers         ; never reads garbage
        jsr     RoadBuild
        jsr     FlipRoadBuffers

        ; ---- HDMA: ch0 TM split at the horizon, ch1/2 road scroll, ch3 sky
        HDMA_set_absolute 0, 0, TM,      tm_buf0
        HDMA_set_absolute 1, 2, BG1HOFS, hofs_buf0
        HDMA_set_absolute 2, 2, BG1VOFS, vofs_buf0
        HDMA_set_absolute 3, 3, CGADD,   SkyTables
        HDMA_set_absolute 4, 4, WH0,     win_buf0       ; headlight cones
        HDMA_set_absolute 5, 2, COLDATA, LightTables    ; headlight falloff
        ; Turn HDMA on inside vblank: enabled mid-frame, channels run from stale
        ; table state and the sky channel scribbles over CGRAM (black blotches
        ; in the scenery until the next palette keyframe).
:       lda     HVBJOY                  ; leave any vblank we are in
        bmi     :-
:       lda     HVBJOY                  ; then wait for the next one
        bpl     :-
        lda     #%00111111
        sta     HDMAEN

        jsr     BuildOam
        OAM_memcpy shadow_oam
        RW a16
        lda     #UPL_NONE
        sta     upl_kind
        lda     #SC_FIGHT
        sta     scene
        RW a8
        ; cloud/mountain raster split: V-IRQ at line 32
        IRQ_set 32, IrqSplit
        lda     SFX_nmitimen
        and     #NMI_HV_TIMER_MASK
        ora     #NMI_V_TIMER_ON
        sta     SFX_nmitimen
        sta     NMITIMEN
        cli
        jmp     ScreenOn

@car:   RW_assume a16i16
        lda     #FR_IDLE
        sta     car_vram,x
        stx     upl_player
        RW a8
        jsr     UplCar
        RW a16
        rts

FightUpdate:
        RW_assume a8i16
        RW a16
        lda     joy_trig                ; START pauses the round
        ora     joy_trig+2
        and     #JOY_START
        beq     @np
        lda     game_state
        cmp     #GS_FIGHT
        bne     @np
        lda     paused
        eor     #1
        sta     paused
        beq     @resume
        lda     msg11
        sta     pause_m11
        lda     msg13
        sta     pause_m13
        lda     #MSG_PAUSED
        jsr     SetText11
        lda     #MSG_SELECT_TO_CHANGE_CARS
        jsr     SetText13
        bra     @np
@resume:
        lda     pause_m11
        jsr     SetText11
        lda     pause_m13
        jsr     SetText13
@np:    lda     paused
        beq     @run
        lda     joy_trig                ; SELECT while paused: back to car select
        ora     joy_trig+2
        and     #JOY_SELECT
        beq     :+
        stz     paused
        lda     #SC_SELECT
        sta     scene_req
:       RW a8
        jsr     ScheduleUpload
        jsr     BuildOam
        jmp     HudUpdate
@run:   RW a8
        jsr     BotInput
        jsr     GameUpdate
        jsr     BrakeLamps
        jsr     WorldUpdate
        jsr     RoadBuild
        jsr     BuildBeams
        jsr     ScheduleUpload
        jsr     BuildOam
        jmp     HudUpdate

; Per-player car setup from the select screen: indices, palette source,
; mirror-match alt paint, and the car's door sprites into that player's slots.
SetupCars:
        RW_assume a8i16
        RW a16
        stz     paused
        lda     rng                     ; stir the bots' dice with the menu time
        eor     frame_count
        bne     :+
        lda     #$ACE1
:       sta     rng
        stz     bot_hold
        stz     bot_hold+2
        stz     bot_mp
        stz     bot_mp+2
        stz     bot_in
        stz     bot_in+2
        stz     bot_prev
        stz     bot_prev+2
        lda     sel_cur
        sta     p_car
        lda     sel_cur+2
        sta     p_car+2
        stz     p_alt
        stz     p_alt+2
        cmp     p_car
        bne     :+
        lda     #1
        sta     p_alt+2
:       ldx     #0
@pl:    lda     p_car,x
        asl
        sta     p_cari,x
        lda     p_car,x                 ; * 14 (CAR_FRAMES)
        asl
        sta     tmp0
        asl
        asl
        asl
        sec
        sbc     tmp0
        sta     p_carbase,x
        stz     p_dmg,x
        jsr     CarPalSrc               ; palette set for (car, alt, damage)
        inx
        inx
        cpx     #4
        bne     @pl

        lda     #DOOR_NONE              ; door poses stream in when used
        sta     door_vram
        sta     door_vram+2
        sta     bb_want                 ; no billboard streamed yet
        sta     bb_vram
        stz     sky_want                ; the OBJ image starts with the sun in the sky slot
        stz     sky_vram
        RW a8
        rts

.include "src/scenes.s"

;-------------------------------------------------------------------------------
; Scene transitions: fade to black while the picture breaks up into mosaic
; blocks, and the reverse when the next scene comes up.
FadeOut:
        RW_assume a8i16
        lda     SFX_inidisp
        bmi     @done                   ; already blanked
        RW a16
        lda     #UPL_NONE
        sta     upl_kind
        RW a8
@step:  lda     z:SFX_tick              ; one step per frame
:       cmp     z:SFX_tick
        beq     :-
        lda     SFX_inidisp
        and     #$0F
        sec
        sbc     #2
        bpl     :+
        lda     #0
:       sta     SFX_inidisp
        jsr     FadeMosaic
        lda     SFX_inidisp
        bne     @step
        lda     z:SFX_tick              ; let the last step reach the screen
:       cmp     z:SFX_tick
        beq     :-
@done:  rts
FadeMosaic:                             ; block size grows as it darkens
        eor     #$0F
        lsr
        asl
        asl
        asl
        asl
        ora     #$0F                    ; BG1-BG4
        sta     MOSAIC
        sta     mosaic_v
        rts

FadeIn:
        RW_assume a8i16
        lda     fade_lvl
        cmp     #15
        bcs     @done
        inc     a
        inc     a
        cmp     #15
        bcc     :+
        lda     #15
:       sta     fade_lvl
        sta     SFX_inidisp
        jsr     FadeMosaic
@done:  rts

; Brake lamps light while a car shows its braking pose; when they go out the
; palettes are reloaded (next vblank) to restore the normal lamp colours.
BrakeLamps:
        RW_assume a8i16
        RW a16
        ldx     #0
@car:   ldy     #0
        lda     p_frame,x
        cmp     #FR_BRAKE
        bne     :+
        lda     p_gone,x
        bne     :+
        lda     p_dmg,x
        cmp     #3
        beq     :+
        ldy     #1
:       tya
        bne     :+
        lda     brake_on,x
        beq     :+
        lda     #1
        sta     cgram_dirty
        lda     #0
:       sta     brake_on,x
        inx
        inx
        cpx     #4
        bne     @car
        RW a8
        rts
.include "src/bot.s"
.include "src/fatality.s"

;-------------------------------------------------------------------------------
; Music intensity and engine rev for the SPC700 (ports 2 and 3), every frame.
; Fight: intensity follows the lower health bar; the engine idles, revs on
; dashes and roars with nitro flames. Menus: no engine.
SendAudio:
        RW_assume a8i16
        RW a16
        ldx     scene
        lda     AudSceneInt,x
        stz     tmp0                    ; engine target
        cpx     #SC_FIGHT
        bne     @set
        lda     p_hp
        cmp     p_hp+2
        bcc     :+
        lda     p_hp+2
:       ldy     #1
        cmp     #DMG1_HP
        bcs     :+
        ldy     #2
        cmp     #DMG2_HP
        bcs     :+
        ldy     #3
:       lda     #60
        sta     tmp0
        lda     p_vx
        ora     p_vx+2
        beq     :+
        lda     #110
        sta     tmp0
:       lda     p_flames
        ora     p_flames+2
        beq     :+
        lda     #190
        sta     tmp0
:       tya
@set:   sta     aud_int
        lda     tmp0
        bne     :+
        stz     aud_rev                 ; engine off right away
        bra     @send
:       sec                             ; rev += (target - rev) / 8
        sbc     aud_rev
        cmp     #$8000
        ror
        cmp     #$8000
        ror
        cmp     #$8000
        ror
        clc
        adc     aud_rev
        sta     aud_rev
@send:  RW a8
        lda     aud_int
        sta     APUIO2
        lda     aud_rev
        bne     :+
        lda     tmp0                    ; never send 0 while the engine is wanted
        beq     :+
        lda     #1
:       sta     APUIO3
        rts

AudSceneInt:    .word 0, 1, 2, 1        ; title, select, VS, fight (overridden)

;-------------------------------------------------------------------------------
; Road buffer bookkeeping
InitRoadBuffers:
        RW_assume a8i16
        ldx     #0
@loop:  lda     RoadBufAddr,x           ; build headers for all 4 buffers
        sta     zp_h
        lda     RoadBufAddr+1,x
        sta     zp_h+1
        ldy     #0
        lda     #96
        sta     (zp_h),y
        iny
        lda     #0
        sta     (zp_h),y
        iny
        sta     (zp_h),y
        ldy     #3
        lda     #$C0                    ; repeat mode, 64 lines
        sta     (zp_h),y
        ldy     #132
        sta     (zp_h),y
        ldy     #261
        lda     #0
        sta     (zp_h),y
        inx
        inx
        cpx     #8
        bne     @loop
        RW a16
        stz     buf_sel
        lda     #.loword(hofs_buf0)
        sta     hofs_pub
        lda     #.loword(vofs_buf0)
        sta     vofs_pub
        RW a8
        rts

; Publish the buffer just built, switch main to the other one.
FlipRoadBuffers:
        RW_assume a8i16
        RW a16
        lda     buf_sel
        eor     #2
        sta     buf_sel
        RW a8
        rts

; Headlight window tables: headers + every line "empty" (left 255, right 0).
InitWinBuffers:
        RW_assume a8i16
        RW a16
        ldx     #0
@buf:   lda     WinBufAddr,x
        sta     zp_w
        ldy     #1                      ; lines 0-95 entry: 2 windows
        lda     #3
        jsr     @fill
        ldy     #6                      ; lines 96-159
        lda     #261
        jsr     @fill
        ldy     #263                    ; lines 160-223
        lda     #518
        jsr     @fill
        RW a8
        ldy     #0
        lda     #HORIZON
        sta     (zp_w),y
        ldy     #5
        lda     #$C0
        sta     (zp_w),y
        ldy     #262
        sta     (zp_w),y
        ldy     #WIN_BUF_SIZE - 1
        lda     #0
        sta     (zp_w),y
        RW a16
        inx
        inx
        cpx     #4
        bne     @buf
        lda     #.loword(win_buf0)
        sta     win_pub
        RW a8
        rts

@fill:  RW_assume a16i16               ; y = first byte, a = last pair start
        sta     tmp0
:       lda     #$00FF                  ; left = 255, right = 0: empty window
        sta     (zp_w),y
        iny
        iny
        cpy     tmp0
        bcc     :-
        beq     :-
        rts

;-------------------------------------------------------------------------------
; Sound effects: PlaySfx (a16, a = SFX_* id) queues one per frame, highest id
; wins; SendSfx hands it to the SPC700 (id on port 0, new sequence on port 1).
PlaySfx:
        RW_assume a16i16
        cmp     sfx_req
        bcc     :+
        sta     sfx_req
:       rts

SendSfx:
        RW_assume a8i16
        lda     sfx_req
        beq     :+
        sta     APUIO0
        inc     sfx_seq
        lda     sfx_seq
        sta     APUIO1
        stz     sfx_req
        stz     sfx_req+1
:       rts

;-------------------------------------------------------------------------------
ReadInput:
        RW_assume a8i16
        RW a16
        lda     z:SFX_joy1cont
        sta     joy_cont
        eor     joy_prev
        and     joy_cont
        sta     joy_trig
        lda     joy_cont
        sta     joy_prev
        lda     z:SFX_joy2cont
        sta     joy_cont+2
        eor     joy_prev+2
        and     joy_cont+2
        sta     joy_trig+2
        lda     joy_cont+2
        sta     joy_prev+2
        RW a8
        rts

;-------------------------------------------------------------------------------
; Decide this frame's single large VRAM/CGRAM transfer.
; Priority: palette keyframe > stars > HUD > car frame (round robin).
ScheduleUpload:
        RW_assume a8i16
        RW a16
        lda     #UPL_NONE
        sta     upl_kind
        lda     cgram_dirty
        beq     :+
        stz     cgram_dirty
        lda     #UPL_CGRAM
        sta     upl_kind
        jmp     @done
:       lda     stars_dirty
        beq     :++
        stz     stars_dirty
        lda     #UPL_STARS_OFF
        ldx     stars_state
        beq     :+
        lda     #UPL_STARS_ON
:       sta     upl_kind
        jmp     @done
:       lda     hud_dirty
        beq     :+
        stz     hud_dirty
        lda     #UPL_HUD
        sta     upl_kind
        jmp     @done
:       lda     zone_phase              ; zone change: stream the next horizon
        cmp     #2
        bne     :++
        lda     zone_chunk
        ldx     zone
        txy
        pha
        txa
        asl
        tax
        pla
        sec
        sbc     ZoneTileChunks,x
        cmp     #4                      ; tiles, then 4 KB of map
        bcc     :+
        bmi     :+
        lda     #3                      ; done: rise, with this zone's colours
        sta     zone_phase
        lda     ZoneCgBank,x
        sta     cgram_bank
        stz     cgram_dirty
        lda     #UPL_CGRAM
        sta     upl_kind
        jmp     @done
:       lda     #UPL_ZONE
        sta     upl_kind
        jmp     @done
:       lda     sky_want                ; small streamed sprites next: sky slot,
        cmp     sky_vram                ; door slots, billboard blocks
        beq     :+
        sta     sky_vram
        lda     #UPL_SKY
        sta     upl_kind
        jmp     @done
:       ldx     #0
        jsr     @door
        bcc     :+
        jmp     @done
:
        ldx     #2
        jsr     @door
        bcc     :+
        jmp     @done
:
        lda     bb_want
        cmp     bb_vram
        beq     :+
        sta     bb_vram
        lda     #UPL_BB
        sta     upl_kind
        jmp     @done
:       ldx     upl_rr                  ; try player upl_rr first, then the other
        jsr     @try
        bcc     :+
        jmp     @done
:
        lda     upl_rr
        eor     #2
        tax
        jsr     @try
@done:  RW a8
        rts

@try:   RW_assume a16i16
        lda     p_frame,x
        cmp     car_vram,x
        beq     @no
        sta     car_vram,x
        stx     upl_player
        lda     #UPL_CAR
        sta     upl_kind
        lda     upl_rr
        eor     #2
        sta     upl_rr
        sec
        rts
@no:    clc
        rts

@door:  RW_assume a16i16
        lda     p_door,x
        cmp     #DOOR_NONE
        beq     @no
        cmp     door_vram,x
        beq     @no
        sta     door_vram,x
        stx     upl_player
        lda     #UPL_DOOR
        sta     upl_kind
        sec
        rts

;-------------------------------------------------------------------------------
; Streamed sprite blocks: 32x32 slots, 4 rows of 4 tiles (128 bytes) each.
; In: A1T6/A1B6 = source, y = byte index of the first row address in BlkRows.
.macro UPL_ROWS table, first, count
.local loop
        ldy     #first
loop:   ldx     table,y
        phy
        ldy     #128
        jsr     DmaVramPrepared
        ply
        iny
        iny
        cpy     #first + count * 2
        bne     loop
.endmacro

UplSky:
        RW_assume a8i16
        RW a16
        lda     sky_vram                ; sun / moon, 512 bytes each
        xba
        asl
        clc
        adc     #.loword(SkyObjTiles)
        sta     A1T6L
        RW a8
        lda     #^SkyObjTiles
        sta     A1B6
        UPL_ROWS SkyRowVram, 0, 4
        rts

UplDoor:
        RW_assume a8i16
        RW a16
        ldx     upl_player
        lda     p_car,x                 ; DoorTiles + car * 1024 + pose * 512
        xba
        asl
        asl
        sta     tmp0
        lda     door_vram,x             ; DOOR_HALF 0 / DOOR_OPEN 64
        asl
        asl
        asl
        clc
        adc     tmp0
        clc
        adc     #.loword(DoorTiles)
        sta     A1T6L
        RW a8
        lda     #^DoorTiles
        sta     A1B6
        cpx     #0
        bne     :+
        UPL_ROWS DoorRowVram, 0, 4
        rts
:       UPL_ROWS DoorRowVram, 8, 4
        rts

UplBB:
        RW_assume a8i16
        RW a16
        lda     bb_vram                 ; BBTiles + n * 1024
        xba
        asl
        asl
        clc
        adc     #.loword(BBTiles)
        sta     A1T6L
        RW a8
        lda     #^BBTiles
        sta     A1B6
        UPL_ROWS BBRowVram, 0, 8
        rts

;-------------------------------------------------------------------------------
; VBlank handler (called by libSFX NMI with a8i16, DB=$80, D=0). Must return a8i16.
VBL:
        RW_assume a8i16
        lda     nmi_ready
        bne     :+
        rtl
:
        OAM_memcpy shadow_oam
        lda     mosaic_v
        sta     MOSAIC

        ldx     bg2_scroll              ; the fight splits BG2: clouds above line
        stx     mtn_latch               ; 32 scroll on their own (IRQ restores the
        ldy     scene                   ; mountains' scroll at line 32)
        cpy     #SC_FIGHT
        bne     :+
        ldx     cloud_scroll
:       RW a16
        txa
        RW a8
        sta     BG2HOFS
        xba
        sta     BG2HOFS

        ldx     scene                   ; fight: TM split table (title uses ch0 too)
        cpx     #SC_FIGHT
        bne     :+
        ldx     tm_pub
        stx     A1T0L
:       ldx     hofs_pub
        stx     A1T1L
        ldx     vofs_pub
        stx     A1T2L
        ldx     sky_ptr
        stx     A1T3L
        ldx     win_pub
        stx     A1T4L
        ldx     light_ptr
        stx     A1T5L

        RW a16
        lda     upl_kind
        tax
        RW a8
        jsr     (UploadJump,x)
        ldx     scene                   ; fight: wreck flash / shake
        cpx     #SC_FIGHT
        beq     :+
        jsr     MenuFx
        jmp     @nofx
:
        lda     flash_t
        beq     @noflash
        stz     CGSWSEL                 ; add white to every layer, everywhere
        lda     #$3F
        sta     CGADSUB
        lda     #%00011111              ; headlight COLDATA channel off meanwhile
        sta     HDMAEN
        lda     flash_t
        asl
        asl
        cmp     #31
        bcc     :+
        lda     #31
:       ora     #$E0
        sta     COLDATA
        bra     @shake
@noflash:
        lda     #$10
        sta     CGSWSEL
        lda     #$01
        sta     CGADSUB
        lda     #%00111111
        sta     HDMAEN
@shake: lda     #32                     ; cloud/mountain split follows the hill
        clc
        adc     hill
        sta     VTIMEL
        RW a16                          ; horizon scenery sits on the hill's horizon
        lda     #0                      ; shake: +-2 lines
        ldx     quake_t
        beq     :++
        lda     frame_count
        and     #2
        beq     :+
        lda     #$FFFF & -4
:       inc     a
        inc     a
:       sta     tmp0
        sec                             ; below the split: -33 - hill - sink
        sbc     #33
        sec
        sbc     hill
        sec
        sbc     sink
        sta     mtn_vofs
        lda     tmp0                    ; clouds above it: 159 - hill
        clc
        adc     #159
        sec
        sbc     hill
        RW a8
        sta     BG2VOFS
        xba
        and     #3
        sta     BG2VOFS
        ldx     #0                      ; brake lamps glow on braking cars
        jsr     @brake
        ldx     #2
        jsr     @brake
@nofx:

        stz     nmi_ready
        lda     SFX_inidisp             ; display back on now, not after libSFX's tail
        sta     INIDISP
        rtl

@brake: lda     brake_on,x              ; lamp colours 13-14 of that car's palette
        beq     :+
        lda     BrakeCgAdd,x
        sta     CGADD
        lda     #<BRAKE_LAMP13
        sta     CGDATA
        lda     #>BRAKE_LAMP13
        sta     CGDATA
        lda     #<BRAKE_LAMP14
        sta     CGDATA
        lda     #>BRAKE_LAMP14
        sta     CGDATA
:       rts
BRAKE_LAMP13    = $001F                 ; pure red
BRAKE_LAMP14    = $52DF                 ; hot white-red
BrakeCgAdd:     .byte 128 + 13, 0, 144 + 13, 0

; V-IRQ at line 32 (fight only): mountains below, clouds above. Runs on any
; register widths / data bank, so long addressing only. Line 32 is open sky.
IrqSplit:
        RW_assume a8
        lda     f:mtn_latch
        sta     f:BG2HOFS
        lda     f:mtn_latch+1
        sta     f:BG2HOFS
        lda     f:mtn_vofs
        sta     f:BG2VOFS
        lda     f:mtn_vofs+1
        sta     f:BG2VOFS
        rtl

UploadJump:
        .addr   UplNone, UplCgram, UplStarsOn, UplStarsOff, UplHud, UplCar, UplSky, UplDoor, UplBB, UplZone

UplNone:
        rts

UplCgram:
        RW_assume a8i16
        stz     CGADD
        stz     DMAP6                   ; 1 register, write once
        lda     #<CGDATA
        sta     BBAD6
        ldx     cgram_ptr
        stx     A1T6L
        lda     cgram_bank              ; this zone's keyframes (same offsets)
        sta     A1B6
        ldx     #512
        stx     DAS6L
        lda     #%01000000
        sta     MDMAEN
        ; car palettes for this keyframe -> OBJ palettes 0 / 1
        RW a16
        lda     kf_prev
        asl
        asl
        asl
        asl
        asl
        sta     tmp0
        clc
        adc     p_palsrc
        sta     A1T6L
        RW a8
        lda     p_palbank
        sta     A1B6
        lda     #128
        sta     CGADD
        ldx     #32
        stx     DAS6L
        lda     #%01000000
        sta     MDMAEN
        RW a16
        lda     tmp0
        clc
        adc     p_palsrc+2
        sta     A1T6L
        RW a8
        lda     p_palbank+2
        sta     A1B6
        lda     #144
        sta     CGADD
        ldx     #32
        stx     DAS6L
        lda     #%01000000
        sta     MDMAEN
        rts

UplStarsOn:
        RW_assume a8i16
        ldx     #.loword(StarRows)
        lda     #^StarRows
        bra     UplStarRows
UplStarsOff:
        ldx     #.loword(ZeroBlock)
        lda     #^ZeroBlock
UplStarRows:
        stx     A1T6L
        sta     A1B6
        ldx     #VRAMW_BG3_MAP + STAR_ROW0*32
        ldy     #STAR_ROWS_SIZE
        jmp     DmaVramPrepared

UplHud:
        RW_assume a8i16
        ldx     #.loword(hud_row1)
        ldy     #VRAMW_BG3_MAP + 1*32
        jsr     DmaRamRow
        ldx     #.loword(hud_row2)
        ldy     #VRAMW_BG3_MAP + 2*32
        jsr     DmaRamRow
        RW a16
        lda     txt_v11                 ; big lettering: the row above row 11's slot
        sec
        sbc     #32
        tay
        RW a8
        ldx     #.loword(txt_row10)
        jsr     DmaRamRow
        ldx     #.loword(txt_row11)
        ldy     txt_v11
        jsr     DmaRamRow
        ldx     #.loword(txt_row13)
        ldy     txt_v13
        jmp     DmaRamRow

; x = source (bank $00 WRAM), y = VRAM word address, 64 bytes
DmaRamRow:
        RW_assume a8i16
        stx     A1T6L
        stz     A1B6
        tyx
        ldy     #64
DmaVramPrepared:                        ; A1T6/A1B6 set, x = VRAM word addr, y = length
        stx     VMADDL
        sty     DAS6L
        lda     #$80
        sta     VMAINC
        lda     #$01                    ; 2 registers ($2118/$2119)
        sta     DMAP6
        lda     #<VMDATAL
        sta     BBAD6
        lda     #%01000000
        sta     MDMAEN
        rts

; Stream one car frame into that player's OBJ slot, one 12-tile row per DMA.
; The DMA source address auto-advances, so only VMADD/DAS change per row.
; One 1 KB chunk of the next zone's horizon (BG2 is sunk out of sight).
UplZone:
        RW_assume a8i16
        RW a16
        lda     zone
        asl
        tax
        lda     zone_chunk
        cmp     ZoneTileChunks,x
        bcs     @map
        xba                             ; tiles: chunk * 1024
        asl
        asl
        sta     tmp0
        clc
        adc     ZoneTileAddr,x
        sta     A1T6L
        lda     ZoneTileSize,x          ; last chunk: only what is there
        sec
        sbc     tmp0
        cmp     #1024
        bcc     :+
        lda     #1024
:       tay
        lda     tmp0
        lsr
        clc
        adc     #VRAM_BG2_TILES >> 1
        pha
        lda     ZoneTileBank,x
        bra     @go
@map:   sec
        sbc     ZoneTileChunks,x
        xba
        asl
        asl
        sta     tmp0
        clc
        adc     ZoneMapAddr,x
        sta     A1T6L
        ldy     #1024
        lda     tmp0
        lsr
        clc
        adc     #VRAM_BG2_MAP >> 1
        pha
        lda     ZoneMapBank,x
@go:    RW a8
        sta     A1B6
        RW a16
        plx
        RW a8
        jsr     DmaVramPrepared
        RW a16
        inc     zone_chunk
        RW a8
        rts

UplCar:
        RW_assume a8i16
        RW a16
        ldx     upl_player
        lda     car_vram,x
        clc
        adc     p_carbase,x             ; global frame index: car*CAR_FRAMES + frame
        sta     tmp0                    ; g
        asl
        tax
        lda     CarFrameAddr,x
        sta     A1T6L
        ldx     tmp0
        lda     CarFrameRow,x           ; first tile row (0/4/8), low byte
        and     #$00FF
        sta     tmp1
        ; skip rows we do not upload: src += row*384
        asl                             ; row*2
        tax
        lda     RowTimes384,x
        clc
        adc     A1T6L
        sta     A1T6L
        ; VRAM word address of first row: slot base + row*256
        lda     tmp1
        xba                             ; row*256
        clc
        ldx     upl_player
        adc     CarSlotVram,x
        sta     dma_dst
        RW a8
        ldx     tmp0
        lda     CarFrameBank,x
        sta     A1B6
        lda     #$80
        sta     VMAINC
        lda     #$01
        sta     DMAP6
        lda     #<VMDATAL
        sta     BBAD6
        ldy     tmp1                    ; row counter
@row:   ldx     dma_dst
        stx     VMADDL
        ldx     #384
        stx     DAS6L
        lda     #%01000000
        sta     MDMAEN
        RW a16
        lda     dma_dst
        clc
        adc     #256
        sta     dma_dst
        RW a8
        iny
        cpy     #12
        bne     @row
        rts

;-------------------------------------------------------------------------------
.include "src/world.s"
.include "src/oam.s"
.include "src/fighter.s"
.include "src/hud.s"
.include "src/data.s"
