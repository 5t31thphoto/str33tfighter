; Str33t Fighter - menu scenes: title, car select, VS
; All three use one full-screen BG1 image (32x32 map, palettes 1-7), BG3 text
; (rows mirrored in txt_row11 / txt_row13, placed by txt_v11 / txt_v13) and,
; on the select screen, corner-bracket cursor sprites.

;-------------------------------------------------------------------------------
; Display off now (and kept off by the vblank handler); HDMA stopped.
ScreenOff:
        RW_assume a8i16
        lda     #inidisp(OFF, DISP_BRIGHTNESS_MIN)
        sta     SFX_inidisp
        sta     INIDISP
        stz     HDMAEN
        rts

; Display back on at the next vblank.
ScreenOn:
        RW_assume a8i16
        lda     #inidisp(ON, DISP_BRIGHTNESS_MAX)
        sta     SFX_inidisp
        rts

; PPU state shared by the menu screens.
MenuPpu:
        RW_assume a8i16
        lda     #$09
        sta     BGMODE
        lda     #(((VRAM_BG1_MAP >> 1) >> 10) << 2) | 0     ; 32x32
        sta     BG1SC
        lda     #(((VRAM_BG3_MAP >> 1) >> 10) << 2) | 0
        sta     BG3SC
        lda     #((VRAM_BG2_TILES >> 1) >> 12) << 4 | ((VRAM_BG1_TILES >> 1) >> 12)
        sta     BG12NBA
        lda     #((VRAM_BG3_TILES >> 1) >> 12)
        sta     BG34NBA
        lda     #$60 | ((VRAM_OBJ >> 1) >> 13)
        sta     OBJSEL
        stz     BG1HOFS
        stz     BG1HOFS
        lda     #$ff                    ; tile rows on screen rows
        sta     BG1VOFS
        sta     BG3VOFS
        lda     #$03
        sta     BG1VOFS
        sta     BG3VOFS
        stz     BG3HOFS
        stz     BG3HOFS
        lda     #$15                    ; BG1, BG3, OBJ
        sta     TM
        stz     TS
        stz     CGADSUB
        stz     CGSWSEL
        stz     WOBJSEL
        lda     #$E0
        sta     COLDATA
        rts

; Hide all sprites in the shadow OAM and push it now (display is off).
HideOam:
        RW_assume a8i16
        RW a16
        ldx     #0
        lda     #$F000
:       sta     shadow_oam,x
        inx
        inx
        inx
        inx
        cpx     #512
        bne     :-
:       stz     shadow_oam,x
        inx
        inx
        cpx     #512+32
        bne     :-
        RW a8
        OAM_memcpy shadow_oam
        rts

; Blank the mirrored BG3 rows (a16).
ClearTextRows:
        RW_assume a16i16
        ldx     #0
:       stz     txt_row10,x
        stz     txt_row11,x
        stz     txt_row13,x
        stz     hud_row1,x
        stz     hud_row2,x
        inx
        inx
        cpx     #64
        bne     :-
        lda     #$FFFF
        sta     msg11
        sta     msg13
        lda     #1
        sta     hud_dirty
        rts

; Car name into a text row. a = car, y = destination address. a16i16.
PutCarName:
        RW_assume a16i16
        phx
        sty     zp_h
        asl
        tax
        lda     CarNameLen,x
        asl
        sta     tmp1                    ; bytes to copy
        txa                             ; car*2 -> car*24
        asl
        sta     tmp0
        asl
        clc
        adc     tmp0
        asl
        tax
        ldy     #0
:       lda     CarNameTiles,x
        sta     (zp_h),y
        inx
        inx
        iny
        iny
        cpy     tmp1
        bne     :-
        plx
        rts

; y = address where a right-aligned name ending before column 31 starts.
; a = car, a16i16. Out: y.
RightAlign:
        RW_assume a16i16
        asl
        tax
        lda     #31
        sec
        sbc     CarNameLen,x
        asl
        clc
        adc     #.loword(txt_row11)
        tay
        rts

