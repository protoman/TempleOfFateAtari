; ==============================================================================
; Bank 2: the inventory and the weapons (selecting, dropping, picking up, using, the shot). Called with FAR from
; Logic in bank 0, which keeps the kernel's budget: this code has all the cycles of the overscan.
; A bank only sees its own ROM, so the little it needs from bank 0 is copied here (PlaySfx2).
; ==============================================================================

PlaySfx2 subroutine         ; A = effect; keeps X (the tables are in this bank too)
    tay
    lda SfxC2,y
    sta AUDC0
    lda SfxF2,y
    sta AUDF0
    lda SfxLen2,y
    sta sfxT
    lda #8
    sta AUDV0
    rts

SfxC2:
    .byte 4, 12, 8, 12, 6, 12, 1
SfxF2:
    .byte 10, 24, 6, 5, 31, 20, 27
SfxLen2:
    .byte 6, 3, 10, 24, 8, 5, 45

SelNext subroutine
    lda #1
    sta cancel
    lda nInv
    beq .ret
    inc sel
    lda sel
    cmp nInv
    bcc .ok
    lda #0
    sta sel
.ok
    lda #SFX_SWAP
    jmp PlaySfx2
.ret
    rts

SelPrev subroutine
    lda #1
    sta cancel
    lda nInv
    beq .ret
    lda sel
    bne .dec
    lda nInv
    sta sel
.dec
    dec sel
    lda #SFX_SWAP
    jmp PlaySfx2
.ret
    rts

RemoveSel subroutine        ; takes the selected slot out of the inventory
    ldx sel
.shift
    lda inv+1,x
    sta inv,x
    inx
    cpx #MAX_INV-1
    bcc .shift
    lda #0
    sta inv+MAX_INV-1
    dec nInv
    lda sel
    cmp nInv
    bcc .ok
    lda nInv
    beq .zero
    sec
    sbc #1
.zero
    sta sel
.ok
    rts

DropItem subroutine         ; hold + down: put the selected item on the floor, where you stand
    lda #1
    sta cancel
    lda nInv
    beq .ret
    jsr FreeSlot
    cpx #0
    beq .full
    stx iter                ; the slot
    lda py
    clc
    adc #PH-4
    lsr
    lsr
    lsr
    cmp #1
    bcs .rowOk
    lda #1
.rowOk
    sta dropR
.try                        ; one floor object per row: the kernel only draws one
    ldx #N_SLOTS
.scan
    cpx iter
    beq .next
    lda fid,x
    beq .next
    lda fr,x
    cmp dropR
    beq .taken
.next
    dex
    bne .scan
    ldx iter
    lda dropR
    sta fr,x
    lda px
    sec
    sbc #BIAS
    bcs .pos
    lda #0
.pos
    bne .nonZero
    lda #1
.nonZero
    sta fx,x
    ldy sel
    lda inv,y
    ora #$80
    sta fid,x
    jsr RemoveSel
    lda #SFX_DROP
    jmp PlaySfx2
.taken
    inc dropR
    lda dropR
    cmp #19
    bcc .try
    lda #1
    sta dropR
    jmp .try
.full
    lda #SFX_NO
    jmp PlaySfx2
.ret
    rts

Pickup subroutine           ; walking onto a floor object: take it, or touch the checkpoint
    ldx #N_SLOTS
.slot
    lda fid,x
    bne .live
    jmp .next
.live
    and #$1E
    cmp #ID_SNAKE
    bne .object
    jmp .next               ; snakes look after themselves (SnakeStep)
.object
    lda fx,x
    clc
    adc #BIAS
    sta tmp                 ; the glyph's x
    lda fr,x
    asl
    asl
    asl
    sta tmp2                ; and its top line
    lda fid,x
    bpl .touch
    ; Dropped or just saved (bit 7): not live until you have stepped off it.
    lda fid,x
    and #$1F
    cmp #ID_CHECK
    beq .distance           ; only the save point wants more than a step off
    bit CXPPMM              ; a dropped item, or a person: armed again as soon as no pixel of him touches an object
    bpl .rearmNear
    jmp .next
.rearmNear
    jmp .rearm
.distance
    ; The checkpoint wants more: re-arming it as soon as you stepped off made small moves at its edge
    ; save again and again, flashing GAME SAVED. So he has to move well away from it.
    lda px
    sec
    sbc tmp
    clc
    adc #REARM_X
    cmp #REARM_X*2
    bcs .rearm
    lda py
    sec
    sbc tmp2
    clc
    adc #PH-3+REARM_Y
    cmp #PH/2+5+REARM_Y*2
    bcs .rearm
    jmp .next               ; still near it
.rearm
    lda fid,x
    and #$7F
    sta fid,x
.nextJ
    jmp .next
.touch
    bit CXPPMM              ; the TIA: did player 0 and player 1 overlap a pixel in this frame?
    bpl .nextJ
    lda px                  ; which object: the one in reach of the player's box (the hardware said it is
    sec                     ; touching one; this only tells which, so the box may be loose)
    sbc tmp
    clc
    adc #PW-1
    cmp #PW+7
    bcs .nextJ
    ldy #7                  ; reach: the glyph's row of 8 against any of the player's PH lines
    lda fid,x
    and #$1F
    cmp #ID_BARTENDER
    bcc .reach
    ldy #15                 ; a person (and the guard) is two rows tall
