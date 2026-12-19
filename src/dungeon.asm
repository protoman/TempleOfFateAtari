; The dungeon's rooms with something going on in them (bank 2: bank 3 was full): the rat, the wall room's vault and the sun
; room. bank 0 calls them each frame (see the room dispatch there), after TempleStep.

TouchingD subroutine         ; is he at the object in slot X? C=1: yes
    lda fx,x
    clc
    adc #BIAS+7
    sec
    sbc px
    cmp #PW+7
    bcs .no
    lda fr,x
    asl
    asl
    asl
    adc #7
    sec
    sbc py
    cmp #PH+5
    bcs .no
    sec
    rts
.no
    clc
    rts

; ---- the rat: it is in the room when he comes in, on one of four spots (the one far from him), and goes after him over the
; floor, a step on one axis, five frames of every eight. The TIA says when a step ended in a wall (player 1 over the
; playfield: Overscan keeps it in bit 7 of snakePose): the step is taken back, and it slides along the wall towards him
; until the way on is free (it tries that every eighth frame). snakePose: bits 0-1 the last step (right, left, down, up),
; 2 a step was taken, 3 sliding, 4 slide towards larger, 5 the blocked axis is y, 6 the step was the way on, 7 hit.
RatStep subroutine
.rat
    lda snakeY
    cmp #160
    bcc .chase
    lda frame               ; (after it was killed) a line every other frame, from 161 round to 0: then it is back
    lsr
    bcs .ratDone
    inc snakeY
    bne .ratDone
    jsr .spot
.ratDone
    rts
.chase
    lda snakePose
    and #4
    beq .tick
    lda snakePose
    bmi .hit
    and #$40                ; a free step: if it was the way on, the slide is over
    beq .stepDone
    lda snakePose
    and #$B7
    sta snakePose
.stepDone
    lda snakePose
    and #$FB
    sta snakePose
    jmp .tick
.hit
    jsr .back               ; the step back
    lda snakePose
    and #$40
    beq .slid
    lda snakePose
    and #8
    beq .enter
    lda snakePose           ; (already sliding: on the same way)
    and #$38
    sta snakePose
    jmp .tick
.enter
    jsr .back               ; two more, to be clear of the corner
    jsr .back
    lda snakePose           ; it was the way on: slide, along the other axis
    and #2
    asl
    asl
    asl
    asl
    ora #8
    sta tmp2
    lda snakePose           ; the same axis as the last time it slid: the same way (not whatever a pixel of difference says now)
    eor tmp2
    and #$20
    bne .pick
    lda snakePose
    and #$10
    ora tmp2
    sta snakePose
    jmp .tick
.pick
    lda snakePose
    and #2
    bne .byY
    lda py                  ; blocked going sideways: slide up or down, whichever is towards him
    cmp snakeY
    jmp .setDir
.byY
    jsr .targetX
    cmp snakeX
.setDir
    lda tmp2
    bcc .smaller
    ora #$10
.smaller
    sta snakePose
    jmp .tick
.slid
    lda snakePose           ; it hit again while sliding: the other way
    and #$38
    eor #$10
    sta snakePose
.tick
    lda frame
    and #7
    tax
    lda RatPace,x
    bne .paced
    rts
.paced
    lda snakePose
    and #8
    beq .either
    txa
    beq .primary
    lda snakePose           ; sliding: along the axis that was not blocked
    and #$20
    tax
    lda snakePose
    lsr
    lsr
    lsr
    lsr
    and #1
    eor #1
    cpx #0
    bne .goS
    ora #2
.goS
    ldy #4
    jmp .go
.primary
    lda snakePose
    and #$20
    bne .yFirst
    beq .xFirst
.either
    lda frame
    and #8
    bne .yFirst
.xFirst
    jsr .dirX
    bcs .goP
    jsr .dirY
    bcs .goP
    rts
.yFirst
    jsr .dirY
    bcs .goP
    jsr .dirX
    bcs .goP
    rts
.goP
    ldy #$44
.go                         ; A = the direction, Y = what to set besides it: take the step
    sta tmp2
    jsr .step
    lda snakePose
    and #$38
    ora tmp2
    sty tmp2
    ora tmp2
    sta snakePose
    rts
.back                       ; one pixel the other way from the last step
    lda snakePose
    and #3
    eor #1
.step                       ; A = the direction: one pixel that way
    tax
    lda snakeX
    clc
    adc RatDX,x
    sta snakeX
    lda snakeY
    clc
    adc RatDY,x
    sta snakeY
    rts
.dirX                       ; C = 1: it has to step, A = the direction
    jsr .targetX
    cmp snakeX
    beq .none
    lda #0
    bcs .need
    lda #1
.need
    sec
    rts
.none
    clc
    rts
.dirY
    lda py
    cmp snakeY
    beq .none
    lda #2
    bcs .need
    lda #3
    sec
    rts
