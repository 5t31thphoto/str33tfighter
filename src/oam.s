; Str33t Fighter - sprite list (shadow OAM) builder
; Sprite-vs-sprite priority is OAM order, so draw front to back:
;   hit spark, doors, cars, roll shadows, roadside posts, sun/moon.

BuildOam:
        RW_assume a8i16
        RW a16i16
        ; hide all 128 sprites: x=0, y=240, small
        ldx     #0
        lda     #$F000
:       sta     shadow_oam,x
        inx
        inx
        inx
        inx
        cpx     #512
        bne     :-
:       stz     shadow_oam,x            ; clear high table (x=512..543)
        inx
        inx
        cpx     #512+32
        bne     :-
        stz     oam_idx
        ldx     #0                      ; per-scanline-band tile budget
:       stz     line_tiles,x
        inx
        inx
        cpx     #28*2
        bne     :-
        lda     #1                      ; gameplay sprites always get their tiles
        sta     oam_ess
        stz     oam_dy                  ; screen shake: everything jolts 2 px
        lda     quake_t
        beq     :++
        lda     frame_count
        and     #2
        beq     :+
        lda     #$FFFC
:       clc
        adc     #2
        sta     oam_dy
:       jsr     DrawParticles           ; wreck effects in front of everything
        jsr     DrawSpark
        ldx     #0
        jsr     DrawProjectile
        ldx     #2
        jsr     DrawProjectile

        ; a wreck: the winner in front. Otherwise the attacker is in front.
        lda     p_state
        cmp     #PS_CINE
        bne     @nocine
        ldx     winner
        jsr     DrawCar
        lda     winner
        eor     #2
        tax
        jsr     DrawCar
        bra     @cars_done
@nocine:
        lda     p_state+2
        cmp     #PS_ATTACK
        bne     @p1first
        lda     p_state
        cmp     #PS_ATTACK
        beq     @p1first
        ldx     #2
        jsr     DrawCar
        ldx     #0
        jsr     DrawCar
        bra     @cars_done
@p1first:
        ldx     #0
        jsr     DrawCar
        ldx     #2
        jsr     DrawCar
@cars_done:
        stz     oam_ess                 ; scenery only draws where the budget allows
        ldx     #0
        jsr     DrawDamage
        ldx     #2
        jsr     DrawDamage
        ldx     #0
        jsr     DrawRollShadow
        ldx     #2
        jsr     DrawRollShadow
        jsr     DrawRoadside
        jsr     DrawSky
        RW a8
        rts

;-------------------------------------------------------------------------------
; Add one sprite. In: oam_x (signed), oam_y (signed), oam_attr (tile | attr<<8),
; oam_big (0/1). Off-screen sprites are dropped (y outside -31..223, x outside -32..255).
OamAdd:
        RW_assume a16i16
        phx
        phy
        lda     oam_y                   ; screen shake (callers keep oam_y)
        clc
        adc     oam_dy
        sta     ob_y
        lda     oam_idx
        cmp     #128
        bcs     @far
        lda     ob_y
        clc
        adc     #32
        cmp     #256
        bcs     @far
        lda     oam_x
        clc
        adc     #32
        cmp     #288
        bcc     @vis
@far:   jmp     @skip
@vis:

        ; ---- scanline budget: the PPU fetches at most 34 tiles per line and, when
        ; over, drops tiles from the FIRST sprites (our cars). Track tiles per
        ; 8-line band; non-essential sprites skip if any covered band would overflow.
        lda     ob_y
        bpl     :+
        lda     #0
:       lsr
        lsr
        lsr
        asl
        sta     ob_first                    ; first band * 2
        lda     #15
        ldx     oam_big
        beq     :+
        lda     #31
:       clc
        adc     ob_y
        cmp     #224
        bcc     :+
        lda     #223
:       lsr
        lsr
        lsr
        asl
        sta     ob_last                    ; last band * 2
        lda     #2
        ldx     oam_big
        beq     :+
        lda     #4
