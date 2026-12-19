; Str33t Fighter - world: time of day, automatic "race" (road curves, speed,
; scenery scroll, roadside posts) and the per-scanline road tables.
; The racing layer takes no input: it is a moving stage behind the fight.

WorldInit:
        RW_assume a8i16
        RW a16
        lda     #TIME_START
        sta     time
        lda     #$FFFF
        sta     kf_prev                 ; force first palette upload
        sta     stars_state
        stz     camz
        stz     curve
        stz     curve_target
        stz     curve_idx
        lda     CurveLength
        sta     curve_timer
        stz     hill
        stz     hill_target
        stz     zone                    ; every match starts in the mountains
        stz     zone_phase
        stz     sink
        lda     #ZONE_FRAMES
        sta     zone_t
        lda     ZoneCgBank
        sta     cgram_bank
        stz     hill_idx
        lda     HillLength
        sta     hill_timer
        stz     bg2_fp
        stz     bg2_scroll
        ldx     #0
        lda     #POST_SPACING
:       sta     post_z,x
        stz     obj_kind,x              ; lamps to start with
        clc
        adc     #POST_SPACING
        inx
        inx
        cpx     #POST_COUNT*2
        bne     :-
        stz     obj_near
        stz     obj_seq
        stz     bb_ad
        stz     bb_side
        RW a8
        rts

;-------------------------------------------------------------------------------
WorldUpdate:
        RW_assume a8i16
        RW a16

        ; ---- time of day (hold SELECT on either pad to fast-forward)
        lda     joy_cont
        ora     joy_cont+2
        and     #JOY_SELECT
        beq     :+
        lda     #TIME_STEP_FAST
        bra     :++
:       lda     #TIME_STEP
:       clc
        adc     time
        sta     time

        ; keyframe = time >> 10
        xba
        lsr
        lsr
        and     #$003F
        cmp     kf_prev
        beq     @same_kf
        sta     kf_prev
        asl
        tax
        lda     SkyPtr,x
        sta     sky_ptr
        lda     CgramPtr,x
        sta     cgram_ptr
        lda     #1
        sta     cgram_dirty
        lda     kf_prev                 ; headlight intensity for this keyframe
        tax
        lda     KfLight,x
        and     #$00FF
        sta     light_level
        asl
        tay
        lda     LightPtr,y
        sta     light_ptr
        lda     KfStars,x
        and     #$00FF
        cmp     stars_state
        beq     @same_kf
        sta     stars_state
        lda     #1
        sta     stars_dirty
@same_kf:

        jsr     PartUpdate              ; sparks, dust, debris fly every frame
        jsr     Unstick
        lda     quake_t                 ; shake runs down every frame, whatever set it
        beq     :+
        dec     quake_t
:
        ; ---- forward motion
        lda     camz
        clc
        adc     #ROAD_SPEED
        sta     camz

        ; ---- curve script: ease curve toward target, advance on timer
        dec     curve_timer
        bne     @ease
        lda     curve_idx
        inc     a
        cmp     #CURVE_COUNT
        bcc     :+
        lda     #0
:       sta     curve_idx
        tax
        lda     CurveTarget,x           ; signed byte -> word
        and     #$00FF
        cmp     #$0080
        bcc     :+
        ora     #$FF00
:       sta     curve_target
        txa
        asl
        tax
        lda     CurveLength,x
        sta     curve_timer
@ease:  lda     curve
        cmp     curve_target
        beq     @scroll
        bpl     :+                      ; curve > target (signed, values are small)
        inc     curve
        bra     @scroll
:       dec     curve

@scroll:
        ; ---- hill script: same scheme, eases one line every 4 frames
        dec     hill_timer
        bne     @hease
        lda     hill_idx
        inc     a
        cmp     #HILL_COUNT
        bcc     :+
        lda     #0
:       sta     hill_idx
        tax
        lda     HillTarget,x            ; signed byte -> word
        and     #$00FF
        cmp     #$0080
        bcc     :+
        ora     #$FF00
:       sta     hill_target
        txa
        asl
        tax
        lda     HillLength,x
        sta     hill_timer
@hease:
        ; ---- zones: now and then the road crests a big hill, the horizon
        ; sinks behind it, the next zone streams in and rises into view
        lda     zone_phase
        bne     @zph
        dec     zone_t
        bne     @zdone
        lda     #1
        sta     zone_phase
        bra     @zdone
@zph:   lda     #12                     ; hold a crest throughout
        sta     hill_target
        lda     zone_phase
        cmp     #1
        bne     @z3
        lda     hill                    ; sink once the crest has built
        cmp     #6
        bmi     @zdone
        inc     sink
        lda     sink
        cmp     #ZONE_SINK
        bcc     @zdone
        lda     zone
        inc     a
        cmp     #NZONES
        bcc     :+
        lda     #0