; This frame's vblank transfer for menus: the text rows when they changed.
MenuUpload:
        RW_assume a16i16
        lda     #UPL_NONE
        sta     upl_kind
        lda     hud_dirty
        beq     :+
        stz     hud_dirty
        lda     #UPL_HUD
        sta     upl_kind
:       rts

;-------------------------------------------------------------------------------
; Title: STR33T FIGHTER splash, PRESS START blinks.
EnterTitle:
        RW_assume a8i16
        jsr     ScreenOff
        VRAM_memcpy VRAM_BG1_TILES, TitleTiles, TitleTiles_SIZE
        VRAM_memcpy VRAM_BG1_MAP,   TitleMap,   TitleMap_SIZE
        VRAM_memset VRAM_BG3_MAP, 2048, 0
        CGRAM_memcpy 0, TitlePal, 512
        jsr     MenuPpu
        jsr     HideOam
        RW a16
        jsr     ClearTextRows
        lda     #VRAMW_BG3_MAP + TITLE_TEXT_ROW*32
        sta     txt_v11
        lda     #VRAMW_BG3_MAP + (TITLE_TEXT_ROW+2)*32
        sta     txt_v13
        stz     menu_timer
        lda     #SC_TITLE
        sta     scene
        RW a8
        jmp     ScreenOn

TitleUpdate:
        RW_assume a8i16
        RW a16
        inc     frame_count
        inc     menu_timer
        lda     menu_timer
        and     #$0020
        bne     :+
        lda     #MSG_PRESS_START
        bra     :++
:       lda     #MSG_BLANK
:       jsr     SetText11
        lda     joy_trig
        ora     joy_trig+2
        and     #JOY_START | JOY_A
        beq     :+
        lda     #SFX_BLIP
        jsr     PlaySfx
        lda     #SC_SELECT
        sta     scene_req
:       jsr     MenuUpload
        RW a8
        rts

;-------------------------------------------------------------------------------
; Car select: 3x2 portrait grid, a cursor per player, any face button locks in.
EnterSelect:
        RW_assume a8i16
        jsr     ScreenOff
        VRAM_memcpy VRAM_BG1_TILES, SelectTiles, SelectTiles_SIZE
        VRAM_memcpy VRAM_BG1_MAP,   SelectMap,   SelectMap_SIZE
        VRAM_memset VRAM_BG3_MAP, 2048, 0
        VRAM_memcpy VRAM_OBJ,       MenuObj,     MenuObj_SIZE
        CGRAM_memcpy 0, SelectPal, 512
        jsr     MenuPpu
        jsr     HideOam
        RW a16
        jsr     ClearTextRows
        lda     #VRAMW_BG3_MAP + SEL_TEXT_ROW*32
        sta     txt_v11
        lda     #VRAMW_BG3_MAP + (SEL_TEXT_ROW-1)*32
        sta     txt_v13
        ldx     #0                      ; "P1" / "P2" labels above the names
:       lda     HudRow2Base,x
        sta     txt_row13,x
        inx
        inx
        cpx     #64
        bne     :-
        stz     sel_lock
        stz     sel_lock+2
        stz     p_bot
        stz     p_bot+2
        lda     #SEL_SECONDS * 60
        sta     sel_timer
        stz     menu_timer
        lda     #SC_SELECT
        sta     scene
        RW a8
        jmp     ScreenOn

SelectUpdate:
        RW_assume a8i16
        RW a16
        inc     frame_count
        ldx     #0
        jsr     SelPlayer
        ldx     #2
        jsr     SelPlayer

        ldx     #0                      ; names: P1 left, P2 right
:       stz     txt_row11,x
        inx
        inx
        cpx     #64
        bne     :-
        lda     sel_cur
        ldy     #.loword(txt_row11) + 2
        jsr     PutCarName
        lda     sel_cur+2
        jsr     RightAlign
        lda     sel_cur+2
        jsr     PutCarName
        lda     #1
        sta     hud_dirty

        lda     sel_lock                ; both locked: short beat, then VS
        and     sel_lock+2
        bne     @locked
        jsr     SelCountdown
        bra     @oam
