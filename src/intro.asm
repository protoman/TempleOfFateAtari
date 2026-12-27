; ==============================================================================
; The title screen: TEMPLE OF FATE, the player in the middle with a ring of eight item slots around him,
; (c) line, and a tune on both voices. Lives in the dialog bank (called with FAR) and uses its copy of the 48 pixel
; trick for the lines of text. It uses no RAM of its own: iter = position in the tune, dropR = frame in the
; note, frame = frames shown (the game sets all of them again before it uses them).
;
; The ring has 8 slots (RingItems: N NE E SE S SW W NW, item id or 0 = empty). Two players do it all: the
; player in the middle is player 1, the items are drawn by player 0 (and by player 1 where the player is
; not): between the bands they are repositioned, a line each (see IntroRing).
; ==============================================================================

IntroScreen subroutine
.loop
    jsr IntroFrame
    lda sel
    cmp #2                  ; the code was keyed in (LiftCode, in the frame's vblank): bank 0 shows the lift
    beq .leave
    inc frame
    lda frame
    cmp #30                 ; a moment before fire counts
    bcc .loop
    bit INPT4
    bmi .loop               ; not pressed
.release
    jsr IntroFrame          ; and wait for it to be let go: held on, it would be a hold in the game
    bit INPT4
    bpl .release
    lda sel
    bmi .chosen
    lda gate                ; the first press brings up the menu, the second one takes it. gate is still unused here:
    ora #$80                ; bank 0 put the option to start on in it (1: there is a save to continue)
    sta sel
    bne .loop
.chosen
    and #1
    sta sel
.leave
    lda #0
    sta AUDV0
    sta AUDV1
    rts

IntroMenu subroutine        ; up and down (sel): NEW GAME / CONTINUE, without a key START / PASSWORD
    lda sel
    bpl .rts
    lda SWCHA
    and #$10
    bne .notUp
    lda #$80
    sta sel
.notUp
    lda SWCHA
    and #$20
    bne .rts
    lda #$81
    sta sel
.rts
    rts

