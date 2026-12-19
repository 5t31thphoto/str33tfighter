; Str33t Fighter - Wrecks: Mortal Kombat style finishing moves, as car crashes.
;
; After the deciding round the loser is left dazed and DEMOLISH IT! flashes. The
; winner has FINISH_FRAMES to enter their car's wreck (three taps + button, from
; the right range; see tools/moves.py FATALITIES). A CPU winner usually does it.
; Hitting the dazed car just knocks it away; waiting it out lets it roll off.
;
; A wreck is a little script (one per car, below): timed steps that drive both
; cars (moves, launches with gravity, rolls, landing on a floor, palettes,
; vanishing) and spawn effects (explosions, debris, lightning, fire trails,
; burning, screen flash and shake). Cars in a script are in PS_CINE and ignore
; the fight logic.

FINISH_FRAMES   = 300
GRAV            = 3                     ; 1/16 px per frame^2
NPART           = 12
PT_FIRE         = 1
PT_SMOKE        = 2
PT_SPARK        = 3
PT_DEBRIS       = 4
PT_DUST         = 5
PT_SHARD        = 6                     ; a roadside prop piece (pt_who = tile), tumbling
CHARGE_DIST     = 92                    ; OP_CHARGE stops this close (px)

; script ops (word ids)
OP_END          = 0
OP_FRAME        = 2                     ; a = sprite frame
OP_MOVE         = 4                     ; a = vx (+ = from the winner toward the loser)
OP_LAUNCH       = 6                     ; a = vx, b = vy up (1/16 px/frame), gravity on
OP_HOP          = 8                     ; jump onto the other car: b must be 96 (64 frames)
OP_FLOOR        = 10                    ; a = landing height (px)
OP_ROLL         = 12                    ; a = 1: barrel roll while it flies
OP_PAL          = 14                    ; a = damage palette (3 = burnt out)
OP_HIDE         = 16                    ; a = 0 shown, 1 flicker, 2 gone
OP_FLAMES       = 18
OP_SMOKE        = 20
OP_DOOR         = 22
OP_BOOMLAND     = 24                    ; a = 1: blow up when it lands
OP_FIRE         = 26                    ; a = 1: keeps burning
OP_BOOM         = 28                    ; a = fireballs
OP_DEBRIS       = 30                    ; a = door panels flung off
OP_SHAKE        = 32                    ; a = frames
OP_FLASH        = 34                    ; a = frames
OP_SFX          = 36
OP_BOLT         = 38                    ; lightning strike
OP_TRAIL        = 40                    ; two fire trails where the car stood
OP_FLASHCAR     = 42                    ; a = frames of white car
OP_CHARGE       = 44                    ; a = vx; next step when the cars meet
OP_BIGBOOM      = 46                    ; the full explosion

W = 2                                   ; who: the winner
L = 0                                   ; ... or the loser

.macro FX op, who, aa, bb, wait
        .word op, who, aa, bb, wait
.endmacro

;-------------------------------------------------------------------------------
; DEMOLISH IT! window
StFinish:
        RW_assume a16i16
        lda     game_timer
        and     #$0010
        bne     :+
        lda     #MSG_DEMOLISH_IT
        bra     :++
:       lda     #MSG_BLANK
:       jsr     SetText11
        jsr     FadeCombo
        inc     game_timer
        ldx     winner
        lda     p_bot,x
        beq     @human
        lda     game_timer              ; a CPU winner makes up its mind
        cmp     #70
        bne     @play
        jsr     Rand16
        and     #3
        beq     @play
        jmp     StartFatality
@human: jsr     CheckFatality
        bcc     @play
        jmp     StartFatality
@play:  lda     #1
        sta     input_on
        jsr     PlayersUpdate
        lda     game_state
        cmp     #GS_FINISH
        bne     @out                    ; the winner knocked the wreck away instead
        lda     game_timer
        cmp     #FINISH_FRAMES
        bcc     @out
        lda     winner                  ; time's up: it rolls off like a normal KO
        eor     #2
        tay
        lda     #PS_KO
        sta     p_state,y
        lda     #GS_MATCHEND
        sta     game_state
        stz     game_timer
@out:   rts

; y = this car's FatalTab entry (x = player). 14 bytes per car.
FatalEntry:
        RW_assume a16i16
        lda     p_cari,x
        asl
        asl
        asl
        sec
        sbc     p_cari,x
        clc
        adc     #.loword(FatalTab)
        tay
        rts

; Winner x entered their wreck this frame? Out: carry.
CheckFatality:
        RW_assume a16i16
        lda     input_on
        beq     @no
        jsr     FatalEntry
        lda     a:6,y                   ; button
        and     joy_trig,x
        beq     @no
        lda     a:0,y
        cmp     p_d0,x
        bne     @no
        lda     a:2,y
        cmp     p_d1,x
        bne     @no
        lda     a:4,y
        cmp     p_d2,x
        bne     @no
        lda     frame_count             ; quick enough
        sec
        sbc     p_t2,x
        cmp     #16
        bcs     @no
        lda     p_t2,x
        sec
        sbc     p_t1,x
        cmp     #25
        bcs     @no
        lda     p_t1,x
        sec
        sbc     p_t0,x
        cmp     #25
        bcs     @no
        jsr     CarDist                 ; and from the right range
        sta     f_reach
        lda     a:8,y
        bne     @far
        lda     f_reach
        cmp     #117
        bcs     @no
        sec
        rts