@locked:
        inc     menu_timer
        lda     menu_timer
        cmp     #45
        bcc     :+
        lda     #SC_VS
        sta     scene_req
:
@oam:   jsr     SelOam
        jsr     MenuUpload
        RW a8
        rts

; x = player. Move the cursor or lock in.
SelPlayer:
        RW_assume a16i16
        lda     sel_lock,x
        bne     @out
        lda     joy_trig,x
        bit     #JOY_A | JOY_B | JOY_X | JOY_Y | JOY_START
        beq     @move
        lda     #1
        sta     sel_lock,x
        stz     p_bot,x                 ; a person
        lda     #SFX_CRASH
        jmp     PlaySfx
@move:  pha
        lda     sel_cur,x
        asl
        tay
        pla
        bit     #JOY_LEFT
        beq     :+
        lda     SelLeft,y
        bra     @set
:       bit     #JOY_RIGHT
        beq     :+
        lda     SelRight,y
        bra     @set
:       bit     #JOY_UP | JOY_DOWN
        beq     @out
        lda     SelVert,y
@set:   sta     sel_cur,x
        lda     #SFX_BLIP
        jmp     PlaySfx
@out:   rts

; Countdown in the middle of the names row. At zero, whoever has not locked in
; gets their default car and the CPU drives it (both idle = CPU vs CPU).
SelCountdown:
        RW_assume a16i16
        lda     sel_timer
        beq     @expire
        dec     sel_timer
        lda     sel_timer               ; seconds left = ceil(t / 60)
        clc
        adc     #59
        ldy     #0
:       cmp     #60
        bcc     :+
        sbc     #60
        iny
        bra     :-
:       tya                             ; two digits at columns 15-16
        ldy     #0
:       cmp     #10
        bcc     :+
        sbc     #10
        iny
        bra     :-
:       clc
        adc     #BG3_FONT + 1
        ora     #ATTR_TEXT
        sta     txt_row11 + 16*2
        tya
        beq     :+
        clc
        adc     #BG3_FONT + 1
        ora     #ATTR_TEXT
:       sta     txt_row11 + 15*2
        rts
@expire:
        ldx     #0
        jsr     @auto
        ldx     #2
        jsr     @auto
        rts
@auto:  lda     sel_lock,x
        bne     :+
        lda     SelDefault,x
        sta     sel_cur,x
        lda     #1
        sta     sel_lock,x
        sta     p_bot,x
        lda     #SFX_CRASH
        jsr     PlaySfx
:       rts

SelDefault: .word 0, 1                  ; Stingray for P1, Testarossa for P2
SelLeft:    .word 2, 0, 1, 5, 3, 4
SelRight:   .word 1, 2, 0, 4, 5, 3
SelVert:    .word 3, 4, 5, 0, 1, 2
SelPx:      .word SEL_GRID_X, SEL_GRID_X + SEL_CELL_W, SEL_GRID_X + 2*SEL_CELL_W
            .word SEL_GRID_X, SEL_GRID_X + SEL_CELL_W, SEL_GRID_X + 2*SEL_CELL_W
SelPy:      .word SEL_GRID_Y, SEL_GRID_Y, SEL_GRID_Y
            .word SEL_GRID_Y + SEL_CELL_H, SEL_GRID_Y + SEL_CELL_H, SEL_GRID_Y + SEL_CELL_H
; corner brackets (16x16, OBJ tile 0): P1 hugs the outside, P2 sits inside
CornerDX:   .word <-5, 53, <-5, 53,   2, 46,  2, 46
CornerDY:   .word <-5, <-5, 37, 37,   2,  2, 30, 30
CornerAttr: .word $3000, $7000, $B000, $F000,  $3200, $7200, $B200, $F200
CornerBase: .word 0, 8

; Cursor sprites into shadow OAM (slots 0-7). Choosing: blink. Locked: solid.
SelOam:
        RW_assume a16i16
        ldx     #0
        stx     tmp3                    ; OAM byte offset
