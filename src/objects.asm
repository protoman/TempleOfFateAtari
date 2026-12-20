; ==============================================================================
; The fixed objects of the rooms and the start state of the items, and the routines that read them (bank 0).
; ==============================================================================
; items by id: 1 key, 2 whip, 3 torch, 4 revolver. The start of a new game, as the entries in the key:
; id | uses << 4 (7 = no limit), room, screen x - BIAS, row
ItemDefaults:
    ITEM_TABLE

; fixed objects of the rooms: room, id, screen x - BIAS, row. $FF ends the list.
StaticObjs:
    .byte ROOM_TESTROOM, ID_CHECK, 130-BIAS, 17
    ; the plane: the guard (tile 8, slot row 3: kernel rows 7-8). The slots are markers the kernel draws, not objects
    .byte ROOM_PLANE, ID_GUARD,   68-BIAS,  7
    ; the nightclub: the bartender behind the counter, a patron beside each of the four tables (on the side towards the
    ; middle: the colour of an object is set on the line before it is drawn, which is too late for x below ~30)
    .byte ROOM_NIGHTCLUB, ID_BARTENDER,  128-BIAS,  3       ; rows 3-4: at the far end of the corridor behind the counter
    .byte ROOM_NIGHTCLUB, ID_PATRON,      34-BIAS,  7       ; two rows each, no two people on the same rows
    .byte ROOM_NIGHTCLUB, ID_PATRON+1,   118-BIAS,  9
    .byte ROOM_NIGHTCLUB, ID_PATRON+2,    34-BIAS, 12
    .byte ROOM_NIGHTCLUB, ID_PATRON+3,   118-BIAS, 14
    ; Karmapore. The order within a room is the slot order: VilTalk in game.asm says what each slot says. $20 = walks left first
    .byte ROOM_BAR, ID_BARTENDER,        128-BIAS,  3
    .byte ROOM_BAR, ID_PATRON,            34-BIAS,  7
    .byte ROOM_BAR, ID_PATRON+1,         118-BIAS,  9
    .byte ROOM_BAR, ID_PATRON+2,          34-BIAS, 12
    .byte ROOM_BAR, ID_PATRON+3,         118-BIAS, 14
    .byte ROOM_TEMPLE, ID_PRIEST,         88-BIAS,  1
    .byte ROOM_TEMPLE, ID_PATRON,         80-BIAS,  6
    .byte ROOM_TEMPLE, ID_PATRON+1,       34-BIAS, 11
    .byte ROOM_TEMPLE, ID_PATRON+2,       72-BIAS, 13
    .byte ROOM_TEMPLE, ID_PATRON+3,      120-BIAS, 15
    .byte ROOM_TEMPLE, ID_PATRON,         44-BIAS, 17
    .byte ROOM_COMMON, ID_BONFIRE,        76-BIAS,  9
    .byte ROOM_COMMON, ID_PATRON,         44-BIAS,  3
    .byte ROOM_COMMON, ID_PATRON+1+$20,  116-BIAS,  6
    .byte ROOM_COMMON, ID_PATRON+2,       60-BIAS, 12
    .byte ROOM_COMMON, ID_PATRON+3+$20,  100-BIAS, 15
    .byte ROOM_MAYOR, ID_MAYOR,           76-BIAS,  4
    .byte ROOM_MAYOR, ID_PATRON,          40-BIAS, 12
    .byte ROOM_MAYOR, ID_PATRON+2,       112-BIAS, 15
    .byte ROOM_STORE, ID_BIGWHIP,          32-BIAS,  4
    .byte ROOM_STORE, ID_BIGFLUTE|LIT,    112-BIAS, 13
    ; the square: the statue (LIT: the other lower half) and three citizens
    .byte ROOM_SQUARE, ID_STATUE|LIT,      76-BIAS,  8
    .byte ROOM_SQUARE, ID_PATRON,          40-BIAS,  2
    .byte ROOM_SQUARE, ID_PATRON+1,       116-BIAS, 14
    .byte ROOM_SQUARE, ID_PATRON+3,        40-BIAS, 16
    ; the passage: always open on the forest side, in the village once the compass has been used (see LoadStatic)
    .byte ROOM_VILLAGE, ID_HOLE|LIT,      128-BIAS,  3
    .byte ROOM_FOREST1, ID_HOLE|LIT,      128-BIAS,  3
    ; the man who tells about the stones, and the five slots at the temple door (their order is the order they fill in)
    .byte ROOM_FOREST5, ID_PATRON+1,       76-BIAS,  9
    .byte ROOM_FOREST8, ID_SLOT,           32-BIAS, 11
    .byte ROOM_FOREST8, ID_SLOT,           50-BIAS,  7
    .byte ROOM_FOREST8, ID_SLOT,           76-BIAS,  5
    .byte ROOM_FOREST8, ID_SLOT,          102-BIAS,  8
    .byte ROOM_FOREST8, ID_SLOT,          120-BIAS, 12
    ; the dinner room, until its key is found: six dishes, one to a row
    .byte ROOM_DINNER, ID_DISH,            44-BIAS,  5
    .byte ROOM_DINNER, ID_DISH,           112-BIAS,  7
    .byte ROOM_DINNER, ID_DISH,            44-BIAS,  9
    .byte ROOM_DINNER, ID_DISH,           112-BIAS, 11
    .byte ROOM_DINNER, ID_DISH,            44-BIAS, 13
    .byte ROOM_DINNER, ID_DISH,           112-BIAS, 15
    ; the bells, one towards each corner, and the idol on its altar (the ladders are placed by TempleStep)
    .byte ROOM_BELL, ID_BELL,              32-BIAS,  3
    .byte ROOM_BELL, ID_BELL+1,           120-BIAS,  5
    .byte ROOM_BELL, ID_BELL+2,            32-BIAS, 14
    .byte ROOM_BELL, ID_BELL+3,           120-BIAS, 16
    .byte ROOM_RITUAL, ID_IDOL,            76-BIAS,  7
    .byte ROOM_DUNGEON_WALL, ID_CLOCK,     76-BIAS,  9
    .byte ROOM_DUNGEON_SUN, ID_CLOCK,      72-BIAS, 18
    .byte ROOM_HALL, ID_STATUE_R,          32-BIAS,  4
    .byte ROOM_HALL, ID_STATUE_L,         120-BIAS,  6
    .byte ROOM_HALL, ID_STATUE_R,          32-BIAS, 13
    .byte ROOM_HALL, ID_STATUE_L,         120-BIAS, 15
    .byte ROOM_LIBRARY, ID_BOOKS,          32-BIAS,  3
    .byte ROOM_LIBRARY, ID_BOOKS,         120-BIAS,  7
    .byte ROOM_LIBRARY, ID_BOOKS,          32-BIAS,  8
    .byte ROOM_LIBRARY, ID_BOOKS,         120-BIAS, 12
    .byte ROOM_LIBRARY, ID_BOOKS,          32-BIAS, 16
    .byte ROOM_LIBRARY, ID_BOOKS,         120-BIAS, 17
    .byte $FF

