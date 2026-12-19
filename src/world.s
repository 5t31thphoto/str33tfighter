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
        stz     bg2_fp
        stz     bg2_scroll
        ldx     #0
        lda     #POST_SPACING
:       sta     post_z,x
        clc
        adc     #POST_SPACING
        inx
        inx
        cpx     #POST_COUNT*2
        bne     :-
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

        ; ---- horizon scenery scrolls against the curve
@scroll:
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

        ; ---- roadside posts move toward the camera and recycle
        ldx     #0
@post:  lda     post_z,x
        sec
        sbc     #ROAD_SPEED
        cmp     #POST_ZMIN
        bcs     :+
        clc
        adc     #POST_SPACING*POST_COUNT
:       sta     post_z,x
        inx
        inx
        cpx     #POST_COUNT*2
        bne     @post

        RW a8
        rts

;-------------------------------------------------------------------------------
; Build the per-scanline road tables for the 128 lines below the horizon.
;   hofs(s) = 128 - (curve * K[s]) >> 8       (curve bends the far road)
;   vofs(s) selects copy A or copy B of the road image (light/dark band),
;           band = ((Z[s] + camz) & BAND_MASK) != 0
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

        ldx     #0                      ; s*2
        ldy     #4                      ; offset into table data
@line:  RW a8
        lda     KTab,x
        sta     M7A
        lda     KTab+1,x
        sta     M7A
        lda     curve
        sta     M7B
        RW a16
        lda     MPYM                    ; (curve * K) >> 8, signed
        sta     road_off,x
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
        lda     #32                     ; copy B starts at map row 128
        bra     :++
:       lda     #($400 - HORIZON)       ; copy A: line 96 shows row 0
:       sta     (zp_v),y

        iny
        iny
        inx
        inx
        cpx     #128                    ; skip second repeat header
        bne     :+
        iny
:       cpx     #ROAD_LINES*2
        bne     @line
        RW a8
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

        ldx     #BEAM_S0*2
        ldy     #6 + BEAM_S0*4
BeamLine:
        lda     road_off,x
        clc
        adc     #128
        sta     bcx
        lda     BeamHW,x
        sta     bhw
        BEAM_SIDE beam_off, beam_dis
        iny
        iny
        BEAM_SIDE beam_off+2, beam_dis+2
        iny
        iny
        inx
        inx
        cpx     #128                    ; skip the second repeat header
        bne     :+
        iny
:       cpx     #(BEAM_S1+1)*2
        beq     :+
        jmp     BeamLine
:       RW a8
        rts
