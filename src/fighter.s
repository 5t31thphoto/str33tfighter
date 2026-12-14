; Str33t Fighter - fight layer: match/round flow, player state machine,
; moves, hit/block resolution and push boxes.
;
; Controls (both pads):
;   Left/Right  move laterally      Hold away from opponent = block (brake lights)
;   Y  Door Slap   (fast, short)     B  Body Check (lunge)
;   A  Barrel Roll Chop (airborne spin, big damage, long recovery)
;   Start  begin match               Select  fast-forward time of day

;-------------------------------------------------------------------------------
; Move data, indexed by move id (MOVE_DOOR=0, MOVE_CHECK=2, MOVE_ROLL=4)
MvStartup:  .word 5, 6, 6
MvActive:   .word 5, 8, 21
MvRecover:  .word 12, 14, 10
MvDamage:   .word 7, 10, 16
MvReach:    .word 66, 92, 96            ; centre-to-centre pixels
MvDash:     .word 0, 56, 32             ; 12.4 px/frame toward opponent (startup+active)
MvStun:     .word 16, 20, 26
MvKnock:    .word 40, 56, 64            ; 12.4 px/frame pushback on hit
MvFrame:    .word FR_IDLE, FR_LEAN, FR_IDLE
MvDoor:     .word 1, 0, 0
MvRoll:     .word 0, 0, 1

RollFrameOfT:
.repeat 28, I
        .word FR_ROLL0 + ((I / 3) .mod ROLL_STEPS)
.endrepeat

;-------------------------------------------------------------------------------
GameInit:
        RW_assume a8i16
        RW a16
        lda     #GS_TITLE
        sta     game_state
        stz     game_timer
        lda     #1
        sta     round_no
        lda     #$FFFF
        sta     msg11
        sta     msg13
        sta     p_hp_shown
        sta     p_hp_shown+2
        sta     p_wins_shown
        sta     p_wins_shown+2
        stz     p_wins
        stz     p_wins+2
        stz     car_vram                ; both VRAM slots hold frame 0 at boot
        stz     car_vram+2
        stz     upl_rr
        stz     cgram_dirty
        stz     stars_dirty
        stz     spark_t
        stz     input_on
        ldx     #0
:       lda     HudRow2Base,x
        sta     hud_row2,x
        inx
        inx
        cpx     #64
        bne     :-
        jsr     ResetPlayers
        lda     #MSG_STR33T_FIGHTER
        jsr     SetText11
        lda     #MSG_BLANK
        jsr     SetText13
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
        rts

;-------------------------------------------------------------------------------
GameUpdate:
        RW_assume a8i16
        RW a16
        ldx     game_state
        jsr     (GameJump,x)
        RW a8
        rts

GameJump:
        .addr   StTitle, StIntro, StFight, StKO, StMatchEnd

StTitle:
        RW_assume a16i16
        lda     #MSG_STR33T_FIGHTER
        jsr     SetText11
        lda     game_timer
        and     #$0020
        beq     :+
        lda     #MSG_PRESS_START
        bra     :++
:       lda     #MSG_BLANK
:       jsr     SetText13
        inc     game_timer
        stz     input_on
        jsr     PlayersUpdate
        lda     joy_trig
        ora     joy_trig+2
        and     #JOY_START
        beq     :+
        stz     p_wins
        stz     p_wins+2
        lda     #1
        sta     round_no
        jsr     StartRound
:       rts

StartRound:
        RW_assume a16i16
        jsr     ResetPlayers
        lda     #GS_INTRO
        sta     game_state
        stz     game_timer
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
        lda     #1
        sta     input_on
        jmp     PlayersUpdate

StKO:
        RW_assume a16i16
        lda     #MSG_KO
        jsr     SetText11
        stz     input_on
        jsr     PlayersUpdate
        inc     game_timer
        lda     game_timer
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
        lda     winner
        lsr
        clc
        adc     #MSG_P1_WINS
        jsr     SetText11
        stz     input_on
        jsr     PlayersUpdate
        inc     game_timer
        lda     game_timer
        cmp     #200
        bcc     :+
        jsr     ResetPlayers
        stz     p_wins
        stz     p_wins+2
        lda     #GS_TITLE
        sta     game_state
        stz     game_timer