CopyDefault subroutine      ; the new-game entry of item `iter` (1..) -> SkBuf[0..3]
    lda iter
    sec
    sbc #1
    asl
    asl
    tax
    ldy #0
.copy
    lda ItemDefaults,x
    sta SkBuf,y
    inx
    iny
    cpy #4
    bne .copy
    rts

LoadStatic subroutine       ; the fixed objects of room `room` into free floor slots (the table is read through
    lda #<StaticObjs        ; (tmp): its 4 byte entries may be more than the 64 that one index register reaches)
    sta tmp
    lda #>StaticObjs
    sta tmp2
    ldy #0
.next
    lda (tmp),y
    cmp #$FF
    beq .rts
    cmp room
    bne .skip
    cmp #ROOM_DINNER
    bne .notDinner
    lda prog
    cmp #PR_DINNER
    bcs .skip               ; the meal is over
    bcc .show
.notDinner
    cmp #ROOM_VILLAGE
    bne .show
    lda prog
    beq .skip               ; the village's only object is the passage, and it has not been opened
.show
    ldx #1
.look
    lda fid,x
    beq .free
    inx
    cpx #N_SLOTS+1
    bcc .look
    bcs .skip               ; all slots taken
.free
    iny
    lda (tmp),y
    ora #$80                ; loaded unarmed: you may be standing on it (a save was just loaded)
    sta fid,x
    iny
    lda (tmp),y
    sta fx,x
    iny
    lda (tmp),y
    sta fr,x
    dey
    dey
    dey
.skip
    iny
    iny
    iny
    iny
    bne .next
    inc tmp2                ; (the second page of the table)
    jmp .next
.rts
    rts
