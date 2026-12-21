; ==============================================================================
; The rope bridge, the last room: you are at the right end with the machete, and a pack of three runs along the bridge
; from the left. Two bars at the top: the time left (it is also how far the pack has run) and the power. Mashing the fire
; button fills the power, which falls fast: the more of it you hold, the faster the ropes are cut. Cut them before the
; pack gets to you: the bridge goes, and so does the pack. If the pack gets to you, the room starts again.
;
; It is in bank 6 (the display bank of the village build) because that is where there is room for it: bank 0 calls it
; with FAR 6, BrFrame once a frame (BrLogic, in bank 5, is the game); in the other builds of that bank it is not there
; (BrFrame is just a number, so bank 0 still assembles).
;
; The picture, 192 lines: 16 of bars, then pairs of lines (88 of them), in bands: sky, the posts of the ropes, the ropes,
; the figures and the bridge's deck, the cliffs. The playfield changes only between bands; the two players change every
; pair, the pack by a window that goes down when the bridge falls.
; ==============================================================================
    IF MAPSET == 0

BrFrame subroutine          ; one whole frame of the picture: the sync, the vertical blank, the 192 lines. Bank 0 calls it, then BrLogic
    lda #2
    sta VBLANK
    sta VSYNC
    sta WSYNC
    sta WSYNC
    sta WSYNC
    lda #0
    sta VSYNC
    lda #T_VBLANK
    sta TIM64T
    jsr BrSetup
.vblank
    lda INTIM
    bne .vblank
    jsr BrPicture
    lda #RV_T_OVER+PAL_FIX
    sta TIM64T
    rts

BrSetup subroutine          ; the vertical blank: what the picture needs, and the two players put in place
    lda #COL_SKY
    sta COLUBK
    lda #1
    sta CTRLPF
    lda #0
    sta PF0
    sta PF1
    sta PF2
    sta GRP0
    sta GRP1
    sta ENAM0
    sta ENAM1
    sta ENABL
    sta NUSIZ0
    sta VDELP0
    sta VDELP1
    lda #3                  ; the pack: three of them, 16 apart
    sta NUSIZ1
    PCOL $2C
    lda #PCV
    sta COLUP0
    PCOL $44
    lda #PCV
    sta COLUP1
    lda #$FF
    ldx #COL_WOOD
    ldy bst
    beq .deck
    lda #0
    ldx #COL_ROCK
.deck
    sta bdk
    stx bdc
    lda bst                 ; the ropes left, in cells: the ones cut are the ones at the ends
    bne .gone
    lda bch
    lsr
    lsr
    lsr
    sta tmp
    lda #16
    sec
    sbc tmp
    bpl .rope
.gone
    lda #0
.rope
    sta rn
    lda #BR_TO
    sec
    sbc bex
    lsr
    lsr
    sta tn
    lda bpow
    lsr
    lsr
    lsr
    sta pn
    lda #<BrPlayer          ; the pictures: the player's, with the machete up or down; the pack's, with the legs one way or the other
    clc
    adc bswing
    sta cptr
    lda #>BrPlayer
    adc #0
    sta cptr+1
    lda bfc
    and #8
    beq .legs
    lda #9
.legs
    clc
    adc #<BrPack
    sta eptr
    lda #>BrPack
    adc #0
    sta eptr+1
    lda #BR_TOP
    clc
    adc bfall
    sta btop
    lda #BR_MIDDLE
    ldx #0
    jsr BrPos
    lda bex
    ldx #1
    jsr BrPos
    sta WSYNC
    sta HMOVE
    rts

BrPos subroutine            ; A = x, X = 0 or 1
    sec
    sbc #POSADJ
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

; ---- the picture. Every line is counted: the loops end on a WSYNC, so what comes after them is at the start of a line
BrPackCalc subroutine       ; g1 for the pair X: the pack's picture, if the pair is in the window of its eight rows
    txa
    sec
    sbc btop
    cmp #8
    bcs .no
    tay
    lda (eptr),y
    jmp .set
.no
    lda #0
.set
    sta g1
    rts

BrPlayerCalc subroutine     ; g0 for the pair X (9 bytes a picture: the ninth is empty)
    txa
    sec
    sbc #BR_TOP
    tay
    lda (cptr),y
    sta g0
    rts