.targetX                    ; its x for being over him (no further left than it can be drawn, no further right than the wall)
    lda px
    sec
    sbc #25
    bcs .tx1
    lda #0
.tx1
    cmp #121
    bcc .tx2
    lda #120
.tx2
    rts
RatSpot
.spot                       ; one of four places, the far one if the first is near him: x, y of the snake as the display counts them
    lda INTIM
    eor frame
    and #3
    tax
    lda RatX,x
    clc
    adc #25
    sec
    sbc px
    bcs .s1
    eor #$FF
    adc #1
.s1
    cmp #36
    bcs .far
    lda RatY,x
    sec
    sbc py
    bcs .s2
    eor #$FF
    adc #1
.s2
    cmp #40
    bcs .far
    txa
    eor #3
    tax
.far
    lda RatX,x
    sta snakeX
    lda RatY,x
    sta snakeY
    lda #0
    sta snakePose
    rts

RatPace:
    .byte 1, 0, 1, 1, 0, 1, 1, 0
RatDX:
    .byte 1, $FF, 0, 0
RatDY:
    .byte 0, 0, 1, $FF
RatX:                       ; sprite x 76, 30, 132, 132, less 25
    .byte 51, 5, 107, 107
RatY:                       ; sprite top 40, 88, 88, 122, less 2
    .byte 38, 86, 86, 120

; ---- the wall room: the clock is in a vault with two walls, which only the whip breaks (a hit each, from outside).
; `gate` says how many are gone, 0-2, and picks the map (in the room only: leave and they are back). The clock is his
; (prog PR_CLOCK) once he touches it.
WallRoom subroutine
    lda temple
    bne .on
    lda #0                  ; just come in: both walls are there, unless he has the clock (nothing left in there to guard:
    ldx prog                ; he may well be standing in it, from a save)
    cpx #PR_CLOCK
    bcc .set
    lda #2
.set
    sta gate
    lda #1
    sta temple
.on
    lda prog
    cmp #PR_CLOCK
    bcc .vault
    ldx #N_SLOTS            ; he has it: no clock on the floor
.gone
    lda fid,x
    and #$1F
    cmp #ID_CLOCK
    bne .notIt
    lda #0
    sta fid,x
.notIt
    dex
    bne .gone
    rts
.vault
    lda gate
    cmp #2
    bcs .reach
    lda shn                 ; the whip, turned back by a wall: was it one of the vault's?
    beq .rts
    lda shd
    and #SH_BOOM|SH_BACK
    cmp #SH_BOOM|SH_BACK
    bne .rts
    lda shy                 ; (the shot is 13 lines below his top: from anywhere in the vault, up to the floor of it)
    sec
    sbc #52
    cmp #68
    bcs .rts
    ldx gate
    lda shx
    sec
    sbc WallA,x
    cmp #WALL_ZONE
    bcc .broken
    lda shx
    sec
    sbc WallB,x
    cmp #WALL_ZONE
    bcs .rts
.broken
    inc gate
    lda #0
    sta shn
    lda #SFX_OK
    jmp PlaySfx2
.reach
    ldx #N_SLOTS            ; open: the clock
.find
    lda fid,x
    and #$1F
    cmp #ID_CLOCK
    bne .next
    jsr TouchingD
    bcc .rts
    jsr RandHour            ; progress 8 + the hour the sun room will show the way at
    clc
    adc #PR_CLOCK
    sta prog
    lda noKey               ; (a password keeps three bits of the progress, a SaveKey four)
    bne .noSave
    lda #1
    sta saveStep
.noSave
    lda #SFX_OK
    jmp PlaySfx2
.next
    dex
    bne .find
.rts
    rts

WALL_ZONE = 17
WallA:                      ; where the shot is when it turns back from the left wall of each layer, from outside
    .byte 38, 52
WallB:                      ; ... and from the right wall
    .byte 104, 92

; ---- the sun room. A window in the top of the room, with the sill in front of it: the sun (player 1, double width) rises from
; behind the sill, climbs until all of it shows, and goes down again: 112 ticks of 32 frames, seven hours of 16 ticks. Then the
; night: 48 ticks with nothing in the window. `stones` counts the ticks. The HUD shows the hour it is. Once he has the clock
; from the wall room (prog = 8 + an hour, the one he sees in the HUD elsewhere in the dungeon), a tile of the floor lights for
; the first eight ticks of that hour: the combat room with the way on (the hour mod 4: A, B, C, D). The target hour is picked
; again each time he comes in. The clock on the floor shows the hour it is.
SunRoom subroutine
    lda snakeY              ; the first moment in the room (it is not 0 once the sun has been put): another hour to wait for
    bne .going
    lda prog
    cmp #PR_CLOCK
    bcc .going
    jsr RandHour
    clc
    adc #PR_CLOCK
    sta prog
.going
    lda frame
    and #31
    bne .timed
    inc stones
.timed
    lda stones
    cmp #160
    bcc .day
    lda #0
    sta stones
