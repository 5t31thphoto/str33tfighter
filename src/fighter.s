; Str33t Fighter - fight layer: match/round flow, player state machine,
; moves, motion specials, chain combos, jumping + air moves, projectiles,
; throws, counters, hitstop, push boxes.
;
; GROUND                                 AIR (after a jump)
;   A / Up  Jump                           L / R  Barrel Roll left / right
;   Y  Door Slap      (light)              Y      Air Door Chop
;   B  Handbrake Whip (tail swing)         B      Dive Slam (shockwave on landing)
;   X  Exhaust Blast  (projectile)         X      Air Blast
;   L  Brake Check    (throw, beats block) Left/Right  drift
;   R  Nitro Ram      (fast lunge)
;   Hold back = block.
; MOTION SPECIALS (two taps relative to facing, then a button): five per car,
; each car's own, plus Down, Up + Y Hydro Slam for everyone. See tools/moves.py.
; CHAIN COMBOS (button sequences, per car, see tools/moves.py): the first press
; is the normal; each next press while the last hit is connecting cancels into
; the next chain hit. The opponent never leaves hitstun, so it can't be broken.

DIR_B           = 1
DIR_F           = 2
DIR_U           = 3
DIR_D           = 4
MOTION_GAP      = 16                    ; max frames between the two taps
MOTION_BUTTON   = 12                    ; max frames from last tap to the button

LINK_BUFFER     = 12                    ; a chain press counts this many frames early
LINK_GRACE      = 8                     ; ... and this long after the active window
COUNTER_DMG     = 14

TELE_DIST       = 96 << 4               ; 88 MPH: reappear this far behind the opponent

; Jump and air moves
JUMP_LEN        = 32                    ; airborne frames (JumpLift has JUMP_LEN+1 entries)
AIR_DRIFT       = 20                    ; 12.4 px/frame
AIR_NONE        = 0
AIR_ROLL_L      = 2
AIR_ROLL_R      = 4
AIR_DOOR        = 6
AIR_DIVE        = 8
AIR_BLASTM      = 10
LAND_LAG        = 3
DIVE_LAG        = 12

;-------------------------------------------------------------------------------
.include "data/moves.inc"

RollFrameOfT:
.repeat 28, I
        .word FR_ROLL0 + ((I / 3) .mod ROLL_STEPS)
.endrepeat
ThrownFrameOfT:                         ; tumbling away from the hit
.repeat 28, I
        .word FR_ROLL0 + ROLL_STEPS - 1 - ((I / 3) .mod ROLL_STEPS)
.endrepeat

;-------------------------------------------------------------------------------
GameInit:
        RW_assume a8i16
        RW a16
        stz     game_timer
        lda     #1
        sta     round_no
        lda     #$FFFF
        sta     msg11
        sta     msg13
        sta     p_hp_shown
        sta     p_hp_shown+2
        stz     p_trail
        stz     p_trail+2
        stz     p_trail_t
        stz     p_trail_t+2
        stz     p_barflash
        stz     p_barflash+2
        sta     p_wins_shown
        sta     p_wins_shown+2
        stz     p_wins
        stz     p_wins+2
        stz     upl_rr
        stz     cgram_dirty
        stz     stars_dirty
        stz     spark_t
        stz     input_on
        stz     combo_timer
        ldx     #0
:       lda     HudRow2Base,x
        sta     hud_row2,x
        inx
        inx
        cpx     #64
        bne     :-
        lda     #MSG_BLANK
        jsr     SetText11
        lda     #MSG_BLANK
        jsr     SetText13
        jsr     StartRound
        RW a8
        rts

ResetPlayers:
        RW_assume a16i16
        lda     #P1_START_X
        sta     p_x
        lda     #P2_START_X
        sta     p_x+2
        stz     p_facing
        lda     #1
        sta     p_facing+2
        ldx     #0
:       stz     p_vx,x
        stz     p_state,x
        stz     p_timer,x
        stz     p_lift,x
        stz     p_yoff,x
        stz     p_flash,x
        stz     p_stun,x
        stz     p_block,x
        stz     p_hits,x
        stz     p_flames,x
        stz     p_smoke,x
        stz     p_combo,x
        stz     p_d1,x
        stz     p_d2,x
        stz     p_proj_on,x
        stz     p_air,x
        stz     p_airmove,x
        stz     p_cstep,x
        stz     p_cseq,x
        stz     p_cname,x
        stz     p_conf,x
        stz     p_buf,x
        stz     p_buf2,x
        stz     p_counter,x
        stz     p_shake,x
        stz     p_hide,x
        stz     p_gone,x
        stz     c_fire,x
        stz     p_d0,x
        lda     p_facing,x
        sta     p_vflip,x
        lda     #MAX_HP
        sta     p_hp,x
        lda     #FR_IDLE
        sta     p_frame,x
        lda     #DOOR_NONE
        sta     p_door,x
        inx
        inx
        cpx     #4
        bne     :-
        stz     hitstop
        stz     flash_t
        stz     quake_t
        ldy     #0
:       lda     #0
        sta     pt_life,y
        iny
        iny
        cpy     #NPART*2
        bne     :-
        stz     name_timer
        stz     spark_big
        stz     f_melee
        stz     f_unblock
        stz     f_flags
        rts

;-------------------------------------------------------------------------------
GameUpdate:
        RW_assume a8i16
        RW a16
        inc     frame_count
        ldx     game_state
        jsr     (GameJump,x)
        RW a8
        rts

GameJump:
        .addr   StIntro, StIntro, StFight, StKO, StMatchEnd, StFinish, StFatal

StartRound:
        RW_assume a16i16
        jsr     ResetPlayers
        lda     #GS_INTRO
        sta     game_state
        stz     game_timer
        stz     combo_timer
        lda     #MSG_BLANK
        jsr     SetText13
        rts

StIntro:
        RW_assume a16i16
        lda     game_timer
        cmp     #90
        bcs     :+
        lda     round_no
        clc
        adc     #MSG_ROUND_1 - 1
        bra     @text
:       cmp     #140
        bcs     :+
        lda     #MSG_FIGHT
        bra     @text
:       lda     #GS_FIGHT
        sta     game_state
        lda     #MSG_BLANK
@text:  jsr     SetText11
        inc     game_timer
        stz     input_on
        jmp     PlayersUpdate

StFight:
        RW_assume a16i16
        lda     name_timer              ; combo name / COUNTER! fades out
        beq     :+
        dec     name_timer
        bne     :+
        lda     #MSG_BLANK
        jsr     SetText11
:       jsr     FadeCombo
        lda     #1
        sta     input_on
        jmp     PlayersUpdate

; The N HIT COMBO line fades out on its own (also through K.O. / DEMOLISH IT!).
FadeCombo:
        RW_assume a16i16
        lda     combo_timer
        beq     :+
        dec     combo_timer
        bne     :+
        lda     #MSG_BLANK
        jsr     SetText13
:       rts

StKO:
        RW_assume a16i16
        lda     #MSG_KO
        jsr     SetText11
        jsr     FadeCombo
        stz     input_on
        jsr     PlayersUpdate
        inc     game_timer
        ldx     winner
        txa
        eor     #2
        tay
        lda     p_state,y
        cmp     #PS_DAZED
        bne     @norm
        lda     game_timer              ; deciding round: on to DEMOLISH IT!
        cmp     #80
        bcc     @out
        lda     #GS_FINISH
        sta     game_state
        stz     game_timer
        stz     p_state,x               ; winner free to move (PS_IDLE)
        stz     p_d0,x
        stz     p_d1,x
        stz     p_d2,x
        rts
