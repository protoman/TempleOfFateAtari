; ==============================================================================
; The rope bridge's game (the picture is in bridge.asm, bank 6): the room again, the power, the cutting, the pack and
; the sounds. In the dialog bank, where there is room; bridge.inc has what it shares with the picture.
; ==============================================================================
BrInit subroutine
    lda #0
    ldx #19
.clear
    sta fid,x
    dex
    bpl .clear
    lda #BR_FROM
    sta bex
    rts

; ---- overscan. C=1: leave (bres = 0 won, 1 RESET)
BrLogic subroutine
    inc bfc
    lda grace
    beq .armed
    dec grace
    jmp .noReset
.armed
    lda SWCHB
    and #1
    bne .noReset
    lda #1
    sta bres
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
    lda bst
    beq .play
    cmp #1
    beq .fall
    cmp #2
    beq .won
    dec bpause              ; lost: the room again
    bne .o1
    jsr BrInit
    jmp .o1
.won
    dec bpause
    bne .o1
    lda #0
    sta bres
    sec
    rts
.o1
    clc
    rts
.fall
    inc bfall               ; the bridge goes: a pair of lines a frame
    lda bfall
    cmp #52
    bcc .o1
    lda #2
    sta bst
    lda #40
    sta bpause
    bne .o1
.play
    lda INPT4
    bmi .released
    lda bfire
    bne .decay
    lda #1                  ; a press: the machete swings, and the power goes up
    sta bfire
    lda bswing
    eor #9
    sta bswing
    lda bpow
    clc
    adc #16
    cmp #BR_POWER+1
    bcc .more
    lda #BR_POWER
.more
    sta bpow
    lda #0
    jsr BrSfx
    jmp .decay
.released
    lda #0
    sta bfire
.decay
    lda bpow                ; the power goes down one a frame: it takes about 4 presses a second to hold it, 6 to fill it
    beq .held
    dec bpow
.held
    lda bfc                 ; every other frame the power is added to what has been cut
    lsr
    bcs .pack
    lda bpow                ; (three quarters of it)
    lsr
    lsr
    sta tmp
    lda bpow
    sec
    sbc tmp
    clc
    adc bcl
    sta bcl
    lda bch
    adc #0
    sta bch
    cmp #BR_CUT
    bcc .pack
    lda #1                  ; cut: the bridge goes
    sta bst
    lda #1
    jsr BrSfx
    jmp .out
.pack
    inc btic                ; the pack runs a pixel every BR_STEP frames, and when it is on him it is lost
    lda btic
    cmp #BR_STEP
    bcc .out
    lda #0
    sta btic
    inc bex
    lda bex
    cmp #BR_TO
    bcc .out
    lda #3
    sta bst
    lda #80
    sta bpause
    lda #1
    jsr BrSfx
.out
    clc
    rts

BrSfx subroutine            ; A = 0 a press, 1 the ropes go, 2 lost
    tay
    lda BrSfxC,y
    sta AUDC0
    lda BrSfxF,y
    sta AUDF0
    lda BrSfxT,y
    sta sfxT
    lda BrSfxV,y
    sta AUDV0
    rts

BrSfxC:     .byte 8, 8
BrSfxF:     .byte 3, 20
BrSfxT:     .byte 3, 30
BrSfxV:     .byte 6, 12



; ---- one frame of what happens to the castle: from the top down, a row at a time (one in 8 frames), the rows crumble:
; each frame a row that has begun loses a random half of its cells one time in eight. When it is all gone (frame 356) the
; sun comes: a ball of 8 rows comes in at the bottom of the castle's column, a row up every 16 frames, behind the mountains.
; When it has risen and stayed for a moment, esun is EN_SUNEND (and ehi is 0): bank 0 waits for fire
EnLogic subroutine
    inc ef
    bne .counted
    inc ehi                 ; (256 frames at a time)
.counted
    lda esun
    bne .sun
    lda ehi
    beq .castle
    lda ef
    cmp #100
    bcs .begin
.castle
    ldy #$FF                ; the rows that have begun, from the top: (frames - the calm) / 8, all of them after the first 256
    lda ehi
    bne .level
    lda ef
    sec
    sbc #EN_CALM
    bcc .rumble
    lsr
    lsr
    lsr
    tay
.level
    sty tmp
    ldx #EN_ROWS-1
.row
    cpx tmp
    bcs .skip               ; (not begun)
    jsr EnRand
    and #7
    bne .skip
    jsr EnRand
    and en,x
    sta en,x
.skip
    dex
    bpl .row
.rumble
    lda #8
    sta AUDC0
    lda #28
    sta AUDF0
    lda ern
    and #7
    adc #4
    sta AUDV0
    rts
.begin
    ldx #EN_ROWS-1          ; nothing is left of it: the column is cleared for the sun
    lda #0
.clr
    sta en,x
    dex
    bpl .clr
    sta AUDV0
    lda #4                  ; the tune's voice: a pure tone (EnFrame plays it)
    sta AUDC0
    inc esun
    rts
.sun
    lda ef
    and #15
    bne .done
    ldx #0                  ; a step: everything a row up, and the sun's next row (or nothing) at the bottom
.up
    lda en+1,x
    sta en,x
    inx
    cpx #EN_ROWS-1
    bne .up
    ldy esun
    dey
    lda #0
    cpy #8
    bcs .z
    lda EnSun,y
.z
    sta en+EN_ROWS-1
    inc esun
    lda esun
    cmp #EN_SUNEND
    bne .done
    lda #0
    sta ehi
.done
    rts

EnRand subroutine           ; A = a random byte (an 8 bit shift register, started by EnInit)
    lda ern
    asl
    bcc .done
    eor #$1D
.done
    sta ern
    rts

; the castle, top row first: a tall spire, a lower one beside it, and the rock it stands on
EnSun:      .byte $18, $3C, $7E, $7E, $7E, $7E, $3C, $18     ; the sun, top row first (cells 4 pixels wide, rows 4 lines: a pixel is wider than a line, so it is narrower than tall)