.reach
    sty tmp
    lda tmp2
    sec
    sbc py
    clc
    adc tmp
    sta tmp2                ; top line - py + reach
    lda tmp
    clc
    adc #PH
    sta tmp                 ; PH + reach
    lda tmp2
    cmp tmp
    bcs .nextL
    jmp .inY
.nextL
    jmp .next
.inY
    lda fid,x               ; touching it
    and #$1F
    cmp #ID_CHECK
    bne .notCheck
    ldy room
    cpy #ROOM_TESTROOM
    beq .check
    jmp .next               ; the bonfire
.notCheck
    ldy room
    cpy #ROOM_DINNER
    bcc .notTemple
    cpy #ROOM_TESTROOM
    beq .notTemple
    cmp #ID_BONFIRE         ; in the temple only the items are picked up: the rest is looked after by the rooms
    bcc .notTemple
    jmp .next
.notTemple
    cmp #ID_BARTENDER
    bcs .notItem
    ldy nInv
    cpy #MAX_INV
    bcs .next
    lda fid,x
    sta inv,y
    inc nInv
    lda #0
    sta fid,x
    lda #SFX_PICK
    jsr PlaySfx2
    jmp .next
.notItem
    cmp #ID_GHOST           ; the ghost, the passage and the store's goods do their own thing
    beq .next
    cmp #ID_HOLE
    beq .next
    cmp #ID_SLOT
    beq .next
    cmp #ID_BIGWHIP
    beq .next
    cmp #ID_BIGFLUTE
    beq .next
.person                     ; a dialog: handled at the frame boundary (Overscan), disarmed until he walks away
    stx talk                ; talk = the slot
    lda fid,x
    ora #$80
    sta fid,x
    jmp .next
.check
    lda fid,x
    ora #$80                ; disarmed until you walk away from it
    sta fid,x
    lda #1
    sta saveStep            ; saved at the next frame boundary (Overscan), not in the middle of this frame
.next
    dex
    beq .done
    jmp .slot
.done
    rts

Spend subroutine            ; a single-use item was used: out of the inventory, and back where it came from
    ldx sel
    ldy inv,x
    lda ItemSingle-1,y
    beq .rts                ; never used up
    tya
    sec
    sbc #1
    asl
    asl
    tay                     ; its row in HomeTab2
    jsr RemoveSel
    lda HomeTab2+1,y
    cmp room
    bne .rts                ; it lives elsewhere: it is there when that room loads
    jsr FreeSlot
    cpx #0
    beq .rts
    lda HomeTab2,y
    ora #$80                ; not pickable until nothing touches him
    sta fid,x
    lda HomeTab2+2,y
    sta fx,x
    lda HomeTab2+3,y
    sta fr,x
.rts
    rts

HomeTab2:
    ITEM_TABLE
ItemSingle:                 ; by item id: 1 = one use and it is gone
    .byte 1, 0, 0, 0, 1, 0, 0, 0

UseItem subroutine
    lda nInv
    bne .have
    rts
.have
    ldx sel
    lda inv,x
    and #$1F
    cmp #ID_WHIP
    beq .whip
    cmp #ID_CAMERA
    beq .camera
    cmp #ID_REVOLVER
    beq .gun
    cmp #ID_COIN
    beq .coin
    cmp #ID_FLUTE
    beq .flute
    cmp #ID_SHOVEL
    bne .notShovel
    jmp UseShovel
.notShovel
    cmp #ID_COMPASS
    bne .notCompass
    jmp UseCompass
.notCompass
    lda #SFX_OK
    jmp PlaySfx2
.flute                      ; starts the tune, from its first note, or stops it
    lda face
    lsr
    bcs .fluteOff
    lda #0
    sta frame               ; FluteTick sees 0 and flips bit 1: from 1 to the first half
    lda face
    ora #3
    sta face
    rts
.fluteOff
    lda face
    and #$FE
    sta face
    rts
.coin
    jmp UseCoin
.whip                       ; a short throw, left or right the way he faces, that comes back (a boomerang)
    lda shn
    bne .no                 ; one shot at a time
    ldx #BTN_RIGHT|SH_BOOM
    lda face
    and #8
    beq .throw
    ldx #BTN_LEFT|SH_BOOM
.throw
    lda #SHOT_STEPS_W
    jmp ShotStart
.gun                        ; a long shot the way he last moved, diagonals too
    lda shn
    bne .no
    lda face
    and #$F0
    tax
    bne .aimed
    ldx #BTN_RIGHT          ; he has not moved yet: the way he faces
    lda face
    and #8
    beq .aimed
    ldx #BTN_LEFT
.aimed
    lda #SHOT_STEPS_G
    jmp ShotStart
.camera                     ; a flash: the dark gallery is lit for a moment, while there is film
    lda room
    cmp #ROOM_GALLERY
    bne .no
    lda prog
    cmp #PR_GALLERY
    bcs .no
    lda flash
    bne .no
    lda film
    beq .no
    lsr film
    lda #40
    sta flash
    lda #SFX_USE
    jmp PlaySfx2
.no
    lda #SFX_NO
    jmp PlaySfx2