@far:   lda     f_reach
        cmp     #150
        bcc     @no
        sec
        rts
@no:    clc
        rts

; |winner x - loser x| in px. y preserved.
CarDist:
        RW_assume a16i16
        phx
        phy
        ldx     winner
        txa
        eor     #2
        tay
        lda     p_x,y
        sec
        sbc     p_x,x
        bpl     :+
        eor     #$FFFF
        inc     a
:       lsr
        lsr
        lsr
        lsr
        ply
        plx
        rts

; x = winner. Hand both cars to the script.
StartFatality:
        RW_assume a16i16
        jsr     FatalEntry
        lda     a:10,y
        sta     fat_ptr
        lda     a:12,y
        sta     fat_name
        stz     fat_wait
        stz     fat_until
        ldx     #0
@car:   lda     #PS_CINE
        sta     p_state,x
        stz     p_vx,x
        stz     c_vx,x
        stz     c_vy,x
        stz     c_on,x
        stz     c_roll,x
        stz     c_floor,x
        stz     c_boom,x
        stz     c_fire,x
        stz     p_gone,x
        stz     p_hide,x
        stz     p_flames,x
        stz     p_smoke,x
        lda     #DOOR_NONE
        sta     p_door,x
        lda     p_lift,x
        asl
        asl
        asl
        asl
        sta     c_l16,x
        inx
        inx
        cpx     #4
        bne     @car
        ldx     #0
:       stz     pt_life,x
        inx
        inx
        cpx     #NPART*2
        bne     :-
        lda     #MSG_BLANK
        jsr     SetText11
        lda     #MSG_BLANK
        jsr     SetText13
        lda     #GS_FATAL
        sta     game_state
        stz     game_timer
        stz     input_on
        rts

;-------------------------------------------------------------------------------
; The wreck plays out, then TOTALED! and its name.
StFatal:
        RW_assume a16i16
        lda     fat_ptr
        beq     @after
        jsr     RunScript
        jmp     CineTick
@after: lda     game_timer
        bne     :+
        lda     #MSG_TOTALED
        jsr     SetText11
        lda     fat_name
        jsr     SetText13
        lda     #SFX_CRASH
        jsr     PlaySfx
:       inc     game_timer
        lda     game_timer
        cmp     #150
        bcc     :+
        lda     #GS_MATCHEND
        sta     game_state
        stz     game_timer
:       jmp     CineTick

RunScript:
        RW_assume a16i16
        lda     fat_until               ; charging: wait until the cars meet
        beq     @timed
        jsr     CarDist
        cmp     #CHARGE_DIST
        bcc     :+
        rts
:       stz     fat_until
        ldx     winner
        stz     c_vx,x
        bra     @exec
@timed: lda     fat_wait
        beq     @exec
        dec     fat_wait
        rts
@exec:  ldy     fat_ptr
        lda     a:0,y
        bne     :+
        stz     fat_ptr                 ; OP_END
        stz     game_timer
        rts
:       sta     f_op
        lda     a:4,y
        sta     fat_a
        lda     a:6,y
        sta     fat_b
        lda     a:8,y
        sta     fat_wait
        lda     a:2,y                   ; who -> player index
        beq     :+
        lda     winner
        bra     :++
:       lda     winner
        eor     #2
:       tax
        tya
        clc
        adc     #10
        sta     fat_ptr
        phx
        ldx     f_op
        lda     OpJump-2,x
        plx
        sta     f_jmp
        jsr     @call
        lda     fat_until
        bne     @r
        lda     fat_wait
        beq     @exec
@r:     rts
@call:  jmp     (f_jmp)

OpJump: .addr   OpFrame, OpMove, OpLaunch, OpHop, OpFloor, OpRoll, OpPal, OpHide
        .addr   OpFlames, OpSmoke, OpDoor, OpBoomLand, OpFire, OpBoom, OpDebris
        .addr   OpShake, OpFlash, OpSfx, OpBolt, OpTrail, OpFlashCar, OpCharge, OpBigBoom

; ops: x = the car, fat_a / fat_b = arguments. a16i16.
OpFrame:    lda     fat_a
            sta     p_frame,x
            rts
OpMove:     lda     fat_a
            jsr     SignW
            sta     c_vx,x
            rts
OpLaunch:   jsr     OpMove
            lda     fat_b
            sta     c_vy,x
            lda     #1
            sta     c_on,x
            rts
OpHop:      txa                         ; vx = (other x - this x) / 64
            eor     #2
            tay
            lda     p_x,y
            sec
            sbc     p_x,x
            cmp     #$8000
            ror
            cmp     #$8000
            ror
            cmp     #$8000
            ror
            cmp     #$8000
            ror
            cmp     #$8000
            ror
            cmp     #$8000
            ror
            sta     c_vx,x
            lda     fat_b
            sta     c_vy,x
            lda     #1
            sta     c_on,x
            rts
