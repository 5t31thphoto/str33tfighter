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
        lda     p_hp,x
        cmp     p_hp_shown,x
        beq     @wins
        sta     p_hp_shown,x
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
        bne     @player
        RW a8
        rts

; x = player. 12 tiles, 8 hp per tile.
BuildBar:
        RW_assume a16i16
        phx
        lda     p_hp,x
        sta     tmp0                    ; remaining hp to draw
        lda     BarCol,x
        asl
        tay                             ; byte offset of the first tile
        lda     BarStep,x
        sta     tmp1                    ; +2 (P1) or -2 (P2)
        lda     BarAttr,x
        sta     tmp2
        ldx     #12
@tile:  lda     tmp0
        cmp     #8
        bcc     :+
        lda     #8
:       pha
        clc
        adc     #BG3_BAR
        ora     tmp2
        sta     hud_row1,y
        pla
        eor     #$FFFF
        sec
        adc     tmp0                    ; remaining -= fill
        sta     tmp0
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