UseCoin subroutine          ; in the store, touching one of the two things for sale: the coin becomes that
    lda room
    cmp #ROOM_SQUARE
    beq .statue
    cmp #ROOM_STORE
    bne .no
    ldx #ID_WHIP
    lda py
    sec
    sbc #19                 ; the whip: rows 4-5
    cmp #28
    bcs .flute
    lda px
    sec
    sbc #27
    cmp #27
    bcc .buy
.flute
    ldx #ID_FLUTE
    lda py
    sec
    sbc #91                 ; the flute: rows 13-14
    cmp #28
    bcs .no
    lda px
    sec
    sbc #107
    cmp #27
    bcs .no
    bcc .buy
.statue                     ; in front of the fountain: a shovel
    ldx #ID_SHOVEL
    lda px
    sec
    sbc #36
    cmp #83
    bcs .no
    lda py
    sec
    sbc #14
    cmp #111
    bcs .no
.buy
    stx tmp
    ldy #MAX_INV-1
.own
    lda inv,y
    cmp tmp
    beq .no                 ; he has one already
    dey
    bpl .own
    ldy sel
    txa
    sta inv,y
    lda #SFX_OK
    jmp PlaySfx2
.no
    lda #SFX_NO
    jmp PlaySfx2

; ---- the shovel: in the cemetery it beeps, higher the nearer he is to what is buried. On the spot, it is the compass.
DIG_X       = 116
DIG_Y       = 58
UseShovel subroutine
    lda room
    cmp #ROOM_CEMETERY
    bne .no
    lda px
    sec
    sbc #DIG_X
    bcs .dx
    eor #$FF
    adc #1
.dx
    sta tmp
    lda py
    sec
    sbc #DIG_Y
    bcs .dy
    eor #$FF
    adc #1
.dy
    sta tmp2
    cmp #13
    bcs .beep
    lda tmp
    cmp #11
    bcs .beep
    ldx sel                 ; found it
    lda #ID_COMPASS
    sta inv,x
    lda #SFX_OK
    jmp PlaySfx2
.beep
    lda tmp
    clc
    adc tmp2
    bcc .far
    lda #255
.far
    lsr
    lsr
    lsr                     ; the distance in steps of 8 pixels is the divider: nearer is higher
    clc
    adc #3
    cmp #32
    bcc .note
    lda #31
.note
    sta AUDF0
    lda #4
    sta AUDC0
    lda #12
    sta sfxT
    lda #8
    sta AUDV0
    rts
.no
    lda #SFX_NO
    jmp PlaySfx2

; ---- the compass: used at the village entrance it opens the passage for good, and is gone. The game is saved there
; and then, so that neither can be had without the other.
HOLE_X      = 128
HOLE_ROW    = 3
UseCompass subroutine
    lda room
    cmp #ROOM_VILLAGE
    bne .no
    lda prog
    bne .no                 ; it is open already
    jsr FreeSlot
    cpx #0
    beq .no
    lda #ID_HOLE|LIT|$80
    sta fid,x
    lda #HOLE_X-BIAS
    sta fx,x
    lda #HOLE_ROW
    sta fr,x
    lda #PR_PASSAGE
    sta prog
    jsr RemoveSel
    lda #1
    sta saveStep
    lda #SFX_OK
    jmp PlaySfx2
.no
    lda #SFX_NO
    jmp PlaySfx2

; ---- the shot: missile 0 (see kernel.asm). One at a time. shd: direction bits (BTN_*), SH_BOOM = comes back, SH_BACK = on its way
; back. shn counts the steps it has left (the boomerang then turns, with shn = $FF as a leash). The TIA reports a wall
; (CXM0FB) for the frame just drawn, like the player's; enemies will be hit here too (CXM0P bit 7 = player 1).
ShotStart subroutine        ; X = shd, A = steps: at his hand
    sta shn
    stx shd
    lda px
    clc
    adc #2
    sta shx
    lda shd
    and #BTN_RIGHT
    beq .noR
    lda px
    clc
    adc #PW
    sta shx
.noR
    lda shd
    and #BTN_LEFT
    beq .noL
    lda px
    sec
    sbc #2
    sta shx
.noL
    lda py
    clc
    adc #13
    sta shy
    lda shd
    and #BTN_UP
    beq .noU
    lda py
    sec
    sbc #2
    bcs .upOk
    lda #0
.upOk
    sta shy
.noU
    lda shd
    and #BTN_DOWN
    beq .noD
    lda py
    clc
    adc #PH
    sta shy
.noD
    lda #SFX_USE
    jmp PlaySfx2

ShotTick subroutine
    lda shn
    beq .rts
    ldx #SHOT_SPEED_G
    lda shd
    and #SH_BOOM
    beq .speed
    ldx #SHOT_SPEED_W
.speed
    stx tmp                 ; pixels per frame (tmp is free here, the pattern pointer is set later in the vblank)
    lda shd
    and #SH_BACK
    bne .back
    bit CXM0FB              ; ---- on its way out
    bmi .turn               ; a wall
    lda shd
    and #BTN_RIGHT
    beq .noR
    lda shx
    clc
    adc tmp
    sta shx
.noR
    lda shd
    and #BTN_LEFT
    beq .noL
    lda shx
    sec
    sbc tmp
    sta shx
.noL
    lda shd
    and #BTN_DOWN
    beq .noD
    lda shy
    clc
    adc tmp
    sta shy
.noD
    lda shd
    and #BTN_UP
    beq .noU
    lda shy
    sec
    sbc tmp
    sta shy