:       sta     zone
        stz     zone_chunk
        lda     #2
        sta     zone_phase
        bra     @zdone
@z3:    cmp     #3
        bne     @zdone                  ; 2: the upload scheduler streams it
        dec     sink
        bne     @zdone
        stz     zone_phase
        lda     #ZONE_FRAMES
        sta     zone_t
@zdone: lda     frame_count
        and     #3
        bne     @hdone
        lda     hill
        cmp     hill_target
        beq     @hdone
        bmi     :+                      ; (small signed values)
        dec     hill
        bra     @hdone
:       inc     hill
@hdone:
        ; ---- horizon scenery scrolls against the curve
        lda     bg2_fp
        clc
        adc     curve
        sta     bg2_fp
        ; bg2_scroll = bg2_fp >> 6 (arithmetic not needed: wraps on 1024 px, map is 512)
        lsr
        lsr
        lsr
        lsr
        lsr
        lsr
        sta     bg2_scroll
        lsr                             ; clouds: half the parallax, plus a drift
        sta     cloud_scroll
        lda     frame_count
        lsr
        lsr
        lsr
        clc
        adc     cloud_scroll
        sta     cloud_scroll

        ; ---- roadside objects move toward the camera; one passing the camera
        ; goes back to the horizon as the next object in the pattern
        ldx     #0
@post:  lda     post_z,x
        sec
        sbc     #ROAD_SPEED
        cmp     #POST_ZMIN
        bcs     :+
        clc
        adc     #POST_SPACING*POST_COUNT
        sta     post_z,x
        jsr     NewRoadside
        bra     :++
:       sta     post_z,x
        cmp     #SMASH_Z                ; just reached the cars' line?
        bcs     :+
        adc     #ROAD_SPEED
        cmp     #SMASH_Z
        bcc     :+
        jsr     CheckSmash
:       inx
        inx
        cpx     #POST_COUNT*2
        bne     @post

        RW a8
        rts

;-------------------------------------------------------------------------------
; Safety net: mid-round, a car that has been gone, script-driven or far above
; the screen for 2 s is put back on the road, upright and fighting.
Unstick:
        RW_assume a16i16
        ldx     #0
@pl:    lda     game_state
        cmp     #GS_FIGHT
        bne     @ok
        lda     p_gone,x
        bne     @bad
        lda     p_state,x
        cmp     #PS_CINE
        beq     @bad
        lda     p_lift,x
        cmp     #160
        bcc     @ok
@bad:   inc     stuck_t,x
        lda     stuck_t,x
        cmp     #120
        bcc     @nx
        stz     p_gone,x
        stz     p_hide,x
        stz     p_lift,x
        stz     p_vx,x
        stz     p_yoff,x
        lda     #PS_IDLE
        sta     p_state,x
        lda     #FR_IDLE
        sta     p_frame,x
        lda     #DOOR_NONE
        sta     p_door,x
@ok:    stz     stuck_t,x
@nx:    inx
        inx
        cpx     #4
        bne     @pl
        rts

;-------------------------------------------------------------------------------
; Slot x's prop is level with the cars: a car shoved onto that verge (pinned at
; the edge of the arena) plows through it. Lamps stand on both sides.
SMASH_Z         = 32768 / 106           ; road line s = 104, the tyres' line
SMASH_EDGE      = 28 << 4               ; out on that verge, level with the prop

CheckSmash:
        RW_assume a16i16
        phx
        lda     obj_kind,x
        bmi     @out                    ; already in pieces
        sta     tmp2
        and     #3
        cmp     #3
        beq     @out
        lda     scene
        cmp     #SC_FIGHT
        bne     @out
        ldy     #0                      ; each player
@pl:    lda     p_gone,y
        bne     @nx
        lda     tmp2                    ; billboard / sign: only its own side
        and     #3
        beq     @left
        lda     tmp2
        and     #4
        bne     @right
@left:  lda     p_x,y
        cmp     #X_MIN + SMASH_EDGE
        bcs     @rt
        lda     #$FFFF
        bra     @hit
@rt:    lda     tmp2
        and     #3
        bne     @nx                     ; one-sided prop on the left: done
@right: lda     p_x,y
        cmp     #X_MAX - SMASH_EDGE
        bcc     @nx
        lda     #1
@hit:   sta     tmp1
        plx
        phx
        lda     obj_kind,x
        ora     #$8000                  ; in pieces until it recycles
        sta     obj_kind,x
        phy
        tyx
        lda     tmp2
        and     #3
        jsr     PropSmash
        ply
