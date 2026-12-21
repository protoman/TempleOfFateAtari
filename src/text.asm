; ==============================================================================
; Text screens: the 48 pixel two player trick (as in Rockbot), 3x5 font from art/texts.txt
; through tools/gen.py. A string is 12 cells of 4 pixels. Full frames, timed with TIM64T.
; ==============================================================================

tPtr    = pptr          ; six pointers, 12 bytes: pptr, iptr, nIptr, icon 0-5

    MAC TEXTPTRS        ; A = low, Y = high of a 30 byte string
        sty tPtr+1
        sty tPtr+3
        sty tPtr+5
        sty tPtr+7
        sty tPtr+9
        sty tPtr+11
        clc
        sta tPtr
        adc #5
        sta tPtr+2
        adc #5
        sta tPtr+4
        adc #5
        sta tPtr+6
        adc #5
        sta tPtr+8
        adc #5
        sta tPtr+10
    ENDM

    MAC TEXTLINE        ; one scanline of the 48 pixel string
        ldy #{1}
        lda (tPtr),y
        sta GRP0
        sta WSYNC
        lda (tPtr+2),y
        sta GRP1
        lda (tPtr+4),y
        sta GRP0
        lda (tPtr+6),y
        sta tmp
        lda (tPtr+8),y
        tax
        lda (tPtr+10),y
        tay
        lda tmp
        sta GRP1
        stx GRP0
        sty GRP1
        sta GRP0
    ENDM

; ---- messages. X = message id. Up to three lines, 2x high, centred.
MSG_PW      = 1
MSG_SAVED   = 2
MSG_PAUSED  = 3
TX_PAUSED   = 3

; Show message `msg` for Y frames (0 = until RESET is pressed). The loop is here so that the
; gap between frames is a few cycles: a frame must start early in a line to be 262 lines.
MessageFrames subroutine    ; the frame count is in RAM, not pushed: this is on the deepest stack path (the save)
    sty dropR
.frame
    jsr MessageTop
    jsr SaveStepRun         ; a pending checkpoint save does one step here, in the blank top of the screen
    jsr MsgSfx              ; and a beep that was playing when the save began plays out
    jsr MessageRest         ; (called from this level, not from inside MessageFrame: two bytes less stack)
    lda dropR
    bne .counted
    lda SWCHB
    and #1
    beq .done
    jmp .frame
.counted
    dec dropR
    bne .frame
.done
    rts

PauseShow subroutine        ; SELECT: PAUSED until SELECT is let go, pressed and let go again. The stack is nearly full when it
    lda msg                 ; is called, so nothing is pushed: msg goes to iter, and dropR counts the three steps. All of them
    sta iter                ; (and tmp, and the pointers) are made again in every vblank, by the rooms and the mini-games alike
    lda #0
    sta AUDV0
    lda #MSG_PAUSED
    sta msg
    lda #3                  ; 3: wait for SELECT up, 2: for it down, 1: for it up again
    sta dropR
.frame
    jsr MessageTop
    jsr MessageRest
    lda dropR
    asl
    and #2                  ; the level SELECT must have (SWCHB bit 1: 1 = up) in this step
    eor SWCHB
    and #2
    bne .frame
    dec dropR
    bne .frame
    lda iter
    sta msg
    rts

MsgSfx subroutine           ; SfxTick of bank 0: the effect's frames count down, then the voice is turned off
    lda sfxT
    beq .off
    dec sfxT
    rts
.off
    lda #0
    sta AUDV0
    rts

MessageTop subroutine       ; the first part of a 262 line frame of message `msg`: sync, vblank, picture on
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
    sta GRP0
    sta GRP1
    sta ENAM0
    sta ENAM1
    sta ENABL
    sta REFP0
    sta PF0
    sta PF1
    sta PF2
    sta CTRLPF
    sta COLUBK
    sta VDELP0
    sta VDELP1
    sta AUDV1
.vblank
    lda INTIM
    bne .vblank
    sta WSYNC
    lda #0
    sta VBLANK              ; picture on
    lda #227                ; expires mid-line, around line 190
    sta TIM64T
    ldx msg
    lda MsgCol,x
    jmp TextColor

MessageRest subroutine      ; ... and the rest: the timer says when the text starts, then the text, then the overscan
    ldx msg
    lda MsgWait,x           ; ... and then the timer says when the text starts (never later than the step ends)
.top
    cmp INTIM
    bcc .top
    sta WSYNC
    jsr SetupText
    ldx msg
    lda MsgL1,x
    jsr DrawLine
    ldx #7
    jsr Blank
    ldx msg
    lda MsgL2,x
    jsr DrawLine
    ldx #7
    jsr Blank
    ldx msg
    lda MsgL3,x
    jsr DrawLine
.wait
    lda INTIM
    bne .wait
    sta WSYNC
    sta WSYNC               ; first line below the picture
    lda #2
    sta VBLANK
    lda #T_OVER
    sta TIM64T
.over
    lda INTIM
    bne .over
    sta WSYNC
    rts

DrawLine subroutine         ; A = string id, 0 = none
    beq .none
    tax
    lda TxLo,x
    ldy TxHi,x
    TEXTPTRS
    jmp Draw2x
.none
    rts

; P0 at 55, P1 at 63, three close copies each, vertical delay (3 lines)
SetupText subroutine
    lda #3
    sta NUSIZ0
    sta NUSIZ1
    sta VDELP0
    sta VDELP1
    lda #55
    ldx #0
    jsr TxPosObj
    lda #63
    ldx #1
    jsr TxPosObj
    sta WSYNC
    sta HMOVE
    sta WSYNC
    sta HMCLR
    rts

    IF ((. + 6) & $FF) >= $FC
    align 256               ; the loop must not cross a page: only when it would
    ENDIF
TxPosObj subroutine         ; the same as PosObj in bank 0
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

Draw2x subroutine
    sta WSYNC
    TEXTLINE 4
    TEXTLINE 4
    TEXTLINE 3
    TEXTLINE 3
    TEXTLINE 2
    TEXTLINE 2
    TEXTLINE 1
    TEXTLINE 1
    TEXTLINE 0
    TEXTLINE 0
    lda #0
    sta WSYNC
    sta GRP0
    sta GRP1
    sta GRP0
    sta GRP1
    rts

TextColor subroutine
    sta COLUP0
    sta COLUP1
    rts

Blank subroutine            ; X lines of nothing
.l
    sta WSYNC
    dex
    bne .l
    rts

    include "../gen/text.inc"

TxLo:   .byte 0, <TxPassword, 0, <TxPaused, <TxSaved, 0, 0, 0, 0, <TxPressFire
TxHi:   .byte 0, >TxPassword, 0, >TxPaused, >TxSaved, 0, 0, 0, 0, >TxPressFire
TX_PASSWORD = 1
TX_START    = 2
TX_FIRE     = 9
TX_NEWGAME  = 10
TX_CONTINUE = 11

;              (none) PW    SAVED  PAUSED
; INTIM value at which the text starts: 227 - lines*76/64, so the text sits where Blank put it
MsgWait: .byte 0,     150,   143,   143
MsgCol: .byte 0
    COLB $0E
    COLB $C8
    COLB $0E
MsgL1:  .byte 0,      1,     4,     TX_PAUSED
MsgL2:  .byte 0,      0,     0,     0
MsgL3:  .byte 0,      0,     0,     0
