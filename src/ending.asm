; ==============================================================================
; The ending: you have cut the bridge, and from the other side you see the temple crumble. Sky, a castle of rock far away
; on the right (player 1 at quad width, a column of 23 rows of 8 cells of 4 pixels, which crumble away from the top), the mountains
; (playfield), the plain, and the hero seen from behind (player 0, double width). EnInit, EnFrame and EnLogic are called
; by bank 0 with FAR 4: bank 4 is the forest's display bank, the one with the room (363 bytes), and the two are
; at EN_BASE in it, as JMPs, so that bank 0 knows where they are whichever build it is from. What happens to the castle
; (EnLogic) is in bank 5, with the rest of the bridge's logic.
; Rows are 4 lines (a row's work takes two of them): 12 of sky, 23 of castle (it stands on the mountains), the rest.
; ==============================================================================
    IF MAPSET == 1
    ds EN_BASE - ., 0
    jmp EnInit
    jmp EnFrame

EnInit subroutine
    lda #0
    sta ef
    sta ehi
    sta esun
    sta AUDV1
    sta VDELP0
    sta VDELP1
    sta REFP0
    lda #$A7
    sta ern
    ldx #EN_ROWS-1
.row
    lda EnCastle,x
    sta en,x
    dex
    bpl .row
    rts

EnFrame subroutine          ; one whole frame: the sync, the vertical blank, 192 lines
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
    lda #0
    sta PF0
    lda #5                  ; (reflected, the playfield in front of the players: the sun rises from behind the mountains)
    sta CTRLPF
    sta NUSIZ0              ; the hero twice as wide, the castle four times
    lda #7
    sta NUSIZ1
    PCOL $92
    lda #PCV
    sta COLUP0
    PCOL $64
    lda #PCV                ; the castle's colour, and the sun's once it is up
    ldx esun
    beq .col
    PCOL $1E
    lda #PCV
.col
    sta COLUP1
    PCOL $0C
    lda #PCV
    sta COLUPF
    lda #>EnSky             ; the sky: dusk, and from the first of the sun the dawn (the two are in one page)
    sta iptr+1
    lda #<EnSky
    ldx esun
    beq .dusk
    lda #<EnDawn
.dusk
    sta iptr
.vblank
    lda INTIM
    bne .vblank
    sta WSYNC               ; the hero at x 25 and the castle at x 112: a strobe at cycle 31 and at cycle 60
    ldx #6
.p0
    dex
    bne .p0
    sta RESP0
    ldx #5
.p1
    dex
    bne .p1
    sta RESP1
    sta WSYNC
    lda #0
    sta VBLANK
    sta tmp
    sta tmp2
    ldx #0                  ; X = the row. Each is 4 lines: the pictures worked out in the one before are written in the first
.row
    txa
    lsr
    lsr
    tay                     ; (the band of 16 lines it is in)
    lda tmp2
    sta GRP1
    lda tmp
    sta GRP0
    lda EnPF1,y
    sta PF1
    lda EnPF2,y
    sta PF2
    lda (iptr),y
    sta COLUBK
    inx                     ; the next row's: the castle from row 12 on, the hero from row 36 on
    txa
    sec
    sbc #12
    ldy #0
    cmp #EN_ROWS
    bcs .nocastle
    tay
    lda en,y
    jmp .castle
.nocastle
    lda #0
.castle
    sta tmp2
    txa
    sec
    sbc #36
    cmp #12
    bcs .nohero
    tay
    lda EnHero,y
    jmp .hero
.nohero
    lda #0
.hero
    sta tmp
    sta WSYNC               ; (the work above is more than a line: this one ends the second)
    sta WSYNC
    sta WSYNC
    cpx #48
    beq .picked
    jmp .row                ; (not a BNE: a branch from page $FF back over a page edge reads $FFxx on the way, the F4 hotspots)
.picked
    lda #2
    sta VBLANK
    lda #0
    sta GRP0
    sta GRP1
    sta PF1
    sta PF2
    lda #RV_T_OVER+PAL_FIX
    sta TIM64T
    ldx esun                ; the tune while the sun rises: a note for two of its steps (EnLogic made voice 0 a pure tone), the last
    beq .quiet              ; one held to the end; when it is up, silence. (Before the sun, voice 0 is the crumbling's rumble)
    lda #0
    cpx #EN_SUNEND
    bcs .set
    txa
    lsr
    tax
    lda EnTune,x
    sta AUDF0
    lda #6
.set
    sta AUDV0
.quiet
    rts

EnCastle:   .byte $10, $10, $38, $38, $28, $7C, $6C, $6C, $7E, $7E, $FE, $FE, $FF, $FF, $FF, $FF, $FF, $FF, $FF, $FF, $FF, $FF, $FF
; the hero from behind: head, shoulders, back, legs
EnHero:     .byte $18, $3C, $18, $7E, $7E, $7E, $3C, $3C, $3C, $24, $24, $66
; the sky from the top (16 lines each) to the horizon, the mountains over it, the plain
EnSky:
    COLB $82
    COLB $84
    COLB $84
    COLB $86
    COLB $86
    COLB $88
    COLB $8A
    COLB $8C
    COLB $8A
    COLB $C6
    COLB $C6
    COLB $C6
EnDawn:
    COLB $62
    COLB $64
    COLB $44
    COLB $44
    COLB $46
    COLB $46
    COLB $26
    COLB $28
    COLB $28
    COLB $C6
    COLB $C6
    COLB $C6
EnTune:     .byte 19, 15, 17, 14, 15, 11, 14, 9, 11, 9     ; C major, the title's notes: a rising phrase
EnPF1:      .byte 0, 0, 0, 0, 0, 0, 0, $10, $FF, 0, 0, 0
EnPF2:      .byte 0, 0, 0, 0, 0, 0, 0, $42, $FF, 0, 0, 0

    ELSE
EnInit = EN_BASE
EnFrame = EN_BASE+3
    ENDIF
