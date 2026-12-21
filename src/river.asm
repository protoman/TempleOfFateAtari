; ==============================================================================
; The river (bank 3): a mini-game like Skiing, with its own kernel and frame loop. The boat stays near the top and
; steers left and right; stumps, bushes and rocks scroll up at it. Three hits and the river starts again, a fish gives
; one back. After RV_SECONDS it is won. Bank 0 calls River and gets back C=0 (won) or C=1 (RESET).
;
; The water is 176 lines of 48 line bands, one object per band, scrolled by rs (0..47). Player 0 is the boat, player 1
; is every object in turn: four lines above each one reposition it. The TIA says when the boat hit something.
; Its RAM is the room's row tables, which nobody needs while this runs.
; ==============================================================================

RV_SECONDS  = 120
RV_BAND     = 48
RV_MINX     = 16
RV_MAXX     = 136
RV_T_OVER   = 34 + PAL_EXTRA_O
RV_STEER    = 102           ; the boat moves 1 pixel a frame plus this many 256ths: 1.4

rs          = rowItem       ; scroll inside a band
robj        = rowItem+1     ; 5 objects, top to bottom: type << 4 | lane
rbx         = rowItem+6     ; the boat's x
rlife       = rowItem+7     ; 0-3
rsec        = rowItem+8     ; seconds survived
rfc         = rowItem+9     ; frames of the current second
rrng        = rowItem+10
rev         = rowItem+11    ; kernel: the line where the next object is set up
rk          = rowItem+12    ; kernel: its index
rtop        = rowItem+13    ; kernel: its top line
rgp         = rowItem+14    ; kernel: pointer to its glyph, offset so the line number indexes it (2 bytes)
rpause      = rowItem+16    ; frames left of the pause after the last hit, or after winning
rwon        = rowItem+17
racc        = rowItem+18    ; the fraction of the boat's movement
rdir        = rowItem+19    ; the way he steered last frame: $80 right, $40 left, 0 neither
rwoosh      = rowItem+20    ; frames left of the water sound

River subroutine
    jsr RvInit
    lda #0
    sta sfxT
    sta AUDV0
    sta AUDV1
RiverLoop:
RiverResume = RiverLoop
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
    jsr RvSetup
.vblank
    lda INTIM
    bne .vblank
    jsr RvPicture
    lda #RV_T_OVER
    sta TIM64T
    jsr RvLogic
    bcs .leave
.over
    lda INTIM
    bne .over
    sta WSYNC
    jmp RiverLoop
.leave                      ; X = 0: won, else RESET
    lda #0
    sta AUDV0
    sta AUDV1
    cpx #1
    rts

RvInit subroutine
    lda #0
    sta rs
    sta rsec
    sta rfc
    sta rpause
    sta rwon
    sta racc
    sta rdir
    sta rwoosh
    ldx #4
.clear
    sta robj,x
    dex
    bpl .clear
    jsr RvSpawn
    sta robj+3
    jsr RvSpawn
    sta robj+4
    lda #3
    sta rlife
    lda #76
    sta rbx
    rts

RvSpawn subroutine          ; A = a new object
    lda rrng
    eor frame
    bne .seed
    lda #$5B
.seed
    lsr
    bcc .noTap
    eor #$B8
.noTap
    sta rrng
    lsr
    lsr
    lsr
    lsr
    and #7
    tax
    lda rrng
    and #7
    ora RvKinds,x
    rts

RvKinds:                    ; what appears, by chance: 2 stumps, 2 bushes, 3 rocks, 1 fish in 8
    .byte $10, $20, $30, $10, $40, $30, $20, $30