OpFloor:    lda     fat_a
            sta     c_floor,x
            rts
OpRoll:     lda     fat_a
            sta     c_roll,x
            rts
OpPal:      lda     fat_a
            sta     p_dmg,x
            jsr     CarPalSrc
            lda     #1
            sta     cgram_dirty
            rts
OpHide:     stz     p_hide,x
            stz     p_gone,x
            lda     fat_a
            beq     :++
            cmp     #1
            bne     :+
            sta     p_hide,x
            rts
:           lda     #1
            sta     p_gone,x
:           rts
OpFlames:   lda     fat_a
            sta     p_flames,x
            rts
OpSmoke:    lda     fat_a
            sta     p_smoke,x
            rts
OpDoor:     lda     fat_a
            sta     p_door,x
            rts
OpBoomLand: lda     fat_a
            sta     c_boom,x
            rts
OpFire:     lda     fat_a
            sta     c_fire,x
            rts
OpBoom:     lda     fat_a
            jmp     Boom
OpDebris:   lda     fat_a
            jmp     Debris
OpShake:    lda     fat_a
            sta     quake_t
            rts
OpFlash:    lda     fat_a
            sta     flash_t
            rts
OpSfx:      lda     fat_a
            jmp     PlaySfx
OpBolt:     jmp     Bolt
OpTrail:    jmp     Trail
OpFlashCar: lda     fat_a
            sta     p_flash,x
            rts
OpCharge:   jsr     OpMove
            lda     #1
            sta     fat_until
            rts
OpBigBoom:  jmp     BigBoom

; a negated when the winner faces left (so + always points at the loser)
SignW:
        RW_assume a16i16
        phy
        ldy     winner
        pha
        lda     p_facing,y
        beq     :+
        pla
        eor     #$FFFF
        inc     a
        ply
        rts
:       pla
        ply
        rts

;-------------------------------------------------------------------------------
; Per frame while cars are scripted (and after, while the wreck burns).
CineTick:
        RW_assume a16i16
        ldx     #0
        jsr     CineCar
        ldx     #2
        jsr     CineCar
        jsr     PartUpdate
        lda     quake_t
        beq     :+
        dec     quake_t
:       lda     flash_t
        beq     :+
        dec     flash_t
:       rts

CineCar:
        RW_assume a16i16
        lda     p_state,x
        cmp     #PS_CINE
        beq     :+
        rts
:       lda     p_shake,x
        beq     :+
        dec     p_shake,x
:       lda     p_flash,x
        beq     :+
        dec     p_flash,x
:       lda     p_x,x                   ; horizontal (no road clamp: may leave the screen)
        clc
        adc     c_vx,x
        bpl     :+
        lda     #0
:       cmp     #6000
        bcc     :+
        lda     #6000
:       sta     p_x,x
        lda     c_on,x                  ; flight
        beq     @pose
        lda     c_vy,x
        sec
        sbc     #GRAV
        sta     c_vy,x
        clc
        adc     c_l16,x
        sta     c_l16,x
        lda     c_vy,x                  ; falling below its floor: landed
        bpl     @lift
        lda     c_floor,x
        asl
        asl
        asl
        asl
        sta     f_tmp
        lda     c_l16,x
        sec
        sbc     f_tmp
        bpl     @lift
        lda     f_tmp
        sta     c_l16,x
        stz     c_on,x
        stz     c_vx,x
        stz     c_vy,x
        stz     c_roll,x
        lda     #FR_HIT
        sta     p_frame,x
        lda     #12
        sta     p_shake,x
        lda     #6
        sta     quake_t
        lda     #SFX_CLANK
        jsr     PlaySfx
        lda     c_boom,x
        beq     @lift
        stz     c_boom,x
        jsr     BigBoom
@lift:  lda     c_l16,x
        bpl     :+
        lda     #0
:       lsr
        lsr
        lsr
        lsr
        sta     p_lift,x
@pose:  lda     c_roll,x                ; barrel roll while flying
        beq     @noroll
        inc     a
        cmp     #29
        bcc     :+
        lda     #1
:       sta     c_roll,x
        dec     a
        asl
        tay
        lda     RollFrameOfT,y
        sta     p_frame,x
        bra     @fire
@noroll:
        lda     p_lift,x                ; off the ground: the shadowless pose
        beq     @fire
        lda     p_frame,x
        cmp     #FR_ROLL0
        bcc     :+
        cmp     #FR_WHIP1
        bcc     @fire
:       lda     #FR_AIR
        sta     p_frame,x
@fire:  lda     c_fire,x                ; burning wreck
        beq     :+
        jmp     CarBurn
:       rts

CarBurn:
        RW_assume a16i16
        bra     @go