.noU
    lda shx                 ; the edges of the screen end it like a wall
    sec
    sbc #8
    cmp #SHOT_MAXX
    bcs .turn
    lda shy
    sec
    sbc #2
    cmp #SHOT_MAXY
    bcs .turn
    dec shn
    bne .rts
.turn                       ; out of range or hit something: a bullet is gone, the boomerang turns back
    lda shd
    and #SH_BOOM
    beq .die
    lda shd
    ora #SH_BACK
    sta shd
    lda #$FF
    sta shn
.rts
    rts
.die
    lda #0
    sta shn
    rts
.back                       ; ---- coming home to his hand, through anything
    dec shn
    beq .die
    lda px
    clc
    adc #2
    cmp shx
    beq .xDone
    bcc .xLeft
    lda shx
    clc
    adc tmp
    sta shx
    jmp .xDone
.xLeft
    lda shx
    sec
    sbc tmp
    sta shx
.xDone
    lda py
    clc
    adc #13
    cmp shy
    beq .yDone
    bcc .yUp
    lda shy
    clc
    adc tmp
    sta shy
    jmp .yDone
.yUp
    lda shy
    sec
    sbc tmp
    sta shy
.yDone
    lda shx                 ; caught: within 3 pixels across and 7 lines up or down of his hand
    sec
    sbc px
    clc
    adc #1
    cmp #7
    bcs .rts
    lda shy
    sec
    sbc py
    sec
    sbc #6
    cmp #15
    bcs .rts
    lda #SFX_PICK
    jsr PlaySfx2
    jmp .die


FreeSlot subroutine         ; X = first free floor slot, 0 if all five are taken
    ldx #1
.look
    lda fid,x
    beq .rts
    inx
    cpx #N_SLOTS+1
    bcc .look
    ldx #0
.rts
    rts


; ==============================================================================
; The plane (room 1): tiles of 8 x 16, 19 by 9 inside a thin frame. The slots are markers the kernel draws (missile 1 on
; the left, the ball on the right) at the ends of the four corridors; he opens one by walking into it. The boat is in one
; of the eight (npcWho bits 0-2). The guard walks tile by tile, in any direction, and is caught by touching him.
; ==============================================================================
PlaneInit subroutine
    lda #6                  ; both markers of each slot row closed
    ldx #4
.mk
    sta mk,x
    dex
    bne .mk
    stx mk                  ; mk[0] = 0: the rows without a marker read it
    stx gst
    rts

PlaneStep subroutine
    ; ---- the corridors are exactly as tall as he is: when a sideways step is blocked, he is nudged towards the tile rows
    lda blocked
    and #BTN_LEFT|BTN_RIGHT
    beq .slots
    lda py
    and #15
    cmp #8                  ; tile rows start at line 8 + 16 k
    beq .slots
    bcc .nudgeDown
    dec py
    jmp .unblock
.nudgeDown
    inc py
.unblock
    lda blocked             ; and the sideways step is tried again at once
    and #~(BTN_LEFT|BTN_RIGHT)
    sta blocked
.slots
    ; ---- a marker touched? (missile 1 over him: CXM1P bit 7, the ball over him: CXP0FB bit 6.) Which slot row: from py
    lda py
    sec
    sbc #9
    bcc .guard
    lsr
    lsr
    lsr
    lsr
    lsr
    cmp #4
    bcs .guard
    sta tmp                 ; the slot row, 0-3
    tax
    inx                     ; 1-4: its index in mk
    bit CXM1P
    bpl .noLeft
    lda #2
    ldy #0
    jsr .open
.noLeft
    lda CXP0FB
    and #$40
    beq .guard
    lda #4
    ldy #1
    jsr .open
    jmp .guard
.open                       ; A = the marker's bit in mk, X = mk index, Y = 0 left / 1 right
    sta tmp2
    and mk,x
    beq .shut               ; already open
    lda mk,x
    eor tmp2
    sta mk,x                ; it disappears
    lda tmp
    asl
    sta tmp2
    tya
    clc
    adc tmp2                ; the slot, 0-7
    sta tmp2
    lda npcWho
    and #7
    cmp tmp2
    beq .boat
    lda #SFX_NO
    jmp PlaySfx2
.boat
    lda #SFX_OK
    jsr PlaySfx2
    lda npcWho
    ora #NPC_RIGHT         ; the beep plays, then the game moves on (NpcFinish)
    sta npcWho
.shut
    rts

    ; ---- the guard (slot 1): 8 frames per tile; a new direction is picked, from the moment's numbers, whenever he is
    ; on a tile. Left and right are one pixel a frame; up and down hop a whole tile (the object lives in two rows)
    ; and then rest the same 8 frames.
.guard
    lda gst
    and #$0F
    beq .decide
    dec gst
    lda gst
    and #$30
    beq .stepR
    cmp #$10
    bne .rts
    dec fx+1
    rts
.stepR
    inc fx+1
.rts
    rts
.decide
    lda frame
    lsr
    lsr
    lsr
    clc
    adc px
    adc py
    adc fx+1
    adc fr+1
    and #3
    sta tmp                 ; the direction to try first
    lda #4
    sta tmp2                ; four tries