@norm:  lda     game_timer
        cmp     #150
        bcc     @out
        ldx     winner
        lda     p_wins,x
        cmp     #WINS_NEEDED
        bcc     :+
        lda     #GS_MATCHEND
        sta     game_state
        stz     game_timer
        rts
:       inc     round_no
        jsr     StartRound
@out:   rts

StMatchEnd:
        RW_assume a16i16
        jsr     CineTick
        lda     winner
        lsr
        clc
        adc     #MSG_P1_WINS
        jsr     SetText11
        stz     input_on
        jsr     PlayersUpdate
        inc     game_timer
        lda     game_timer
        cmp     #60                     ; a beat of victory first
        bcc     @out
        ldx     winner
        lda     p_bot,x
        bne     @bot
        lda     #MSG_PRESS_ANY_BUTTON   ; a person won: they move things on
        jsr     SetText13
        ldx     winner
        lda     joy_trig,x
        and     #JOY_B | JOY_Y | JOY_START | JOY_A | JOY_X | JOY_L | JOY_R | JOY_SELECT
        bne     @go
        lda     game_timer
        cmp     #60*30                  ; nobody there after 30 s: carry on anyway
        bcs     @go
        rts
@bot:   lda     game_timer              ; a CPU won: a couple of seconds, then on
        cmp     #160
        bcc     @out
@go:    lda     #SC_SELECT              ; back to car select, like the arcade
        sta     scene_req
@out:   rts

; Damage level per car from its health (0 clean, 1 dented, 2 wrecked). A change
; swaps that car's palette set and reloads CGRAM at the next vblank.
UpdateDamage:
        RW_assume a16i16
        ldx     #0
@l:     lda     p_dmg,x                 ; burnt out by a wreck: stays that way
        cmp     #3
        beq     @n
        ldy     #0
        lda     p_hp,x
        cmp     #DMG1_HP
        bcs     :+
        ldy     #1
        cmp     #DMG2_HP
        bcs     :+
        ldy     #2
:       tya
        cmp     p_dmg,x
        beq     @n
        sta     p_dmg,x
        jsr     CarPalSrc
        lda     #1
        sta     cgram_dirty
@n:     inx
        inx
        cpx     #4
        bne     @l
        rts

; p_palsrc / p_palbank for player x from car, alt paint and damage. a16i16.
CarPalSrc:
        RW_assume a16i16
        lda     p_dmg,x
        asl
        tay
        lda     p_car,x                 ; (car*2 + alt) * 2048
        asl
        ora     p_alt,x
        xba
        asl
        asl
        asl
        clc
        adc     CarKfAddr,y
        sta     p_palsrc,x
        lda     CarKfBank,y
        sta     p_palbank,x
        rts

;-------------------------------------------------------------------------------
PlayersUpdate:
        RW_assume a16i16
        lda     hitstop                 ; impact freeze: cars and shots hold still
        beq     @run
        dec     hitstop
        ldx     #0
        jsr     @frozen
        ldx     #2
@frozen:
        lda     p_shake,x
        beq     :+
        dec     p_shake,x
:       inc     p_buf_t,x               ; buffered chain presses don't age while frozen
        inc     p_buf2_t,x
        lda     input_on
        beq     :+
        lda     joy_trig,x
        jsr     ButtonCode
        beq     :+
        jsr     BufPress
:       rts
@run:   ldx     #0
        jsr     PlayerUpdate
        ldx     #2
        jsr     PlayerUpdate
        jsr     UpdateProjectiles
        jsr     UpdateDamage
        jmp     ResolvePush

; x = player index (0/2). a16i16 in and out.
PlayerUpdate:
        RW_assume a16i16
        txa
        eor     #2
        sta     f_opp
        stz     f_cont
        stz     f_trig
        lda     input_on
        beq     :+
        lda     joy_cont,x
        sta     f_cont
        lda     joy_trig,x
        sta     f_trig
        jsr     RecordTaps
:       lda     p_flash,x
        beq     :+
        dec     p_flash,x
:       lda     p_shake,x
        beq     :+
        dec     p_shake,x
:       stz     p_counter,x
        stz     p_flames,x
        stz     p_smoke,x
        lda     p_facing,x              ; sprite mirror follows facing unless a move overrides
        sta     p_vflip,x

        lda     p_state,x               ; states are even: index into PsJump
        cmp     #PS_CINE
        bne     :+
        rts                             ; a wreck script owns this car
:       cmp     #PS_CINE + 2
        bcs     @move
        phx
        tax
        lda     PsJump,x
        plx
        sta     f_tmp
        jsr     @call
        bra     @move
@call:  jmp     (f_tmp)

@move:  ; off the ground the shadowed poses swap for the shadowless one
        lda     p_lift,x
        beq     @mv
        lda     p_frame,x
        cmp     #FR_ROLL0
        bcc     :+
        cmp     #FR_WHIP1
        bcc     @mv
:       lda     #FR_AIR
        sta     p_frame,x
@mv:    ; integrate lateral motion and clamp to the road
        lda     p_x,x
        clc
        adc     p_vx,x
        bpl     :+
        lda     #0
:       cmp     #X_MIN
        bcs     :+
        lda     #X_MIN
:       cmp     #X_MAX
        bcc     :+
        lda     #X_MAX
:       sta     p_x,x
        rts

PsJump: .addr   PsIdle, PsAttack, PsHit, PsBlock, PsKO, PsWin, PsThrown, PsAir, PsLand, PsDazed, PsCine

; Lost the match: rocks on its springs, smoking, waiting for the wreck.
PsDazed:
        RW_assume a16i16
        lda     frame_count
        and     #$0010
        beq     :+
        lda     #FR_HIT
        bra     :++
:       lda     #FR_IDLE
:       sta     p_frame,x
        lda     #DOOR_NONE
        sta     p_door,x
        stz     p_lift,x
        jmp     Friction
PsCine:
        rts

PsHit:
        RW_assume a16i16
        lda     #FR_HIT
        jmp     PsStunned
PsBlock:
        RW_assume a16i16
        lda     #FR_BRAKE
        jmp     PsStunned
PsLand:
        RW_assume a16i16
        lda     #FR_BRAKE               ; squash into the landing
        jmp     PsStunned

;-------------------------------------------------------------------------------
; Motion input history: the last two d-pad taps (relative to facing) + times.
RecordTaps:
        RW_assume a16i16
        lda     f_trig
        and     #JOY_UP
        beq     :+
        lda     #DIR_U
        jsr     PushTap
:       lda     f_trig
        and     #JOY_DOWN
        beq     :+
        lda     #DIR_D
        jsr     PushTap
:       lda     #JOY_LEFT               ; back = away from the opponent
        ldy     p_facing,x
        beq     :+
        lda     #JOY_RIGHT
:       and     f_trig
        beq     :+
        lda     #DIR_B
        jsr     PushTap
:       lda     #JOY_RIGHT              ; forward
        ldy     p_facing,x
        beq     :+
        lda     #JOY_LEFT
:       and     f_trig
        beq     :+
        lda     #DIR_F
        jsr     PushTap
:       rts

PushTap:
        RW_assume a16i16
        pha
        lda     p_d1,x
        sta     p_d0,x
        lda     p_t1,x
        sta     p_t0,x
        lda     p_d2,x
        sta     p_d1,x
        lda     p_t2,x
        sta     p_t1,x
        pla
        sta     p_d2,x
        lda     frame_count
        sta     p_t2,x
        rts

