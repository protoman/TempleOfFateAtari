; ==============================================================================
; The room display (bank 6): vblank setup, the kernel, and everything they read while drawing: the wall maps, the
; sprites, the colours. A bank only sees its own ROM, so the maps live with the code that draws them. Bank 0 calls
; Display once a frame.
; ==============================================================================

Display subroutine
    IF MAPSET != 0
    lda #>Icons             ; bank 0 pointed the HUD icons at the first display's copy, and in this one they can be
    sta icon+1              ; on another page
    sta icon+3
    sta icon+5
    sta icon+7
    ENDIF
    IF MAPSET != 0
    lda iter                ; the HUD cursor waits on the stack while the room is drawn: its two bytes hold the
    pha                     ; snake's graphics pointer meanwhile
    lda dropR
    pha
    jsr SnakePtr
    ENDIF
    jsr VBlankWork
.wait
    lda INTIM
    bne .wait
    jmp Kernel

; ------------------------------------------------------------------ vertical blank
VBlankWork subroutine
    lda ColPF
    sta COLUPF
    lda ColBG
    sta COLUBK
    lda #COL_PLAYER
    sta COLUP0
    lda #COL_ITEM
    sta COLUP1
    lda #SHOT_W
    sta NUSIZ0              ; player 0 single, missile 0 as wide as the shot
    lda #0
    sta NUSIZ1
    sta VDELP0
    sta VDELP1
    sta ENAM0
    sta ENAM1
    sta ENABL
    sta GRP0
    sta GRP1
    sta PF0
    sta PF1
    sta PF2
    lda #1
    sta CTRLPF              ; reflected playfield
    lda room
    sec
    sbc #ROOM_FOREST1
    cmp #N_ROOMS-ROOM_FOREST1        ; the forest and the temple
    bcs .solid
    lda hp                  ; just bitten: he blinks while he can't be bitten again
    and #$3F
    beq .solid
    lda frame
    and #4
    beq .solid
    PCOL $D0
    lda #PCV
    sta COLUP0
.solid
    lda face
    sta REFP0
    ldx #2                  ; stand, unless he stepped this frame
    lda moving
    beq .frame
    ldx #0                  ; else walk A / walk B
    lda frame               ; every 8 frames of walking
    and #8
    beq .frame
    ldx #1
.frame
    lda PlayerLo,x
    sec
    sbc py
    sta pptr
    lda PlayerHi,x
    sbc #0
    sta pptr+1
    lda face
    and #8
    beq .right
    lda px
    sec
    sbc #8-PW               ; mirrored: the sprite's empty columns are on its left now
    jmp .place
.right
    lda px
.place
    ldx #0
    jsr PosObj
    lda shx
    ldx shn
    bne .mx
    lda #HUD_X              ; no shot: any x in range (PosObj's divide loop must not run away)
.mx
    clc
    adc #CURADJ             ; (a missile strobe, like the ball's, lands a pixel left of a player's)
    ldx #2                  ; PosObj reaches RESM0 / HMM0 with X = 2
    jsr PosObj
    lda room
    cmp #ROOM_PLANE
    bne .noMarkers
    lda #COL_CABIN          ; the plane: cabin colours, the slot markers (missile 1 left, the ball right) 8 wide
    sta COLUPF
    sta COLUP1
    lda #$30
    sta NUSIZ1
    lda #$31
    sta CTRLPF
    lda #0
    sta VDELBL
    lda #MK_LX+CURADJ
    ldx #3
    jsr PosObj
    lda #MK_RX+CURADJ
    ldx #4
    jsr PosObj
.noMarkers
    lda room
    cmp #ROOM_MAZE
    bne .noForest
    lda #COL_TREES
    sta COLUPF
    lda #COL_FOREST
    sta COLUBK
.noForest
    lda room
    sec
    IF MAPSET == 2
    sbc #ROOM_DINNER        ; (the temple's tables start at the dinner room)
    cmp #N_ROOMS-ROOM_DINNER    ; (only for the plugs: the colours below the dinner room are set further down)
    ELSE
    sbc #ROOM_VILLAGE
    cmp #17
    ENDIF
    bcs .noVillage
    tax
    IF MAPSET != 2
    cmp #ROOM_STORE-ROOM_VILLAGE
    bne .notStore
    ldy #5
    sty NUSIZ1              ; what the store sells is shown big
