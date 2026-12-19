; Str33t Fighter - HUD (BG3): health bars on row 1, labels + win pips on row 2.
; Rows live in RAM and are pushed by the VBL upload scheduler when hud_dirty.

HUD_P1_COL      = 2                     ; P1 bar: cols 2..13, drains toward the centre
HUD_P2_COL      = 29                    ; P2 bar: cols 29..18 (h-flipped tiles)
HUD_P1_PIP      = 4
HUD_P2_PIP      = 26

HudUpdate:
        RW_assume a8i16
        RW a16
        ldx     #0
@player:
        stz     f_tmp                   ; rebuild this bar?
        lda     p_hp_shown,x            ; first draw of the round
        cmp     #$FFFF
        beq     @heal
        lda     p_hp,x
        cmp     p_hp_shown,x
        beq     @trail
        bcs     @heal
        lda     p_hp_shown,x            ; took damage: flash, hold the trail a moment
        cmp     p_trail,x
        bcc     :+
        sta     p_trail,x
:       lda     #26
        sta     p_trail_t,x
        lda     #4
        sta     p_barflash,x
@heal:  lda     p_hp,x
        sta     p_hp_shown,x
        cmp     p_trail,x               ; healed (new round): no trail
        bcc     :+
        sta     p_trail,x
:       inc     f_tmp
@trail: lda     p_barflash,x
        beq     :+
        dec     p_barflash,x
        bne     :+
        inc     f_tmp                   ; flash just ended
:       lda     p_trail_t,x             ; then the red chunk drains away
        beq     :+
        dec     p_trail_t,x
        bra     @build
:       lda     p_trail,x
        cmp     p_hp,x
        beq     @build
        bcc     @build
        lda     frame_count
        and     #1
        bne     @build
        dec     p_trail,x
        inc     f_tmp
@build: lda     f_tmp
        ora     p_barflash,x
        beq     @wins
        jsr     BuildBar
        lda     #1
        sta     hud_dirty
@wins:  lda     p_wins,x
        cmp     p_wins_shown,x
        beq     @next
        sta     p_wins_shown,x
        jsr     BuildPips
        lda     #1
        sta     hud_dirty
@next:  inx
        inx
        cpx     #4
        beq     :+
        jmp     @player
:       RW a8
        rts

; x = player. 12 tiles of 8 hp: health, then the red damage trail, then empty.
BuildBar:
        RW_assume a16i16
        phx
        lda     p_hp,x
        sta     tmp0                    ; health still to draw
        lda     p_trail,x
        sta     f_reach                 ; health + trail still to draw
        lda     BarCol,x
        asl
        tay                             ; byte offset of the first tile
        lda     BarStep,x
        sta     tmp1                    ; +2 (P1) or -2 (P2)
        lda     BarAttr,x
        sta     tmp2
        lda     p_barflash,x
        beq     :+
        lda     tmp2
        eor     #ATTR_BAR ^ ATTR_BARFLASH
        sta     tmp2
:
        ldx     #12
@tile:  lda     tmp0                    ; health px in this tile
        cmp     #8
        bcc     :+
        lda     #8
:       sta     f_dmg
        lda     f_reach                 ; trail px = min(8, trail left) - health px
        cmp     #8
        bcc     :+
        lda     #8
:       sec
        sbc     f_dmg
        bpl     :+
        lda     #0
:       sta     f_stun
        lda     f_dmg                   ; tile = base + health*9 + trail
        asl
        asl
        asl
        clc
        adc     f_dmg
        adc     f_stun
        clc
        adc     #BG3_BAR
        ora     tmp2
        sta     hud_row1,y
        lda     tmp0
        sec
        sbc     #8
        bpl     :+
        lda     #0
:       sta     tmp0
        lda     f_reach
        sec
        sbc     #8
        bpl     :+
        lda     #0
:       sta     f_reach
        tya
        clc
        adc     tmp1
        tay
        dex
        bne     @tile
        plx
        rts

; x = player. Two pips, filled per round won.
BuildPips:
        RW_assume a16i16
        phx
        lda     PipCol,x
        asl
        tay
        lda     p_wins,x
        sta     tmp0
        lda     #2
        sta     tmp1
@pip:   lda     tmp0
        beq     :+
        dec     tmp0
        lda     #(BG3_PIP + 1) | ATTR_BAR
        bra     :++
:       lda     #BG3_PIP | ATTR_BAR
:       sta     hud_row2,y
        iny
        iny
        dec     tmp1
        bne     @pip
        plx
        rts

BarCol:     .word HUD_P1_COL, HUD_P2_COL
BarStep:    .word 2, $FFFE
BarAttr:    .word ATTR_BAR, ATTR_BAR | $4000
PipCol:     .word HUD_P1_PIP, HUD_P2_PIP
