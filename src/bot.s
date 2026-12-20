; Str33t Fighter - CPU driver for players who never picked a car.
; A bot writes joy_cont / joy_trig for its pad slot, so the fight code cannot
; tell it from a person. Inputs are "abstract": JOY_RIGHT means toward the
; opponent and JOY_LEFT away (block); they are mirrored when the car faces left.
; Decisions are held for a few frames (reaction time); specials are played as
; input macros (tap, release, tap, button).

BOT_BUTTONS     = JOY_B | JOY_Y | JOY_A | JOY_X | JOY_L | JOY_R

; Run after ReadInput, before the fight update. a8i16 in/out.
BotInput:
        RW_assume a8i16
        RW a16
        lda     game_state              ; DEMOLISH IT!: a CPU winner drives on
        cmp     #GS_FINISH              ; (it picks its wreck in StFinish), the
        bne     @run                    ; dazed loser gets no input
        lda     winner
        tax
        lda     p_bot,x
        beq     :+
        jsr     BotOne
:       lda     winner
        eor     #2
        tax
        jsr     @quiet
        RW a8
        rts
@quiet: RW_assume a16i16
        lda     p_bot,x
        beq     :+
        stz     joy_cont,x
        stz     joy_trig,x
:       rts
@run:
        ldx     #0
        jsr     BotOne
        ldx     #2
        jsr     BotOne
        RW a8
        rts

; 16-bit Galois LFSR, a16. Out: a.
Rand16:
        RW_assume a16i16
        lda     rng
        lsr
        bcc     :+
        eor     #$B400
:       sta     rng
        rts

BotOne:
        RW_assume a16i16
        lda     p_bot,x
        bne     :+
        rts
:       lda     bot_hold,x
        beq     @next
        dec     bot_hold,x
        bra     @out
@next:  lda     bot_mp,x                ; macro running?
        beq     @decide
        tay
        lda     a:0,y
        cmp     #$FFFF
        bne     @step
        stz     bot_mp,x
        stz     bot_in,x
        lda     #6
        sta     bot_hold,x
        bra     @out
@step:  sta     bot_in,x
        iny
        iny
        tya
        sta     bot_mp,x
        lda     #1                      ; each macro step lasts 2 frames
        sta     bot_hold,x
        bra     @out
@decide:
        lda     bot_prev,x              ; let go of buttons for a frame first,
        and     #BOT_BUTTONS            ; so the next press is a fresh trigger
        beq     :+
        stz     bot_in,x
        bra     @out
:       jsr     BotDecide

@out:   lda     bot_in,x                ; abstract -> real directions
        bit     #JOY_L | JOY_R          ; shoulders are screen sides now: any
        beq     :+                      ; shoulder the bot presses means toward
        and     #($FFFF ^ (JOY_L | JOY_R))  ; the opponent (throw / ram)
        ora     #JOY_R
        ldy     p_facing,x
        beq     :+
        eor     #JOY_R | JOY_L
:       ldy     p_facing,x
        beq     @set
        sta     tmp0
        and     #($FFFF ^ (JOY_LEFT | JOY_RIGHT))
        sta     tmp1
        lda     tmp0
        and     #JOY_LEFT
        beq     :+
        lda     #JOY_RIGHT
        tsb     tmp1
:       lda     tmp0
        and     #JOY_RIGHT
        beq     :+
        lda     #JOY_LEFT
        tsb     tmp1
:       lda     tmp1
@set:   sta     joy_cont,x
        eor     bot_prev,x
        and     joy_cont,x
        sta     joy_trig,x
        lda     joy_cont,x
        sta     bot_prev,x
        rts

; Pick the next action. x = bot. Sets bot_in / bot_hold (or starts a macro).
BotDecide:
        RW_assume a16i16
        txa
        eor     #2
        tay                             ; y = opponent
        jsr     Rand16                  ; reaction time 4..11 frames
        and     #7
        clc
        adc     #4
        sta     bot_hold,x
        stz     bot_in,x

        lda     p_state,x
        cmp     #PS_AIR
        bne     :+
        jmp     @air
:       cmp     #PS_IDLE
        beq     @idle
        cmp     #PS_BLOCK               ; keep the guard up while blocking
        bne     :+
        lda     #JOY_LEFT
        sta     bot_in,x
:       lda     #2                      ; busy (attacking, reeling): wait
        sta     bot_hold,x
        rts
@idle:
        lda     p_x,y                   ; distance in pixels
        sec
        sbc     p_x,x
        bpl     :+
        eor     #$FFFF
        inc     a
:       lsr
        lsr
        lsr
        lsr
        sta     b_dist

        lda     p_state,y               ; opponent swinging nearby: mostly block
        cmp     #PS_ATTACK
        bne     @nothreat
        lda     b_dist
        cmp     #132
        bcs     @nothreat
        jsr     Rand16
        and     #3
        beq     @nothreat
        lda     #JOY_LEFT
        sta     bot_in,x
        lda     #10
        sta     bot_hold,x
        rts
@nothreat:
        lda     p_proj_on,y             ; fireball coming: jump it or block
        beq     @noproj
        lda     p_x,x
        lsr
        lsr
        lsr
        lsr
        sec
        sbc     p_proj_x,y
        bpl     :+
        eor     #$FFFF
        inc     a
