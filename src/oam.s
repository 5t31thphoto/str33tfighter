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

        jsr     DrawSpark
        ldx     #0
        jsr     DrawProjectile
        ldx     #2
        jsr     DrawProjectile

        ; attacker drawn in front of the other car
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
        jsr     DrawPosts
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
        lda     oam_idx
        cmp     #128
        bcs     @far
        lda     oam_y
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
        lda     oam_y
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
        adc     oam_y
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
        lda     oam_y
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
        lda     p_hide,x                ; 88 MPH flicker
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
        lda     #CAR_GROUND - 87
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
        clc
        adc     CarDoorTile,x           ; p_door is DOOR_HALF (0) or DOOR_OPEN (64)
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
DrawPosts:
        RW_assume a16i16
        ldx     #0
@post:  phx
        lda     post_z,x
        lsr
        lsr
        lsr
        lsr
        lsr                             ; z >> 5
        cmp     #256
        bcs     @skip
        tay
        lda     SofZ,y
        and     #$00FF
        cmp     #ROAD_LINES
        bcs     @skip
        sta     tmp0                    ; s
        tay
        lda     PostOfS,y
        and     #$00FF
        cmp     #$00FF
        beq     @skip
        asl
        tay                             ; post kind * 2
        stz     oam_big                 ; posts are 16 wide (tall ones = two stacked 16x16)
        lda     PostBig,y
        sta     post_two
        lda     PostTile,y
        ora     #(OBJ_PRIO2 | OBJ_PAL_MISC) << 8
        sta     oam_attr
        ; sprite top = horizon + s - size + 1
        lda     tmp0
        clc
        adc     #HORIZON + 1
        sec
        sbc     PostSize,y
        sta     oam_y
        lda     #8
        sta     tmp1                    ; half sprite width
        ; offset from road centre: hw(s) * 1.25
        lda     tmp0
        asl
        tax
        lda     HWTab,x
        sta     tmp2
        lsr
        lsr
        clc
        adc     tmp2
        sta     tmp2
        ; centre x = 128 + road_off(s)
        lda     road_off,x
        clc
        adc     #128
        sta     tmp0
        ; right post
        clc
        adc     tmp2
        sec
        sbc     tmp1
        sta     oam_x
        jsr     PostSprite
        ; left post
        lda     tmp0
        sec
        sbc     tmp2
        sec
        sbc     tmp1
        sta     oam_x
        jsr     PostSprite
@skip:  plx
        inx
        inx
        cpx     #POST_COUNT*2
        beq     :+
        jmp     @post
:       rts

;-------------------------------------------------------------------------------
; One post: top 16x16, plus the lower 16x16 (tile + 2 rows) for tall posts.
PostSprite:
        RW_assume a16i16
        jsr     OamAdd
        lda     post_two
        beq     :+
        lda     oam_y
        pha
        clc
        adc     #16
        sta     oam_y
        lda     oam_attr
        pha
        clc
        adc     #32
        sta     oam_attr
        jsr     OamAdd
        pla
        sta     oam_attr
        pla
        sta     oam_y
:       rts

DrawSky:
        RW_assume a16i16
        lda     #1
        sta     oam_big
        lda     time
        xba
        and     #$00FF                  ; time >> 8
        tax
        lda     SunY,x
        and     #$00FF
        cmp     #$00FF
        beq     :+
        sec
        sbc     #16
        sta     oam_y
        lda     #SUN_X - 16
        sta     oam_x
        lda     #((OBJ_PRIO0 | OBJ_PAL_MISC) << 8) | TILE_SUN
        sta     oam_attr
        jsr     OamAdd
:       lda     MoonY,x
        and     #$00FF
        cmp     #$00FF
        beq     :+
        sec
        sbc     #16
        sta     oam_y
        lda     #MOON_X - 16
        sta     oam_x
        lda     #((OBJ_PRIO0 | OBJ_PAL_MISC) << 8) | TILE_MOON
        sta     oam_attr
        jsr     OamAdd
:       rts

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
; Damage: smoke rising off the car (light when dented, dark and thick when
; wrecked) plus sparks off a wrecked body. Drawn behind the cars, cosmetic.
DrawDamage:
        RW_assume a16i16
        lda     p_dmg,x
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
        lda     #(OBJ_PRIO3 | OBJ_PAL_MISC) << 8
        ldy     p_dmg,x
        cpy     #2
        bne     :+
        lda     #(OBJ_PRIO3 | OBJ_PAL_SMOKE) << 8
:       sta     car_attr
        lda     frame_count             ; puff 1: 32-frame rise
        clc
        adc     DmgPhase,x
        and     #31
        sta     car_r
        ldy     p_dmg,x
        cpy     #2
        beq     :+
        cmp     #20                     ; dented: wisps, not a column
        bcs     @spark
:       lda     #40
        jsr     @puff
        lda     p_dmg,x
        cmp     #2
        bne     @out
        lda     car_r                   ; wrecked: a second column, half a cycle later
        clc
        adc     #16
        and     #31
        sta     car_r
        lda     #28
        jsr     @puff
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
        lda     frame_count
        and     #$00C0
        lsr
        lsr
        lsr
        lsr                             ; 0, 4, 8, 12
        clc
        adc     #30
        adc     car_left
        sta     oam_x
        lda     car_top
        clc
        adc     #44
        sta     oam_y
        jmp     OamAdd
@out:   rts

; a = x offset in the car box; car_r = phase 0..31
@puff:  clc
        adc     car_left
        sta     oam_x
        lda     car_r                   ; drift back as it rises
        lsr
        lsr
        lsr
        clc
        adc     oam_x
        sta     oam_x
        lda     car_r                   ; rises a pixel a frame from the deck
        eor     #$FFFF
        sec
        adc     car_top
        clc
        adc     #30
        sta     oam_y
        lda     car_r
        and     #16
        lsr
        lsr
        lsr                             ; 0 / 2: grows as it rises
        tay
        lda     SmokeTiles,y
        ora     car_attr
        sta     oam_attr
        jmp     OamAdd

DmgPhase:       .word 0, 13