; Out: carry set and a = move id if a motion special was entered this frame.
CheckSpecials:
        RW_assume a16i16
        lda     f_trig
        and     #JOY_A | JOY_B | JOY_X | JOY_Y
        beq     @none
        lda     frame_count             ; button soon enough after the last tap
        sec
        sbc     p_t2,x
        cmp     #MOTION_BUTTON + 1
        bcs     @none
        lda     p_t2,x                  ; taps close enough together
        sec
        sbc     p_t1,x
        cmp     #MOTION_GAP + 1
        bcs     @none
        ldy     p_cari,x
        lda     SpecTable,y
        sta     zp_s
        ldy     #0
@entry: lda     (zp_s),y
        beq     @none
        cmp     p_d1,x
        bne     @next
        iny
        iny
        lda     (zp_s),y
        cmp     p_d2,x
        bne     @next2
        iny
        iny
        lda     (zp_s),y
        and     f_trig
        beq     @next4
        iny
        iny
        lda     (zp_s),y                ; matched: move id
        sta     f_tmp
        tay                             ; projectile specials need a free slot
        lda     MvKind,y
        cmp     #K_BLAST
        bne     :+
        lda     p_proj_on,x
        bne     @none
:       stz     p_d1,x                  ; consume the motion
        stz     p_d2,x
        lda     f_tmp
        sec
        rts
@next4: dey
        dey
@next2: dey
        dey
@next:  tya
        clc
        adc     #8
        tay
        bra     @entry
@none:  clc
        rts

; a = buttons pressed this frame -> chain button code (Y 1, B 2, X 3, R 4), 0 none.
ButtonCode:
        RW_assume a16i16
        bit     #JOY_Y
        beq     :+
        lda     #1
        rts
:       bit     #JOY_B
        beq     :+
        lda     #2
        rts
:       bit     #JOY_X
        beq     :+
        lda     #3
        rts
:       pha                             ; the shoulder toward the opponent (x =
        lda     p_facing,x              ; player) is the chain's R press
        beq     @r
        pla
        and     #JOY_L
        bra     @sh
@r:     pla
        and     #JOY_R
@sh:    beq     :+
        lda     #4
:       rts

; Queue a chain press (a = code): two deep, first come first served, a stale
; press (older than LINK_BUFFER) is replaced.
BufPress:
        RW_assume a16i16
        pha
        lda     p_buf,x
        beq     @one
        lda     frame_count
        sec
        sbc     p_buf_t,x
        cmp     #LINK_BUFFER + 1
        bcs     @one
        lda     p_buf2,x
        bne     @drop
        pla
        sta     p_buf2,x
        lda     frame_count
        sta     p_buf2_t,x
        rts
@one:   pla
        sta     p_buf,x
        lda     frame_count
        sta     p_buf_t,x
        rts
@drop:  pla
        rts

; Does p_buf continue one of this car's chains? Out: carry set, a = next move,
; chain state advanced (p_cseq, p_cstep, and p_cname when the chain completes).
; Entries: length, packed buttons, name, moves for presses 2..5 (14 bytes).
ChainNext:
        RW_assume a16i16
        lda     p_buf,x                 ; candidate = seq | code << (3 * step)
        ldy     p_cstep,x
:       dey
        bmi     :+
        asl
        asl
        asl
        bra     :-
:       ora     p_cseq,x
        sta     f_tmp
        lda     p_cstep,x               ; mask covers presses 1..step+1
        asl
        tay
        lda     ChainMask,y
        sta     f_reach
        ldy     p_cari,x
        lda     ComboTable,y
        tay
@entry: lda     a:0,y                   ; length (0 = end of list)
        beq     @none
        dec     a
        cmp     p_cstep,x               ; must have a press number step+1
        bcc     @next
        lda     a:2,y
        eor     f_tmp
        and     f_reach
        bne     @next
        lda     f_tmp                   ; match
        sta     p_cseq,x
        sty     f_dmg                   ; entry address (scratch)
        lda     p_cstep,x               ; move for press step+1 at +4 + step*2
        asl
        clc
        adc     f_dmg
        tay
        lda     a:4,y
        sta     f_stun                  ; (scratch)
        inc     p_cstep,x
        ldy     f_dmg
        lda     a:0,y
        cmp     p_cstep,x
        bne     :+
        lda     a:4,y                   ; last press: remember the chain's name
        sta     p_cname,x
:       lda     f_stun
        sec
        rts
@next:  tya
        clc
        adc     #14
        tay
        bra     @entry
@none:  clc
        rts

ChainMask:      .word $0007, $003F, $01FF, $0FFF, $7FFF, $7FFF

;-------------------------------------------------------------------------------
PsIdle:
        RW_assume a16i16
        ; face the opponent
        ldy     f_opp
        stz     p_facing,x
        lda     p_x,y
        cmp     p_x,x
        bcs     :+
        lda     #1
        sta     p_facing,x
:       lda     p_facing,x
        sta     p_vflip,x
        ; lateral movement: ease toward the walk speed (or a stop)
        stz     f_tmp
        lda     f_cont
        and     #JOY_RIGHT
        beq     :+
        lda     #WALK_SPEED
        sta     f_tmp
:       lda     f_cont
        and     #JOY_LEFT
        beq     :+
        lda     f_tmp
        sec
        sbc     #WALK_SPEED
        sta     f_tmp
:       lda     f_tmp                   ; vx += (target - vx) / 4
        sec
        sbc     p_vx,x
        cmp     #$8000
        ror
        cmp     #$8000
        ror
        clc
        adc     p_vx,x
        sta     p_vx,x
        cmp     f_tmp                   ; close enough: settle exactly
        beq     :+
        sec
        sbc     f_tmp
        clc
        adc     #3
        cmp     #7
        bcs     :+
        lda     f_tmp
        sta     p_vx,x
:       ; body language: lean into a walk (roll away from the motion), dip the
        ; nose for a moment when a walk stops
        lda     #FR_IDLE
        sta     p_frame,x
        lda     p_vx,x
        bpl     :+
        eor     #$FFFF
        inc     a
:       cmp     #WALK_SPEED * 3 / 4
        bcc     @nolean
        lda     #FR_LEAN
        sta     p_frame,x
        stz     p_vflip,x
        lda     p_vx,x
        bmi     :+
        lda     #1
        sta     p_vflip,x
:       lda     #7
        sta     p_dip,x
        bra     @lean
@nolean:
        lda     p_dip,x
        beq     @lean
        dec     p_dip,x
        lda     f_tmp                   ; still asking to walk: no dip
        bne     @lean
        lda     p_dip,x
        cmp     #6
        bcs     @lean
        lda     #FR_BRAKE
        sta     p_frame,x
@lean:  ; block = holding away from the opponent
        stz     p_block,x
        lda     #JOY_LEFT
        ldy     p_facing,x
        beq     :+
        lda     #JOY_RIGHT
:       and     f_cont
        beq     :+
        lda     #1
        sta     p_block,x
        lda     #FR_BRAKE
        sta     p_frame,x
:       lda     #DOOR_NONE
        sta     p_door,x
        stz     p_lift,x

        ; motion specials first
        jsr     CheckSpecials
        bcc     :+
        jmp     StartMove
:       ; generic moves
        lda     f_trig
        bit     #JOY_A
        beq     :+
        jmp     StartJump
:       bit     #JOY_Y
        beq     :+
        lda     #1                      ; chain starters: Y, B, R
        ldy     #MOVE_DOOR
        jmp     StartNormal
:       bit     #JOY_B
        beq     :+
        lda     #2
        ldy     #MOVE_WHIP
        jmp     StartNormal