:       rts

;-------------------------------------------------------------------------------
PlayersUpdate:
        RW_assume a16i16
        ldx     #0
        jsr     PlayerUpdate
        ldx     #2
        jsr     PlayerUpdate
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
:       lda     p_flash,x
        beq     :+
        dec     p_flash,x
:
        lda     p_state,x
        cmp     #PS_IDLE
        bne     :+
        jsr     PsIdle
        bra     @move
:       cmp     #PS_ATTACK
        bne     :+
        jsr     PsAttack
        bra     @move
:       cmp     #PS_HIT
        bne     :+
        lda     #FR_HIT
        jsr     PsStunned
        bra     @move
:       cmp     #PS_BLOCK
        bne     :+
        lda     #FR_BRAKE
        jsr     PsStunned
        bra     @move
:       cmp     #PS_KO
        bne     :+
        jsr     PsKO
        bra     @move
:       jsr     PsWin

@move:  ; integrate lateral motion and clamp to the road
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
:       ; lateral movement
        stz     p_vx,x
        lda     f_cont
        and     #JOY_RIGHT
        beq     :+
        lda     #WALK_SPEED
        sta     p_vx,x
:       lda     f_cont
        and     #JOY_LEFT
        beq     :+
        lda     p_vx,x
        sec
        sbc     #WALK_SPEED
        sta     p_vx,x
:       ; block = holding away from the opponent
        stz     p_block,x
        lda     #FR_IDLE
        sta     p_frame,x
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
        ; attacks
        lda     f_trig
        bit     #JOY_Y
        beq     :+
        lda     #MOVE_DOOR
        bra     StartMove
:       bit     #JOY_B
        beq     :+
        lda     #MOVE_CHECK
        bra     StartMove
:       bit     #JOY_A
        beq     :+
        lda     #MOVE_ROLL
        bra     StartMove
:       rts

StartMove:
        RW_assume a16i16
        sta     p_move,x
        lda     #PS_ATTACK
        sta     p_state,x
        stz     p_timer,x
        stz     p_hitdone,x
        stz     p_block,x
        rts

;-------------------------------------------------------------------------------
PsAttack:
        RW_assume a16i16
        ldy     p_move,x
        ; phase from timer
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

        ; velocity: dash toward the opponent during startup + active
        stz     p_vx,x
        lda     f_phase
        cmp     #2
        bcs     :++
        lda     MvDash,y
        ldy     p_facing,x
        beq     :+
        eor     #$FFFF
        inc     a
:       sta     p_vx,x
:       ldy     p_move,x

        ; sprite frame / lift / door
        lda     MvFrame,y
        sta     p_frame,x
        stz     p_lift,x
        lda     MvRoll,y
        beq     @door
        lda     f_phase
        cmp     #2
        bcs     @door
        lda     p_timer,x
        asl
        tay
        lda     RollFrameOfT,y
        sta     p_frame,x
        lda     LiftTab,y
        sta     p_lift,x
        ldy     p_move,x
@door:  lda     #DOOR_NONE
        sta     p_door,x
        lda     MvDoor,y
        beq     @hit
        lda     #DOOR_HALF
        ldy     f_phase
        cpy     #1
        bne     :+
        lda     #DOOR_OPEN
:       sta     p_door,x

@hit:   lda     f_phase
        cmp     #1
        bne     :+
        lda     p_hitdone,x
        bne     :+
        jsr     TryHit
:       rts

;-------------------------------------------------------------------------------
; Attacker x, defender f_opp. Called during active frames until it connects.
TryHit:
        RW_assume a16i16
        ldy     f_opp
        lda     p_state,y
        cmp     #PS_KO
        bne     :+
        rts
:       lda     p_x,y
        sec
        sbc     p_x,x                   ; dx = defender - attacker
        ldy     p_facing,x
        beq     :+
        eor     #$FFFF                  ; facing left: want dx < 0
        inc     a
:       cmp     #$8000                  ; negative: opponent is behind us
        bcs     @miss
        lsr
        lsr
        lsr
        lsr
        ldy     p_move,x
        cmp     MvReach,y
        bcc     :+
        beq     :+