.try
    lda fx+1
    clc
    adc #BIAS-4
    lsr
    lsr
    lsr
    tax                     ; his tile column
    lda fr+1
    sec
    sbc #1
    lsr
    tay                     ; his tile row
    lda tmp
    beq .toR
    cmp #1
    beq .toL
    cmp #2
    beq .toU
    iny
    jmp .test
.toR
    inx
    jmp .test
.toL
    dex
    jmp .test
.toU
    dey
.test
    cpy #9                  ; rows 0-8 (a step above 0 wraps to 255)
    bcs .bad
    cpx #3                  ; columns 3-15: objects cannot be drawn further out
    bcc .bad
    cpx #16
    bcs .bad
    tya
    and #1
    bne .go                 ; a slot row: open
    lda SeatTab,x           ; a seat row: only between the seats
    bne .go
.bad
    lda tmp
    clc
    adc #1
    and #3
    sta tmp
    dec tmp2
    bne .try
    rts
.go
    lda tmp
    asl
    asl
    asl
    asl
    ora #8
    sta gst
    lda tmp
    cmp #2
    bne .notUp
    dec fr+1
    dec fr+1
    rts
.notUp
    cmp #3
    bne .rts
    inc fr+1
    inc fr+1
    rts

SeatTab:                    ; by tile column: the seat rows are open between the seats
    .byte 0, 0, 0, 1, 1, 0, 1, 1, 1, 0, 1, 1, 1, 0, 1, 1

; ==============================================================================
; The maze (room 3): a clearing with four ways out. They have to be taken in the order of mazeSeq, drawn when the room
; is entered. A right one beeps and leads to the next clearing, a wrong one buzzes and leads back to the first.
; ==============================================================================
MAZE_X      = 77
MAZE_Y      = 72

MazeInit subroutine
    lda frame
    eor INTIM
    sta tmp
    asl
    asl
    clc
    adc tmp                 ; times 5, and on: spreads the few bits of the moment over all eight
    adc #$35
    eor frame
    sta mazeSeq
    lda #0
    sta mk
    sta mazeStep
    jmp MazeFirst
MazeCentre subroutine       ; after the beep or the buzz. Right: he comes in on the side opposite to the way he left by
    lda npcWho
    and #NPC_RIGHT
    beq MazeFirst
    lda py                  ; in the middle of that side
    cmp #3
    bcc .fromBelow
    cmp #142
    bcs .fromAbove
    ldx #12
    lda px
    cmp #6
    bcs .side
    ldx #140
.side
    lda #72
    bne .set
.fromBelow
    lda #134
    bne .end
.fromAbove
    lda #8
.end
    ldx #MAZE_X
.set
    stx px
    sta py
    jmp MazePut
MazeFirst subroutine        ; the first clearing: in the middle
    lda #MAZE_X
    sta px
    lda #MAZE_Y
    sta py
MazePut subroutine
    lda px
    sta opx
    lda py
    sta opy
    lda #0
    sta npcWho
    sta blocked
    sta probe
    sta shn
    sta CXCLR
    rts

MazeStep subroutine
    ldx #0                  ; which way out, if any
    lda py
    cmp #3
    bcc .out
    inx
    cmp #142
    bcs .out
    inx
    lda px
    cmp #6
    bcc .out
    inx
    cmp #149
    bcs .out
    rts
.out
    stx tmp
    lda mazeSeq
    ldy mazeStep
    beq .have
.shift
    lsr
    lsr
    dey
    bne .shift
.have
    and #3
    cmp tmp
    bne .wrong
    inc mazeStep
    lda #SFX_OK
    jsr PlaySfx2
    lda #NPC_RIGHT
    sta npcWho              ; the game waits for the beep to end (NpcFinish follows)
    rts
.wrong
    lda #0
    sta mazeStep
    lda #SFX_WRONG
    jsr PlaySfx2
    lda #NPC_WRONG
    sta npcWho
    rts

; ==============================================================================
; Karmapore village: rooms ROOM_VILLAGE .. +7, two rows of four. Walking out of an exit changes `room` and puts him at the
; opposite side (bank 0 then loads the room). The walls decide where the exits are: the edges can only be reached there.
; ==============================================================================
VillageStep subroutine
    lda room
    cmp #ROOM_CEMETERY
    bne .doors
    jsr Cemetery
.doors
    ; ---- into the passage?
    ldx #N_SLOTS
.hole
    lda fid,x
    and #$1F
    cmp #ID_HOLE
    beq .found
    dex
    bne .hole
    beq .noHole
.found
    lda px
    sec
    sbc #HOLE_X-4
    cmp #9
    bcs .noHole
    lda py
    sec
    sbc #HOLE_ROW*8-8
    cmp #17
    bcs .noHole
    ldx #HOLE_X-22          ; he comes out beside the other end
    ldy #HOLE_ROW*8
    lda room
    cmp #ROOM_VILLAGE
    bne .back
    lda #1
    sta saveStep            ; a new zone: saved (without a SaveKey: the password)
    lda #ROOM_FOREST1
    bne .goHole
.back
    lda #ROOM_VILLAGE
.goHole
    sta room
    stx px
    stx opx
    sty py
    sty opy
    lda #0
    sta blocked
    sta probe
    sta shn
    sta talk
    rts