:       bit     #JOY_X
        beq     :+
        lda     p_proj_on,x             ; one projectile on screen per car
        bne     @noblast
        lda     #MOVE_BLAST
        jmp     StartMove
@noblast:
        lda     f_trig
:       bit     #JOY_R | JOY_L
        bne     @shoulder
@out:   rts

; L / R are screen directions. Toward the opponent: throw them if touching,
; else the nitro ram. Away from them: a nitro dash that way (turns to go).
@shoulder:
        and     #JOY_R
        beq     :+
        lda     #0                      ; R: right (facing value 0)
        bra     :++
:       lda     #1                      ; L: left
:       pha
        ldy     f_opp
        lda     p_x,y
        cmp     p_x,x
        lda     #0                      ; side the opponent is on
        bcs     :+
        lda     #1
:       cmp     1,s
        bne     @away
        pla
        lda     p_x,y                   ; touching?
        sec
        sbc     p_x,x
        bpl     :+
        eor     #$FFFF
        inc     a
:       cmp     #104 << 4
        bcs     :+
        lda     #MOVE_THROW
        jmp     StartMove
:       lda     #4
        ldy     #MOVE_NITRO
        jmp     StartNormal
@away:  pla
        sta     p_facing,x
        sta     p_vflip,x
        lda     #MOVE_NITRO
        jmp     StartMove

; A normal that may begin a chain: a = button code, y = move.
StartNormal:
        RW_assume a16i16
        stz     p_buf2,x
        sta     p_cseq,x
        lda     #1
        sta     p_cstep,x
        stz     p_cname,x
        tya
        bra     StartLink

; Any move outside a chain (specials, throws, blasts).
StartMove:
        RW_assume a16i16
        stz     p_buf2,x
        stz     p_cstep,x
        stz     p_cseq,x
        stz     p_cname,x
; Next hit of a chain (chain state already advanced). a = move.
StartLink:
        stz     p_conf,x
        pha                             ; the queued press (if any) is next
        lda     p_buf2,x
        sta     p_buf,x
        lda     p_buf2_t,x
        sta     p_buf_t,x
        stz     p_buf2,x
        pla
        sta     p_move,x
        lda     #PS_ATTACK
        sta     p_state,x
        stz     p_timer,x
        stz     p_hits,x
        stz     p_nexthit,x
        stz     p_block,x
        rts

StartJump:
        RW_assume a16i16
        lda     #SFX_JUMP
        jsr     PlaySfx
        lda     #PS_AIR
        sta     p_state,x
        stz     p_air,x
        stz     p_airmove,x
        stz     p_airused,x
        stz     p_block,x
        rts

;-------------------------------------------------------------------------------
PsAttack:
        RW_assume a16i16
        ldy     p_move,x
        lda     MvStartup,y
        sta     f_end1
        clc
        adc     MvActive,y
        sta     f_end2
        clc
        adc     MvRecover,y
        sta     f_end3
        lda     p_timer,x
        cmp     f_end3
        bcc     :+
        ; move finished
        stz     p_state,x
        stz     p_vx,x
        stz     p_lift,x
        lda     #FR_IDLE
        sta     p_frame,x
        lda     #DOOR_NONE
        sta     p_door,x
        rts
:       stz     f_phase
        cmp     f_end1
        bcc     :+
        lda     #1
        sta     f_phase
        lda     p_timer,x
        cmp     f_end2
        bcc     :+
        lda     #2
        sta     f_phase
:       inc     p_timer,x
        lda     MvKind,y
        sta     f_kind

        ; ---- chain: remember the latest attack press
        lda     f_trig
        jsr     ButtonCode
        beq     :+
        jsr     BufPress
:       ; ---- chain link: last hit connected + a fresh press that continues
        ; one of this car's combos -> cancel straight into the next chain hit
        lda     p_conf,x
        beq     @nocancel
        lda     p_cstep,x
        beq     @nocancel
        lda     p_buf,x
        beq     @nocancel
        lda     frame_count
        sec
        sbc     p_buf_t,x
        cmp     #LINK_BUFFER + 1
        bcs     @nocancel
        lda     f_end2
        clc
        adc     #LINK_GRACE
        cmp     p_timer,x
        bcc     @nocancel
        jsr     ChainNext
        bcc     @nocancel
        jmp     StartLink
@nocancel:
        ldy     p_move,x

        ; ---- velocity: dash toward the opponent during startup + active,
        ; then ease out through recovery
        lda     f_phase
        cmp     #2
        bcc     :+
        jsr     Friction
        bra     :+++
:       stz     p_vx,x
        lda     MvDash,y
        ldy     p_facing,x
        beq     :+
        eor     #$FFFF
        inc     a
:       sta     p_vx,x
:       ldy     p_move,x

        ; ---- dust kicked up by a lunge
        lda     f_phase
        cmp     #2
        bcs     :+
        lda     MvDash,y
        cmp     #40
        bcc     :+
        lda     frame_count
        and     #3
        bne     :+
        lda     #<-34                   ; behind the car: opposite its facing
        ora     #$FF00
        jsr     SignByFacing
        jsr     Dust
:       ldy     p_move,x
        ; ---- sprite frame per phase, lift (ground-started air moves)
        lda     f_phase
        beq     @fs
        cmp     #1
        beq     @fa
        lda     MvFrameR,y
        bra     @fset
@fa:    lda     MvFrameA,y
        bra     @fset
@fs:    lda     MvFrame,y
@fset:  sta     p_frame,x
        ; tyre smoke while the handbrake whip is out
        stz     p_smoke,x
        lda     MvFrameA,y
        cmp     #FR_WHIP2
        bne     :+
        lda     f_phase
        beq     :+
        lda     #1
        sta     p_smoke,x
:
        stz     p_lift,x
        lda     f_phase
        cmp     #2
        bcs     @door
        lda     f_kind
        cmp     #K_AIR
        bne     @door
        lda     p_timer,x
        asl
        tay
        lda     LiftTab,y
        sta     p_lift,x
        phy
        ldy     p_move,x
        lda     MvSpin,y
        ply
        cmp     #0
        beq     :+
        lda     RollFrameOfT,y
        sta     p_frame,x
:       ldy     p_move,x

        ; ---- door piece (multi-hit door moves flap the door)
@door:  lda     #DOOR_NONE
        sta     p_door,x
        lda     MvDoor,y
        beq     @flames
        lda     f_phase
        cmp     #1
        beq     :+
        lda     #DOOR_HALF
        sta     p_door,x
        bra     @flames
:       lda     #DOOR_OPEN
        sta     p_door,x
        lda     MvHits,y
        cmp     #2
        bcc     @flames
        lda     p_timer,x
        and     #4
        beq     @flames
        lda     #DOOR_HALF
        sta     p_door,x

        ; ---- exhaust flames (nitro lunge, blast muzzle)
@flames:
        lda     f_kind
        cmp     #K_NITRO
        bne     :+
        lda     f_phase
        cmp     #2
        bcs     @act
        bra     @flame_on
:       cmp     #K_BLAST
        bne     @act
        lda     f_phase
        cmp     #1
        bne     @act
@flame_on:
        lda     #1
        sta     p_flames,x

        ; ---- active frames
@act:   lda     f_kind
        cmp     #K_TELE
        bne     @act2
        lda     f_phase
        bne     :+
        lda     #1                      ; 88 MPH: flicker out during startup
        sta     p_hide,x
        bra     @out
:       cmp     #1
        bne     @out
        lda     p_hits,x
        bne     @act2
        lda     p_timer,x
        dec     a
        cmp     f_end1
        bne     @act2
        jsr     Teleport