; ---- vertical blank: registers, the boat and the first object in place
RvSetup subroutine
    lda #0
    sta GRP0
    sta GRP1
    sta ENAM0
    sta ENAM1
    sta ENABL
    sta REFP0
    sta REFP1
    sta VDELP0
    sta VDELP1
    sta NUSIZ0
    sta PF0
    sta PF1
    sta PF2
    sta COLUBK
    lda #5
    sta NUSIZ1              ; the objects are double width
    lda #1
    sta CTRLPF
    PCOL $2C
    lda #PCV
    sta COLUP0
    lda rbx
    ldx #0
    jsr RvPos
    lda robj
    and #7
    tax
    lda RvLaneX,x
    ldx #1
    jsr RvPos
    sta WSYNC
    sta HMOVE
    sta WSYNC
    sta HMCLR
    lda robj
    lsr
    lsr
    lsr
    lsr
    tax
    lda RvCol,x
    sta COLUP1
    lda #16
    sec
    sbc rs                  ; top line of the first object, negative while it leaves at the top
    sta tmp
    lda #0
    sbc #0
    sta tmp2
    lda RvGlo,x
    sec
    sbc tmp
    sta rgp
    lda RvGhi,x
    sbc tmp2
    sta rgp+1
    lda #RV_BAND+4
    sec
    sbc rs
    sta rev
    lda #RV_BAND+16
    sec
    sbc rs
    sta rtop
    lda #1
    sta rk
    rts

RvPos subroutine            ; A = x, X = 0 or 1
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

; ---- the picture: 16 lines of status (a square per hit left, a bar for the time left), 176 lines of river
RvPicture subroutine
    ldx rlife
    lda #RV_SECONDS+7
    sec
    sbc rsec
    lsr
    lsr
    lsr
    tay
    jsr RvStatus
    PCOL $96
    lda #PCV
    sta COLUBK
    PCOL $C4
    lda #PCV
    sta COLUPF
    lda #$F0
    sta PF0
    ldy #0
    jmp RvLines

RvStatus subroutine         ; X = hearts left (0-3), Y = the bar's length (0-15). The mine cart has it too
    sta WSYNC
    lda #0
    sta VBLANK
    PCOL $44
    lda #PCV
    sta COLUPF
    stx tmp
    ldx #2
    jsr .lines
    ldx tmp
    lda RvSquares,x
    sta PF2
    ldx #8
    jsr .lines
    lda #0
    sta PF2
    ldx #2
    jsr .lines
    sta WSYNC
    PCOL $0C
    lda #PCV
    sta COLUPF
    lda RvBar1,y
    sta PF1
    lda RvBar2,y
    sta PF2
    sta WSYNC
    sta WSYNC
    lda #0
    sta PF1
    sta PF2
    sta WSYNC
    rts
.lines
    sta WSYNC
    dex
    bne .lines
    rts

RvSquares:  .byte $00, $80, $18, $98
RvBar1:     .byte $00,$00,$00,$00,$00,$00,$00,$00,$00,$01,$03,$07,$0F,$1F,$3F,$7F
RvBar2:     .byte $00,$80,$C0,$E0,$F0,$F8,$FC,$FE,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF

RvLaneX:    .byte 20, 34, 48, 62, 76, 90, 104, 118
RvCoarse:   .byte 3, 4, 5, 6, 7, 8, 9, 10
RvHM:       .byte $E0, $F0, $00, $10, $20, $30, $40, $50

RvCol:
    COLB $00
    COLB $F4
    COLB $C8
    COLB $08
    COLB $3A
    align 256
RvLines subroutine
.line
    sta WSYNC
    lda RvBoat,y
    sta GRP0
    lda (rgp),y
    sta GRP1
    iny
    cpy rev
    bne .line
    cpy #176
    beq .done
    ; ---- four lines that hand player 1 to the next object
    sta WSYNC               ; 1: its fine offset, and how long to wait for its coarse one
    lda RvBoat,y
    sta GRP0
    ldx rk
    lda robj,x
    and #7
    tax
    lda RvHM,x
    sta HMP1
    lda RvCoarse,x
    tax
    iny
    sta WSYNC               ; 2: the coarse position
    lda RvBoat,y
    sta GRP0
.wait
    dex
    bne .wait
    sta RESP1
    iny
    sta WSYNC               ; 3: fine position, glyph and colour
    sta HMOVE
    lda RvBoat,y
    sta GRP0
    ldx rk
    lda robj,x
    lsr
    lsr
    lsr
    lsr
    tax
    lda RvCol,x
    sta COLUP1
    lda RvGlo,x
    sec
    sbc rtop
    sta rgp
    lda RvGhi,x
    sbc #0
    sta rgp+1
    iny
    sta WSYNC               ; 4: where the one after it starts
    sta HMCLR
    lda RvBoat,y
    sta GRP0
    iny
    inc rk
    lda rtop
    clc
    adc #RV_BAND
    sta rtop
    lda rev
    clc
    adc #RV_BAND
    bcs .last
    cmp #172
    bcc .keep