BrPicture subroutine
    sta WSYNC               ; line 0: the bars start on line 2, 4 lines each, with 2 between
    lda #0
    sta VBLANK
    sta WSYNC
    sta WSYNC
    ldx tn
    lda BrBar1,x
    sta PF1
    lda BrBar2,x
    sta PF2
    lda #COL_TIMER
    sta COLUPF
    sta WSYNC
    sta WSYNC
    sta WSYNC
    sta WSYNC
    lda #0
    sta PF1
    sta PF2
    sta WSYNC
    sta WSYNC
    ldx pn
    lda BrBar1,x
    sta PF1
    lda BrBar2,x
    sta PF2
    lda #COL_POWER
    sta COLUPF
    sta WSYNC
    sta WSYNC
    sta WSYNC
    sta WSYNC
    lda #0
    sta PF1
    sta PF2
    sta WSYNC
    sta WSYNC
    sta WSYNC
    sta WSYNC               ; (line 16: the scene)
    ldy #BR_SKY
.sky
    sta WSYNC
    sta WSYNC
    dey
    bne .sky
    lda #COL_WOOD           ; the posts at the ends of the ropes (the first cell of the bars)
    sta COLUPF
    lda #$80
    sta PF1
    ldy #BR_POST
.posts
    sta WSYNC
    sta WSYNC
    dey
    bne .posts
    ldx rn                  ; the ropes: from the middle out, the bars' cells; what is cut goes from the ends in
    lda BrBar1,x
    ora #$80
    sta PF1
    lda BrBar2,x
    sta PF2
    sta WSYNC
    sta WSYNC
    sta WSYNC               ; (the fourth line of the ropes: they are over, and the first pair of the figures is worked out)
    lda #0
    sta PF2
    lda #$80
    sta PF1
    ldx #BR_TOP             ; g0 and g1 are for the pair to come, written at the start of its first line
    jsr BrPlayerCalc
    jsr BrPackCalc
    sta WSYNC
.figs
    lda g1
    sta GRP1
    lda g0
    sta GRP0
    inx
    jsr BrPackCalc
    sta WSYNC
    jsr BrPlayerCalc
    sta WSYNC
    cpx #BR_DECK
    bne .figs
    lda #$F0                ; the deck (if the ropes hold), between the cliffs: 2 pairs
    sta PF0
    lda bdk
    sta PF1
    sta PF2
    lda bdc
    sta COLUPF
    lda g1
    sta GRP1
    lda g0
    sta GRP0                ; (the player is not here)
.deckp
    inx
    jsr BrPackCalc
    sta WSYNC
    sta WSYNC
    lda g1
    sta GRP1
    cpx #BR_DECK+1
    beq .deckd
    jmp .deckp              ; (no BNE: see tools/branchcheck.py)
.deckd
    inx
    jsr BrPackCalc
    sta WSYNC
    sta WSYNC
    lda #0                  ; the cliffs, and the chasm between them
    sta PF1
    sta PF2
    lda #COL_ROCK
    sta COLUPF
    lda g1
    sta GRP1
.cliffs
    inx
    jsr BrPackCalc
    sta WSYNC
    sta WSYNC
    lda g1
    sta GRP1
    cpx #BR_END-1
    bne .cliffs
    sta WSYNC
    sta WSYNC               ; (the last pair)
    lda #2
    sta VBLANK
    lda #0
    sta PF0
    sta GRP0
    sta GRP1
    rts

; the bars, in cells from the middle out (the ropes use them too)
BrBar1:     .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$01,$03,$07,$0F,$1F,$3F,$7F,$FF
BrBar2:     .byte $00,$80,$C0,$E0,$F0,$F8,$FC,$FE,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF

; the player, with the machete up and down, and the pack (the legs one way, the other): 9 bytes each, the last empty
BrPlayer:   .byte %10000000, %01011000, %00111100, %00111100, %00011000, %00111100, %00100100, %00100100, 0
            .byte %00110000, %00110000, %11111100, %00111100, %00011000, %00111100, %00100100, %00100100, 0
BrPack:     .byte %00011000, %00111100, %01011010, %00011000, %00011000, %00100100, %01000010, %10000001, 0
            .byte %00011000, %00111100, %01011010, %00011000, %00011000, %00011000, %00100100, %00100100, 0



    ELSE
BrFrame = $F000
    ENDIF