@act2:  lda     f_phase
        cmp     #1
        bne     @out
        ldy     p_move,x
        lda     MvFlags,y               ; counter stance: any melee hit is turned back
        and     #F_COUNTER
        beq     :+
        lda     #1
        sta     p_counter,x
        rts
:       lda     f_kind
        cmp     #K_BLAST
        bne     :+
        lda     p_hits,x
        bne     @out
        jmp     SpawnProjectile
:       cmp     #K_THROW
        bne     :+
        lda     p_hits,x
        bne     @out
        jmp     TryThrow
:       lda     p_hits,x                ; melee / air / nitro, possibly multi-hit
        cmp     MvHits,y
        bcs     @out
        lda     p_timer,x
        cmp     p_nexthit,x
        bcc     @out
        jmp     TryHit
@out:   rts

; 88 MPH: reappear TELE_DIST on the far side of the opponent, turned around.
; Does nothing if the opponent is too close to that wall (the hit still comes).
Teleport:
        RW_assume a16i16
        ldy     f_opp
        lda     p_facing,x
        bne     @left
        lda     p_x,y                   ; opponent to the right: land beyond them
        clc
        adc     #TELE_DIST
        cmp     #X_MAX + 1
        bcs     @out
        bra     @set
@left:  lda     p_x,y
        sec
        sbc     #TELE_DIST
        bcc     @out
        cmp     #X_MIN
        bcc     @out
@set:   sta     p_x,x
        lda     p_facing,x
        eor     #1
        sta     p_facing,x
        sta     p_vflip,x
        lda     p_x,x                   ; flash where it lands
        lsr
        lsr
        lsr
        lsr
        sta     spark_x
        lda     #CAR_GROUND - 40
        sta     spark_y
        lda     #8
        sta     spark_t
        lda     #SFX_WHOOSH
        jsr     PlaySfx
@out:   rts

;-------------------------------------------------------------------------------
; Airborne: jump arc from JumpLift, one air move per jump.
PsAir:
        RW_assume a16i16
        lda     #DOOR_NONE
        sta     p_door,x
        lda     #FR_IDLE
        sta     p_frame,x
        ; dive: jump to the falling half of the arc and fall fast
        lda     p_airmove,x
        cmp     #AIR_DIVE
        bne     @rise
        lda     p_air,x
        cmp     #JUMP_LEN / 2
        bcs     :+
        eor     #$FFFF
        sec
        adc     #JUMP_LEN               ; mirror onto the falling side
        sta     p_air,x
:       inc     p_air,x
        inc     p_air,x
@rise:  inc     p_air,x
        lda     p_air,x
        cmp     #JUMP_LEN
        bcc     @aloft

        ; ---- landing
        stz     p_lift,x
        stz     p_air,x
        lda     #<-30                   ; dust off both rear wheels
        ora     #$FF00
        jsr     Dust
        lda     #30
        jsr     Dust
        lda     #PS_LAND
        sta     p_state,x
        lda     #LAND_LAG
        sta     p_stun,x
        lda     p_airmove,x
        stz     p_airmove,x
        cmp     #AIR_DIVE
        bne     :+
        lda     #DIVE_LAG
        sta     p_stun,x
        stz     p_vx,x
        jmp     DiveImpact
:       rts

@aloft: asl
        tay
        lda     JumpLift,y
        sta     p_lift,x
        lda     p_airmove,x
        beq     @free
        inc     p_atimer,x
        tay
        lda     AirJump-2,y
        sta     f_tmp
        jmp     (f_tmp)

@free:  ; air control
        stz     p_vx,x
        lda     f_cont
        and     #JOY_RIGHT
        beq     :+
        lda     #AIR_DRIFT
        sta     p_vx,x
:       lda     f_cont
        and     #JOY_LEFT
        beq     :+
        lda     #($10000 - AIR_DRIFT) & $FFFF
        sta     p_vx,x
:       lda     p_airused,x
        bne     @out
        lda     f_trig
        bit     #JOY_L
        beq     :+
        lda     #AIR_ROLL_L
        bra     @start
:       bit     #JOY_R
        beq     :+
        lda     #AIR_ROLL_R
        bra     @start
:       bit     #JOY_Y
        beq     :+
        lda     #AIR_DOOR
        bra     @start
:       bit     #JOY_B
        beq     :+
        lda     #AIR_DIVE
        bra     @start
:       bit     #JOY_X
        beq     @out
        lda     p_proj_on,x
        bne     @out
        lda     #AIR_BLASTM
@start: sta     p_airmove,x
        stz     p_atimer,x
        stz     p_hits,x
        lda     #1
        sta     p_airused,x
@out:   rts

AirJump: .addr  AirRollL, AirRollR, AirDoor, AirDive, AirBlast

; Barrel roll in the button's direction: dodges one way, hits the other.
AirRollL:
        RW_assume a16i16
        lda     #1
        sta     f_face
        lda     #($10000 - 40) & $FFFF
        bra     AirRoll
AirRollR:
        RW_assume a16i16
        stz     f_face
        lda     #40
AirRoll:
        sta     p_vx,x
        lda     f_face
        sta     p_vflip,x               ; frames spin clockwise; mirrored = rolling left
        lda     p_atimer,x
        cmp     #21
        bcc     :+
        stz     p_airmove,x             ; roll done, still airborne
        rts
:       asl
        tay
        lda     RollFrameOfT,y
        sta     p_frame,x
        lda     p_hits,x
        bne     :+
        lda     #12
        sta     f_dmg
        lda     #22
        sta     f_stun
        lda     #64
        sta     f_knock
        lda     #112
        jmp     AirHit
:       rts

AirDoor:
        RW_assume a16i16
        lda     p_atimer,x
        cmp     #12
        bcc     :+
        stz     p_airmove,x
        rts
:       cmp     #3
        bcs     :+
        lda     #DOOR_HALF
        sta     p_door,x
        rts
:       lda     #DOOR_OPEN
        sta     p_door,x
        lda     p_hits,x
        bne     :+
        lda     p_facing,x
        sta     f_face
        lda     #9
        sta     f_dmg
        lda     #18
        sta     f_stun
        lda     #48
        sta     f_knock
        lda     #108
        jmp     AirHit
:       rts

AirDive:
        RW_assume a16i16
        stz     p_vx,x
        lda     #FR_LEAN
        sta     p_frame,x
        rts

AirBlast:
        RW_assume a16i16
        lda     p_atimer,x
        cmp     #12
        bcc     :+
        stz     p_airmove,x
        rts
:       cmp     #4
        bcc     @out
        cmp     #9
        bcs     @out
        lda     #1
        sta     p_flames,x
        lda     p_atimer,x
        cmp     #4
        bne     @out
        lda     p_proj_on,x
        bne     @out
        lda     #MOVE_BLAST
        sta     p_move,x
        jsr     SpawnProjectile
@out:   rts

; Air hit: a = reach, f_face = direction, f_dmg/f_stun/f_knock (magnitude).
AirHit:
        RW_assume a16i16
        sta     f_reach
        ldy     f_opp
        lda     p_state,y
        cmp     #PS_KO
        beq     @miss
        cmp     #PS_THROWN
        beq     @miss
        lda     f_reach
        jsr     InReach
        bcs     @miss
        lda     #1
        sta     p_hits,x
        lda     f_face
        beq     :+
        lda     f_knock
        eor     #$FFFF
        inc     a
        sta     f_knock
:       stz     f_mode
        ldy     f_opp
        jmp     ApplyHit
@miss:  rts