:       sta     ob_w                    ; tiles per line
        lda     oam_ess
        bne     @take
        ldx     ob_first
:       lda     line_tiles,x
        clc
        adc     ob_w
        cmp     #35
        bcc     :+
        jmp     @skip
:       inx
        inx
        cpx     ob_last
        bcc     :--
        beq     :--
@take:  ldx     ob_first
:       lda     line_tiles,x
        clc
        adc     ob_w
        sta     line_tiles,x
        inx
        inx
        cpx     ob_last
        bcc     :-
        beq     :-

        lda     oam_idx
        asl
        asl
        tax
        lda     ob_y
        and     #$00FF
        xba
        sta     tmp3
        lda     oam_x
        and     #$00FF
        ora     tmp3
        sta     shadow_oam,x            ; x, y
        lda     oam_attr
        sta     shadow_oam+2,x          ; tile, attributes

        ; high table: bit 0 = x bit 8, bit 1 = size; 4 sprites per byte
        lda     oam_idx
        and     #3
        asl
        tay
        stz     tmp3
        lda     oam_x
        and     #$0100
        beq     :+
        lda     HiX9Mask,y
        sta     tmp3
:       lda     oam_big
        beq     :+
        lda     HiBigMask,y
        ora     tmp3
        sta     tmp3
:       lda     oam_idx
        lsr
        lsr
        tax
        RW a8
        lda     tmp3
        ora     shadow_oam+512,x
        sta     shadow_oam+512,x
        RW a16
        inc     oam_idx
@skip:  ply
        plx
        rts

HiX9Mask:  .word $01, $04, $10, $40
HiBigMask: .word $02, $08, $20, $80

;-------------------------------------------------------------------------------
; Car metasprite: 3x3 grid of 32x32 cells from the player's VRAM slot.
; In: x = player index (0/2). Uses the frame that is (or will be, after this
; vblank) resident in VRAM, so tiles and layout always match.
DrawCar:
        RW_assume a16i16
        lda     p_gone,x                ; vanished (a wreck)
        beq     :+
        rts
:       lda     p_hide,x                ; 88 MPH flicker
        beq     :+
        lda     frame_count
        and     #2
        beq     :+
        rts
:       phx
        ldy     p_cari,x                ; per-car offsets into scratch
        lda     CarDoorX,y
        sta     car_dx
        lda     CarDoorY,y
        sta     car_dy
        lda     CarFlameX1,y
        sta     car_fx1
        lda     CarFlameX2,y
        sta     car_fx2
        lda     CarFlameY,y
        sta     car_fy
        ; screen position
        lda     p_x,x
        lsr
        lsr
        lsr
        lsr
        sec
        sbc     #48
        sta     car_left
        lda     p_shake,x               ; hit: rattle sideways during the freeze
        beq     :++
        lda     frame_count
        and     #1
        beq     :+
        lda     #4
:       dec     a
        dec     a
        clc
        adc     car_left
        sta     car_left
:       lda     #CAR_GROUND - 87
        sec
        sbc     p_lift,x
        clc
        adc     p_yoff,x
        sta     car_top
        lda     camz                    ; 1px road bump, out of phase per car
        lsr
        lsr
        lsr
        lsr
        lsr
        stx     tmp3
        eor     tmp3
        lsr
        and     #1
        clc
        adc     car_top
        sta     car_top

        ; attributes: priority 3, palette by player (or flash), h-flip by facing
        lda     #OBJ_PRIO3
        ora     CarPal,x
        ldy     p_flash,x
        beq     :+
        lda     #OBJ_PRIO3 | OBJ_PAL_FLASH
:       ldy     p_vflip,x
        beq     :+
        ora     #OBJ_HFLIP
