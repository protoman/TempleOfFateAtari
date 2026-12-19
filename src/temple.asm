; ==============================================================================
; Bank 3 has room besides the river, and bank 0 can call anything in it with FAR: the temple's rooms live here. It
; has its own copy of the little routines it shares with bank 2 (a bank sees only its own ROM).
; ==============================================================================
PlaySfx3 subroutine         ; A = effect; keeps X
    tay
    lda SfxC3,y
    sta AUDC0
    lda SfxF3,y
    sta AUDF0
    lda SfxLen3,y
    sta sfxT
    lda #8
    sta AUDV0
    rts

FreeSlot3 subroutine        ; X = first free floor slot, 0 if all are taken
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

SfxC3:
    .byte 4, 12, 8, 12, 6, 12, 1
SfxF3:
    .byte 10, 24, 6, 5, 31, 20, 27
SfxLen3:
    .byte 6, 3, 10, 24, 8, 5, 45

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
    cmp #ROOM_DUNGEON_WALL
    bne .notWall
    jmp WallRoom
.notWall
    cmp #ROOM_DUNGEON_SUN
    bne .notSun
    jmp SunRoom
.notSun
    cmp #ROOM_DUNGEON_A
    bcs .rts                ; the dungeon's own rooms: the snake is bank 0's
    cmp #ROOM_LIBRARY
    beq .libraryJ
    bcs .hallJ
    cmp #ROOM_GALLERY
    beq .galleryJ
    bcc .bellsJ
    jmp Ritual
.galleryJ
    jmp Gallery
.bellsJ
    jmp Bells
.libraryJ
    jmp Library
.hallJ
    jmp Hall
.rts
    rts

Hurt subroutine
    lda hp
    clc
    adc #$40+55
    sta hp
    lda #SFX_WRONG
    jmp PlaySfx3

Touching subroutine         ; is he at the object in slot X? C=1: yes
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

; ---- the bells: the room plays 3 notes, then 4, then 5, and each time he has to ring them back. `seed` is the tune.
Bells subroutine
    lda prog
    cmp #PR_BELL
    bcc .closed
    lda #1
    sta gate
    lda flash               ; (the last bell goes quiet)
    beq .rts
    dec flash
    beq .quiet
.rts
    rts
.quiet
    jmp Unring
.closed
    lda #0
    sta gate
    lda temple
    bne .ready
    ldx #N_SLOTS
.camera                     ; the camera lives here, but on the floor only once the bells are done
    lda fid,x
    and #$1F
    cmp #ID_CAMERA
    bne .notIt
    lda #0
    sta fid,x
.notIt
    dex
    bne .camera
    lda INTIM
    eor frame
    adc px
    sta seed
    lda #$80                ; round 1, the room plays
    sta bells
    lda #120
    sta flash
    lda #1
    sta temple
    rts
.ready
    lda flash
    beq .due
    dec flash
    lda flash
    cmp #10
    bne .wait
    jsr Unring
.wait
    lda bells
    bmi .rts                ; while it plays he only listens
    lda flash
    cmp #10
    bcs .rts
    bcc .listen
.due
    lda bells
    bpl .listen
    ; -- the room's turn: the next note, or over to him
    jsr BellLen
    bne .play
    lda bells
    and #$18
    sta bells
    rts
.play
    jsr BellNote
    jsr Ring
    inc bells
    lda #40
    sta flash
    rts
.listen
    lda face
    lsr
    bcc .noFlute
    lda face                ; the flute: play it to me again
    and #$FE
    sta face
    lda #50
    bne .again
.noFlute
    ldx #N_SLOTS
.bell
    lda fid,x
    and #$1F
    sec
    sbc #ID_BELL
    cmp #4
    bcs .next
    tay
    jsr Touching
    bcs .hit
.next
    dex
    bne .bell
    lda #1
    sta temple              ; at none of them
    rts
.hit
    lda temple
    cmp #1
    bne .done               ; the same touch as last frame
    lda #3
    sta temple
    sty tmp2
    tya
    jsr Ring
    lda #24
    sta flash
    jsr BellNote
    cmp tmp2
    beq .right
    jsr Hurt
    lda #90
.again                      ; A = frames until the room plays this round again
    sta flash
    lda bells
    and #$18
    ora #$80
    sta bells
.done
    rts
.right
    inc bells
    jsr BellLen
    bne .done
    lda bells               ; the whole round
    and #$18
    cmp #$10
    beq .won
    clc
    adc #8
    ora #$80
    sta bells
    lda #90
    sta flash
    rts