.day
    ldx #0
    stx fid+2               ; no lit tile, unless
    cmp #112
    bcc .up
    lda #8                  ; the night: nothing in the window, and the clock on the floor dim
    sta snakePose
    stx fid+N_SLOTS
    stx fid+N_SLOTS-1
    stx fid+N_SLOTS-2
    inx
    stx snakeY              ; (not 0: that is how the first moment in the room is told)
    jmp .clock
.up
    lsr
    lsr
    lsr
    lsr
    sta snakePose           ; the hour, 0-6
    lda stones
    sec
    sbc #111
    eor #$FF                ; 111 - t
    clc
    adc #1
    cmp stones
    bcc .low                ; (111 - t) < t: the second half of the day
    lda stones
.low
    lsr                     ; how far up it is, half: 0-27
    sta tmp2
    lda #70                 ; its top line: 72 behind the sill, 45 at noon (the picture starts two lines below snakeY)
    sec
    sbc tmp2
    sta snakeY
    lda stones              ; left to right, 2 + t - t/4
    lsr
    lsr
    sta tmp2
    lda stones
    sec
    sbc tmp2
    clc
    adc #2
    sta snakeX
    sta fx+N_SLOTS
    lda #0
    sta fx+N_SLOTS-1
    sta fx+N_SLOTS-2
    lda snakeY
    lsr
    lsr
    lsr
    tay
    ldx #N_SLOTS
.rows
    sty fr,x
    txa
    sta rowItem,y           ; at once: it is drawn this frame
    lda #ID_SNAKE
    sta fid,x
    dex
    iny
    cpy #9                  ; the sill, which is where the sun is hidden: rows from there on are not drawn
    beq .placed
    cpx #N_SLOTS-2
    bcs .rows
.placed
    lda prog
    cmp #PR_CLOCK
    bcc .clock
    sbc #PR_CLOCK
    cmp snakePose           ; the hour he is waiting for
    bne .clock
    lda stones
    and #15
    cmp #8                  ; (four seconds)
    bcs .clock
    lda prog
    sec
    sbc #PR_CLOCK
    and #3
    tax
    lda TileX,x
    sta fx+2
    lda TileRow,x
    sta fr+2
    lda #ID_TILE|LIT
    sta fid+2
    lda stones              ; the first moment of the hour: a sound
    and #15
    bne .clock
    lda frame
    and #31
    bne .clock
    lda #SFX_OK
    jsr PlaySfx2
.clock
    ldx snakePose           ; the clock on the floor shows the hour it is (it is dim at night)
    lda ClockId,x
    sta fid+1
    rts

ClockId:                    ; the glyph for each hour: 0-6 (id 29 is the one he takes in the wall room: noon), 8 the night
    .byte 23, 24, 25, 29, 26, 27, 28, 0, ID_CLOCK|LIT

RandHour subroutine         ; A = an hour, 0-6, other than the one he has (prog - 8)
.again
    lda INTIM
    eor frame
    and #7
    cmp #7
    bcs .again
    sta tmp2
    lda prog
    sec
    sbc #PR_CLOCK
    cmp tmp2
    beq .again
    lda tmp2
    rts

TileX:                      ; the lit tile's x less BIAS, and row, by room: A, B, C, D
    .byte 50-BIAS, 126-BIAS, 50-BIAS, 126-BIAS
TileRow:                    ; (over the slab: sprites are in front of the playfield)
    .byte 14, 14, 16, 16

; ---- the way on. In the combat room that the sun room pointed at (the hour he has, mod 4: A, B, C, D), once the insect room
; is solved, a ladder lies at the bottom of the room. Touching it will be the mine cart (not built yet: a message for now,
; NpcTalk). It is put in the lowest free slot of 1-4, the others being the snake's.
ExitStep subroutine
    lda face
    and #FACE_INSECT
    beq .rts
    lda prog
    sec
    sbc #PR_CLOCK
    bcc .rts
    and #3
    sta tmp
    lda room
    sec
    sbc #ROOM_DUNGEON_A
    lsr
    cmp tmp
    bne .rts
    ldx #4
.find
    lda fid,x
    and #$1F
    cmp #ID_LADDER
    beq .have
    dex
    bne .find
    ldx #1                  ; not there yet: make it, in a free slot
.free
    lda fid,x
    beq .make
    inx
    cpx #5
    bcc .free
.rts
    rts
.make
    lda #ID_LADDER|$80      ; (armed once he steps off it)
    sta fid,x
    lda #100-BIAS           ; (not over the door in the bottom wall: he would walk on through it)
    sta fx,x
    lda #17
    sta fr,x
    rts
.have
    jsr TouchingD
    bcc .away
    lda fid,x
    bmi .rts                ; (still on it: it already said)
    ora #$80
    sta fid,x
    stx talk                ; NpcTalk, at the frame boundary
    rts
.away
    lda fid,x
    and #$7F
    sta fid,x
    rts