:       ora     CarTileHi,x             ; tile bit 8 (P2 slot is in the upper table)
        xba
        sta     car_attr                ; attr in high byte
        stx     car_player

        ; frame metadata
        lda     car_vram,x
        clc
        adc     p_carbase,x
        tay
        lda     CarFrameRow,y
        and     #$00FF
        lsr
        lsr                             ; first cell row
        sta     car_row
        tya
        asl
        tay
        lda     CarFrameMask,y
        sta     car_mask

        ; door piece (drawn before the body so it overlaps the door seam)
        lda     p_door,x
        cmp     #DOOR_NONE
        beq     @cells
        cmp     door_vram,x             ; that pose's tiles not streamed in yet
        bne     @cells
        lda     CarDoorTile,x
        sta     tmp3
        lda     car_attr
        and     #$FF00
        ora     tmp3
        sta     oam_attr
        lda     p_vflip,x
        bne     :+
        lda     car_left
        clc
        adc     #48
        adc     car_dx
        bra     :++
:       lda     car_left
        clc
        adc     #48 - 32
        sec
        sbc     car_dx
:       sta     oam_x
        lda     car_top
        clc
        adc     car_dy
        sta     oam_y
        lda     #1
        sta     oam_big
        jsr     OamAdd

@cells: jsr     DrawFlames
        jsr     DrawSmoke
        lda     #1
        sta     oam_big
        lda     car_row
        sta     car_r
@row:   stz     car_c
@col:   ; mask bit = r*3 + c
        lda     car_r
        asl
        adc     car_r
        adc     car_c
        tay
        lda     car_mask
:       cpy     #0
        beq     :+
        lsr
        dey
        bra     :-
:       and     #1
        beq     @next
        ; x: left + c*32 (mirrored column when flipped)
        ldx     car_player
        lda     car_c
        ldy     p_vflip,x
        beq     :+
        eor     #3
        dec     a                       ; 2 - c
:       asl
        asl
        asl
        asl
        asl
        clc
        adc     car_left
        sta     oam_x
        lda     car_r
        asl
        asl
        asl
        asl
        asl
        clc
        adc     car_top
        sta     oam_y
        ; tile = slot + r*64 + c*4 (low 8 bits; bit 8 is in attr)
        lda     car_r
        asl
        asl
        asl
        asl
        asl
        asl
        sta     tmp3
        lda     car_c
        asl
        asl
        clc
        adc     tmp3
        and     #$00FF
        ora     car_attr
        sta     oam_attr
        jsr     OamAdd
@next:  inc     car_c
        lda     car_c
        cmp     #3
        bne     @col
        inc     car_r
        lda     car_r
        cmp     #3
        bne     @row
        plx
        rts

;-------------------------------------------------------------------------------
; Ground shadow while a car is airborne (barrel roll): end, middle, end(flipped)
DrawRollShadow:
        RW_assume a16i16
        lda     p_gone,x
        beq     :+
        rts
:
        lda     p_lift,x
        beq     @out
        lda     p_yoff,x
        bne     @out
        lda     p_x,x
        lsr
        lsr
        lsr
        lsr
        sec
        sbc     #48
        sta     oam_x
        lda     #CAR_GROUND - 28
        sta     oam_y
        lda     #1
        sta     oam_big
        lda     #((OBJ_PRIO2 | OBJ_PAL_MISC) << 8) | TILE_SHADOW_END
        sta     oam_attr
        jsr     OamAdd
        lda     oam_x
        clc
        adc     #32
        sta     oam_x
        lda     #((OBJ_PRIO2 | OBJ_PAL_MISC) << 8) | TILE_SHADOW_MID
        sta     oam_attr
        jsr     OamAdd
        lda     oam_x
        clc
        adc     #32
        sta     oam_x
        lda     #((OBJ_PRIO2 | OBJ_PAL_MISC | OBJ_HFLIP) << 8) | TILE_SHADOW_END
        sta     oam_attr
        jsr     OamAdd
@out:   rts

;-------------------------------------------------------------------------------
; Roadside posts: each z slot has a post on both shoulders.
DrawRoadside:
        RW_assume a16i16
        stz     oam_big
        stz     bb_set
        lda     obj_near                ; nearest first: it covers the farther ones
        sta     rs_i
        lda     #POST_COUNT
        sta     rs_n