@q:     rts
@go:    lda     p_gone,x
        bne     @q
        lda     frame_count
        and     #3
        bne     @q
        jsr     CarCenter
        jsr     PartAlloc
        bcc     @q
        lda     #PT_FIRE
        sta     pt_type,y
        jsr     Rand16
        and     #$03FF                  ; +-32 px
        sec
        sbc     #$0200
        clc
        adc     f_cx
        sta     pt_x,y
        lda     f_cy
        clc
        adc     #8 << 4
        sta     pt_y,y
        jsr     Rand16
        and     #15
        clc
        adc     #8
        eor     #$FFFF
        inc     a
        sta     pt_vy,y
        lda     #0
        sta     pt_vx,y
        sta     pt_g,y
        jsr     Rand16
        and     #15
        clc
        adc     #18
        sta     pt_life,y
        lda     frame_count             ; and black smoke off it
        and     #7
        bne     @out
        jsr     PartAlloc
        bcc     @out
        lda     #PT_SMOKE
        sta     pt_type,y
        lda     f_cx
        sta     pt_x,y
        lda     f_cy
        sta     pt_y,y
        lda     #<-10
        ora     #$FF00
        sta     pt_vy,y
        jsr     Rand16
        and     #7
        sec
        sbc     #4
        sta     pt_vx,y
        lda     #0
        sta     pt_g,y
        lda     #50
        sta     pt_life,y
@out:   rts

; f_cx / f_cy = centre of car x in 1/16 px, kept on screen. x, y preserved.
CarCenter:
        RW_assume a16i16
        lda     p_x,x
        lsr
        lsr
        lsr
        lsr
        cmp     #12
        bcs     :+
        lda     #12
:       cmp     #244
        bcc     :+
        lda     #244
:       asl
        asl
        asl
        asl
        sta     f_cx
        lda     #CAR_GROUND - 36
        sec
        sbc     p_lift,x
        bpl     :+
        lda     #8
:       cmp     #8
        bcs     :+
        lda     #8
:       asl
        asl
        asl
        asl
        sta     f_cy
        rts

; Free particle slot -> y, carry set (none: carry clear). x preserved.
PartAlloc:
        RW_assume a16i16
        ldy     #0
:       lda     pt_life,y
        beq     :+
        iny
        iny
        cpy     #NPART*2
        bne     :-
        clc
        rts
:       sec
        rts

; Explosion at car x: a = fireballs, plus smoke and sparks.
Boom:
        RW_assume a16i16
        sta     f_cnt
        jsr     CarCenter
@fire:  jsr     PartAlloc
        bcc     @rest
        lda     #PT_FIRE
        sta     pt_type,y
        jsr     Rand16
        and     #$3F
        sec
        sbc     #32
        sta     pt_vx,y
        jsr     Rand16
        and     #$1F
        clc
        adc     #12
        eor     #$FFFF
        inc     a
        sta     pt_vy,y
        lda     #1
        sta     pt_g,y
        jsr     Rand16
        and     #15
        clc
        adc     #22
        sta     pt_life,y
        jsr     @at
        dec     f_cnt
        bne     @fire
@rest:  lda     #2                      ; smoke
        sta     f_cnt
:       jsr     PartAlloc
        bcc     @sparks
        lda     #PT_SMOKE
        sta     pt_type,y
        jsr     Rand16
        and     #$0F
        sec
        sbc     #8
        sta     pt_vx,y
        lda     #<-12
        ora     #$FF00
        sta     pt_vy,y
        lda     #0
        sta     pt_g,y
        lda     #56
        sta     pt_life,y
        jsr     @at
        dec     f_cnt
        bne     :-
@sparks:
        lda     #3
        sta     f_cnt
:       jsr     PartAlloc
        bcc     @done
        lda     #PT_SPARK
        sta     pt_type,y
        jsr     Rand16
        and     #$7F
        sec
        sbc     #64
        sta     pt_vx,y
        jsr     Rand16
        and     #$1F
        clc
        adc     #16
        eor     #$FFFF
        inc     a
        sta     pt_vy,y
        lda     #3
        sta     pt_g,y
        lda     #16
        sta     pt_life,y
        jsr     @at
        dec     f_cnt
        bne     :-
@done:  rts
@at:    jsr     Rand16                  ; start near the centre (+-8 px)
        and     #$00FF
        sec
        sbc     #$0080
        clc
        adc     f_cx
        sta     pt_x,y
        jsr     Rand16
        and     #$00FF
        sec
        sbc     #$0080
        clc
        adc     f_cy
        sta     pt_y,y
        rts

; Door panels flung off car x: a = count.
Debris:
        RW_assume a16i16
        sta     f_cnt
        jsr     CarCenter
:       jsr     PartAlloc
        bcc     @done
        lda     #PT_DEBRIS
        sta     pt_type,y
        txa
        sta     pt_who,y
        jsr     Rand16
        and     #$7F
        sec
        sbc     #64
        sta     pt_vx,y
        jsr     Rand16
        and     #$1F
        clc
        adc     #44
        eor     #$FFFF
        inc     a
        sta     pt_vy,y
        lda     #3
        sta     pt_g,y
        lda     #56
        sta     pt_life,y
        lda     f_cx
        sta     pt_x,y
        lda     f_cy
        sta     pt_y,y
        dec     f_cnt
        bne     :-
@done:  rts