.won
    lda #PR_BELL
    sta prog
    lda #1
    sta saveStep
    ldy #MAX_INV-1
.own
    lda inv,y
    and #$0F
    cmp #ID_CAMERA
    beq .done
    dey
    bpl .own
    jsr FreeSlot3
    cpx #0
    beq .done
    lda #ID_CAMERA|$80
    sta fid,x
    lda #76-BIAS
    sta fx,x
    lda #9
    sta fr,x
    rts

BellLen subroutine          ; Z=1: every note of this round has been played (or rung)
    lda bells
    and #$18
    lsr
    lsr
    lsr
    clc
    adc #3
    sta tmp
    lda bells
    and #7
    cmp tmp
    rts

BellNote subroutine         ; A = the bell of note number bells&7
    lda seed
    and #15
    asl
    tay
    lda bells
    and #7
    cmp #4
    bcc .first
    iny
    lda #0
.first
    tax
    lda Tunes,y
.shift
    dex
    bmi .got
    lsr
    lsr
    jmp .shift
.got
    and #3
    rts

Tunes:                      ; five notes, two bits each. No bell three times in a row
    .byte $36, $00    ; 2 1 3 0 0
    .byte $48, $00    ; 0 2 0 1 0
    .byte $3C, $01    ; 0 3 3 0 1
    .byte $0C, $01    ; 0 3 0 0 1
    .byte $4C, $00    ; 0 3 0 1 0
    .byte $79, $00    ; 1 2 3 1 0
    .byte $46, $02    ; 2 1 0 1 2
    .byte $70, $02    ; 0 0 3 1 2
    .byte $3D, $00    ; 1 3 3 0 0
    .byte $E0, $00    ; 0 0 2 3 0
    .byte $B8, $03    ; 0 2 3 2 3
    .byte $B2, $01    ; 2 0 3 2 1
    .byte $4C, $02    ; 0 3 0 1 2
    .byte $F4, $02    ; 0 1 3 3 2
    .byte $ED, $02    ; 1 3 2 3 2
    .byte $17, $01    ; 3 1 1 0 1

Ring subroutine             ; bell A lights up and sounds
    tay
    clc
    adc #ID_BELL
    sta tmp
    ldx #N_SLOTS
.find
    lda fid,x
    and #$1F
    cmp tmp
    bne .next
    lda fid,x
    ora #LIT
    sta fid,x
.next
    dex
    bne .find
    lda BellTone,y
    sta AUDF0
    lda #4
    sta AUDC0
    lda #8
    sta AUDV0
    lda #24
    sta sfxT
    rts

BellTone:
    .byte 19, 15, 12, 9

Unring subroutine
    ldx #N_SLOTS
.slot
    lda fid,x
    and #$1F
    sec
    sbc #ID_BELL
    cmp #4
    bcs .next
    lda fid,x
    and #~LIT
    sta fid,x
.next
    dex
    bne .slot
    rts

; ---- the dark gallery: pits he can't see, five flashes of the camera, and back to the door for every fall
Gallery subroutine
    lda prog
    cmp #PR_GALLERY
    bcs .rts
    lda temple
    bne .ready
    lda #%11111
    sta film
    lda #1
    sta temple
.ready
    lda flash
    beq .dark
    dec flash
.dark
    lda py
    cmp #132
    bcc .feet
    lda #PR_GALLERY         ; across
    sta prog
    lda #1
    sta saveStep
    lda #SFX_OK
    jmp PlaySfx3
.feet
    clc
    adc #14
    sta tmp                 ; the line his feet are on
    lda px
    clc
    adc #3
    cmp #80
    bcc .left
    eor #$FF
    adc #159                ; 159 - x: the right half is the left one mirrored
.left
    sta tmp2
    ldx #0
.pit
    lda Pits,x
    cmp #$FF
    beq .rts
    lda tmp2
    cmp Pits,x
    bcc .next
    lda Pits+1,x
    cmp tmp2
    bcc .next
    lda tmp
    cmp Pits+2,x
    bcc .next
    lda Pits+3,x
    cmp tmp
    bcc .next
    lda #77
    sta px
    sta opx
    lda #8
    sta py
    sta opy
    jmp Hurt
.next
    inx
    inx
    inx
    inx
    bne .pit
.rts
    rts

    include "../gen/pits.inc"

; ---- the ritual room, and the top of the dungeon under it: the idol, and the ladder that taking it uncovers
Ritual subroutine
    cmp #ROOM_DUNGEON
    beq .ladder
    lda prog
    cmp #PR_IDOL
    bcs .open
    lda #0
    sta gate
    ldx #N_SLOTS