.noHole
    ; ---- the exits are just as big as he needs: pushing against the wall next to one slides him into it
    lda blocked
    and #BTN_LEFT|BTN_RIGHT
    beq .vertical
    lda px
    sec
    sbc #16
    cmp #124
    bcc .vertical           ; not near a side
    lda py
    sec
    sbc #60
    cmp #25
    bcs .vertical           ; not near the gap
    lda py
    cmp #72
    beq .vertical
    bcc .nudgeDown
    dec py
    jmp .freeLR
.nudgeDown
    inc py
.freeLR
    lda blocked
    and #~(BTN_LEFT|BTN_RIGHT)
    sta blocked
.vertical
    lda blocked
    and #BTN_UP|BTN_DOWN
    beq .exits
    lda py
    sec
    sbc #16
    cmp #113
    bcc .exits              ; not near the top or the bottom
    lda px
    sec
    sbc #66
    cmp #23
    bcs .exits
    lda px
    cmp #77
    beq .exits
    bcc .nudgeRight
    dec px
    jmp .freeUD
.nudgeRight
    inc px
.freeUD
    lda blocked
    and #~(BTN_UP|BTN_DOWN)
    sta blocked
.exits
    lda room
    cmp #ROOM_DINNER
    bcc .grid
    jmp .temple
.grid
    lda py
    beq .up
    cmp #143
    bcs .down
    lda room
    sec
    sbc #ROOM_VILLAGE
    tax
    lda px
    cmp #6                  ; (before the edge itself: facing left, x below 5 cannot be drawn)
    bcc .leftSide
    cmp #152
    bcc .walkJ
    lda VilExits,x
    and #BTN_RIGHT
    beq .walkJ
    jmp .right
.walkJ
    jmp Walkers
.leftSide
    lda py                  ; out only through the gap: the wall above and below it is as near the edge
    sec
    sbc #66
    cmp #13
    bcs .noWay
    lda VilExits,x
    and #BTN_LEFT
    beq .noWay
    jmp .left
.noWay
    lda #6                  ; no way out here
    sta px
    sta opx
    jmp Walkers
.up
    lda room
    sec
    sbc #4
    ldx #77
    ldy #134
    bne .go
.down
    lda room
    cmp #ROOM_FOREST8
    bne .downRow
    lda #1                  ; through the temple door: the forest is done, save (or show the password)
    sta saveStep
    lda #0
    sta hp                  ; a new zone: all his hearts, and the dishes not laid yet
    sta seed
    lda #ROOM_DINNER-4
.downRow
    clc
    adc #4
    ldx #77
    ldy #4
    bne .go
; the temple's rooms are not on a grid of four: where each exit goes is in tables
.temple
    tax
    lda py
    beq .tUp
    cmp #143
    bcs .tDown
    lda px
    cmp #6
    bcc .tLeft
    cmp #152
    bcs .tRight
.tNone
    rts
.tUp
    lda TempleUp-ROOM_DINNER,x
    beq .tNone
    ldx #77
    ldy #134
    cmp #ROOM_DINNER
    bne .go
    ldy #136                ; between the door and the table
    bne .go
.tDown
    lda TempleDown-ROOM_DINNER,x
    beq .tNone
    ldx #77
    ldy #4
    bne .go
.tLeft
    lda TempleLeft-ROOM_DINNER,x
    beq .tNone
    ldx #147
    ldy #72
    bne .go
.tRight
    lda TempleRight-ROOM_DINNER,x
    beq .tNone
    ldx #9
    ldy #72
    bne .go
.left
    lda room
    sec
    sbc #1
    ldx #147
    ldy #72
    bne .go
.right
    lda room
    clc
    adc #1
    ldx #9
    ldy #72
.goFar
.go
    sta room
    stx px
    stx opx
    sty py
    sty opy
    lda #0
    sta blocked
    sta probe
    sta shn
    sta talk
    rts
TempleUp:                   ; from the dinner room on: dinner, test room, bells, gallery, ritual, dungeon, library, hall
    .byte ROOM_FOREST8, 0, ROOM_LIBRARY, ROOM_HALL, ROOM_GALLERY, 0, 0, ROOM_DINNER
    .byte 0, 0, 0, ROOM_DUNGEON, ROOM_DUNGEON_A, ROOM_DUNGEON_INSECT, ROOM_DUNGEON_B   ; the dungeon: A, insect, B, wall, C, sun, D
TempleDown:
    .byte ROOM_HALL, 0, 0, ROOM_RITUAL, 0, ROOM_DUNGEON_WALL, ROOM_BELL, ROOM_GALLERY
    .byte ROOM_DUNGEON_C, ROOM_DUNGEON_SUN, ROOM_DUNGEON_D, 0, 0, 0, 0
TempleLeft:
    .byte 0, 0, ROOM_HALL, 0, 0, 0, ROOM_DINNER, 0
    .byte ROOM_DUNGEON, ROOM_DUNGEON_A, ROOM_DUNGEON_INSECT, 0, ROOM_DUNGEON_WALL, ROOM_DUNGEON_C, ROOM_DUNGEON_SUN
TempleRight:
    .byte ROOM_LIBRARY, 0, 0, 0, 0, ROOM_DUNGEON_A, 0, ROOM_BELL
    .byte ROOM_DUNGEON_INSECT, ROOM_DUNGEON_B, 0, ROOM_DUNGEON_C, ROOM_DUNGEON_SUN, ROOM_DUNGEON_D, 0