; A car clipped a roadside prop on its side of the road: it shatters. x = player,
; a = prop type (0 lamp, 1 billboard, 2 sign), tmp1 = side (-1 left, +1 right).
; Pieces of the prop itself (poles, lamp head, sign / board panels) cartwheel
; inward over the car with a shower of glass, a crunch and a jolt.
PropSmash:
        RW_assume a16i16
        phy
        asl
        tay
        lda     SmashTiles,y            ; this prop's pieces
        sta     f_tmp
        lda     SmashCount,y
        sta     f_cnt
        lda     p_x,x                   ; impact point: the car's outer flank
        lsr
        lsr
        lsr
        lsr
        bit     tmp1
        bmi     :+
        clc
        adc     #40
        bra     :++
:       sec
        sbc     #40
:       asl
        asl
        asl
        asl
        sta     f_cx
        lda     #(CAR_GROUND - 30) << 4
        sta     f_cy
@piece: jsr     PartAlloc
        bcc     @glass
        lda     #PT_SHARD
        sta     pt_type,y
        lda     f_cnt                   ; cycle through the piece tiles
        and     #3
        asl
        clc
        adc     f_tmp
        phx
        tax
        lda     a:0,x
        plx
        sta     pt_who,y
        jsr     Rand16                  ; fly inward (away from the verge) and up
        and     #$3F
        clc
        adc     #12
        bit     tmp1
        bpl     :+
        eor     #$FFFF
        inc     a
:       eor     #$FFFF                  ; left verge -> +vx, right verge -> -vx
        inc     a
        sta     pt_vx,y
        jsr     Rand16
        and     #$1F
        clc
        adc     #40
        eor     #$FFFF
        inc     a
        sta     pt_vy,y
        lda     #3
        sta     pt_g,y
        lda     #48
        sta     pt_life,y
        lda     f_cx
        sta     pt_x,y
        jsr     Rand16
        and     #$FF
        clc
        adc     f_cy
        sta     pt_y,y
        dec     f_cnt
        bne     @piece
@glass: lda     #6                      ; glass / bulb sparkle
        sta     f_cnt
:       jsr     PartAlloc
        bcc     @fx
        lda     #PT_SPARK
        sta     pt_type,y
        jsr     Rand16
        and     #$7F
        sec
        sbc     #64
        sta     pt_vx,y
        jsr     Rand16
        and     #$1F
        clc
        adc     #24
        eor     #$FFFF
        inc     a
        sta     pt_vy,y
        lda     #2
        sta     pt_g,y
        lda     #20
        sta     pt_life,y
        lda     f_cx
        sta     pt_x,y
        lda     f_cy
        sta     pt_y,y
        dec     f_cnt
        bne     :-
@fx:    lda     #8
        sta     quake_t
        lda     #6
        sta     p_shake,x
        lda     #SFX_CRASH
        jsr     PlaySfx
        ply
        rts

; pieces per prop type: 4 tiles each (lamp, billboard, sign)
SmashTiles:     .word   .loword(SmashLamp), .loword(SmashBB), .loword(SmashSign)
SmashCount:     .word   5, 7, 4
SmashLamp:      .word   TILE_LAMP_L, TILE_POLE_4, TILE_LAMP_S, TILE_POLE_4
SmashBB:        .word   TILE_BB_0_1, TILE_BB_2_1, TILE_POLE_4, TILE_BB_1_1
SmashSign:      .word   TILE_SIGN_16, TILE_POLE_1, TILE_SIGN_8, TILE_POLE_1

; The full explosion: fireballs, panels, burnt-out paint, fire, flash, shake.
BigBoom:
        RW_assume a16i16
        lda     #7
        jsr     Boom
        lda     #2
        jsr     Debris
        lda     #3
        sta     p_dmg,x
        jsr     CarPalSrc
        lda     #1
        sta     cgram_dirty
        sta     c_fire,x
        lda     #24
        sta     quake_t
        lda     #8
        sta     flash_t
        lda     #16
        sta     p_shake,x
        lda     #SFX_CRASH
        jmp     PlaySfx

; Lightning down onto car x.
Bolt:
        RW_assume a16i16
        jsr     CarCenter
        lda     #16 << 4
        sta     f_tmp
        lda     #6
        sta     f_cnt
:       jsr     PartAlloc
        bcc     @fx
        lda     #PT_SPARK
        sta     pt_type,y
        jsr     Rand16
        and     #$7F
        sec
        sbc     #64
        clc
        adc     f_cx
        sta     pt_x,y
        lda     f_tmp
        sta     pt_y,y
        clc
        adc     #22 << 4
        sta     f_tmp
        lda     #0
        sta     pt_vx,y
        sta     pt_vy,y
        sta     pt_g,y
        lda     #10
        sta     pt_life,y
        dec     f_cnt
        bne     :-
@fx:    lda     #6
        sta     flash_t
        sta     quake_t
        sta     p_flash,x
        sta     p_shake,x
        lda     #SFX_CRASH
        jmp     PlaySfx

; Two fire trails running up the road from where car x stood.
Trail:
        RW_assume a16i16
        jsr     CarCenter
        stz     f_cnt