@obj:   ldx     rs_i
        lda     post_z,x
        lsr
        lsr
        lsr
        lsr
        lsr                             ; z >> 5
        cmp     #256
        bcs     @next
        tay
        lda     SofZ,y
        and     #$00FF
        cmp     #ROAD_LINES
        bcs     @next
        sta     rs_s
        lda     hill                    ; ground line of s on this hill
        clc
        adc     #HILL_MAX
        xba
        lsr                             ; * 128
        clc
        adc     rs_s
        tax
        lda     f:HillY,x
        and     #$00FF
        sta     rs_yg
        lda     rs_s                    ; road centre at that line
        asl
        tax
        jsr     RoadOffS
        clc
        adc     #128
        sta     rs_cx
        ldx     rs_i
        lda     obj_kind,x
        bmi     @next                   ; smashed
        sta     rs_kind
        and     #3
        asl
        tax
        jsr     (RsKindJump,x)
@next:  lda     rs_i
        inc     a
        inc     a
        cmp     #POST_COUNT*2
        bcc     :+
        lda     #0
:       sta     rs_i
        dec     rs_n
        bne     @obj
        stz     oam_big
        rts

RsKindJump:     .addr   RsLamps, RsBillboard, RsSign, RsLamps

;-------------------------------------------------------------------------------
; Street lamps, a pair: arms reach over the road (right lamp mirrored).
RsLamps:
        RW_assume a16i16
        ldy     rs_s
        lda     LampP,y
        and     #$00FF
        sta     rs_p
        lda     LampBig,y
        and     #$00FF
        sta     rs_big
        lda     LampX,y
        and     #$00FF
        sta     rs_dx
        lda     rs_cx
        sec
        sbc     rs_dx
        sta     rs_x
        stz     rs_flip
        jsr     @one
        lda     rs_cx
        clc
        adc     rs_dx
        sta     rs_x
        lda     #OBJ_HFLIP << 8
        sta     rs_flip
@one:   lda     rs_yg                   ; head sits on the pole top
        sec
        sbc     rs_p
        sec
        sbc     #16
        sta     oam_y
        lda     rs_x
        sec
        sbc     #8
        sta     oam_x
        lda     #TILE_LAMP_S
        ldy     rs_big
        beq     :+
        lda     #TILE_LAMP_L
:       ora     #(OBJ_PRIO2 | OBJ_PAL_RS) << 8
        ora     rs_flip
        sta     oam_attr
        jsr     OamAdd
        lda     #TILE_POLE_1
        ldy     rs_big
        beq     :+
        lda     #TILE_POLE_4
:       jmp     RsPole

;-------------------------------------------------------------------------------
; Billboard: face on two legs. The nearest big one streams its size into the
; billboard blocks; until that lands it shows the size already there (same ad)
; or the small resident board.
RsBillboard:
        RW_assume a16i16
        ldy     rs_s
        lda     BBCls,y
        and     #$00FF
        cmp     #$00FF
        bne     :+
        rts
:       sta     rs_cls
        lda     BBP,y
        and     #$00FF
        sta     rs_p
        lda     BBX,y
        and     #$00FF
        sta     rs_dx
        lda     rs_kind
        and     #4
        bne     :+
        lda     rs_cx
        sec
        sbc     rs_dx
        bra     :++
:       lda     rs_cx
        clc
        adc     rs_dx
:       sta     rs_x
        stz     rs_flip
        lda     rs_yg
        sec
        sbc     rs_p
        sta     rs_top

        lda     rs_cls                  ; face
        cmp     #2
        bcs     @big
        ldx     #TILE_BB_0
        cmp     #0
        beq     @small
@ad16:  lda     rs_kind                 ; resident 16 px board of this ad
        lsr
        lsr
        lsr
        and     #6
        tax
        lda     BBAd16Tile,x
        tax
@small: stz     oam_big
        txa
        ora     #(OBJ_PRIO2 | OBJ_PAL_RS) << 8
        sta     oam_attr
        lda     rs_x
        sec
        sbc     #8
        sta     oam_x
        lda     rs_top
        sec
        sbc     #16
        sta     oam_y
        jsr     OamAdd
        jmp     @legs

