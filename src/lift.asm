; ==============================================================================
; The lift: an easter egg on the title screen. Up, up, down, down, left, right, left, right, and a red scissor lift
; raises the hero (the game's own sprite) to a wide golden ark on its pedestal, to a march of its own. Watch only: when
; the ark has been reached it glows for a moment, and the title is back. (A nod to an old favourite; the art is ours.)
;
; Three banks do it: this one has the code, the climb and the march (LiftCode on the title, LiftLogic once a frame in the
; lift's overscan), bank 3 the picture (liftpic.asm), bank 0 the driver (LiftScene). The title returns with sel = 2.
; ==============================================================================
; ---- the code, checked once a frame on the title screen (in its vblank: the line after the overscan has no time to spare).
; One direction at a time, each press counts once
LiftCode subroutine
    lda SWCHA
    lsr
    lsr
    lsr
    lsr
    eor #$0F                ; 1 up, 2 down, 4 left, 8 right
    cmp lheld
    beq .rts                ; nothing new
    sta lheld
    cmp #0
    beq .rts                ; (let go)
    ldy lseq
    cmp LiftKeys,y
    bne .wrong
    iny
    sty lseq
    cpy #8
    bne .rts
    lda #0
    sta lseq
    lda #2                  ; the title goes (IntroScreen sees sel = 2 after the frame): bank 0 runs the lift (LiftScene)
    sta sel
    rts
.wrong
    ldy #0
    cmp #1
    bne .set
    iny                     ; an up could be the first of a new try
.set
    sty lseq
.rts
    clc
    rts

LiftKeys:
    .byte 1, 1, 2, 2, 4, 8, 4, 8

LiftLogic subroutine        ; in the overscan: the climb and the music
    inc lcnt
    lda lfl
    bne .glow
    dec lsub
    bne .music
    lda #LIFT_STEP
    sta lsub
    dec lhy
    lda lhy
    cmp #LIFT_END
    bne .music
.glow
    inc lfl                 ; (the first time: he has arrived)
.music
    lda lwait
    bne .go
    ldy ltun
    lda LiftTune+2,y        ; the length in sixteens of frames, 0 = the end
    beq .end
    asl
    asl
    asl
    asl
    sta lwait
    lda LiftTune,y
    sta lnote
    lda LiftTune+1,y
    sta AUDF1
    lda #5
    sta AUDV1
    iny
    iny
    iny
    sty ltun
.go
    dec lwait
    lda lnote
    cmp #$FF
    beq .mute
    sta AUDF0
    lda lwait
    cmp #3
    bcc .mute               ; the last frames of a note are a gap: the same note twice is two notes
    lda #7
    bne .set
.mute
    lda #0
.set
    sta AUDV0
    rts
.end
    lda #0
    sta AUDV0
    sta AUDV1
    rts

; the march: melody, bass (both AUDF), length in sixteens of frames. Voice 0 plays pure tones (AUDC 4: E5 23, F5 22,
; G5 19, A5 17, B5 15, C6 14, D6 12, E6 11, G6 9, D5 26), voice 1 is the bass (AUDC 12: C4 19, G3 26, F3 29). $FF: a rest
LiftTune:
    .byte 23,19,1, 22,19,1, 19,19,1, 14,19,3, $FF,19,1
    .byte 26,26,1, 23,26,1, 22,26,1, 15,26,3, $FF,26,1
    .byte 19,29,1, 17,29,1, 15,29,1, 12,29,3, $FF,29,1
    .byte 14,19,2, 12,19,1, 11,19,2, 12,26,1, 11,26,1, 9,26,2
    .byte 14,19,6
    .byte 0,0,0
