; Str33t Fighter - ROM data: generated tables, bank-packed blobs, small tables

.segment "RODATA"
.include "data/gen.inc"

.segment "RODATA"
; HDMA ch0 -> TM: sky lines show BG2/BG3/OBJ, road lines add BG1
TmTable:
        .byte   HORIZON, $16
        .byte   1, $17
        .byte   0

RoadBufAddr:
        .word   .loword(hofs_buf0), .loword(hofs_buf1)
        .word   .loword(vofs_buf0), .loword(vofs_buf1)

TmBufAddr:
        .word   .loword(tm_buf0), .loword(tm_buf1)

WinBufAddr:
        .word   .loword(win_buf0), .loword(win_buf1)

CarPal:         .word OBJ_PAL_P1, OBJ_PAL_P2
CarTileHi:      .word 0, 1                      ; P2 slot starts at tile 256
CarDoorTile:    .word TILE_DOOR_P1 & $1FF, TILE_DOOR_P2 & $1FF
; per car (stingray, testarossa, countach, charger, delorean, 930), measured by tools/render_cars.py
CarDoorX:       .word 33, 38, 37, 38, 39, 32    ; hinge offset from car centre
CarDoorY:       .word 38, 38, 38, 38, 38, 38    ; door sprite top in the 96px box
CarFlameX1:     .word 19, 17, 33, 17, 32, 21    ; tailpipe flame positions in the 96px box
CarFlameX2:     .word 61, 63, 47, 63, 48, 59
CarFlameY:      .word 80, 81, 81, 83, 81, 80
CarSlotVram:    .word VRAMW_OBJ, VRAMW_OBJ + CAR_SLOT_P2*16
RowTimes384:
.repeat 12, I
        .word   I * 384
.endrepeat

ZeroBlock:      .res STAR_ROWS_SIZE, 0

.include "data/banks.inc"

; SPC700 sound driver + samples (Audio/, linked to Audio.bin by libSFX)
.segment "ROM31"
incbin  AudioBin, "Audio.bin"