@k:     ldy     f_cnt                   ; step k: distance up the road, lane spread
        lda     TrailY,y
        sta     f_tmp
        lda     TrailX,y
        sta     fat_b
        jsr     PartAlloc
        bcc     @done
        lda     f_cx
        sec
        sbc     fat_b
        jsr     @fire
        jsr     PartAlloc
        bcc     @done
        lda     f_cx
        clc
        adc     fat_b
        jsr     @fire
        lda     f_cnt
        clc
        adc     #2
        sta     f_cnt
        cmp     #8
        bne     @k
@done:  rts
@fire:  sta     pt_x,y
        lda     f_tmp
        sta     pt_y,y
        lda     #PT_FIRE
        sta     pt_type,y
        lda     #0
        sta     pt_vx,y
        sta     pt_vy,y
        sta     pt_g,y
        lda     #160
        sta     pt_life,y
        rts
TrailY:     .word (CAR_GROUND - 6) << 4, (CAR_GROUND - 16) << 4, (CAR_GROUND - 24) << 4, (CAR_GROUND - 30) << 4
TrailX:     .word 26 << 4, 22 << 4, 19 << 4, 17 << 4

PartUpdate:
        RW_assume a16i16
        ldx     #0
@l:     lda     pt_life,x
        beq     @n
        dec     pt_life,x
        lda     pt_x,x
        clc
        adc     pt_vx,x
        sta     pt_x,x
        lda     pt_y,x
        clc
        adc     pt_vy,x
        sta     pt_y,x
        lda     pt_vy,x
        clc
        adc     pt_g,x
        sta     pt_vy,x
@n:     inx
        inx
        cpx     #NPART*2
        bne     @l
        rts

; Dust puff at car x's rear wheel: a = offset from the car centre (px). x, y kept.
Dust:
        RW_assume a16i16
        phy
        sta     f_cnt
        jsr     PartAlloc
        bcc     @out
        lda     #PT_DUST
        sta     pt_type,y
        lda     p_x,x
        lsr
        lsr
        lsr
        lsr
        clc
        adc     f_cnt
        asl
        asl
        asl
        asl
        sta     pt_x,y
        lda     #(CAR_GROUND - 8) << 4
        sta     pt_y,y
        lda     f_cnt                   ; drifts out from under the car
        cmp     #$8000
        ror
        cmp     #$8000
        ror
        sta     pt_vx,y
        lda     #<-6
        ora     #$FF00
        sta     pt_vy,y
        lda     #0
        sta     pt_g,y
        lda     #18
        sta     pt_life,y
@out:   ply
        rts

; a = sparks flying off the hit point (spark_x / spark_y). x, y kept.
SparkBurst:
        RW_assume a16i16
        phy
        sta     f_cnt
:       jsr     PartAlloc
        bcc     @out
        lda     #PT_SPARK
        sta     pt_type,y
        jsr     Rand16
        and     #$3F
        sec
        sbc     #32
        sta     pt_vx,y
        jsr     Rand16
        and     #$1F
        clc
        adc     #14
        eor     #$FFFF
        inc     a
        sta     pt_vy,y
        lda     #3
        sta     pt_g,y
        lda     #12
        sta     pt_life,y
        jsr     HitPos
        dec     f_cnt
        bne     :-
@out:   ply
        rts

; A heavy hit: three fireballs and a puff of smoke at the hit point. x, y kept.
FireBurst:
        RW_assume a16i16
        phy
        lda     #3
        sta     f_cnt
:       jsr     PartAlloc
        bcc     @smoke
        lda     #PT_FIRE
        sta     pt_type,y
        jsr     Rand16
        and     #$1F
        sec
        sbc     #16
        sta     pt_vx,y
        jsr     Rand16
        and     #$0F
        clc
        adc     #8
        eor     #$FFFF
        inc     a
        sta     pt_vy,y
        lda     #0
        sta     pt_g,y
        jsr     Rand16
        and     #7
        clc
        adc     #12
        sta     pt_life,y
        jsr     HitPos
        dec     f_cnt
        bne     :-
@smoke: jsr     PartAlloc
        bcc     @out
        lda     #PT_SMOKE
        sta     pt_type,y
        lda     #0
        sta     pt_vx,y
        sta     pt_g,y
        lda     #<-10
        ora     #$FF00
        sta     pt_vy,y
        lda     #40
        sta     pt_life,y
        jsr     HitPos
@out:   ply
        rts

; particle y at the hit point (spark_x / spark_y in px)
HitPos:
        lda     spark_x
        asl
        asl
        asl
        asl
        sta     pt_x,y
        lda     spark_y
        asl
        asl
        asl
        asl
        sta     pt_y,y
        rts

;-------------------------------------------------------------------------------
; Particles -> OAM (drawn before the cars, so explosions sit in front).
DrawParticles:
        RW_assume a16i16
        ldx     #0
@l:     lda     pt_life,x
        bne     :+
        jmp     @n
:       stz     oam_big
        lda     pt_x,x
        lsr
        lsr
        lsr
        lsr
        sec
        sbc     #8
        sta     oam_x
        lda     pt_y,x
        cmp     #$8000
        ror
        cmp     #$8000
        ror
        cmp     #$8000
        ror
        cmp     #$8000
        ror
        sec
        sbc     #8
        sta     oam_y
        lda     pt_type,x
        cmp     #PT_SHARD
        bne     :+
        lda     pt_who,x                ; prop piece: its own tile, spinning
        ora     #(OBJ_PRIO3 | OBJ_PAL_RS) << 8
        sta     oam_attr
        lda     pt_life,x
        and     #$0C
        xba
        asl
        asl
        asl
        asl
        eor     oam_attr
        sta     oam_attr
        jmp     @add