@big:   lda     rs_kind                 ; want = ad * 4 + cls - 2
        lsr
        lsr
        and     #$000C
        clc
        adc     rs_cls
        dec     a
        dec     a
        sta     tmp0
        lda     bb_set                  ; only the nearest big board streams
        bne     :+
        inc     bb_set
        lda     tmp0
        sta     bb_want
:       lda     bb_vram
        cmp     tmp0
        beq     @have
        eor     tmp0                    ; same ad in VRAM at another size?
        and     #$FFFC
        bne     @ad16
        lda     bb_vram
@have:  and     #3                      ; size actually in VRAM (cls - 2)
        sta     tmp1
        lda     #1
        sta     oam_big
        lda     #((OBJ_PRIO2 | OBJ_PAL_RS) << 8) | TILE_BBA
        sta     oam_attr
        lda     rs_top
        sec
        sbc     #32
        sta     oam_y
        lda     tmp1
        cmp     #2
        bcs     @wide                   ; 48 / 64 px: both blocks
        lda     rs_x
        sec
        sbc     #16
        sta     oam_x
        jsr     OamAdd
        bra     @bigdone
@wide:  lda     rs_x
        sec
        sbc     #32
        sta     oam_x
        jsr     OamAdd
        lda     rs_x
        sta     oam_x
        lda     #((OBJ_PRIO2 | OBJ_PAL_RS) << 8) | TILE_BBB
        sta     oam_attr
        jsr     OamAdd
@bigdone:
        stz     oam_big

@legs:  lda     rs_cls
        asl
        tax
        lda     BBLegDX,x
        sta     rs_dx
        lda     rs_x
        pha
        lda     rs_dx
        beq     @one
        lda     rs_x
        sec
        sbc     rs_dx
        sta     rs_x
        jsr     @leg
        pla
        pha
        clc
        adc     rs_dx
        sta     rs_x
@one:   jsr     @leg
        pla
        sta     rs_x
        rts
@leg:   lda     #TILE_POLE_1
        ldy     rs_cls
        cpy     #4
        bcc     :+
        lda     #TILE_POLE_4
:       jmp     RsPole

BBAd16Tile:     .word   TILE_BB_0_1, TILE_BB_1_1, TILE_BB_2_1

;-------------------------------------------------------------------------------
; Curve chevron sign on the verge, on a short pole.
RsSign:
        RW_assume a16i16
        ldy     rs_s
        lda     SignCls,y
        and     #$00FF
        cmp     #$00FF
        bne     :+
        rts
:       sta     rs_cls
        lda     SignP,y
        and     #$00FF
        sta     rs_p
        lda     SignX,y
        and     #$00FF
        sta     rs_dx
        stz     rs_flip
        lda     rs_kind
        and     #4
        bne     :+
        lda     rs_cx
        sec
        sbc     rs_dx
        bra     :++
:       lda     #OBJ_HFLIP << 8
        sta     rs_flip
        lda     rs_cx
        clc
        adc     rs_dx
:       sta     rs_x
        lda     rs_yg
        sec
        sbc     rs_p
        sta     rs_top
        lda     rs_cls
        cmp     #2
        bcs     @big
        tax
        lda     #TILE_SIGN_8
        cpx     #0
        beq     :+
        lda     #TILE_SIGN_16
:       ora     #(OBJ_PRIO2 | OBJ_PAL_RS) << 8
        ora     rs_flip
        sta     oam_attr
        lda     rs_x
        sec
        sbc     #8
        sta     oam_x
        lda     rs_top
        sec
        sbc     #16
        sta     oam_y
        jsr     OamAdd
        bra     @pole
@big:   lda     #1
        sta     oam_big
        lda     #((OBJ_PRIO2 | OBJ_PAL_RS) << 8) | TILE_SIGN_32
        ora     rs_flip
        sta     oam_attr
        lda     rs_x
        sec
        sbc     #16
        sta     oam_x
        lda     rs_top
        sec
        sbc     #32
        sta     oam_y
        jsr     OamAdd
        stz     oam_big
