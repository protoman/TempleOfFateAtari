; ==============================================================================
; The temple's puzzle rooms that need the most code (the bells, the dark gallery, the ritual room, the library), in
; bank 1: bank 3 is the river's and the mine cart's. Bank 0 calls TempleRooms once a frame, next to TempleStep. A bank
; sees only its own ROM, so the small routines they share with bank 3 are here once more.
; ==============================================================================
TempleRooms subroutine
    lda room
    cmp #ROOM_BELL
    beq .bells
    cmp #ROOM_GALLERY
    beq .gallery
    cmp #ROOM_RITUAL
    beq .ritual
    cmp #ROOM_DUNGEON       ; (the top of the dungeon is the ritual room's, with the ladder)
    beq .ritual
    cmp #ROOM_LIBRARY
    bne .rts
    jmp Library
.bells
    jmp Bells
.gallery
    jmp Gallery
.ritual
    jmp Ritual
.rts
    rts

PlaySfxB subroutine         ; A = effect; keeps X
    tay
    lda SfxCB,y
    sta AUDC0
    lda SfxFB,y
    sta AUDF0
    lda SfxLenB,y
    sta sfxT
    lda #8
    sta AUDV0
    rts

FreeSlotB subroutine        ; X = first free floor slot, 0 if all are taken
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

SfxCB:
    .byte 4, 12, 8, 12, 6, 12, 1
SfxFB:
    .byte 10, 24, 6, 5, 31, 20, 27
SfxLenB:
    .byte 6, 3, 10, 24, 8, 5, 45

HurtB subroutine
    lda hp
    clc
    adc #$40+55
    sta hp
    lda #SFX_WRONG
    jmp PlaySfxB

TouchingB subroutine         ; is he at the object in slot X? C=1: yes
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
    jsr TouchingB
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
    jsr HurtB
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
    jsr FreeSlotB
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
    jmp PlaySfxB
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
    jmp HurtB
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
    jmp PlaySfxB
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
    jsr FreeSlotB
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
    beq .rts
    jmp .rung               ; (no BNE: a branch over a page edge in the last page reads a bank hotspot, tools/branchcheck.py)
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
    jsr TouchingB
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
    jmp HurtB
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
    jmp PlaySfxB
.empty
    lda #0
    sta fid,x
    lda #SFX_NO
    jmp PlaySfxB

ShelfRow:
    .byte 3, 7, 8, 12, 16, 17
ShelfLay:                   ; six of these, from seed&7 on: 0 nothing, 1 a snake, 2 the revolver
    .byte 2, 1, 0, 1, 0, 0, 2, 1, 0, 1, 0, 0, 2

