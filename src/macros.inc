; kernel macros, used by the kernel and by the vblank code
    MAC PREFETCH
        iny
        lda (iptr),y
        tax
        lda (pptr),y
    ENDM

    MAC PLAIN
        sta WSYNC
        sta GRP0
        stx GRP1
        PREFETCH
    ENDM

    MAC SHOTLINE            ; the shot's line: its enable for this screen line out of the pattern, Y = this line.
        lda (mptr),y        ; A and X are dead between the two TIA writes of a line and PREFETCH
        sta ENAM0
    ENDM

    MAC PLAINS              ; PLAIN, with the shot's enable. Only on lines with the cycles for it (see kernel.asm).
        sta WSYNC
        sta GRP0
        stx GRP1
        SHOTLINE
        PREFETCH
    ENDM

    MAC PREP                ; item pointer and x of the row named by row/row8 -> nIptr, nCurX
        ldx row
        lda rowItem,x           ; floor slot drawn in this row, 0 = none (slot 0 reads as empty)
        tax
        lda fx,x
        sta nCurX
        lda fid,x
        and #$5F                ; glyph of that item id (the glyph ignores bit 6, LIT: it only changes the colour)
        sta nId
        IF MAPSET != 0          ; only the forest's and the temple's copies of the display ever see a snake
        IF {1} == 0
        cmp #ID_SNAKE
        bne .glyph
        lda iter
        sta nIptr
        lda dropR
        sta nIptr+1
        bcs .prepped
.glyph
        ELSE
        cmp #ID_SNAKE
        beq SnakeRow            ; out of line: this is the kernel, with 4 cycles to spare
        ENDIF
        ENDIF
        asl
        asl
        asl
        sec
        sbc row8
        sta nIptr
        lda #>ItemGfx
        sbc #0
        sta nIptr+1
.prepped
    ENDM


    MAC ITEM_TABLE          ; where each item lives when nobody has moved it: id | uses << 4 (1 = single use, 7 = never used up),
        .byte ID_BEETLE        , ROOM_DINNER,    40-BIAS, 17   ; room, screen x - BIAS, row. In every bank that needs it.
        .byte ID_WHIP          , ROOM_TESTROOM,  32-BIAS, 11
        .byte ID_CAMERA        , ROOM_BELL,      76-BIAS,  9
        .byte ID_REVOLVER      , ROOM_LIBRARY,   76-BIAS, 10
        .byte ID_COIN          , $FF,             0,       0   ; the coin lives nowhere: it is earned
        .byte ID_FLUTE         , $FF,             0,       0   ; bought in the store
        .byte ID_SHOVEL        , $FF,             0,       0   ; from the statue
        .byte ID_COMPASS       , $FF,             0,       0   ; dug up in the cemetery
    ENDM

    MAC FARROW              ; one line of FARLIST (data.asm), read in four passes
        IF FARPASS == 0
Far_{2} = FarIdx
FarIdx SET FarIdx + 1
        ENDIF
        IF FARPASS == 1
        .byte <{2}
        ENDIF
        IF FARPASS == 2
        .byte >{2}
        ENDIF
        IF FARPASS == 3
        .byte {1}
        ENDIF
    ENDM

    MAC FAR                 ; FAR bank, routine: call it in another bank, from bank 0 only (the stub returns there).
        ldx #Far_{2}        ; Result flags are kept (carry). The bank is named again in FARLIST (data.asm)
        jsr FarGo
    ENDM

; ---- the TV standard: TV = 0 NTSC (262 lines, 60 Hz), 1 PAL (312 lines, 50 Hz), 2 PAL60 (262 lines, 60 Hz, PAL colours).
; PCOL c: PCV = the NTSC colour c as the PAL chip shows it (same luminance, the PAL hue that looks most like it).
; (a nibble per NTSC hue, hue 0 in the lowest one)
PALHUE0 = $4420         ; NTSC hues 0-3 -> PAL: grey 0, yellow 2, orange 4, red-orange 4
PALHUE1 = $AA86         ; 4-7: red 6, purple 8, violet A, blue-violet A
PALHUE2 = $79BC         ; 8-B: blue C, light blue B, cyan 9, green-cyan 7
PALHUE3 = $4235         ; C-F: green 5, yellow-green 3, olive 2, orange-brown 4
    MAC PCOL
    IF TV == 0
PCV SET {1}
    ELSE
.h  SET ({1}>>4)
.g  SET .h>>2
.w  SET (PALHUE0*(.g==0))|(PALHUE1*(.g==1))|(PALHUE2*(.g==2))|(PALHUE3*(.g==3))
PCV SET (((.w>>((.h&3)*4))&15)<<4)|({1}&15)
    ENDIF
    ENDM
    MAC COLB                ; .byte of the colour {1}
    PCOL {1}
    .byte PCV
    ENDM
