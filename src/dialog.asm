; ==============================================================================
; The dialogs (bank 5): the text of art/dialogs.txt and what draws it. A bank only reads its own ROM, so the draw
; routines are a copy of the ones in text.asm (bank 1: title, password, GAME SAVED), with a D in front.
;   msg = DLG_something, FAR DIALOG_BANK, DialogShow     shows it until fire is pressed and let go
; ==============================================================================

; P0 at 55, P1 at 63, three close copies each, vertical delay (3 lines). A macro as well, for the message: that is the
; deepest place in the stack of the whole game, and one level less there is worth a few bytes.
    MAC DSETUPTEXT
    lda #3
    sta NUSIZ0
    sta NUSIZ1
    sta VDELP0
    sta VDELP1
    lda #55
    ldx #0
    jsr DTxPosObj
    lda #63
    ldx #1
    jsr DTxPosObj
    sta WSYNC
    sta HMOVE
    sta WSYNC
    sta HMCLR
    ENDM

DialogShow subroutine  ; message `msg` until fire is pressed (after 20 frames) and let go again; the sound keeps going
    lda #0
    sta dropR
.frame
    jsr DMessageTop
    jsr DMessageRest
    jsr DMsgSfx
    inc dropR
    lda dropR
    cmp #20
    bcc .frame
    bit INPT4
    bmi .frame
.release
    jsr DMessageTop
    jsr DMessageRest
    jsr DMsgSfx
    bit INPT4
    bpl .release
    lda #0
    sta dropR               ; it is also the HUD cursor's x: none, until the next HudPrep
    rts

DMsgSfx subroutine           ; SfxTick of bank 0: the effect's frames count down, then the voice is turned off
    lda sfxT
    beq .off
    dec sfxT
    rts
.off
    lda #0
    sta AUDV0
    rts

DMessageTop subroutine       ; the first part of a 262 line frame of message `msg`: sync, vblank, picture on
    jsr DFrameTop
    sta AUDV1
    jsr DPictureOn
    ldx msg
    lda DlgCol,x
    jmp DTextColor

DFrameTop subroutine         ; sync, the vblank timer, and everything off (the intro shares it). Leaves A = 0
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
    sta REFP1
    sta PF0
    sta PF1
    sta PF2
    sta CTRLPF
    sta COLUBK
    sta VDELP0
    sta VDELP1
    rts

DPictureOn subroutine        ; wait for the vblank timer, picture on, and a timer that expires mid-line, around line 190
.vblank
    lda INTIM
    bne .vblank
    sta WSYNC
    lda #0
    sta VBLANK
    lda #227
    sta TIM64T
    rts

DMessageRest subroutine      ; ... and the rest: the timer says when the text starts, then the text, then the overscan
    ldx msg
    lda DlgWait,x           ; ... and then the timer says when the text starts (never later than the step ends)
.top
    cmp INTIM
    bcc .top
    sta WSYNC
    DSETUPTEXT
    ldx msg
    lda DlgL1,x
    jsr DDrawLine
    ldx #7
    jsr DBlank
    ldx msg
    lda DlgL2,x
    jsr DDrawLine
    ldx #7
    jsr DBlank
    ldx msg
    lda DlgL3,x
    jsr DDrawLine
DFrameEnd subroutine         ; the rest of the picture, then the overscan, to the first line of the next frame (the intro shares it)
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

DDrawLine subroutine         ; A = string id, 0 = none
    beq .none
    tax
    lda DlgLo,x
    ldy DlgHi,x
    TEXTPTRS
    jmp DDraw2x
.none
    rts

DSetupText subroutine
    DSETUPTEXT
    rts

    IF ((. + 6) & $FF) >= $FC
    align 256               ; the loop must not cross a page: only when it would
    ENDIF
DTxPosObj subroutine         ; the same as PosObj in bank 0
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

DDraw2x subroutine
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

DTextColor subroutine
    sta COLUP0
    sta COLUP1
    rts

DBlank subroutine            ; X lines of nothing
.l
    sta WSYNC
    dex
    bne .l
    rts

    include "../gen/dialog.inc"