; ---- the people who walk: both bartenders, the priest, and everybody in the common house. Bit 5 = going left
Walkers subroutine
    lda frame
    and #3
    bne .rts
    lda room
    cmp #ROOM_FOREST1
    bcs .rts                ; nobody walks in the forest, and the frames there are busy enough
    ldx #N_SLOTS
.slot
    lda fid,x
    and #$1F
    beq .next
    cmp #ID_PRIEST
    beq .walker
    ldy room
    beq .bar                ; room 0: the nightclub
    cpy #ROOM_BAR
    bne .notClub
.bar
    cmp #ID_BARTENDER
    beq .walker
    bne .next
.notClub
    cpy #ROOM_COMMON
    bne .next
    cmp #ID_BONFIRE
    beq .next
.walker
    lda fid,x
    and #$20
    bne .goLeft
    inc fx,x
    lda fx,x
    cmp #116
    bcc .next
    bcs .turn
.goLeft
    dec fx,x
    lda fx,x
    cmp #11
    bcs .next
.turn
    lda fid,x
    eor #$20
    sta fid,x
.next
    dex
    bne .slot
.rts
    rts

VilExits:                   ; the side exits, by room: the village, then the forest
    .byte BTN_RIGHT, BTN_LEFT|BTN_RIGHT, BTN_LEFT|BTN_RIGHT, BTN_LEFT, BTN_RIGHT, BTN_LEFT|BTN_RIGHT, BTN_LEFT|BTN_RIGHT, BTN_LEFT
    .byte BTN_RIGHT, BTN_LEFT|BTN_RIGHT, BTN_LEFT|BTN_RIGHT, BTN_LEFT, BTN_RIGHT, BTN_LEFT|BTN_RIGHT, BTN_LEFT|BTN_RIGHT, BTN_LEFT
    .byte 0

; ---- the coin: everybody in a village room talked to, in one visit, and it appears (unless there is one already)
CoinTalk subroutine         ; after a dialog; `talk` still says who. C=1: everybody has been heard and no coin is here
    ldx talk
    lda #0
    sec
.bit
    rol
    dex
    bne .bit
    ora talked
    sta talked
    lda room
    sec
    sbc #ROOM_VILLAGE
    tax
    lda CoinWho,x
    beq .no
    and talked
    cmp CoinWho,x
    bne .no
    ldx #MAX_INV-1
.inv
    lda inv,x
    and #$1F
    cmp #ID_COIN
    beq .no
    dex
    bpl .inv
    ldx #N_SLOTS
.floor
    lda fid,x
    and #$1F
    cmp #ID_COIN
    beq .no
    dex
    bne .floor
    sec
    rts
.no
    clc
    rts

CoinSpawn subroutine
    jsr FreeSlot
    cpx #0
    beq .rts
    lda #ID_COIN|$80
    sta fid,x
    lda #76-BIAS
    sta fx,x
    lda room
    sec
    sbc #ROOM_VILLAGE
    tay
    lda CoinRow,y
    sta fr,x
    lda #0
    sta talked
    lda #SFX_OK
    jmp PlaySfx2
.rts
    rts

CoinWho:                    ; by room of the zone: the slots that are people
    .byte 0, %011111, %111111, %011110, %000111, 0, 0, %001110
CoinRow:                    ; and the free row the coin appears in
    .byte 0, 17, 9, 11, 10, 0, 0, 18

; ---- the cemetery. Walking into a tomb checks it (once per visit); about every other one has a ghost in it. He is
; slot 1: ghostT frames of blinking where he appeared, harmless, and then he comes after the player.
Cemetery subroutine
    lda fid+1
    and #$1F
    cmp #ID_GHOST
    beq .ghost
    lda blocked
    beq .rts
    lda buttons
    and #$F0
    beq .rts
    ; which tomb is he against, if any: two bands of four
    ldy #0
    lda py
    sec
    sbc #13
    cmp #39                 ; py 13..51: the upper tombs, lines 32..47
    bcc .band
    ldy #4
    lda py
    sec
    sbc #93
    cmp #39                 ; py 93..131: the lower ones, lines 112..127
    bcs .rts
.band
    ldx #3
.col
    lda px
    sec
    sbc TombX,x
    clc
    adc #PW+2
    cmp #12+PW+4
    bcc .found
    dex
    bpl .col
.rts
    rts
.found
    stx tmp
    tya
    clc
    adc tmp
    tax
    lda TombBit,x
    and tombs
    bne .rts                ; this one has been checked
    lda TombBit,x
    ora tombs
    sta tombs
    lda frame               ; a coin toss (frame and px alone move together while he walks at the tomb)
    lsr
    lsr
    eor frame
    eor INTIM
    eor tombs
    lsr
    bcs .empty
    lda #ID_GHOST|$80
    sta fid+1
    lda tmp
    tay
    lda TombX,y
    clc
    adc #2-BIAS
    sta fx+1
    lda #7
    cpx #4
    bcc .row
    lda #11
.row
    sta fr+1
    lda #90                 ; a second and a half
    sta ghostT
    lda #SFX_USE
    jmp PlaySfx2
.empty
    lda #SFX_NO
    jmp PlaySfx2

.ghost
    lda ghostT
    beq .chase
    dec ghostT
    lda ghostT
    and #8
    asl
    asl
    asl                     ; LIT every other 8 frames: the dark colour
    ora #ID_GHOST|$80
    sta fid+1
    rts
