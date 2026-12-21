; ==============================================================================
; Passwords, for consoles without a SaveKey. Six characters of 5 bits (0, 2-9 and A-Y without I and O. 000000 is a new game):
; the room, the four inventory slots (item id or 0) and a check symbol, the first five scrambled with it.
; While these screens are up the six symbols live in rowItem (rebuilt by every Logic): no RAM of their own.
; ==============================================================================

pw          = rowItem
PW_BLANK    = 32
PW_CURSOR   = 33

PwCheck subroutine          ; A = check symbol of pw[0..4]
    ldx #0
    lda #$15
.l
    sta tmp
    asl
    clc
    adc tmp                 ; times 3: odd, so any one wrong symbol changes the result
    clc
    adc pw,x
    inx
    cpx #5
    bne .l
    and #31
    rts

PwScramble subroutine       ; A = check symbol: pw[0..4] ^= a key that depends on it (its own inverse)
    clc
    adc #11
    ldx #0
.l
    pha
    and #31
    eor pw,x
    sta pw,x
    pla
    clc
    adc #7
    inx
    cpx #5
    bne .l
    rts

PwEncode subroutine         ; room + inventory -> pw[0..5]
    lda room
    sta pw
    ldx #MAX_INV-1
.inv
    lda inv,x
    and #$0F
    sta pw+1,x
    dex
    bpl .inv
    lda prog                ; item ids leave the top bit of a symbol free: the three bits of the progress go in the
    sta tmp2                ; first three
    ldx #1
.bit
    lsr tmp2
    bcc .zero
    lda pw,x
    ora #$10
    sta pw,x
.zero
    inx
    cpx #4
    bne .bit
    jsr PwCheck
    sta pw+5
    jsr PwScramble
    lda pw+5
    eor #$0D
    sta pw+5
    rts

PwDecode subroutine         ; pw[0..5] -> room + inventory. C=1: not a password (pw is left as it was typed)
    ldx #5
    lda #0
.any
    ora pw,x
    dex
    bpl .any
    tax
    bne .real
    sta room                ; 000000, what the screen opens with: the start of the game (no real password is all zero)
    sta prog
    sta nInv
    sta sel
    clc
    rts
.real
    lda pw+5
    eor #$0D
    jsr PwScramble
    jsr PwCheck
    sta tmp2
    lda pw+5
    eor #$0D
    cmp tmp2
    bne .badJ
    lda pw
    cmp #ROOM_TESTROOM      ; only rooms of the game
    bcc .room
    beq .badJ
    cmp #N_ROOMS
    bcc .room
.badJ
    jmp .bad
.room
    ldx #3                  ; the progress out of the first three symbols, into tmp2
    lda #0
    sta tmp2
.bit
    lda pw,x
    cmp #$10                ; C: the bit
    and #$0F
    sta pw,x
    rol tmp2
    dex
    bne .bit
    lda tmp2
    cmp #PR_MAX+1
    bcs .badItem
    ldx #MAX_INV
.item
    lda pw,x
    beq .nextItem
    cmp #N_ITEMS+1
    bcc .known
    jmp .badItem
.known
    txa
    tay
.twice                      ; nobody carries the same item twice
    dey
    beq .nextItem
    lda pw,y
    cmp pw,x
    bne .twice
    jmp .badItem
.nextItem
    dex
    bne .item
    lda tmp2
    sta prog
    lda #0
    sta seed
    sta stones
    ldx #0
    lda pw
    sta room
    ldy #0
.take
    lda pw+1,x
    beq .skip
    stx tmp
    sec
    sbc #1
    asl
    asl
    tax
    lda HomeTab,x           ; id | uses
    sta inv,y
    iny
    ldx tmp