@pole:  lda     #TILE_POLE_1
        ; fall through

;-------------------------------------------------------------------------------
; A pole from the ground line (rs_yg) up rs_p px, centred on rs_x, a = the full
; 16 px pole tile. 16 px pieces stack up from the ground and the last one is
; top-aligned, so the pole ends exactly at both ends; short poles use the 8 px
; piece.
RsPole:
        RW_assume a16i16
        ora     #(OBJ_PRIO2 | OBJ_PAL_RS) << 8
        ora     rs_flip
        sta     oam_attr
        stz     oam_big
        lda     rs_x
        sec
        sbc     #8
        sta     oam_x
        lda     rs_yg
        sec
        sbc     rs_p
        sta     rs_top
        lda     rs_p
        cmp     #16
        bcc     @short
        lda     rs_yg
@loop:  sec
        sbc     #16
        sta     oam_y
        sec
        sbc     rs_top
        bmi     @last
        beq     @last
        jsr     OamAdd
        lda     oam_y
        bra     @loop
@last:  lda     rs_top
        sta     oam_y
        jmp     OamAdd
@short: lda     oam_attr
        and     #$FE00
        ora     #TILE_POLE_1H
        sta     oam_attr
        lda     rs_top                  ; covers [top, top + 8)
        sec
        sbc     #8
        sta     oam_y
        jsr     OamAdd
        lda     rs_p
        cmp     #9
        bcc     :+
        lda     rs_yg                   ; and [ground - 8, ground)
        sec
        sbc     #16
        sta     oam_y
        jsr     OamAdd
:       rts

DrawSky:
        RW_assume a16i16
        lda     #1
        sta     oam_big
        lda     time
        xba
        and     #$00FF                  ; time >> 8
        tax
        lda     SunY,x                  ; sun and moon share one VRAM slot: the
        and     #$00FF                  ; sun wins when both are up
        cmp     #$00FF
        beq     @moon
        stz     sky_want
        ldy     sky_vram
        bne     @done
        sec
        sbc     #16
        clc
        adc     hill                    ; sits on the hill's horizon
        sta     oam_y
        lda     #SUN_X - 16
        sta     oam_x
        lda     #((OBJ_PRIO0 | OBJ_PAL_MISC) << 8) | TILE_SUN
        sta     oam_attr
        jsr     OamAdd
        bra     @done
@moon:  lda     MoonY,x
        and     #$00FF
        cmp     #$00FF
        beq     @done
        ldy     #1
        sty     sky_want
        cpy     sky_vram
        bne     @done
        sec
        sbc     #16
        clc
        adc     hill
        sta     oam_y
        lda     #MOON_X - 16
        sta     oam_x
        lda     #((OBJ_PRIO0 | OBJ_PAL_MISC) << 8) | TILE_MOON
        sta     oam_attr
        jsr     OamAdd
@done:  stz     oam_big
        rts

;-------------------------------------------------------------------------------
DrawSpark:
        RW_assume a16i16
        lda     spark_t
        beq     :+
        dec     spark_t
        lda     #7                      ; frame = (7 - t) >> 1, 0..3
        sec
        sbc     spark_t
        lsr
        asl
        tax
        lda     SparkTiles,x
        ora     #(OBJ_PRIO3 | OBJ_PAL_MISC) << 8
        sta     oam_attr
        lda     spark_x
        sec
        sbc     #8
        sta     oam_x
        lda     spark_y
        sec
        sbc     #8
        sta     oam_y
        stz     oam_big
        jsr     OamAdd
        lda     spark_big               ; heavy hits: a burst of three
        beq     :+
        lda     oam_attr
        eor     #OBJ_HFLIP << 8
        sta     oam_attr
        lda     oam_x
        clc
        adc     #11
        sta     oam_x
        lda     oam_y
        sec
        sbc     #7
        sta     oam_y
        jsr     OamAdd
        lda     oam_attr
        eor     #(OBJ_HFLIP | OBJ_VFLIP) << 8
        sta     oam_attr
        lda     oam_x
        sec
        sbc     #21
        sta     oam_x
        lda     oam_y
        clc
        adc     #12
        sta     oam_y
        jsr     OamAdd