; Dive Slam landing shockwave: hits a grounded opponent on either side.
DiveImpact:
        RW_assume a16i16
        ldy     f_opp
        lda     p_state,y
        cmp     #PS_KO
        beq     @miss
        cmp     #PS_THROWN
        beq     @miss
        lda     p_lift,y
        bne     @miss
        lda     p_x,y
        sec
        sbc     p_x,x
        sta     f_tmp
        bpl     :+
        eor     #$FFFF
        inc     a
:       lsr
        lsr
        lsr
        lsr
        cmp     #105
        bcs     @miss
        lda     #12
        sta     f_dmg
        lda     #20
        sta     f_stun
        lda     #72
        bit     f_tmp
        bpl     :+
        eor     #$FFFF
        inc     a
:       sta     f_knock
        stz     f_mode
        jmp     ApplyHit
@miss:  rts

;-------------------------------------------------------------------------------
; Range check. x attacker, y defender, a = reach (px), f_face = attack direction
; (0 right, 1 left). Out: carry clear = in reach. Preserves y.
InReach:
        RW_assume a16i16
        sta     f_reach
        lda     p_x,y
        sec
        sbc     p_x,x                   ; dx = defender - attacker
        sta     f_tmp
        lda     f_face
        beq     :+
        lda     f_tmp                   ; facing left: want dx < 0
        eor     #$FFFF
        inc     a
        sta     f_tmp
:       lda     f_tmp
        cmp     #$8000                  ; negative: opponent is behind
        bcs     @out
        lsr
        lsr
        lsr
        lsr
        cmp     f_reach
        beq     :+
        bcs     @out
:       clc
        rts
@out:   sec
        rts

; Melee contact attempt during active frames.
TryHit:
        RW_assume a16i16
        ldy     p_move,x
        lda     MvFlags,y
        sta     f_flags
        ldy     f_opp
        lda     p_state,y
        cmp     #PS_KO
        bne     :+
        rts
:       lda     f_flags                 ; chain hits juggle a tumbling car
        and     #F_JUGGLE
        bne     :+
        lda     p_state,y
        cmp     #PS_THROWN
        beq     @miss2
        lda     f_kind                  ; ground attacks pass under airborne cars
        cmp     #K_AIR
        beq     :+
        lda     p_lift,y
        cmp     #AIRBORNE_LIFT + 1
        bcc     :+
@miss2: rts
:       lda     p_facing,x
        sta     f_face
        phy
        ldy     p_move,x
        lda     MvReach,y
        ply
        jsr     InReach
        bcs     @miss
        inc     p_hits,x
        ldy     p_move,x
        lda     p_timer,x
        clc
        adc     MvGap,y
        sta     p_nexthit,x
        lda     MvDamage,y
        sta     f_dmg
        lda     MvStun,y
        sta     f_stun
        lda     p_cname,x               ; the hit that completes a chain lands
        beq     :+                      ; like a finisher
        lda     f_flags
        ora     #F_FINISH
        sta     f_flags
:       ldy     p_move,x
        lda     MvKnock,y
        ldy     p_cstep,x               ; inside a chain (not its finisher) the
        beq     @kn                     ; push is small so the next hit reaches
        pha
        lda     f_flags
        and     #F_FINISH
        bne     @fin
        pla
        lsr
        lsr
        bra     @kn
@fin:   pla                             ; finisher: sends them well away
        cmp     #64
        bcs     @kn
        lda     #64
@kn:    jsr     SignByFacing
        sta     f_knock
        stz     f_mode
        lda     f_flags
        and     #F_UNBLOCK
        sta     f_unblock
        lda     #1
        sta     f_melee
        ldy     f_opp
        jmp     ApplyHit
@miss:  rts

; Brake-check throw: unblockable, only on grounded cars that are not reeling.
TryThrow:
        RW_assume a16i16
        lda     #1
        sta     p_hits,x                ; one attempt per throw
        ldy     f_opp
        lda     p_state,y
        cmp     #PS_KO
        beq     @whiff
        cmp     #PS_THROWN
        beq     @whiff
        cmp     #PS_HIT
        beq     @whiff
        lda     p_lift,y
        bne     @whiff
        lda     p_facing,x
        sta     f_face
        phy
        ldy     p_move,x
        lda     MvReach,y
        ply
        jsr     InReach
        bcs     @whiff
        ldy     p_move,x
        lda     MvDamage,y
        sta     f_dmg
        lda     MvStun,y
        sta     f_stun
        lda     MvKnock,y
        jsr     SignByFacing
        sta     f_knock
        lda     #1
        sta     f_mode
        stz     f_flags
        stz     f_unblock
        stz     f_melee
        ldy     f_opp
        jmp     ApplyHit
@whiff: rts

; a = value; negated when attacker x faces left
SignByFacing:
        RW_assume a16i16
        pha
        lda     p_facing,x
        beq     :+
        pla
        eor     #$FFFF
        inc     a
        rts
:       pla
        rts

;-------------------------------------------------------------------------------
; Resolve a connecting attack. x = attacker (owner), y = defender.
; f_dmg, f_stun, f_knock (signed), f_mode: 0 normal, 1 throw (unblockable).
; Airborne defenders are knocked out of the air (tumble like a throw).
ApplyHit:
        RW_assume a16i16
        phx                             ; a counter swaps x/y inside: keep the caller's x
        jsr     ApplyHitCore
        plx
        stz     f_melee                 ; hit flags are per hit
        stz     f_unblock
        stz     f_flags
        stz     f_hitpos
        rts

ApplyHitCore:
        RW_assume a16i16
        lda     p_state,y               ; a plain hit on the dazed car: knocked away
        cmp     #PS_DAZED
        bne     :+
        lda     #PS_KO
        sta     p_state,y
        lda     f_knock
        sta     p_vx,y
        lda     #SFX_CRASH
        jsr     PlaySfx
        lda     #GS_MATCHEND
        sta     game_state
        stz     game_timer
        rts
:
        ; counter stance: the defender turns a melee hit straight back
        lda     f_melee
        beq     @nocounter
        lda     p_counter,y
        beq     @nocounter
        lda     #0
        sta     p_counter,y
        sta     f_melee
        phy                             ; roles swap: x = counterer, y = attacker
        txa
        tay
        plx
        phy                             ; counterer jumps to its recovery pose
        ldy     p_move,x
        lda     MvStartup,y
        clc
        adc     MvActive,y
        sta     p_timer,x
        ply
        lda     #COUNTER_DMG
        sta     f_dmg
        lda     #26
        sta     f_stun
        lda     #88
        jsr     SignByFacing
        sta     f_knock
        stz     f_mode
        lda     #1
        sta     f_unblock
        lda     #F_FINISH               ; lands like a finisher
        sta     f_flags
        lda     #MSG_COUNTER
        phy
        jsr     SetText11
        ply
        lda     #60
        sta     name_timer
@nocounter:
        ; spark where the cars meet, at the height of the blow (a projectile
        ; sets its own impact point and f_hitpos)
        lda     f_hitpos
        bne     :+
        lda     p_x,x
        clc
        adc     p_x,y
        lsr
        lsr
        lsr
        lsr
        lsr
        sta     spark_x
        lda     p_lift,x
        clc
        adc     p_lift,y
        lsr
        eor     #$FFFF
        sec
        adc     #CAR_GROUND - 40
        sta     spark_y
:       lda     #8
        sta     spark_t
        stz     spark_big

        lda     p_state,y
        sta     f_was
        lda     f_mode
        bne     @hurt
        lda     f_unblock
        bne     @hurt
        lda     f_was
        cmp     #PS_BLOCK
        beq     @blocked
        cmp     #PS_IDLE
        bne     @hurt
        lda     p_block,y
        beq     @hurt