IntroFrame subroutine       ; one whole 262 line frame
    jsr DFrameTop
    jsr IntroMusic
    jsr LiftCode            ; (the easter egg: lift.asm)
    jsr IntroMenu           ; (these two here, in the vblank: after the last WSYNC of the overscan they made the menu's frame a line too long)
    jsr DPictureOn
    ldx #18
    jsr DBlank
    lda #COL_TITLE
    jsr DTextColor
    jsr DSetupText
    lda #TX_TITLE1
    jsr IDrawLine
    ldx #4
    jsr DBlank
    lda #TX_TITLE2
    jsr IDrawLine
    ldx #5
    jsr DBlank
    jsr IntroRing
    ldx #5
    jsr DBlank
    lda #COL_COPY
    jsr DTextColor
    jsr DSetupText
    lda sel
    bmi .menu
    lda #TX_COPY1
    jsr IDrawLine
    ldx #3
    jsr DBlank
    lda #TX_COPY2
    jsr IDrawLine
    jmp DFrameEnd
.menu
    and #1
    jsr MenuColor
    ldx noKey
    lda FirstLabel,x
    jsr IDrawLine
    ldx #3
    jsr DBlank
    lda sel
    and #1
    eor #1
    jsr MenuColor
    ldx noKey
    lda SecondLabel,x
    jsr IDrawLine
    jmp DFrameEnd

FirstLabel:                 ; the menu's two lines, with a key and without
    .byte TX_NEWGAME, TX_START
SecondLabel:
    .byte TX_CONTINUE, TX_PASSWORD

MenuColor subroutine        ; A = 0: this line is the selected one
    cmp #0
    bne .off
    PCOL $C8
    lda #PCV
    jmp DTextColor
.off
    PCOL $06
    lda #PCV
    jmp DTextColor

; ---- the ring. x positions (left edge of an 8 pixel sprite, centre 80): a circle is 1.6 times narrower than tall
; in pixels, so the radius is ~21 pixels across for the 33 lines it has down.
RX_C        = 76
RX_NW       = 61        ; 45 degrees: 15 across
RX_NE       = 91
RX_W        = 55        ; 21 across
RX_E        = 97
RX_PL       = 77        ; the player: 6 pixels wide, left edge
GAP_A       = 5         ; blank lines between the bands
GAP_B       = 5
GAP_C       = 2

ITEM_N  = 7             ; the item ids of the ring (1 beetle, 2 whip, 3 camera, 4 revolver, 5 coin, 6 flute,
ITEM_NE = 1             ; 7 shovel, 8 compass), 0 = empty
ITEM_E  = 2
ITEM_SE = 3
ITEM_S  = 4
ITEM_SW = 5
ITEM_W  = 6
ITEM_NW = 8
IT = IntroItems         ; (8 bytes a glyph; the first is empty)

    include "../gen/intro.inc"  ; here because it falls inside one page (see the check below)

; The ring, a band at a time: x of player 0 and of player 1 (0 = where it is), what each draws (the low byte of the
; address of its picture: they are all in one page), the lines of the band, the blank lines after it. Player 1 is
; the hero in the middle bands.
RingTab:
    .byte RX_C,  0,     <(IT+8*ITEM_N),  <IT, 7, 0                                      ; N
    .byte RX_NW, RX_NE, <(IT+8*ITEM_NW), <(IT+8*ITEM_NE), 7, GAP_A
    .byte RX_W,  RX_PL, <IT, <IntroPlayer, 6, 0                                         ; the hero, with W and E at his sides
    .byte 0,     0,     <(IT+8*ITEM_W),  <(IntroPlayer+6), 7, 0
    .byte RX_E,  0,     <(IT+8*ITEM_E),  <(IntroPlayer+13), 7, 0                        ; (player 0 moves over, the hero keeps his line)
    .byte 0,     0,     <IT, <(IntroPlayer+20), 5, GAP_B
    .byte RX_NW, RX_NE, <(IT+8*ITEM_SW), <(IT+8*ITEM_SE), 7, GAP_C
    .byte RX_C,  0,     <(IT+8*ITEM_S),  <IT, 7, 0                                      ; S
RING_END = . - RingTab
    IF >IntroPlayer != >(IntroItems+8*9-1)
        ERR "the title's pictures must all be in one page"
    ENDIF

IntroRing subroutine
    lda #0
    sta NUSIZ0
    sta NUSIZ1
    sta VDELP0
    sta VDELP1
    lda #COL_RING
    sta COLUP0
    sta COLUP1
    ldy #0                  ; where in RingTab (kept in Y: the positioning leaves it alone)
.band
    lda RingTab,y           ; (player 1 only moves when player 0 does)
    beq .ptrs
    ldx #0
    jsr DTxPosObj
    lda RingTab+1,y
    beq .hm
    ldx #1
    jsr DTxPosObj
.hm
    jsr ApplyHM             ; two lines, the second one to set the pointers in
.ptrs
    lda #>IntroItems        ; the text's pointers share these bytes: the pages are set again each band
    sta pptr+1
    sta iptr+1
    lda RingTab+2,y
    sta pptr
    lda RingTab+3,y
    sta iptr
    ldx RingTab+4,y         ; the lines
    sty tmp
    jsr Rows
    ldy tmp
    ldx RingTab+5,y
    beq .next
    jsr DBlank
.next
    tya
    clc
    adc #6
    tay
    cpy #RING_END
    bne .band
    rts

Rows subroutine             ; X lines: player 0 from (pptr), player 1 from (iptr), one byte each per line
    ldy #0
.line
    sta WSYNC
    lda (pptr),y
    sta GRP0
    lda (iptr),y
    sta GRP1
    iny
    dex
    bne .line
    rts

ApplyHM subroutine          ; the fine positions set by the last TxPosObj calls, then cleared again
    sta WSYNC
    sta HMOVE
    ldx #5
.wait
    dex                     ; no HM register may change for 24 cycles after HMOVE
    bne .wait
    sta HMCLR
    sta WSYNC
    rts

; ---- the tune: two voices, one entry per eighth note (13 frames): melody AUDF (pure tone, high) and bass AUDF (lower
; tone), $FF = silent. A melody note repeated in the next entry is held; a different one (or a rest) ends with a
; short gap. C major, a rising fanfare and an answer.
IntroMusic subroutine
    ldy iter
    lda IntroTune,y
    cmp #$FF
    beq .mOff
    sta AUDF0
    lda #4
    sta AUDC0
    lda dropR
    cmp #11
    bcc .mOn
    lda IntroTune+2,y
    cmp IntroTune,y
    bne .mOff
.mOn
    lda #7
    jmp .mSet
.mOff
    lda #0
.mSet
    sta AUDV0
    lda IntroTune+1,y
    cmp #$FF
    beq .bOff
    sta AUDF1
    lda #12
    sta AUDC1
    lda #5
    ldx dropR
    cpx #7
    bcc .bSet
    lda #3                  ; the bass dies away
    jmp .bSet
.bOff
    lda #0
.bSet
    sta AUDV1
    inc dropR
    lda dropR
    cmp #13
    bcc .done
    lda #0
    sta dropR
    iny
    iny
    cpy #64
    bcc .store
    ldy #0
.store
    sty iter
.done
    rts

;            G5 A5 B5 C6 E6 G6 (AUDC 4: F = 19 17 15 14 11 9)   bass C4 G3 F3 (AUDC 12: 19 26 29)
IntroTune:
    .byte 19,19, 17,$FF, 15,26, 14,$FF, 14,19, 14,$FF, $FF,26, 19,$FF
    .byte 17,19, 15,$FF, 14,26, 11,$FF, 11,19, 11,$FF, 11,26, $FF,$FF
    .byte 11,29, 9,$FF,  9,19,  9,$FF,  11,29, 14,$FF, $FF,19, 19,$FF
    .byte 17,26, 15,$FF, 14,26, 14,$FF, 14,19, 14,$FF, $FF,19, $FF,$FF
    .byte 19,19                     ; (the first entry again: the gap test looks one entry ahead)

IDrawLine subroutine        ; DrawLine of text.asm, with the title's own strings
    tax
    lda ITxLo,x
    ldy ITxHi,x
    TEXTPTRS
    jmp DDraw2x

ITxLo:  .byte 0, <TxPassword2, <TxStart, 0, 0, <TxTitle1, <TxTitle2, <TxCopy1, <TxCopy2, 0, <TxNewGame, <TxContinue
ITxHi:  .byte 0, >TxPassword2, >TxStart, 0, 0, >TxTitle1, >TxTitle2, >TxCopy1, >TxCopy2, 0, >TxNewGame, >TxContinue
TX_TITLE1   = 5
TX_TITLE2   = 6
TX_COPY1    = 7
TX_COPY2    = 8

    include "../gen/introtext.inc"