@nx:    iny
        iny
        cpy     #4
        bne     @pl
@out:   plx
        rts

;-------------------------------------------------------------------------------
; Slot x (slot*2) just went back to the horizon: give it the next pattern entry.
NewRoadside:
        RW_assume a16i16
        lda     obj_seq
        inc     a
        cmp     #ROADSIDE_LEN
        bcc     :+
        lda     #0
:       sta     obj_seq
        tay
        lda     RoadsidePattern,y
        and     #$00FF
        cmp     #1
        beq     @bb
        cmp     #2
        beq     @sign
@lamp:  lda     #0
        bra     @set
@bb:    lda     bb_ad                   ; ads rotate, sides alternate
        inc     a
        cmp     #3
        bcc     :+
        lda     #0
:       sta     bb_ad
        asl
        asl
        asl
        asl
        ora     #1
        sta     tmp0
        lda     bb_side
        eor     #4
        sta     bb_side
        ora     tmp0
        bra     @set
@sign:  lda     curve_target            ; chevrons on the outside of the curve
        beq     @lamp
        bmi     :+
        lda     #2                      ; right-hand curve: left side, arrows right
        bra     @set
:       lda     #2 | 4                  ; left-hand curve: right side, arrows left
@set:   sta     obj_kind,x
        lda     obj_near                ; ring order: the next slot is now nearest
        inc     a
        inc     a
        cmp     #POST_COUNT*2
        bcc     :+
        lda     #0
:       sta     obj_near
        rts

;-------------------------------------------------------------------------------
; Build the per-scanline road tables from the hill's horizon (96 + hill) down.
; Each screen line shows road line s (HillX), so:
;   hofs = 128 - (curve * K[s]) >> 8        (curve bends the far road)
;   vofs = s - y (HillD), + 128 for copy B (light/dark band of the road image),
;          band = ((Z[s] + camz) & BandMask[s]) != 0
; and the TM split (BG1 on) moves to the same line. Same work per line as a
; flat road: the hill only changes which s each line reads.
; Multiply uses the PPU's signed 16x8 multiplier (M7A * M7B -> MPY).
RoadBuild:
        RW_assume a8i16
        RW a16
        ldx     buf_sel
        lda     RoadBufAddr,x
        sta     zp_h
        sta     hofs_pub
        lda     RoadBufAddr+4,x
        sta     zp_v
        sta     vofs_pub
        lda     TmBufAddr,x
        sta     zp_t
        sta     tm_pub

        lda     hill                    ; this hill's rows: k = hill + 16,
        clc                             ; k * 296 = k * 256 + k * 40
        adc     #HILL_MAX
        asl
        asl
        asl
        sta     road_end                ; (scratch) 8k
        asl
        asl                             ; 32k
        clc
        adc     road_end
        sta     road_end                ; 40k
        lda     hill
        clc
        adc     #HILL_MAX
        xba
        and     #$FF00                  ; 256k
        clc
        adc     road_end                ; 296k
        clc
        adc     #.loword(HillTabs)
        sta     zp_hx
        clc
        adc     #(HILL_MAX * 2 + 1) * HILL_ROW
        sta     zp_hd
        RW a8
        lda     #^HillTabs
        sta     zp_hx+2
        sta     zp_hd+2

        ; headers: sky lines, 64 road lines, the rest (64 - hill), end
        lda     #HORIZON
        clc
        adc     hill
        ldy     #0
        sta     (zp_h),y
        sta     (zp_v),y
        sta     (zp_t),y                ; TM: sky lines without BG1 ...
        lda     #$16
        iny
        sta     (zp_t),y
        lda     #1                      ; ... then BG1 on
        iny
        sta     (zp_t),y
        lda     #$17
        iny
        sta     (zp_t),y
        lda     #0
        iny
        sta     (zp_t),y
        lda     #$80 | 64
        sec
        sbc     hill
        ldy     #132
        sta     (zp_h),y
        sta     (zp_v),y
        RW a16
        lda     #ROAD_LINES * 2 + 5     ; end = 5 + 2 * (128 - hill)
        sec
        sbc     hill
        sec
        sbc     hill
        sta     road_end
        tay
        RW a8
        lda     #0
        sta     (zp_h),y
        sta     (zp_v),y
        RW a16

        ldy     #4                      ; offset into table data