@blocked:
        lda     #SFX_CLANK
        jsr     PlaySfx
        lda     #2
        jsr     SparkBurst
        lda     #4                      ; small freeze on block
        sta     hitstop
        sta     p_shake,y
        lda     #PS_BLOCK
        sta     p_state,y
        lda     f_stun
        lsr
        sta     p_stun,y
        lda     f_knock
        cmp     #$8000
        ror
        sta     p_vx,y
        lda     f_dmg                   ; chip damage, never lethal
        lsr
        lsr
        lsr
        inc     a
        sta     f_tmp
        lda     p_hp,y
        sec
        sbc     f_tmp
        beq     :+
        bcs     :++
:       jmp     @ko                     ; chip damage finishes a car on its last legs
:       sta     p_hp,y
        rts

@hurt:  ; combo counter: hits landing on a reeling car keep the combo going
        lda     #SFX_HIT
        jsr     PlaySfx
        lda     #1                      ; hit confirmed: the attacker may chain
        sta     p_conf,x
        lda     #5                      ; impact freeze, bigger for bigger hits
        sta     f_tmp
        lda     f_dmg
        cmp     #8
        bcc     :+
        lda     #7
        sta     f_tmp
:       lda     f_dmg
        cmp     #12
        bcc     :+
        lda     #10
        sta     f_tmp
        lda     #1
        sta     spark_big
:       lda     f_flags
        and     #F_FINISH
        beq     :+
        lda     #14
        sta     f_tmp
        lda     #1
        sta     spark_big
:       lda     f_tmp
        sta     hitstop
        sta     p_shake,y
        lda     spark_big               ; impact debris: sparks, fire for big hits
        beq     :+
        jsr     FireBurst
        bra     :++
:       lda     #2
        jsr     SparkBurst
:       lda     f_knock                 ; knocked well back: tyres scrub
        bpl     :+
        eor     #$FFFF
        inc     a
:       cmp     #48
        bcc     :+
        phx
        tyx
        lda     #<-30
        ora     #$FF00
        jsr     Dust
        lda     #30
        jsr     Dust
        plx
:
        lda     f_was
        cmp     #PS_HIT
        beq     :+
        cmp     #PS_THROWN
        beq     :+
        stz     p_combo,x
:       inc     p_combo,x

        ; thrown, or hit while airborne -> tumble; otherwise reel on the ground
        lda     #0
        sta     p_timer,y
        sta     p_air,y
        sta     p_airmove,y
        sta     p_hits,y
        lda     f_mode
        bne     @tumble
        lda     f_flags                 ; launcher: up into a full tumble arc
        and     #F_LAUNCH
        bne     @tumble
        lda     p_lift,y
        beq     @reel
        lda     #14                     ; knocked out of the air: start mid-arc
        sta     p_timer,y
@tumble:
        lda     #PS_THROWN
        bra     :+
@reel:  lda     #PS_HIT
:       sta     p_state,y
        lda     f_stun
        sta     p_stun,y
        lda     f_knock
        sta     p_vx,y
        lda     #2
        sta     p_flash,y
        lda     #DOOR_NONE
        sta     p_door,y
        lda     p_state,y
        cmp     #PS_THROWN
        beq     :+
        lda     #0
        sta     p_lift,y
:       lda     p_hp,y
        sec
        sbc     f_dmg
        beq     @ko
        bcc     @ko
        sta     p_hp,y
        jmp     ShowCombo

@ko:    lda     #SFX_CRASH
        jsr     PlaySfx
        lda     #0
        sta     p_hp,y
        sta     p_lift,y
        lda     #PS_KO
        sta     p_state,y
        lda     #PS_WIN
        sta     p_state,x
        lda     #0
        sta     p_proj_on,x
        sta     p_air,x
        stx     winner
        inc     p_wins,x
        lda     p_wins,x                ; the deciding round: left dazed for the wreck
        cmp     #WINS_NEEDED
        bcc     :+
        lda     #PS_DAZED
        sta     p_state,y
:
        lda     #20                     ; the knockout blow hangs in the air
        sta     hitstop
        sta     p_shake,y
        lda     #GS_KO
        sta     game_state
        stz     game_timer
        jmp     ShowCombo

ShowCombo:
        RW_assume a16i16
        lda     p_cname,x               ; completed chain: its name on the big row
        beq     :+
        phy
        jsr     SetText11
        ply
        lda     #90
        sta     name_timer
        stz     p_cname,x
:       lda     p_combo,x
        cmp     #2
        bcc     @out
        cmp     #9
        bcc     :+
        lda     #9
:       clc
        adc     #MSG_2_HIT_COMBO - 2
        phy
        jsr     SetText13
        ply
        lda     #60
        sta     combo_timer
@out:   rts

;-------------------------------------------------------------------------------
; Projectiles: one per car. Spawned on the first active frame of a blast move.
SpawnProjectile:
        RW_assume a16i16
        lda     #SFX_WHOOSH
        jsr     PlaySfx
        lda     #1
        sta     p_hits,x
        sta     p_proj_on,x
        stz     p_proj_t,x
        ldy     p_move,x
        lda     MvPSpeed,y
        jsr     SignByFacing
        sta     p_proj_speed,x
        lda     MvPLife,y
        sta     p_proj_life,x
        lda     MvDamage,y
        sta     p_proj_dmg,x
        lda     MvStun,y
        sta     p_proj_stun,x
        lda     MvKnock,y
        jsr     SignByFacing
        sta     p_proj_knock,x
        lda     MvPBig,y
        sta     p_proj_big,x
        lda     MvFlags,y
        and     #F_UNBLOCK
        sta     p_proj_ub,x
        lda     p_lift,x                ; fired from the air: stays at that height
        sta     p_proj_lift,x
        lda     #PROJ_PIPE_X
        jsr     SignByFacing
        sta     f_tmp
        lda     p_x,x
        lsr
        lsr
        lsr
        lsr
        clc
        adc     f_tmp
        sta     p_proj_x,x
        sta     p_proj_x0,x
        rts

UpdateProjectiles:
        RW_assume a16i16
        ldx     #0
@each:  lda     p_proj_on,x
        bne     :+
        jmp     @next
:       inc     p_proj_t,x
        lda     p_proj_x,x
        clc
        adc     p_proj_speed,x
        ldy     p_proj_t,x              ; flares out of the pipe: double speed at first
        cpy     #4
        bcs     :+
        clc
        adc     p_proj_speed,x
:       sta     p_proj_x,x
        cmp     #8                      ; off the road / expired
        bcs     :+
        jmp     @kill
:       cmp     #249
        bcc     :+
        jmp     @kill
:       dec     p_proj_life,x
        bne     :+
        jmp     @kill
:       lda     p_proj_lift,x           ; air shots angle down to the road
        beq     :+
        dec     a
        dec     a
        bpl     @lift_ok
        lda     #0
@lift_ok:
        sta     p_proj_lift,x
:       txa
        eor     #2
        tay
        ; clash with the other car's projectile
        lda     p_proj_on,y
        beq     @vs_car
        lda     p_proj_x,x
        sec
        sbc     p_proj_x,y
        bpl     :+
        eor     #$FFFF
        inc     a
:       cmp     #12
        bcs     @vs_car
        lda     p_proj_x,x
        sta     spark_x
        lda     #PROJ_Y + 8
        sta     spark_y
        lda     #8
        sta     spark_t
        lda     p_proj_big,x            ; big fireballs survive a clash
        bne     :+
        stz     p_proj_on,x
:       lda     p_proj_big,y
        beq     :+
        jmp     @next