.find
    lda fid,x
    and #$1F
    cmp #ID_IDOL
    beq .idol
    dex
    bne .find
    rts
.idol
    lda px                  ; he reaches it from any side of the altar
    sec
    sbc #56
    cmp #43
    bcs .rts
    lda py
    sec
    sbc #44
    cmp #70
    bcs .rts
    ldy #MAX_INV-1          ; the way back is shut for good, and the whip is needed below
.whip
    lda inv,y
    and #$0F
    cmp #ID_WHIP
    beq .take
    dey
    bpl .whip
    lda #1
    sta talk                ; the altar says so (NpcTalk), and he is moved off it until he has the whip
    lda #20
    sta py
    sta opy
    rts
.take
    lda #PR_IDOL
    sta prog
    lda #1
    sta saveStep
    lda #0
    sta temple
    lda #SFX_OK
    jmp PlaySfx3
.open
    lda #1
    sta gate
.ladder
    lda temple
    bne .ready
    lda #1
    sta temple
    ldx #N_SLOTS
.idolGone
    lda fid,x
    and #$1F
    cmp #ID_IDOL
    bne .notIt
    lda #0
    sta fid,x
.notIt
    dex
    bne .idolGone
    ldy #9
.rung
    jsr FreeSlot3
    cpx #0
    beq .rts
    lda #ID_LADDER|$80
    sta fid,x
    lda #76-BIAS
    sta fx,x
    tya
    sta fr,x
    iny
    cpy #12
    bne .rung
.rts
    rts
.ready
    lda px                  ; on the ladder?
    sec
    sbc #72
    cmp #9
    bcs .rts
    lda py
    sec
    sbc #64
    cmp #25
    bcs .rts
    lda room
    ora #$80
    sta talk                ; as with any exit: the new room is loaded at the frame boundary
    lda room
    eor #ROOM_RITUAL^ROOM_DUNGEON
    sta room
    lda #32
    sta px
    sta opx
    lda #72
    sta py
    sta opy
    lda #0
    sta blocked
    sta probe
    sta shn
    rts

; ---- the library: six shelves to search. Snakes on two, the revolver behind one, nothing on the rest
Library subroutine
    ldx #N_SLOTS
    lda temple
    bne .shelf
.gun                        ; the revolver lives here, but behind the books
    lda fid,x
    and #$1F
    cmp #ID_REVOLVER
    bne .notIt
    lda #0
    sta fid,x
.notIt
    dex
    bne .gun
    lda INTIM
    eor frame
    adc px
    sta seed
    lda #1
    sta temple
    rts
.shelf
    lda fid,x
    and #$1F
    cmp #ID_BOOKS
    bne .next
    jsr Touching
    bcs .search
.next
    dex
    bne .shelf
    rts
.search
    lda fr,x
    ldy #5
.which
    cmp ShelfRow,y
    beq .found
    dey
    bne .which
.found
    lda seed
    and #7
    sta tmp
    tya
    clc
    adc tmp
    tay
    lda ShelfLay,y
    beq .empty
    cmp #2
    beq .gunHere
    lda #ID_DISHSNAKE|$80
    sta fid,x
    lda face
    lsr
    bcs .quiet              ; the flute is playing: it does not bite
    jmp Hurt
.gunHere
    ldy #MAX_INV-1
.own
    lda inv,y
    and #$0F
    cmp #ID_REVOLVER
    beq .empty
    dey
    bpl .own
    lda #ID_REVOLVER|$80
    sta fid,x
.quiet
    lda #SFX_OK
    jmp PlaySfx3
.empty
    lda #0
    sta fid,x
    lda #SFX_NO
    jmp PlaySfx3

ShelfRow:
    .byte 3, 7, 8, 12, 16, 17
ShelfLay:                   ; six of these, from seed&7 on: 0 nothing, 1 a snake, 2 the revolver
    .byte 2, 1, 0, 1, 0, 0, 2, 1, 0, 1, 0, 0, 2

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
    jsr Touching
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
    jmp PlaySfx3
.notYet
    lda #SFX_USE
    jmp PlaySfx3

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
    jmp PlaySfx3
.reach
    ldx #N_SLOTS            ; open: the clock
.find
    lda fid,x
    and #$1F
    cmp #ID_CLOCK
    bne .next
    jsr Touching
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
    jmp PlaySfx3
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
    jsr PlaySfx3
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