:       rts

;-------------------------------------------------------------------------------
; Exhaust flames (nitro / blast): two 16x16 sprites at the tailpipes, in front
; of the car. Uses car_left/car_top/car_attr from DrawCar; x = player.
DrawFlames:
        RW_assume a16i16
        lda     p_flames,x
        beq     @out
        stz     oam_big
        lda     frame_count
        and     #2
        tay
        lda     NitroTiles,y
        ora     #(OBJ_PRIO3 | OBJ_PAL_MISC) << 8
        sta     oam_attr
        lda     car_top
        clc
        adc     car_fy
        sta     oam_y
        lda     car_fx1
        jsr     @one
        lda     car_fx2
        jsr     @one
@out:   rts
@one:   ldy     p_vflip,x               ; mirrored car: x' = 80 - x
        beq     :+
        eor     #$FFFF
        sec
        adc     #80
:       clc
        adc     car_left
        sta     oam_x
        jmp     OamAdd

; Projectile: fireball (big ones draw a second ball as a trail).
DrawProjectile:
        RW_assume a16i16
        lda     p_proj_on,x
        bne     :+
        rts
:       stz     oam_big
        ; muzzle flare at the tailpipe for the first frames
        lda     p_proj_t,x
        cmp     #6
        bcs     @ball
        and     #6
        tay
        lda     SparkTiles,y
        ora     #(OBJ_PRIO3 | OBJ_PAL_MISC) << 8
        sta     oam_attr
        lda     p_proj_x0,x
        sec
        sbc     #8
        sta     oam_x
        lda     #PROJ_Y - 4
        sec
        sbc     p_proj_lift,x
        sta     oam_y
        jsr     OamAdd
@ball:
        lda     p_proj_t,x
        lsr
        and     #6
        tay
        lda     FireballTiles,y
        ora     #(OBJ_PRIO3 | OBJ_PAL_MISC) << 8
        ldy     p_proj_speed,x
        bpl     :+
        ora     #OBJ_HFLIP << 8
:       sta     oam_attr
        lda     #PROJ_Y
        sec
        sbc     p_proj_lift,x
        sta     oam_y
        lda     p_proj_x,x
        sec
        sbc     #8
        sta     oam_x
        jsr     OamAdd
        lda     oam_y                   ; its shadow on the road
        pha
        lda     #CAR_GROUND - 12
        sta     oam_y
        lda     #((OBJ_PRIO2 | OBJ_PAL_MISC) << 8) | TILE_PSHADOW
        pha
        lda     oam_attr
        tay
        pla
        sta     oam_attr
        jsr     OamAdd
        sty     oam_attr
        pla
        sta     oam_y
        lda     p_proj_big,x
        beq     @out
        lda     oam_y                   ; second, offset ball for the big fireball
        sec
        sbc     #6
        sta     oam_y
        lda     p_proj_speed,x
        bpl     :+
        lda     oam_x
        clc
        adc     #7
        bra     :++
:       lda     oam_x
        sec
        sbc     #7
:       sta     oam_x
        jsr     OamAdd
@out:   rts

; Tyre smoke off the outside rear wheel during the handbrake whip.
DrawSmoke:
        RW_assume a16i16
        lda     p_smoke,x
        beq     @out
        stz     oam_big
        lda     frame_count
        and     #4
        lsr
        tay
        lda     SmokeTiles,y
        ora     #(OBJ_PRIO3 | OBJ_PAL_MISC) << 8
        sta     oam_attr
        lda     #CAR_GROUND - 18
        sta     oam_y
        lda     #48 + 30 - 8            ; outside rear wheel (tail swings toward facing side)
        ldy     p_facing,x
        beq     :+
        lda     #48 - 30 - 8