@pl:    stx     f_tmp
        lda     #$F000                  ; hide this player's 4 slots first
        ldy     tmp3
        sta     shadow_oam,y
        sta     shadow_oam+4,y
        sta     shadow_oam+8,y
        sta     shadow_oam+12,y
        lda     sel_lock,x
        bne     @show
        lda     frame_count
        and     #$0018
        cmp     #$0018
        beq     @skip
@show:  lda     sel_cur,x
        asl
        tay
        lda     SelPx,y
        sta     tmp0
        lda     SelPy,y
        sta     tmp1
        lda     CornerBase,x
        tax
        lda     #4
        sta     tmp2
@c:     lda     tmp1
        clc
        adc     CornerDY,x
        xba
        and     #$FF00
        sta     f_reach
        lda     tmp0
        clc
        adc     CornerDX,x
        and     #$00FF
        ora     f_reach
        ldy     tmp3
        sta     shadow_oam,y
        lda     CornerAttr,x
        sta     shadow_oam+2,y
        tya
        clc
        adc     #4
        sta     tmp3
        inx
        inx
        dec     tmp2
        bne     @c
        bra     @next
@skip:  lda     tmp3
        clc
        adc     #16
        sta     tmp3
@next:  ldx     f_tmp
        inx
        inx
        cpx     #4
        beq     :+
        jmp     @pl
:       rts

;-------------------------------------------------------------------------------
; VS: both portraits (P2 mirrored) and names, then the fight.
EnterVs:
        RW_assume a8i16
        jsr     ScreenOff
        RW a16
        lda     sel_cur                 ; map = VsMaps[p1] + p2 * 2048
        asl
        tax
        lda     sel_cur+2
        xba
        asl
        asl
        asl
        clc
        adc     VsMapAddr,x
        sta     A1T6L
        lda     VsMapBank,x
        RW a8
        sta     A1B6
        ldx     #VRAM_BG1_MAP >> 1
        ldy     #2048
        jsr     DmaVramPrepared
        jsr     HideOam
        RW a16
        jsr     ClearTextRows
        lda     #VRAMW_BG3_MAP + VS_TEXT_ROW*32
        sta     txt_v11
        lda     #VRAMW_BG3_MAP + (VS_TEXT_ROW+2)*32
        sta     txt_v13
        lda     sel_cur
        ldy     #.loword(txt_row11) + 2
        jsr     PutCarName
        lda     sel_cur+2
        jsr     RightAlign
        lda     sel_cur+2
        jsr     PutCarName
        lda     p_bot                   ; "CPU" under a car nobody picked
        beq     :+
        ldy     #.loword(txt_row13) + 1*2
        jsr     PutCpu
:       lda     p_bot+2
        beq     :+
        ldy     #.loword(txt_row13) + 28*2
        jsr     PutCpu
:       lda     #1
        sta     hud_dirty
        lda     #SFX_HIT
        jsr     PlaySfx
        stz     menu_timer
        lda     #SC_VS
        sta     scene
        RW a8
        jmp     ScreenOn

; "CPU" at address y (a16i16)
PutCpu:
        RW_assume a16i16
        lda     #(BG3_FONT + 13) | ATTR_TEXT
        sta     a:0,y
        lda     #(BG3_FONT + 26) | ATTR_TEXT
        sta     a:2,y
        lda     #(BG3_FONT + 31) | ATTR_TEXT
        sta     a:4,y
        rts

VsUpdate:
        RW_assume a8i16
        RW a16
        inc     frame_count
        inc     menu_timer
        lda     menu_timer
        cmp     #VS_FRAMES
        bcs     @go
        cmp     #20                     ; START skips (after a moment)
        bcc     @out
        lda     joy_trig
        ora     joy_trig+2
        and     #JOY_START
        beq     @out
@go:    lda     #SC_FIGHT
        sta     scene_req
@out:   jsr     MenuUpload
        RW a8
        rts