.last
    lda #176
.keep
    sta rev
    jmp .line
.done
    sta WSYNC
    lda #2
    sta VBLANK
    lda #0
    sta GRP0
    sta GRP1
    sta PF0
    sta COLUBK
    rts

; ---- overscan. C=1: leave (X = 0 won, X = 1 RESET)
RvLogic subroutine
    inc frame
    lda grace
    beq .armed
    dec grace
    jmp .noReset
.armed
    lda SWCHB
    and #3                  ; RESET or SELECT: out (the caller reads which, and the game goes on or starts again)
    eor #3
    beq .noReset
    ldx #1
    sec
    rts
.noReset
    lda sfxT
    beq .quiet
    dec sfxT
    jmp .sounded
.quiet
    sta AUDV0
.sounded
    ldx rwoosh              ; the water, on the other voice: noise that swells and fades
    beq .dry
    dec rwoosh
.dry
    lda RvWoosh,x
    sta AUDV1
    lda #8
    sta AUDC1
    lda #6
    sta AUDF1
    lda rpause
    beq .play
    dec rpause
    bne .idle
    lda rwon
    beq .again
    ldx #0
    sec
    rts
.again
    jsr RvInit              ; three hits: from the start
.idle
    jmp .out
.play
    bit CXPPMM
    bpl .steer
    ldx #0                  ; which object is at the boat
    lda rs
    cmp #33
    bcc .which
    inx
.which
    lda robj,x
    cmp #$10
    bcc .steer              ; already dealt with
    tay
    and #$0F
    sta robj,x              ; it is gone
    tya
    cmp #$40
    bcc .hit
    ldx rlife               ; a fish
    cpx #3
    bcs .fed
    inc rlife
.fed
    lda #3                  ; SFX_OK
    jsr RvSfx
    jmp .steer
.hit
    lda #6                  ; SFX_WRONG
    jsr RvSfx
    dec rlife
    bne .steer
    lda #90
    sta rpause
    jmp .out
.steer
    lda SWCHA
    eor #$FF
    and #$C0
    tax
    beq .same
    cmp rdir
    beq .same
    lda #16                 ; he starts moving this way: woosh, once
    sta rwoosh
.same
    stx rdir
    txa
    beq .steered
    ldy #1                  ; pixels this frame: 1, or 2 when the fraction overflows
    lda racc
    clc
    adc #RV_STEER
    sta racc
    bcc .move
    iny
.move
    sty tmp
    txa
    bpl .left
    lda rbx
    clc
    adc tmp
    cmp #RV_MAXX+1
    bcc .put
    lda #RV_MAXX
    bne .put
.left
    lda rbx
    sec
    sbc tmp
    cmp #RV_MINX
    bcs .put
    lda #RV_MINX
.put
    sta rbx
.steered
    ; ---- the water moves: a line a frame, and a line and a half in the second minute
    ldx #1
    lda rsec
    cmp #RV_SECONDS/2
    bcc .speed
    lda frame
    and #1
    beq .speed
    inx
.speed
    txa
    clc
    adc rs
    cmp #RV_BAND
    bcc .set
    sbc #RV_BAND
    pha
    ldx #0
.shift
    lda robj+1,x
    sta robj,x
    inx
    cpx #4
    bne .shift
    jsr RvSpawn
    sta robj+4
    pla
.set
    sta rs
    inc rfc
    lda rfc
    cmp #FPS
    bcc .out
    lda #0
    sta rfc
    inc rsec
    lda rsec
    cmp #RV_SECONDS
    bcc .out
    lda #1
    sta rwon
    lda #90
    sta rpause
    lda #3
    jsr RvSfx
.out
    sta CXCLR
    clc
    rts

RvWoosh:                    ; volume by frames left
    .byte 0, 1, 1, 1, 2, 2, 2, 3, 3, 4, 4, 5, 5, 5, 4, 3, 2

RvSfx subroutine            ; A = SFX_OK or SFX_WRONG
    cmp #3
    bne .wrong
    lda #12
    sta AUDC0
    lda #5
    sta AUDF0
    lda #24
    bne .go
.wrong
    lda #1
    sta AUDC0
    lda #27
    sta AUDF0
    lda #45
.go
    sta sfxT
    lda #8
    sta AUDV0
    rts

    include "../gen/river.inc"