.notStore
    ENDIF
    lda VilPF,x
    sta COLUPF
    lda VilBG,x
    sta COLUBK
    lda #0
    sta mk
    sta VDELBL
    ldy VilBall,x
    beq .noPlug
    lda #$21
    sta CTRLPF              ; the ball 4 wide, like a column of the playfield
    cpy #1
    bne .plugRight
    sta WSYNC               ; at the left edge: strobed in the blank it lands on pixel 2, and HMOVE takes it to 0
    sta RESBL
    lda #$20
    sta HMBL
    bne .plugOn
.plugRight
    lda #156+CURADJ
    ldx #4
    jsr PosObj
.plugOn
    ldy #4                  ; mk bit 2: the kernel shifts it into ENABL
.noPlug
    sty mk+1
    lda room
    sec
    sbc #ROOM_FOREST1
    cmp #7
    bcs .noVillage
    lda #$05                ; bushes: the playfield is in front of the sprites
    cpy #0
    beq .front
    lda #$25
.front
    sta CTRLPF
.noVillage
    IF MAPSET == 2
    lda room
    sec
    sbc #ROOM_BELL
    bcc .noTemple
    tax
    ldy TempleBG,x
    lda TemplePF,x
    cpx #ROOM_GALLERY-ROOM_BELL
    bne .lit
    ldx prog                ; the gallery is pitch dark until it has been crossed, except while the camera flashes
    cpx #PR_GALLERY
    bcs .lit
    ldx flash
    bne .lit
    tay
.lit
    sta COLUPF
    sty COLUBK
    lda room
    cmp #ROOM_DUNGEON_SUN
    beq .double
    cmp #ROOM_DUNGEON_INSECT
    bne .noTemple
.double
    lda #5                  ; the sun room: the sun, and the tile and clock on the floor, are double width (the insect room's lamps too)
    sta NUSIZ1
.noTemple
    ENDIF
    IF MAPSET != 0
    lda fid+N_SLOTS         ; the snake's x is the same on all its rows: placed here, with this HMOVE. Repositioning in
    cmp #ID_SNAKE           ; the picture would leave HMOVE's black dash on the left wall, moving down with it
    bne .noSnake
    lda snakeX
    clc
    adc #BIAS
    ldx #1
    jsr PosObj
.noSnake
    ENDIF
    sta WSYNC
    sta HMOVE
    sta WSYNC
    sta HMCLR
    lda room                ; the tables of this room, gate open or closed
    asl
    IF MAPSET == 2
    tax
    lda room                ; (in the dungeon only the wall room has one: in the others it is left over from it)
    cmp #ROOM_DUNGEON_A
    bcc .gated
    cmp #ROOM_DUNGEON_WALL
    bne .ungated
.gated
    txa
    ora gate
    tax
.ungated
    ELSE
    ora gate
    tax
    ENDIF
    IF MAPSET == 2
    cpx #ROOM_DINNER*2+1    ; the dinner room once the idol is taken: its door to the forest is shut for good
    bne .doorOpen
    lda prog
    cmp #PR_IDOL
    bcc .doorOpen
    ldx #ROOM_TESTROOM*2    ; (the test room's slot: it has none in this set)
.doorOpen
    cpx #ROOM_DUNGEON_WALL*2    ; the wall room with both walls broken (gate 2, which the ORA above lost: 62 | 2 = 62)
    bne .wallsUp
    lda gate
    cmp #2
    bne .wallsUp
    ldx #ROOM_TESTROOM*2+1
.wallsUp
    ENDIF
    lda VariantBase,x       ; the number of the list: its address is RoomRows + 20 * that
    IF MAPSET == 2
    ldy room
    cpy #ROOM_DUNGEON_INSECT    ; the insect room: the roof's step (`stones`, 0-3) picks the map
    bne .listOk
    lda stones
    and #3
    clc
    adc #INSECT_LIST