@line:  lda     [zp_hx],y               ; s * 2 for this line
        tax
        RW a8
        lda     KTab,x
        sta     M7A
        lda     KTab+1,x
        sta     M7A
        lda     curve
        sta     M7B
        RW a16
        lda     MPYM                    ; (curve * K) >> 8, signed
        eor     #$FFFF
        sec
        adc     #128                    ; 128 - off
        and     #$03FF
        sta     (zp_h),y

        lda     ZTab,x
        clc
        adc     camz
        and     BandMask,x              ; longer bands in the distance (no aliasing)
        beq     :+
        lda     #128                    ; copy B: 128 rows further down the map
:       clc
        adc     [zp_hd],y
        and     #$03FF
        sta     (zp_v),y

        iny
        iny
        cpy     #132                    ; skip the second repeat header
        bne     :+
        iny
:       cpy     road_end
        bcc     @line
        RW a8
        rts

; Road centre offset of road line s (x = s*2): (curve * K[s]) >> 8. a16i16.
RoadOffS:
        RW_assume a16i16
        RW a8
        lda     KTab,x
        sta     M7A
        lda     KTab+1,x
        sta     M7A
        lda     curve
        sta     M7B
        RW a16
        lda     MPYM
        rts

;-------------------------------------------------------------------------------
; Headlight cones: per road line, a color window around each car's lane,
; narrowing with perspective toward the vanishing point. The fixed color
; (added to BG1 inside the windows) fades with distance via HDMA ch5.
;   centre(s) = 128 + road_off(s) + (car_off * BeamScale[s]) >> 8
;   window    = centre +- BeamHW[s], clamped to the screen
.macro BEAM_SIDE off, dis
.local empty, l_ok, r_ok, store
        lda     dis
        bne     empty
        RW a8
        lda     BeamScale,x
        sta     M7A
        lda     BeamScale+1,x
        sta     M7A
        lda     off
        sta     M7B
        RW a16
        lda     MPYM
        clc
        adc     bcx
        sta     bcc_
        sec
        sbc     bhw
        bpl     l_ok
        lda     #0
l_ok:   cmp     #256
        bcs     empty
        sta     bl
        lda     bcc_
        clc
        adc     bhw
        bmi     empty
        cmp     #256
        bcc     r_ok
        lda     #255
r_ok:   xba
        ora     bl
        bra     store
empty:  lda     #$00FF                  ; left 255 > right 0: no window
store:  sta     (zp_w),y
.endmacro

BuildBeams:
        RW_assume a8i16
        RW a16
        ldx     buf_sel
        lda     WinBufAddr,x
        sta     zp_w
        sta     win_pub
        lda     light_level             ; daytime: fixed color is 0, skip the work
        bne     @night
        RW a8
        rts
@night: RW_assume a16i16                ; reached from the a16 branch above
        ldx     #0
@car:   lda     p_x,x                   ; lane offset from screen centre
        lsr
        lsr
        lsr
        lsr
        sec
        sbc     #128
        sta     beam_off,x
        clc                             ; off screen (a wreck flung it): the
        adc     #128                    ; signed 8-bit multiply would wrap
        and     #$FF00
        ora     p_lift,x                ; no beam while airborne or sliding out,
        ora     p_yoff,x
        ora     p_gone,x                ; vanished,
        sta     beam_dis,x
        lda     p_dmg,x                 ; or burnt out (lights dead)
        cmp     #3
        bne     :+
        sta     beam_dis,x
:
        inx
        inx
        cpx     #4
        bne     @car

        ; screen lines 96+BEAM_S0 .. 96+BEAM_S1; each shows road line s from
        ; this frame's hill rows (or sky, above a crest's horizon)
        lda     #BEAM_S0*2
        sta     bi
        ldy     #6 + BEAM_S0*4
BeamLine:
        sty     bwy
        lda     bi
        lsr
        sec
        sbc     hill                    ; j = line - (96 + hill)
        bpl     :+
        jmp     BeamSky
:       asl                             ; offset of line j in the road tables
        clc
        adc     #4
        cmp     #132
        bcc     :+
        inc     a
:       tay
        lda     [zp_hx],y               ; s * 2
        tax
        jsr     RoadOffS
        clc
        adc     #128
        sta     bcx
        lda     BeamHW,x
        sta     bhw
        ldy     bwy
        BEAM_SIDE beam_off, beam_dis
        iny
        iny
        BEAM_SIDE beam_off+2, beam_dis+2
        bra     BeamNext
BeamSky: ldy    bwy
        lda     #$00FF
        sta     (zp_w),y
        iny
        iny
        sta     (zp_w),y
BeamNext: iny
        iny
        lda     bi
        inc     a
        inc     a
        sta     bi
        cmp     #(BEAM_S1+1)*2
        beq     :+
        jmp     BeamLine
:       RW a8
        rts