.skip
    inx
    cpx #MAX_INV
    bne .take
    sty nInv
    lda #0
    sta sel                 ; (it held the title menu's choice)
    clc
    rts
.badItem                    ; put the progress bits back: pw is left as it was typed
    ldx #1
.back
    lsr tmp2
    bcc .backZero
    lda pw,x
    ora #$10
    sta pw,x
.backZero
    inx
    cpx #4
    bne .back
.bad
    lda pw+5
    eor #$0D
    jsr PwScramble
    sec
    rts

PwPtr subroutine            ; A = glyph -> the text pointer at tPtr,x
    sta tmp
    asl
    asl
    clc
    adc tmp
    sta tPtr,x
    lda #>PwFont
    sta tPtr+1,x
    rts

PwPicture subroutine        ; one frame up to the line below the picture. Y = third line: 0..5 the cursor there, $FF PRESS FIRE
    sty dropR
    lda #MSG_PW
    sta msg
    jsr MessageTop
    ldx msg
    lda MsgWait,x
.top
    cmp INTIM
    bcc .top
    sta WSYNC
    jsr SetupText
    lda #TX_PASSWORD
    jsr DrawLine
    ldx #7
    jsr Blank
    ldy #5
.code
    tya
    asl
    tax
    lda pw,y
    jsr PwPtr
    dey
    bpl .code
    jsr Draw2x
    ldx #5
    jsr Blank
    lda dropR
    bmi .fire
    ldy #5
.cur
    tya
    asl
    tax
    lda #PW_BLANK
    cpy dropR
    bne .put
    lda #PW_CURSOR
.put
    jsr PwPtr
    dey
    bpl .cur
    jsr Draw2x
    jmp .wait
.fire
    lda #TX_FIRE
    jsr DrawLine
.wait
    lda INTIM
    bne .wait
    sta WSYNC
    sta WSYNC               ; first line below the picture
    lda #2
    sta VBLANK
    rts

PwOver subroutine           ; ... and the rest of the frame
.over
    lda INTIM
    bne .over
    sta WSYNC
    rts

; A checkpoint or a finished room, without a key: show the password until fire is pressed and let go.
; Returns below the picture of the last frame (bank 0 goes on with Overscan).
PasswordShow subroutine
    lda #0
    sta saveStep
    sta iter                ; frames shown, then $FF once fire went down
.frame
    ldy #$FF
    jsr PwPicture
    lda #T_OVER
    sta TIM64T
    jsr MsgSfx
    lda iter
    bne .made
    jsr PwEncode            ; in the first frame's overscan, where there is time for it
.made
    lda iter
    bmi .down
    cmp #40                 ; a moment before fire counts
    bcs .ready
    inc iter
    bne .again
.ready
    bit INPT4
    bmi .again
    lda #$FF
    sta iter
    bne .again
.down
    bit INPT4
    bmi .done               ; let go
.again
    jsr PwOver
    jmp .frame
.done
    rts

; Typing one in. Left/right: which character, up/down: change it, fire: try it, fire + down: back to the title.
; C=0: room and inventory are set. C=1: cancelled.
PasswordEntry subroutine
    lda #0
    ldx #5
.clear
    sta pw,x
    dex
    bpl .clear
    sta iter                ; the cursor
    sta sfxT
    lda #$F0
    sta prev                ; a direction held now is not a press (and fire is up: the title waited for that)
.frame
    ldy iter
    jsr PwPicture
    lda #T_OVER
    sta TIM64T
    jsr MsgSfx
    lda SWCHA
    eor #$FF
    and #$F0
    bit INPT4
    bmi .noFire
    ora #BTN_FIRE
.noFire
    tax
    eor #$FF
    and prev
    sta pressed             ; what was let go this frame
    lda prev
    eor #$FF
    stx prev
    stx tmp2
    and tmp2
    tay                     ; Y = what went down this frame
    txa
    and #BTN_FIRE
    beq .stick
    txa                     ; ---- fire held: down cancels
    and #BTN_DOWN
    beq .next
    jmp .cancel
.stick
    lda pressed
    and #BTN_FIRE
    bne .try
    tya
    and #BTN_RIGHT
    beq .noRight
    inc iter
    lda iter
    cmp #6
    bcc .next
    lda #0
    sta iter
    beq .next
.noRight
    tya
    and #BTN_LEFT
    beq .noLeft
    dec iter
    bpl .next
    lda #5
    sta iter
    bne .next
.noLeft
    ldx iter
    tya
    and #BTN_UP
    beq .noUp
    inc pw,x
    jmp .wrap
.noUp
    tya
    and #BTN_DOWN
    beq .next
    dec pw,x
.wrap
    lda pw,x
    and #31
    sta pw,x
    jmp .next
.try
    jsr PwDecode
    bcc .ok
    lda #1                  ; the buzz (SFX_WRONG)
    sta AUDC0
    lda #27
    sta AUDF0
    lda #8
    sta AUDV0
    lda #45
    sta sfxT
.next
    jsr PwOver
    jmp .frame
.ok
    jsr PwOver
    clc
    rts
.cancel
    jsr PwOver
.release
    ldy iter
    jsr PwPicture
    lda #T_OVER
    sta TIM64T
    jsr PwOver
    bit INPT4
    bpl .release
    sec
    rts