.listOk
    ENDIF
    sta rowPtr
    lda #0
    sta rowPtr+1
    asl rowPtr
    rol rowPtr+1
    asl rowPtr
    rol rowPtr+1
    ldx rowPtr              ; 4 times it
    asl rowPtr
    rol rowPtr+1
    asl rowPtr
    rol rowPtr+1            ; 16 times it
    txa
    clc
    adc rowPtr
    tax
    lda rowPtr+1
    adc #0
    sta rowPtr+1
    txa
    clc
    adc #<RoomRows
    sta rowPtr
    lda rowPtr+1
    adc #>RoomRows
    sta rowPtr+1
    ldy #0
    lda (rowPtr),y
    sta rowD
    lda #0
    sta row
    sta row8
    PREP 0
    lda nIptr
    sta iptr
    lda nIptr+1
    sta iptr+1
    lda nCurX
    sta curX
    lda shy                 ; the shot's pattern pointer, offset so that Y (the screen line) indexes it:
    ldx shn                 ; ShotPat + 160 - shy. Without a shot, shy = 160 reads only zeros.
    bne .shot
    lda #160
.shot
    sta mptr+1
    lda #<(ShotPat+160)
    sec
    sbc mptr+1
    sta mptr
    lda #>(ShotPat+160)
    sbc #0
    sta mptr+1
    rts

    include "kernel.asm"

; ---- room and sprites (generated from art/)
    include "../gen/maps.inc"

; The shot: the enable bit (bit 1) of ENAM0 for each screen line, read through a pointer offset by the shot's top line,
; like the player. Two lines on, zeros around; with shy = 160 the room only ever reads the zeros.
ShotPat:
    ds 160, 0
    .byte $02, $02
    ds 158, 0

PlayerLo:                   ; walk A, walk B, stand
    .byte <PlayerGfx, <PlayerGfx2, <PlayerGfx3
PlayerHi:
    .byte >PlayerGfx, >PlayerGfx2, >PlayerGfx3


; dark room, then lit by the torch
ColPF:
    COLB $04
    COLB $2A
ColBG:
    COLB $00
    COLB $F2