:       clc
        adc     car_left
        sta     oam_x
        jsr     OamAdd
        lda     oam_y                   ; second puff, drifting up and out
        sec
        sbc     #8
        sta     oam_y
        lda     #10
        ldy     p_facing,x
        beq     :+
        lda     #($10000 - 10) & $FFFF
:       clc
        adc     oam_x
        sta     oam_x
        jmp     OamAdd
@out:   rts

;-------------------------------------------------------------------------------
; Damage: smoke off the deck (light when dented, dark when wrecked) and sparks
; off a wrecked body; the wear itself is in the palettes. Drawn behind the cars.
DrawDamage:
        RW_assume a16i16
        lda     p_gone,x
        bne     :+
        lda     p_dmg,x
        bne     :++
:       rts
:       cmp     #3                      ; burnt out: the wreck's own fire takes over
        bne     :+
        rts
:       lda     p_hide,x
        beq     :+
        rts
:       stz     oam_big
        lda     p_x,x                   ; same box as DrawCar
        lsr
        lsr
        lsr
        lsr
        sec
        sbc     #48
        sta     car_left
        lda     #CAR_GROUND - 87
        sec
        sbc     p_lift,x
        clc
        adc     p_yoff,x
        sta     car_top
        ; smoke: puffs on a 32-frame cycle rise off the deck, swell, sway and
        ; tumble (flip every few frames). Dented: 2 light puffs. Wrecked: 3 dark.
        lda     #(OBJ_PRIO3 | OBJ_PAL_MISC) << 8
        ldy     p_dmg,x
        cpy     #2
        bne     :+
        lda     #(OBJ_PRIO3 | OBJ_PAL_SMOKE) << 8
:       sta     car_attr
        stz     car_c                   ; puff number
@puff:  lda     car_c                   ; phase = frame + car offset + puff * 11
        asl
        asl
        asl
        clc
        adc     car_c
        adc     car_c
        adc     car_c
        adc     frame_count
        adc     DmgPhase,x
        and     #31
        sta     car_r
        lda     car_c                   ; columns at the deck: 40, 30, 50 px in
        asl
        tay
        lda     PuffX,y
        clc
        adc     car_left
        sta     oam_x
        lda     car_r                   ; sway
        lsr
        lsr
        and     #7
        tay
        lda     PuffSway,y
        and     #$00FF
        clc
        adc     oam_x
        sec
        sbc     #2
        sta     oam_x
        lda     car_r                   ; rises a pixel a frame
        eor     #$FFFF
        sec
        adc     car_top
        clc
        adc     #30
        sta     oam_y
        lda     car_r                   ; young puff, then grown
        cmp     #12
        lda     #0
        bcc     :+
        lda     #2
:       tay
        lda     SmokeTiles,y
        ora     car_attr
        sta     oam_attr
        lda     car_r                   ; tumble
        and     #4
        beq     :+
        lda     #OBJ_HFLIP << 8
        tsb     oam_attr
:       jsr     OamAdd
        inc     car_c
        lda     car_c
        cmp     #2
        bcs     :+
        jmp     @puff
:       lda     p_dmg,x
        cmp     #2
        bne     @spark
        lda     car_c
        cmp     #3
        bcs     @spark
        jmp     @puff
@spark: lda     p_dmg,x
        cmp     #2
        bne     @out
        lda     frame_count             ; a spark burst every ~second
        clc
        adc     DmgPhase,x
        and     #63
        cmp     #8
        bcs     @out
        and     #6
        tay
        lda     SparkTiles,y
        ora     #(OBJ_PRIO3 | OBJ_PAL_MISC) << 8
        sta     oam_attr
        lda     frame_count             ; off a rear corner, alternating sides
        and     #$0040
        beq     :+
        lda     #76
:       clc
        adc     #2
        adc     car_left
        sta     oam_x
        lda     car_top
        clc
        adc     #66
        sta     oam_y
        jmp     OamAdd
@out:   rts

DmgPhase:       .word 0, 13
PuffX:          .word 40, 30, 50
PuffSway:       .byte 2, 3, 4, 4, 3, 2, 1, 1
