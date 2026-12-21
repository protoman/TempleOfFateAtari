; ==============================================================================
; Display. 192 lines:
;   1       first picture line (VBLANK goes off in it)
;   160     the room, 20 rows of 8 lines, 40 column reflected playfield
;   31      HUD: separator, four item icons (48 pixel sprite, two glyphs empty), underline
;
; Room lines: P0 is the player, P1 the floor items. Both gfx values for a line are fetched
; on the line before and written right after WSYNC (before cycle 22), so a line never
; shows half of one value. Y is the screen line, the pointers are offset so Y indexes them.
;   A = player gfx, X = item gfx for the line about to start, Y = its line.
;
; A row with a floor item uses its line 1 to position P1 (the divide by 15 loop) and
; line 2 to apply HMOVE. Glyphs have two empty lines on top for that. HMOVE blanks the
; first 8 pixels of line 2, you can see a notch in the left wall there.
; ==============================================================================

Kernel subroutine
    sta WSYNC               ; picture line 0
    lda #0
    sta VBLANK
    ldy #0
    lda (iptr),y
    tax
    lda (pptr),y

RowStart                    ; ---- line 0: new row
    sta WSYNC
    sta GRP0
    stx GRP1
    ldx rowD                ; this row in the dictionary of rows (its PF0 also has the row's marker in the low bits)
    lda DictPF0,x
    sta PF0
    lda DictPF1,x
    sta PF1
    lda DictPF2,x
    sta PF2
    SHOTLINE                ; line 0 (after the playfield: it is the most urgent thing in the line)
    iny
    lda (iptr),y
    tax
    lda curX
    beq .plain
    lda (pptr),y
    jmp ItemPath
.plain
    lda (pptr),y
    PLAIN                   ; line 1 (no room for the shot here: its enable stays as line 0 left it)
    PLAINS                  ; line 2
Line3
    sta WSYNC
    sta GRP0
    stx GRP1
    SHOTLINE
    inc row
    sty rowD                ; the next row's dictionary row, from the room's list: Y is kept in rowD meanwhile
    ldy row
    lda (rowPtr),y
    ldy rowD
    sta rowD
    lda row8
    clc
    adc #8
    sta row8
    PREFETCH
    sta WSYNC               ; line 4
    sta GRP0
    stx GRP1
    PREP 1
.prefetch4
    PREFETCH
    sta WSYNC               ; line 5: the slot markers of the plane (missile 1 left, the ball right), by RoomMk
    sta GRP0
    stx GRP1
    SHOTLINE
    ldx rowD                ; rowD is the NEXT row's already (line 3): its marker, in the low bits of its PF0
    lda DictPF0,x           ; (see gen.py): 0 = off, 1-4 = the slot row whose markers are on from here
    and #15
    tax
    lda mk,x                ; bit 1 = left marker closed (ENAM1 reads bit 1), bit 2 = right (shifted into bit 1: ENABL)
    sta ENAM1               ; the left one is switched after its pixel has gone by (x 12): a line later than the ball
    lsr
    sta ENABL
    lda curId               ; the markers are missile 1: they use player 1's colour. A row with no object leaves it
    bne .keepCol            ; alone; any other sets it back to the plane's colour so a guard above does not recolour them
    IF MAPSET == 1
    PCOL $1C
    lda #PCV                ; the forest: the snake's colour, as no row of it sets one
    ELSE
    lda #COL_CABIN
    ENDIF
    sta COLUP1
.keepCol
    PREFETCH
    PLAINS                  ; line 6
    sta WSYNC               ; line 7
    sta GRP0
    stx GRP1
    SHOTLINE
    lda nIptr
    sta iptr
    lda nIptr+1
    sta iptr+1
    lda nCurX
    sta curX
    lda nId
    sta curId
    lda row
    cmp #20
    beq .hud
    PREFETCH
    jmp RowStart

    IF MAPSET != 0
SnakeRow
    lda iter
    sta nIptr
    lda dropR
    sta nIptr+1
    jmp .prefetch4
    ENDIF

; ------------------------------------------------------------------ HUD
.hud
    sta WSYNC               ; H0: separator
    lda #0
    sta ENAM0               ; the shot ends with the room
    sta GRP0
    sta GRP1
    sta GRP0                ; again: the copy VDELP1 is about to show is taken on a GRP0 write
    sta CTRLPF
    sta REFP0               ; the player's facing is not the icons': they never mirror
    IF MAPSET == 2
    sta REFP1               ; (nor is the rat's)
    ENDIF
    sta COLUBK
    lda #COL_SEP
    sta COLUPF
    lda #$FF
    sta PF0
    sta PF1
    sta PF2
    lda #3                  ; three copies, close: with both players, six 8 pixel glyphs
    sta NUSIZ0
    sta NUSIZ1
    lda #1
    sta VDELP0
    sta VDELP1
    lda #COL_HUD
    sta COLUP0
    sta COLUP1
    sta WSYNC               ; H1
    IF MAPSET != 0
    pla                     ; the HUD cursor, back (see Display)
    sta dropR
    pla
    sta iter
    ENDIF
    sta WSYNC               ; H2
    lda #0
    sta PF0
    sta PF1
    sta PF2
    lda #HUD_X
    ldx #0
    jsr PosObj              ; H3
    lda #HUD_X+8
    ldx #1
    jsr PosObj              ; H4
    lda ulX                 ; the cursor is the ball: PosObj's X = 4 reaches RESBL / HMBL
    bne .ballX
    lda #HUD_X              ; (none: any x in range, PosObj's divide loop must not run away)
.ballX
    ldx #4
    jsr PosObj              ; H5
    sta WSYNC               ; H6
    sta HMOVE
    sta WSYNC               ; H7
    sta HMCLR
    sta WSYNC               ; H8
    sta WSYNC               ; H9
    lda #7
    sta hrow
.glyph                      ; H10-H17. The classic 48 pixel loop; glyphs 0 and 1 are empty and the
    ldy hrow                ; inventory is glyphs 2-5, centred. The writes at cycles 42/45/48/51
    lda #0                  ; are what place each glyph, so the padding keeps them there.
    sta GRP0
    sta WSYNC
    sta GRP1
    lda (icon),y
    sta GRP0
    lda (icon+6),y
    sta tmp
    lda (icon+4),y
    tax
    lda (icon+2),y
    ldy tmp
    nop
    bit tmp
    sta GRP1
    stx GRP0
    sty GRP1
    sty GRP0
    dec hrow
    bpl .glyph
    sta WSYNC               ; H18
    lda #0
    sta GRP0
    sta GRP1
    sta GRP0
    sta VDELP0
    sta VDELP1
    sta NUSIZ0
    sta NUSIZ1
    lda #$30
    sta CTRLPF              ; the ball is 8 wide
    lda ulCol
    sta COLUPF
    lda #2
    ldy ulX
    bne .cursor
    lda #0                  ; no inventory, no cursor
.cursor
    sta WSYNC               ; H19-H21: the cursor, three lines under the selected glyph. Meanwhile player 1
    sta ENABL               ; goes where the forest's hearts are drawn
    lda #HEART_X
    ldx #1
    jsr PosObj              ; H20
    sta WSYNC               ; H21
    lda #0
    sta WSYNC               ; H22
    sta ENABL
    lda room
    sec
    sbc #ROOM_FOREST1
    cmp #N_ROOMS-ROOM_FOREST1
    IF MAPSET == 2
    bcc .hudIn
    jmp .nothing
.hudIn
    ELSE
    bcs .nothing
    ENDIF
    IF MAPSET == 2
    lda room                ; the temple: the gallery counts its film, the dungeon shows a clock, the rest shows nothing
    cmp #ROOM_DUNGEON_A
    bcs .dunHud
    cmp #ROOM_GALLERY
    beq .counted
    lda #0
    sta tmp                 ; (the mask of the digit lines)
    sta tmp2
    sta WSYNC               ; (the counting of the gallery takes the rest of this line and a good part of the next: the same time)
    beq .hudSet
.dunHud
    lda #35                 ; the clock he took, with the hour the sun room will show the way out at (the empty one until he has it)
    ldx prog
    cpx #PR_CLOCK
    bcc .clockT
    txa
    sec
    sbc #PR_CLOCK
    sta tmp2
    asl
    asl
    clc
    adc tmp2
.clockT
    clc
    adc #48
    sta tmp2
    lda #$FF
    sta tmp
    sta WSYNC
    bne .hudSet
.counted
    ENDIF
    lda stones              ; the forest: a stone and how many he carries, under the icons on the left
    lsr
    lsr
    lsr
    lsr
    lsr
    sta tmp
    lda stones
    ldy #0
    ldx #5
.count
    lsr
    bcc .zero
    iny
.zero
    dex
    bne .count
    tya
    sec
    sbc tmp
    asl
    asl
    asl
    sta tmp2
    IF MAPSET == 2
    lda #$FF
    sta tmp
    ENDIF
.hudSet
    lda #COL_HUD
    sta COLUP0
    lda #HUD_X
    ldx #0
    jsr PosObj              ; H23, H24
    sta WSYNC
    sta HMOVE               ; H25
    lda hp                  ; a heart for each hit he can still take: one, two or three copies of player 1
    asl
    rol
    rol
    and #3
    tax
    lda HeartCopies,x
    sta NUSIZ1
    PCOL $46
    lda #PCV
    sta COLUP1
    ldy tmp2
    ldx #5
.digit
    sta WSYNC               ; H26-H30
    IF MAPSET == 2
    lda StoneCtr,y          ; the temple: hearts, and in the gallery how much film is left, in the dungeon the clock
    and tmp                 ; (nothing in the other rooms: tmp is 0)
    ELSE
    lda StoneCtr,y
    ENDIF
    sta GRP0
    lda hp
    cmp #$C0
    lda #0
    bcs .noHeart
    lda HeartGfx-1,x
.noHeart
    sta GRP1
    iny
    dex
    bne .digit
    beq .below
HeartCopies:
    .byte 3, 1, 0, 0
.nothing
    ldx #8
.blank
    sta WSYNC               ; H23-H30
    dex
    bne .blank
.below
    sta WSYNC               ; first line below the picture
    lda #0
    sta GRP0
    sta GRP1
    lda #2
    sta VBLANK
    lda #T_OVER             ; the overscan's timer starts here: the way back to bank 0 takes a while
    sta TIM64T
    sta TIM64T              ; twice on purpose: a write on the cycle the old, expired timer wraps leaves the timer
                            ; counting one per cycle (a 6532 quirk) and the frames come out long. Never remove one
    rts                     ; back to bank 0 (MainLoop), which goes on with the overscan

; ------------------------------------------------------------------ positioning
; Each of these loops must not cross a page: a taken branch across one costs a cycle.
    align 256
ItemPath                    ; lines 1 and 2 of a row with an item; A, X, Y as at the end of line 0
    sta WSYNC
    sta GRP0
    stx GRP1
    lda curX
    sec
.div
    sbc #15
    bcs .div
    eor #7
    asl
    asl
    asl
    asl
    sta HMP1
    sta RESP1
    sta WSYNC
    sta HMOVE
    iny
    lda (pptr),y
    sta GRP0
    lda (iptr),y
    sta GRP1
    ldx curId               ; the colour of this object, in time for sprites from x = 30 on
    lda IdColor,x
    sta COLUP1
    SHOTLINE
    PREFETCH
    jmp Line3

PosObj subroutine           ; A = x, X = 0 (P0) or 1 (P1); takes the rest of the line
    sec
    sbc #POSADJ             ; sta RESP0,x is a cycle slower than the strobes in ItemPath
    sta WSYNC
    sec
.div
    sbc #15
    bcs .div
    eor #7
    asl
    asl
    asl
    asl
    sta HMP0,x
    sta RESP0,x
    rts
