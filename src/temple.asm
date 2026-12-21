; ==============================================================================
; The temple's first rooms (bank 2, with the dungeon): bank 0 calls TempleStep with FAR.
; ==============================================================================
; ==============================================================================
; The temple below the dinner room: the bells, the dark gallery, the ritual room and the top of the dungeon. Once a
; frame, in the vblank.
; ==============================================================================
TempleStep subroutine
    lda hp                  ; bitten, or fallen: he blinks for a while
    and #$3F
    beq .calm
    lda frame
    lsr
    bcc .calm
    dec hp
.calm
    lda room
    cmp #ROOM_HALL
    bne .rts
    jmp Hall                ; (the other rooms are TempleRooms', in bank 1)
.rts
    rts

; ---- the hall of idols: four statues, to be turned so that all look at the altar. Touching one turns it and the
; next one clockwise. They only move once the bells have rung.
Hall subroutine
    lda prog
    cmp #PR_HALL
    bcc .closed
    lda #1
    sta gate
.rts
    rts
.closed
    lda #0
    sta gate
    lda temple
    bne .ready
    lda #1
    sta temple
    lda INTIM
    eor frame
    and #7
    tax
    lda StatueMix,x
    sta tmp2
    ldy #0
.mix
    lsr tmp2
    bcc .keep
    jsr TurnOne
.keep
    iny
    cpy #4
    bne .mix
    rts
.ready
    lda prog
    cmp #PR_BELL
    bcc .rts
    ldx #N_SLOTS
.statue
    lda fid,x
    and #$1F
    sec
    sbc #ID_STATUE_L
    cmp #2
    bcs .next
    jsr TouchingD
    bcs .hit
.next
    dex
    bne .statue
    lda #1
    sta temple              ; at none of them
    rts
.hit
    lda temple
    cmp #1
    bne .rts                ; the same touch as last frame
    lda #3
    sta temple
    lda fr,x
    ldy #3
.which
    cmp StatueRow,y
    beq .found
    dey
    bne .which
.found
    jsr TurnOne
    iny
    tya
    and #3
    tay
    jsr TurnOne
    ldy #3
.all
    jsr FindStatue
    lda fid,x
    and #$1F
    cmp StatueDone,y
    bne .notYet
    dey
    bpl .all
    lda #PR_HALL
    sta prog
    lda #1
    sta saveStep
    lda #SFX_OK
    jmp PlaySfx2
.notYet
    lda #SFX_USE
    jmp PlaySfx2

FindStatue subroutine       ; X = the slot of statue Y
    ldx #N_SLOTS
.slot
    lda fid,x
    beq .next
    lda fr,x
    cmp StatueRow,y
    beq .rts
.next
    dex
    bne .slot
.rts
    rts

TurnOne subroutine          ; statue Y looks the other way
    jsr FindStatue
    lda fid,x
    eor #ID_STATUE_L^ID_STATUE_R
    sta fid,x
    rts

StatueRow:                  ; clockwise from the top left
    .byte 4, 6, 15, 13
StatueDone:
    .byte ID_STATUE_R, ID_STATUE_L, ID_STATUE_L, ID_STATUE_R
StatueMix:                  ; which start turned away: always an even number, or it could not be solved
    .byte 3, 5, 6, 9, 10, 12, 15, 5