:       cmp     #PT_FIRE
        bne     @smoke
        lda     pt_life,x               ; flicker between the two flame frames
        lsr
        lsr
        and     #3
        asl
        tay
        lda     FireballTiles,y
        ora     #(OBJ_PRIO3 | OBJ_PAL_MISC) << 8
        jmp     @flip
@smoke: cmp     #PT_SMOKE
        bne     @spark
        ldy     #0
        lda     pt_life,x
        cmp     #36
        bcs     :+
        ldy     #2
:       lda     SmokeTiles,y
        ora     #(OBJ_PRIO3 | OBJ_PAL_SMOKE) << 8
        bra     @flip
@spark: cmp     #PT_DUST
        bne     @spark2
        lda     SmokeTiles              ; small light puff
        ora     #(OBJ_PRIO3 | OBJ_PAL_MISC) << 8
        bra     @flip
@spark2:
        cmp     #PT_SPARK
        bne     @debris
        lda     pt_life,x
        lsr
        and     #3
        asl
        tay
        lda     SparkTiles,y
        ora     #(OBJ_PRIO3 | OBJ_PAL_MISC) << 8
        sta     oam_attr
        bra     @add
@debris:                                ; a door panel, tumbling
        ldy     pt_who,x
        lda     CarPal,y
        ora     #OBJ_PRIO3
        ora     CarTileHi,y
        xba
        ora     CarDoorTile,y
        sta     oam_attr
        lda     #1
        sta     oam_big
        lda     oam_x
        sec
        sbc     #8
        sta     oam_x
        lda     oam_y
        sec
        sbc     #8
        sta     oam_y
        lda     pt_life,x
        and     #$0C
        xba
        asl
        asl
        asl
        asl                             ; bits 2-3 of life -> H/V flip ($40, $80 << 8)
        eor     oam_attr
        sta     oam_attr
        bra     @add
@flip:  sta     oam_attr
        lda     pt_life,x
        and     #8
        beq     @add
        lda     #OBJ_HFLIP << 8
        tsb     oam_attr
@add:   jsr     OamAdd
@n:     inx
        inx
        cpx     #NPART*2
        beq     :+
        jmp     @l
:       rts

;-------------------------------------------------------------------------------
; The wrecks, one per car (same order as the roster).

FatalScript0:                           ; 63 Stingray - Side Pipe Inferno
        FX OP_FRAME,    W, FR_BRAKE, 0, 0
        FX OP_SFX,      W, SFX_WHOOSH, 0, 0
        FX OP_MOVE,     W, <-28, 0, 22  ; backs up
        FX OP_MOVE,     W, 0, 0, 0
        FX OP_FLAMES,   W, 1, 0, 0
        FX OP_SMOKE,    W, 1, 0, 28     ; revs it, tyres smoking
        FX OP_SMOKE,    W, 0, 0, 0
        FX OP_FRAME,    W, FR_LEAN, 0, 0
        FX OP_CHARGE,   W, 160, 0, 0    ; nitro ram
        FX OP_FLAMES,   W, 0, 0, 0
        FX OP_FRAME,    W, FR_BRAKE, 0, 0
        FX OP_SFX,      W, SFX_CRASH, 0, 0
        FX OP_SHAKE,    W, 10, 0, 0
        FX OP_FLASH,    W, 3, 0, 0
        FX OP_BOOM,     L, 2, 0, 0
        FX OP_BOOMLAND, L, 1, 0, 0
        FX OP_ROLL,     L, 1, 0, 0
        FX OP_LAUNCH,   L, 40, 88, 30   ; rolls through the air, blows up on landing
        FX OP_FRAME,    W, FR_IDLE, 0, 70
        FX OP_END,      0, 0, 0, 0

FatalScript1:                           ; Testarossa - Flat Twelve Furnace
        FX OP_ROLL,     W, 1, 0, 0
        FX OP_SFX,      W, SFX_WHOOSH, 0, 0
        FX OP_CHARGE,   W, 56, 0, 0     ; spins into it like a grinder
        FX OP_BOOM,     L, 1, 0, 0
        FX OP_SFX,      L, SFX_HIT, 0, 0
        FX OP_SHAKE,    L, 6, 0, 0
        FX OP_FLASHCAR, L, 2, 0, 9
        FX OP_BOOM,     L, 1, 0, 0
        FX OP_DEBRIS,   L, 1, 0, 0
        FX OP_SFX,      L, SFX_CLANK, 0, 0
        FX OP_SHAKE,    L, 6, 0, 9
        FX OP_BOOM,     L, 1, 0, 0
        FX OP_PAL,      L, 3, 0, 0
        FX OP_FIRE,     L, 1, 0, 0
        FX OP_SFX,      L, SFX_HIT, 0, 0
        FX OP_SHAKE,    L, 6, 0, 9
        FX OP_BOOM,     L, 2, 0, 0
        FX OP_DEBRIS,   L, 1, 0, 0
        FX OP_SFX,      L, SFX_CLANK, 0, 0
        FX OP_SHAKE,    L, 6, 0, 9
        FX OP_ROLL,     W, 0, 0, 0
        FX OP_FRAME,    W, FR_IDLE, 0, 0
        FX OP_MOVE,     W, <-24, 0, 18  ; backs off
        FX OP_MOVE,     W, 0, 0, 12
        FX OP_BIGBOOM,  L, 0, 0, 70
        FX OP_END,      0, 0, 0, 0