:       cmp     #72
        bcs     @noproj
        jsr     Rand16
        and     #1
        beq     :+
        lda     #JOY_A | JOY_RIGHT
        sta     bot_in,x
        rts
:       lda     #JOY_LEFT
        sta     bot_in,x
        lda     #12
        sta     bot_hold,x
        rts
@noproj:
        jsr     Rand16
        and     #15
        asl
        sta     tmp0
        lda     b_dist                  ; action table by range
        cmp     #140
        bcs     @far
        cmp     #96
        bcs     @mid
        lda     #.loword(BotClose)
        bra     @pick
@mid:   lda     #.loword(BotMid)
        bra     @pick
@far:   lda     #.loword(BotFar)
@pick:  clc
        adc     tmp0
        tay
        lda     a:0,y                   ; action id (word index)
        tay
        lda     ActMacro,y
        beq     :+
        cmp     #1                      ; 1 = this car's back-motion special
        bne     @chain
        ldy     p_cari,x
        lda     BotBackMac,y
        bra     @mac
@chain: cmp     #2                      ; 2 = one of this car's chain combos
        bne     @mac
        lda     p_cari,x
        asl
        asl
        sta     tmp0
        jsr     Rand16
        and     #3
        asl
        clc
        adc     tmp0
        tay
        lda     BotChainTab,y
@mac:   sta     bot_mp,x
        stz     bot_hold,x
        rts
:       lda     ActInput,y
        sta     bot_in,x
        lda     ActHold,y
        sta     bot_hold,x
        rts

@air:   lda     p_airused,x             ; one air move per jump
        bne     @drift
        jsr     Rand16
        and     #3
        bne     @drift
        jsr     Rand16
        and     #7
        asl
        tay
        lda     BotAir,y
        sta     bot_in,x
        lda     #3
        sta     bot_hold,x
        rts
@drift: lda     #JOY_RIGHT
        sta     bot_in,x
        lda     #4
        sta     bot_hold,x
        rts

; actions (word index *2): input, hold frames, macro (0 = none, 1 = car's back special)
A_WALK  = 0*2
A_BACK  = 1*2
A_SLAP  = 2*2
A_WHIP  = 3*2
A_BLAST = 4*2
A_THROW = 5*2
A_NITRO = 6*2
A_JUMP  = 7*2
A_FFB   = 8*2
A_BACKS = 9*2
A_DDX   = 10*2
A_DUY   = 11*2
A_IDLE  = 12*2
A_JUMPF = 13*2
A_CHAIN = 14*2
ActInput:   .word JOY_RIGHT, JOY_LEFT, JOY_Y, JOY_B, JOY_X, JOY_L, JOY_R, JOY_A
            .word 0, 0, 0, 0, 0, JOY_A | JOY_RIGHT, 0
ActHold:    .word 12, 10, 3, 3, 3, 3, 3, 3,   0, 0, 0, 0, 8, 8, 0
ActMacro:   .word 0, 0, 0, 0, 0, 0, 0, 0
            .word .loword(MacFFB), 1, .loword(MacDDX), .loword(MacDUY), 0, 0, 2

BotClose:   .word A_CHAIN, A_CHAIN, A_SLAP, A_WHIP, A_CHAIN, A_THROW, A_THROW, A_THROW
            .word A_JUMP, A_BACK, A_BACK, A_DUY, A_BACKS, A_IDLE, A_CHAIN, A_SLAP
BotMid:     .word A_WALK, A_WALK, A_CHAIN, A_WHIP, A_CHAIN, A_NITRO, A_NITRO, A_FFB
            .word A_FFB, A_BACKS, A_JUMPF, A_BLAST, A_DDX, A_JUMP, A_IDLE, A_WALK
BotFar:     .word A_WALK, A_WALK, A_WALK, A_WALK, A_WALK, A_BLAST, A_BLAST, A_DDX
            .word A_NITRO, A_JUMPF, A_IDLE, A_WALK, A_WALK, A_FFB, A_BLAST, A_WALK
BotAir:     .word JOY_Y, JOY_B, JOY_X, JOY_L, JOY_R, JOY_Y, JOY_B, JOY_X

; specials as input macros (2 frames per step), $FFFF ends
MacFFB:     .word JOY_RIGHT, 0, JOY_RIGHT, JOY_B, 0, $FFFF
MacBBY:     .word JOY_LEFT, 0, JOY_LEFT, JOY_Y, 0, $FFFF
MacBFY:     .word JOY_LEFT, 0, JOY_RIGHT, JOY_Y, 0, $FFFF
MacDDX:     .word JOY_DOWN, 0, JOY_DOWN, JOY_X, 0, $FFFF
MacDUY:     .word JOY_DOWN, 0, JOY_UP, JOY_Y, 0, $FFFF
; each car's back-motion special: B,B (Stingray, Charger, DeLorean) or B,F
BotBackMac: .word .loword(MacBBY), .loword(MacBFY), .loword(MacBFY)
            .word .loword(MacBBY), .loword(MacBBY), .loword(MacBFY)