:       lda     #0
        sta     p_proj_on,y
        bra     @next
@vs_car:
        lda     p_state,y
        cmp     #PS_KO
        beq     @next
        cmp     #PS_THROWN
        beq     @next
        lda     p_lift,y                ; height difference: jump over / under it
        sec
        sbc     p_proj_lift,x
        bpl     :+
        eor     #$FFFF
        inc     a
:       cmp     #13
        bcs     @next
        lda     p_x,y
        lsr
        lsr
        lsr
        lsr
        sec
        sbc     p_proj_x,x
        bpl     :+
        eor     #$FFFF
        inc     a
:       cmp     #PROJ_HIT_RANGE
        bcs     @next
        stz     p_proj_on,x
        lda     p_proj_dmg,x
        sta     f_dmg
        lda     p_proj_stun,x
        sta     f_stun
        lda     p_proj_knock,x
        sta     f_knock
        stz     f_mode
        stz     f_melee
        stz     f_flags
        lda     p_proj_ub,x
        sta     f_unblock
        lda     p_proj_x,x              ; impact at the fireball, on the car's flank
        sta     spark_x
        lda     #PROJ_Y + 2
        sec
        sbc     p_proj_lift,x
        sta     spark_y
        lda     #1
        sta     f_hitpos
        sty     f_opp
        phx
        jsr     ApplyHit
        plx
        bra     @next
@kill:  stz     p_proj_on,x
@next:  inx
        inx
        cpx     #4
        beq     :+
        jmp     @each
:       rts

;-------------------------------------------------------------------------------
; Hit/block/landing stun. a = sprite frame to show.
PsStunned:
        RW_assume a16i16
        sta     p_frame,x
        lda     #DOOR_NONE
        sta     p_door,x
        stz     p_lift,x
        jsr     Friction
        dec     p_stun,x
        bne     :+
        stz     p_state,x               ; PS_IDLE
:       rts

; Thrown / knocked out of the air: tumbles, then lands reeling.
PsThrown:
        RW_assume a16i16
        lda     #DOOR_NONE
        sta     p_door,x
        inc     p_timer,x
        lda     p_timer,x
        cmp     #27
        bcc     @arc
        cmp     #27 + 7                 ; hits the road, bounces once
        bcs     @land
        sec
        sbc     #27
        asl
        tay
        lda     BounceTab,y
        sta     p_lift,x
        lda     #FR_HIT
        sta     p_frame,x
        jmp     Friction
@land:  stz     p_lift,x
        lda     #PS_HIT
        sta     p_state,x
        lda     #14
        sta     p_stun,x
        lda     #FR_HIT
        sta     p_frame,x
        rts
@arc:   asl
        tay
        lda     LiftTab,y
        sta     p_lift,x
        lda     ThrownFrameOfT,y
        sta     p_frame,x
        rts

BounceTab:      .word 0, 3, 5, 6, 5, 3, 0

PsKO:
        RW_assume a16i16
        lda     #FR_HIT
        sta     p_frame,x
        lda     #DOOR_NONE
        sta     p_door,x
        stz     p_lift,x
        jsr     Friction
        lda     p_yoff,x                ; falls behind: slides off the bottom
        cmp     #160
        bcs     :+
        inc     a
        inc     a
        sta     p_yoff,x
:       rts

PsWin:
        RW_assume a16i16
        lda     #FR_IDLE
        sta     p_frame,x
        lda     #DOOR_NONE
        sta     p_door,x
        stz     p_lift,x
        stz     p_vx,x
        rts

; vx -= vx/8 (signed)
Friction:
        RW_assume a16i16
        lda     p_vx,x
        cmp     #$8000
        ror
        cmp     #$8000
        ror
        cmp     #$8000
        ror
        sta     f_tmp
        lda     p_vx,x
        sec
        sbc     f_tmp
        sta     p_vx,x
        cmp     #$FFF8                  ; snap tiny residuals to zero
        bcs     :+
        cmp     #8
        bcs     :++
:       stz     p_vx,x
:       rts

;-------------------------------------------------------------------------------
; Keep the cars at least MIN_SEP apart. Either side works (cars can cross by
; jumping over each other); airborne cars pass over without pushing.
ResolvePush:
        RW_assume a16i16
        bra     @go
@quit:  rts
@go:    lda     p_state
        cmp     #PS_KO
        beq     @quit
        lda     p_state+2
        cmp     #PS_KO
        beq     @quit
        lda     p_lift
        cmp     #AIRBORNE_LIFT + 1
        bcs     @quit
        lda     p_lift+2
        cmp     #AIRBORNE_LIFT + 1
        bcs     @quit
        ; left / right car indices
        ldx     #0
        ldy     #2
        lda     p_x+2
        cmp     p_x
        bcs     :+
        ldx     #2
        ldy     #0
:       lda     p_x,y
        sec
        sbc     p_x,x                   ; d = right - left (>= 0)
        cmp     #MIN_SEP
        bcs     @out
        eor     #$FFFF
        sec
        adc     #MIN_SEP                ; over = MIN_SEP - d
        sta     f_tmp
        lsr
        sta     f_end1                  ; half
        lda     p_x,x
        sec
        sbc     f_end1
        sta     p_x,x
        lda     f_tmp
        sec
        sbc     f_end1
        clc
        adc     p_x,y
        sta     p_x,y
        ; clamp to the road, then make room against the edge
        lda     p_x,x
        cmp     #X_MIN
        bcs     :+
        lda     #X_MIN
        sta     p_x,x
:       lda     p_x,y
        cmp     #X_MAX
        bcc     :+
        lda     #X_MAX
        sta     p_x,y
:       lda     p_x,y
        sec
        sbc     p_x,x
        cmp     #MIN_SEP
        bcs     @out
        lda     p_x,x
        cmp     #X_MIN
        bne     :+
        clc
        adc     #MIN_SEP
        sta     p_x,y
        rts
:       lda     p_x,y
        sec
        sbc     #MIN_SEP
        sta     p_x,x
@out:   rts

;-------------------------------------------------------------------------------
; a = message id; copies the pre-centred row from MsgTable if it changed.
; Row 11 message. The short fight calls have big chrome versions (rows 10-11).
SetText11:
        RW_assume a16i16
        cmp     msg11
        beq     @out
        sta     msg11
        phx
        asl
        tax
        lda     BigMsgIdx,x
        cmp     #$FFFF
        beq     @small
        tax                             ; copy the two big rows
        ldy     #0
:       lda     f:BigMsgTable,x
        sta     txt_row10,y
        lda     f:BigMsgTable+64,x
        sta     txt_row11,y
        inx
        inx
        iny
        iny
        cpy     #64
        bne     :-
        lda     #1
        sta     hud_dirty
        plx
@out:   rts
@small: ldx     #0
:       stz     txt_row10,x
        inx
        inx
        cpx     #64
        bne     :-
        plx
        lda     msg11
        ldy     #.loword(txt_row11)
        jmp     CopyMsgRow

SetText13:
        RW_assume a16i16
        cmp     msg13
        beq     @out
        sta     msg13
        ldy     #.loword(txt_row13)
        jmp     CopyMsgRow
@out:   rts

; a = message id, y = destination row buffer
CopyMsgRow:
        RW_assume a16i16
        phx
        sty     zp_h
        asl
        asl
        asl
        asl
        asl
        asl
        tax
        ldy     #0
:       lda     f:MsgTable,x
        sta     (zp_h),y
        inx
        inx
        iny
        iny
        cpy     #64
        bne     :-
        lda     #1
        sta     hud_dirty
        plx
        rts