FatalScript2:                           ; Countach - Sky High Stampede
        FX OP_FRAME,    W, FR_BRAKE, 0, 0
        FX OP_FLAMES,   W, 1, 0, 0
        FX OP_SFX,      W, SFX_WHOOSH, 0, 22
        FX OP_FRAME,    W, FR_LEAN, 0, 0
        FX OP_CHARGE,   W, 160, 0, 0    ; the bull charges
        FX OP_FLAMES,   W, 0, 0, 0
        FX OP_FRAME,    W, FR_BRAKE, 0, 0
        FX OP_SFX,      W, SFX_CRASH, 0, 0
        FX OP_SHAKE,    W, 10, 0, 0
        FX OP_BOOM,     L, 2, 0, 0
        FX OP_ROLL,     L, 1, 0, 0
        FX OP_BOOMLAND, L, 1, 0, 0
        FX OP_LAUNCH,   L, 0, 176, 24   ; gored clean off the top of the screen
        FX OP_MOVE,     W, <-32, 0, 24
        FX OP_MOVE,     W, 0, 0, 0
        FX OP_FRAME,    W, FR_IDLE, 0, 120
        FX OP_END,      0, 0, 0, 0

FatalScript3:                           ; 69 Charger - Hood Hop Crush
        FX OP_FRAME,    W, FR_BRAKE, 0, 0
        FX OP_SFX,      W, SFX_JUMP, 0, 14
        FX OP_FLOOR,    W, 30, 0, 0     ; lands on the roof
        FX OP_HOP,      W, 0, 96, 64
        FX OP_SFX,      L, SFX_CRASH, 0, 0
        FX OP_SHAKE,    L, 16, 0, 0
        FX OP_PAL,      L, 3, 0, 0
        FX OP_DEBRIS,   L, 2, 0, 0
        FX OP_FRAME,    L, FR_HIT, 0, 0
        FX OP_FLASHCAR, L, 3, 0, 30
        FX OP_FIRE,     L, 1, 0, 24
        FX OP_BOOM,     L, 7, 0, 0      ; it blows, throwing the Charger clear
        FX OP_FLASH,    L, 8, 0, 0
        FX OP_SHAKE,    L, 20, 0, 0
        FX OP_SFX,      L, SFX_CRASH, 0, 0
        FX OP_FLOOR,    W, 0, 0, 0
        FX OP_LAUNCH,   W, <-36, 64, 90
        FX OP_END,      0, 0, 0, 0

FatalScript4:                           ; DeLorean - Outatime
        FX OP_FRAME,    W, FR_BRAKE, 0, 0
        FX OP_FLAMES,   W, 1, 0, 0
        FX OP_SFX,      W, SFX_WHOOSH, 0, 24
        FX OP_BOLT,     L, 0, 0, 14
        FX OP_BOLT,     L, 0, 0, 10
        FX OP_HIDE,     L, 1, 0, 0
        FX OP_BOLT,     L, 0, 0, 16
        FX OP_HIDE,     L, 2, 0, 0      ; gone
        FX OP_TRAIL,    L, 0, 0, 0      ; two fire trails where it stood
        FX OP_FLASH,    L, 10, 0, 0
        FX OP_SHAKE,    L, 12, 0, 0
        FX OP_SFX,      L, SFX_CRASH, 0, 40
        FX OP_FLAMES,   W, 0, 0, 0
        FX OP_FRAME,    W, FR_IDLE, 0, 90
        FX OP_END,      0, 0, 0, 0

FatalScript5:                           ; 930 Turbo - Oversteer Oblivion
        FX OP_FRAME,    W, FR_WHIP1, 0, 0
        FX OP_SMOKE,    W, 1, 0, 0
        FX OP_SFX,      W, SFX_WHOOSH, 0, 8
        FX OP_FRAME,    W, FR_WHIP2, 0, 0   ; the tail comes round
        FX OP_SFX,      L, SFX_CRASH, 0, 0
        FX OP_SHAKE,    L, 8, 0, 0
        FX OP_BOOM,     L, 1, 0, 0
        FX OP_ROLL,     L, 1, 0, 0
        FX OP_BOOMLAND, L, 1, 0, 0
        FX OP_LAUNCH,   L, 96, 56, 14   ; cartwheels off the road
        FX OP_FRAME,    W, FR_WHIP1, 0, 10
        FX OP_SMOKE,    W, 0, 0, 0
        FX OP_FRAME,    W, FR_IDLE, 0, 70
        FX OP_END,      0, 0, 0, 0