.chase
    lda #ID_GHOST|$80
    sta fid+1
    lda px                  ; where he hunts: the player, but he cannot be drawn further left than 28
    cmp #28
    bcs .target
    lda #28
.target
    sta tmp2
    lda fx+1
    clc
    adc #BIAS
    sta tmp                 ; his x
    sec
    sbc tmp2
    clc
    adc #5
    cmp #11
    bcs .move               ; not within reach across
    lda fr+1
    asl
    asl
    asl
    sec
    sbc py
    clc
    adc #11
    cmp #23
    bcs .move               ; nor up or down
    lda #SFX_WRONG
    jsr PlaySfx2
    lda #NPC_WRONG
    sta npcWho              ; the buzz, and then the room starts again (NpcFinish)
    rts
.move
    lda frame
    and #1
    bne .done
    lda tmp2
    cmp tmp
    beq .vert
    bcc .left
    inc fx+1
    bne .vert
.left
    lda fx+1
    cmp #5
    bcc .vert
    dec fx+1
.vert
    lda frame
    and #15
    bne .done
    lda py
    lsr
    lsr
    lsr
    cmp fr+1
    beq .done
    bcc .up
    inc fr+1
    rts
.up
    dec fr+1
.done
    rts

TombX:
    .byte 16, 48, 100, 132
TombBit:
    .byte 1, 2, 4, 8, 16, 32, 64, 128

; ---- the insect room. A side view: he can only walk along the floor (his line is fixed) and the roof comes down in four steps
; of 256 frames. Four lamps on the wall (slots 4-7, each a row lower than the one before), one of them the right switch
; (`snakeY` is its slot; 0 = the room was just entered). Standing under a lamp and pressing fire is pressing the switch: a
; wrong one goes dark and costs a heart, the roof reaching the end costs one and goes back up, the right one solves the room
; for good (face bit 2, saved). `stones` is the roof, 0-3. The right lamp flickers for a moment now and then; with the beetle
; in his bag it blinks for all to see.
InsectRoom subroutine
    lda #128                ; on the floor
    sta py
    sta opy
    lda snakeY
    bne .going
    ldx #N_SLOTS            ; just come in: the lamps (in the top slots, where the things he dropped here are not)
.make
    lda #ID_TILE|$80
    sta fid,x
    lda LampX-4,x
    sta fx,x
    txa
    clc
    adc #12-4
    sta fr,x
    dex
    cpx #N_SLOTS-4
    bne .make
    lda INTIM               ; which of them is the switch, and the roof at the top
    eor frame
    and #3
    clc
    adc #N_SLOTS-3
    sta snakeY
    lda #0
    sta stones
.going
    lda face
    and #FACE_INSECT
    beq .play
    jsr InsectLit           ; solved: the roof stays up and the lamps are lit
    lda #0
    sta stones
    rts
.play
    lda frame
    bne .still
    inc stones
    lda stones
    cmp #4
    bcc .still
    lda #0                  ; the roof is down: a heart, and it goes up again
    sta stones
    jsr InsectHurt
.still
    ldx #N_SLOTS
.lamps
    lda fx,x
    beq .nextLamp           ; (one that was pressed is gone)
    cpx snakeY
    bne .plain
    ldy #3                  ; the right one: the beetle makes it blink, otherwise only a flicker
.bag
    lda inv,y
    and #$0F
    cmp #ID_BEETLE
    beq .beetle
    dey
    bpl .bag
    lda frame
    and #63
    cmp #3
    bcc .on
    bcs .plain
.beetle
    lda frame
    and #16
    beq .plain
.on
    lda #ID_TILE|$80|LIT
    bne .set
.plain
    lda #ID_TILE|$80
.set
    sta fid,x
.nextLamp
    dex
    cpx #N_SLOTS-4
    bne .lamps
    lda pressed
    and #BTN_FIRE
    beq .rts
    ldx #N_SLOTS
.try
    lda fx,x                ; the lamp's middle less his, +10: within 10 pixels
    beq .nx
    clc
    adc #BIAS+12
    sec
    sbc px
    cmp #21
    bcc .hit
.nx
    dex
    cpx #N_SLOTS-4
    bne .try
.rts
    rts
.hit
    lda #1
    sta cancel              ; (this press is not the use of an item)
    cpx snakeY
    beq .right
    lda #0
    sta fx,x
    jmp InsectHurt
.right
    lda face
    ora #FACE_INSECT
    sta face
    jsr InsectLit
    lda noKey
    bne .noSave
    lda #1
    sta saveStep
.noSave
    lda #SFX_OK
    jmp PlaySfx2

InsectLit subroutine        ; all four lit (the one that was pressed too: it comes back)
    ldx #N_SLOTS
.lit
    lda #ID_TILE|$80|LIT
    sta fid,x
    lda LampX-4,x
    sta fx,x
    dex
    cpx #N_SLOTS-4
    bne .lit
    rts

LampX:                      ; the lamps' x less BIAS, slots 4-7
    .byte 30-BIAS, 62-BIAS, 94-BIAS, 126-BIAS

InsectHurt subroutine       ; a heart, and a moment in which he cannot be hurt again
    lda hp
    cmp #$C0
    bcs .rts
    and #$C0
    clc
    adc #$40
    ora #55
    sta hp
    lda #SFX_WRONG
    jmp PlaySfx2
.rts
    rts