@miss:  rts
:
        lda     #1
        sta     p_hitdone,x
        ; f_dir = knockback direction (sign applied to velocities)
        lda     MvKnock,y
        sta     f_knock
        lda     MvStun,y
        sta     f_stun
        lda     MvDamage,y
        sta     f_dmg
        lda     p_facing,x
        beq     :+
        lda     f_knock
        eor     #$FFFF
        inc     a
        sta     f_knock
:
        ; spark between the cars
        ldy     f_opp
        lda     p_x,x
        clc
        adc     p_x,y
        lsr
        lsr
        lsr
        lsr
        lsr
        sta     spark_x
        lda     #CAR_GROUND - 40
        sta     spark_y
        lda     #8
        sta     spark_t

        ; blocked?
        lda     p_state,y
        cmp     #PS_BLOCK
        beq     @blocked
        cmp     #PS_IDLE
        bne     @hurt
        lda     p_block,y
        beq     @hurt
@blocked:
        lda     #PS_BLOCK
        sta     p_state,y
        lda     f_stun
        lsr
        sta     p_stun,y
        lda     f_knock
        cmp     #$8000
        ror
        sta     p_vx,y
        lda     p_hp,y                  ; chip damage, never lethal
        cmp     #2
        bcc     :+
        dec     a
        sta     p_hp,y
:       rts

@hurt:  lda     #PS_HIT
        sta     p_state,y
        lda     f_stun
        sta     p_stun,y
        lda     f_knock
        sta     p_vx,y
        lda     #6
        sta     p_flash,y
        lda     #DOOR_NONE
        sta     p_door,y
        lda     #0
        sta     p_lift,y
        lda     p_hp,y
        sec
        sbc     f_dmg
        beq     @ko
        bcs     :+
@ko:    lda     #0
        sta     p_hp,y
        lda     #PS_KO
        sta     p_state,y
        lda     #PS_WIN
        sta     p_state,x
        stx     winner
        inc     p_wins,x
        lda     #GS_KO
        sta     game_state
        stz     game_timer
        rts
:       sta     p_hp,y
        rts

;-------------------------------------------------------------------------------
; Hit/block stun. a = sprite frame to show.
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
; Keep the cars at least MIN_SEP apart (P1 always stays on the left).
ResolvePush:
        RW_assume a16i16
        lda     p_state
        cmp     #PS_KO
        beq     @out
        lda     p_state+2
        cmp     #PS_KO
        beq     @out
        lda     p_x+2
        sec
        sbc     p_x
        bmi     @crossed
        cmp     #MIN_SEP
        bcs     @out
        ; overlap: push both apart
        eor     #$FFFF
        sec
        adc     #MIN_SEP                ; over = MIN_SEP - d
        sta     f_tmp
        lsr
        sta     f_end1                  ; half
        lda     p_x
        sec
        sbc     f_end1
        sta     p_x
        lda     f_tmp
        sec
        sbc     f_end1
        clc
        adc     p_x+2
        sta     p_x+2
@clamp: lda     p_x
        cmp     #X_MIN
        bcs     :+
        lda     #X_MIN
        sta     p_x
:       lda     p_x+2
        cmp     #X_MAX
        bcc     :+
        lda     #X_MAX
        sta     p_x+2
:       lda     p_x+2
        sec
        sbc     p_x
        cmp     #MIN_SEP
        bcs     @out
        lda     p_x
        cmp     #X_MIN
        bne     :+
        clc
        adc     #MIN_SEP
        sta     p_x+2
        rts
:       lda     p_x+2
        sec
        sbc     #MIN_SEP
        sta     p_x
@out:   rts
@crossed:                               ; should not happen; restore order
        lda     p_x
        pha
        lda     p_x+2
        sta     p_x
        pla
        sta     p_x+2
        bra     @clamp

;-------------------------------------------------------------------------------
; a = message id; copies the pre-centred row from MsgTable if it changed.
SetText11:
        RW_assume a16i16
        cmp     msg11
        beq     @out
        sta     msg11
        ldy     #.loword(txt_row11)
        jmp     CopyMsgRow
@out:   rts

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
:       lda     MsgTable,x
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
