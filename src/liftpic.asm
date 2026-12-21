; ==============================================================================
; The lift (the picture of it; see lift.asm): 192 lines in bands that need no per-line work: 16 empty, the ark (player 1
; at quad width, 16 rows of two lines), the pedestal (the playfield), then the hero and the lift: empty lines down to
; the hero, his 16, and the lift (player 0 again, a pattern of 8 lines that stays where it is, so the column seems to
; grow) down to the base, which is the playfield again. The lines of the three in the middle always add up to 96.
; ==============================================================================
LiftFrame subroutine        ; one whole frame, the sync, the vertical blank, the 192 lines. Leaves the overscan's timer on
    lda #2                  ; the sync and the vertical blank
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
    sta NUSIZ0              ; what the title's text left: the text's copies and its delay (nothing else of the title's is on)
    sta VDELP0
    sta VDELP1
    sta PF1                 ; (the last frame's base)
    sta PF2
    lda #1
    sta CTRLPF              ; the playfield mirrored: the pedestal and the base are centred
    lda #7
    sta NUSIZ1              ; the ark, 32 pixels wide
    lda #COL_PLAYER
    sta COLUP0
    PCOL $1E
    lda #PCV
    sta COLUP1
    PCOL $00
    lda #PCV
    sta COLUBK
    lda lfl
    beq .calm
    and #4                  ; arrived: the ark glows
    beq .glow2
    PCOL $0E
    lda #PCV
    sta COLUP1
    PCOL $14
    lda #PCV
    bne .bk
.glow2
    PCOL $0A
    lda #PCV
.bk
    sta COLUBK
.calm
    lda lcnt
    and #8
    beq .red
    lda #COL_LIFT2
    bne .lcol
.red
    lda #COL_LIFT
.lcol
    sta lcol
    lda #77
    ldx #0
    jsr RvPos
    lda #64
    ldx #1
    jsr RvPos
    sta WSYNC
    sta HMOVE
    sta WSYNC
    sta HMCLR
.vblank
    lda INTIM
    bne .vblank
    sta WSYNC
    lda #0
    sta VBLANK
    ldx #16                 ; ---- 16 lines of nothing
.top
    sta WSYNC
    dex
    bne .top
    ldy #0                  ; ---- the ark: 16 rows of two lines
.ark
    lda LiftArk,y
    sta WSYNC
    sta GRP1
    sta WSYNC
    iny
    cpy #16
    bne .ark
    sta WSYNC               ; ---- the pedestal, 16 lines (the last is empty)
    lda #$F0
    sta PF2
    PCOL $26
    lda #PCV
    sta COLUPF
    ldx #14
.ped
    sta WSYNC
    dex
    bne .ped
    sta WSYNC
    lda #0
    sta PF2
    sta GRP1
    lda lhy                 ; ---- down to the hero
    sec
    sbc #LIFT_END
    tax
    beq .hero
.air
    sta WSYNC
    dex
    bne .air
.hero
    ldy #0                  ; his 16 lines
.him
    sta WSYNC
    lda LiftHero,y
    sta GRP0
    iny
    cpy #16
    bne .him
    lda #LIFT_TOP           ; ---- the lift: 144 - top lines
    sec
    sbc lhy
    tax
    beq .base
    lda lhy
    and #7
    tay                     ; where its pattern is on the first of them
.lift
    sta WSYNC
    lda lcol                ; (it blinks)
    sta COLUP0
    lda LiftPat,y
    sta GRP0
    iny
    tya
    and #7
    tay
    dex
    bne .lift
.base
    sta WSYNC               ; ---- the base, 32 lines
    lda #0
    sta GRP0
    lda #$FC
    sta PF2
    PCOL $9C
    lda #PCV
    sta COLUPF
    ldx #15
.b1
    sta WSYNC
    dex
    bne .b1
    sta WSYNC
    lda #$03
    sta PF1
    lda #$FF
    sta PF2
    PCOL $96
    lda #PCV
    sta COLUPF
    ldx #15
.b2
    sta WSYNC
    dex
    bne .b2
    lda #2
    sta VBLANK
    lda #T_OVER
    sta TIM64T
    rts

; the ark: cherubim with their wings up, the lid, the chest. Rows of 8 cells of 4 pixels
LiftArk:
    .byte %00000000
    .byte %00000000
    .byte %00000000
    .byte %00000000
    .byte %01000010
    .byte %11100111
    .byte %01000010
    .byte %11111111
    .byte %11111111
    .byte %01011010
    .byte %01111110
    .byte %11111111
    .byte %01111110
    .byte %01111110
    .byte %11111111
    .byte %01000010

; the lift: a chain of diamonds, 8 lines to the pattern
LiftPat:
    .byte %11000011
    .byte %01100110
    .byte %00111100
    .byte %00011000
    .byte %00011000
    .byte %00111100
    .byte %01100110
    .byte %11000011


    include "../gen/lifthero.inc"