; colour of a floor object by id (index = id, plus $40 when LIT): items and the save point gold, all the people the
; same blue, so the one the bartender points out (gold) is the only one that stands out
IdColor:
    .byte 0
    COLB $C8  ; 1: the green beetle
    ds 7, COL_ITEM                                      ; 2-8: items
    IF MAPSET == 2
    .byte COL_ITEM
    COLB $C6  ; 9 and 10: the key and a snake, on their plates
    COLB $42
    COLB $C4
    COLB $84
    COLB $14
    COLB $1E
    COLB $F6
    COLB $0A
    COLB $0A  ; 11-14 the bells, 15 the idol, 16 the ladder, 17-18 a statue
    ELSE
    COLB $38
    COLB $8E  ; 9 bonfire, 10 a person's legs
    COLB $8E
    COLB $8E
    COLB $8E
    COLB $8E
    COLB $8E
    COLB $8E
    COLB $0E
    COLB $C8  ; 11-18: people, guard, priest, mayor
    ENDIF
    IF MAPSET == 2
    COLB $28
    COLB $0C
    COLB $0A
    .byte COL_ITEM
    .byte COL_ITEM  ; 19: books, 20 a covered dish, 21 an empty plate, 22 the lit tile, 23 a clock
    ELSE
    COLB $0A
    COLB $0E
    .byte COL_ITEM
    .byte COL_ITEM
    COLB $00  ; 19-23: statue, ghost, the store's goods, the passage
    ENDIF
    IF MAPSET == 2
    ds 5, COL_ITEM                                      ; 24-28: clocks (the sun room's), one for each hour
    ELSE
    COLB $0A
    COLB $0E
    .byte COL_ITEM
    .byte COL_ITEM
    COLB $00  ; 24-28: their lower halves
    ENDIF
    IF MAPSET == 2
    .byte COL_ITEM                                      ; 29: the clock
    ELSE
    COLB $04  ; 29: an empty slot (LIT: a stone is in it)
    ENDIF
    COLB $1C
    COLB $1C  ; 30-31: a snake
    ds $40-32, 0
    IF MAPSET == 2
    ds 11, COL_ITEM                                     ; the same ids, LIT: a bell that is ringing
    COLB $4A
    COLB $CC
    COLB $8C
    COLB $1E
    ds 4, COL_ITEM
    ELSE
    ds 19, COL_ITEM                                     ; the same ids, LIT
    ENDIF
    IF MAPSET == 2
    COLB $0A
    COLB $02
    .byte COL_ITEM
    COLB $1E
    COLB $00  ; (lit: id 22 is the sun room's tile)
    ELSE
    COLB $0A
    COLB $02
    .byte COL_ITEM
    .byte COL_ITEM
    COLB $00
    ENDIF
    COLB $0A
    COLB $02
    .byte COL_ITEM
    .byte COL_ITEM
    COLB $00
    IF MAPSET == 2
    COLB $06  ; (id 29 in the sun room at night: a dim clock)
    ELSE
    COLB $0E
    ENDIF

HeartGfx:                   ; bottom line first
    .byte $10, $38, $7C, $FE, $6C

    include "../gen/sprites.inc"

; (the colour and plug tables, the snake's pointer tables: dtables.inc, in the gap that the HUD icons' page alignment leaves)

    IF MAPSET != 0
; the snake: iter/dropR = its animation frame, offset so that Y (the screen line) indexes it. snakeY + 2 is its top line.
SnakePtr subroutine
    IF MAPSET == 2
    lda room                ; the sun room: the sun, one picture
    cmp #ROOM_DUNGEON_SUN
    bne .notSun
    ldx #9
    lda #0
    sta REFP1
    beq .same
.notSun
    lda room                ; the dungeon's rooms B and D have a rat in place of the snake
    sec
    sbc #ROOM_DUNGEON_A
    bcc .snake
    and #2
    beq .snake
    lda frame
    lsr
    lsr
    lsr
    lsr
    and #1
    clc
    adc #7
    tax
    ldy #0                  ; it looks left, and is turned to face him: he is on its right if he is 25 or more past its x
    lda px
    sec
    sbc snakeX
    bcc .faceLeft
    cmp #25
    bcc .faceLeft
    ldy #8
.faceLeft
    sty REFP1
    txa
    bne .same
.snake
    lda #0
    sta REFP1               ; (what the rat turned it to)
    ENDIF
    ldx snakePose
    lda frame
    and #15
    bne .same
    dex                     ; the frames are played last to first
    bpl .in
    ldx #6
.in
    stx snakePose
.same
    lda SnakeLo,x
    sec
    sbc snakeY
    sta iter
    lda SnakeHi,x
    sbc #0
    sta dropR
    rts
; where each frame's first line is (see gen.py), less the 2 lines the snake starts below snakeY
    IF MAPSET == 2
SnakeLo:
    .byte <(SnakeGfx+7), <(SnakeGfx+30), <(SnakeGfx+53), <(SnakeGfx+76), <(SnakeGfx+99), <(SnakeGfx+122), <(SnakeGfx+145)
    .byte <(SprGfx+7), <(SprGfx+29)           ; the rat's two
    .byte <(SprGfx+51)
SnakeHi:
    .byte >(SnakeGfx+7), >(SnakeGfx+30), >(SnakeGfx+53), >(SnakeGfx+76), >(SnakeGfx+99), >(SnakeGfx+122), >(SnakeGfx+145)
    .byte >(SprGfx+7), >(SprGfx+29)
    .byte >(SprGfx+51)
    ELSE
SnakeLo:
    .byte <(ItemGfx+119), <(ItemGfx+142), <(ItemGfx+279), <(ItemGfx+199), <(ItemGfx+247), <(ItemGfx+302), <(ItemGfx+325)
SnakeHi:
    .byte >(ItemGfx+119), >(ItemGfx+142), >(ItemGfx+279), >(ItemGfx+199), >(ItemGfx+247), >(ItemGfx+302), >(ItemGfx+325)
    ENDIF
    ENDIF

    include "bridge.asm"
    include "ending.asm"
