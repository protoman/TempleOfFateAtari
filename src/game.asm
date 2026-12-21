; ==============================================================================
; Boot, frame loop, game logic.
;
; The button works on release. Hold it and press left/right to change the item, down to
; drop it: that marks the hold as cancelled, so letting go does nothing. A tap uses
; the selected item. While the button is held the player does not walk.
; ==============================================================================

ColdStart subroutine
    sei
    cld
    ldx #0
    txa
.clear
    dex
    txs
    pha
    bne .clear
    lda #0                  ; Stella powers the RIOT up with random registers (real ones are cleared):
    sta SWACNT              ; a console switch line set to "output" reads 0, SELECT looks held and
    sta SWBCNT              ; the save would be thrown away
    lda #GRACE_FRAMES
    sta grace
    FAR 1, SkDetect         ; C=1: no SaveKey. The game is the same, with passwords instead of saves
    lda #0
    rol
    sta noKey
    bne .title
    FAR 1, SkHasSave        ; with a save in the key, the menu starts on CONTINUE (gate carries that to the title)
    lda #0
    rol
    eor #1
    sta gate
.title
    FAR DIALOG_BANK, IntroScreen      ; the title, until fire, then its menu: sel = 0 new game / start, 1 continue / password
    lda sel
    cmp #2
    bne .chosen
    jsr LiftScene           ; the code was keyed in: the easter egg, and the title again
    jmp .title
.chosen
    lda noKey
    beq .haveKey
    lda sel
    beq .new
    FAR 1, PasswordEntry    ; room and inventory from the password. C=1: back to the title
    bcc .password
    jmp ColdStart
.password
    jsr EnterAt
    jmp MainLoop
.haveKey
    lda sel
    beq .new
    lda #0
    sta sel
    FAR 1, LoadGame         ; SELECT held when leaving the title starts a new game (LoadGame reads it)
    bcc .loaded
.new
    jsr NewGame             ; no key, nothing valid in the key, or SELECT held
.loaded
    jsr LoadRoom
    lda px
    sta opx
    lda py
    sta opy                 ; where he is now is the last free spot
    sta CXCLR

MainLoop subroutine
    lda room
    cmp #ROOM_RIVER
    beq .river
    cmp #ROOM_MINE
    beq .mine
    cmp #ROOM_BRIDGE
    bne .frame
    lda saveStep
    bne .frame
    jmp BridgeRoom
.mine
    lda saveStep
    bne .frame
    jmp MineRoom
.river
    lda saveStep
    bne .frame              ; getting here is saved first
    jmp RiverRoom
.frame
    lda #2
    sta VSYNC
    sta WSYNC
    sta WSYNC
    sta WSYNC
    lda #0
    sta VSYNC
    lda #T_VBLANK
    sta TIM64T
    lda room                ; the forest's own logic runs up here: there is time to spare, and none in the overscan
    sec
    sbc #ROOM_FOREST1
    cmp #8
    bcs .noForest
    lda saveStep
    ora talk
    bne .noForest
    jsr ForestStep          ; (it uses iter and dropR, where the HUD's cursor lives: HudPrep comes again below)
.noForest
    lda room
    cmp #ROOM_DINNER
    bne .noDinner
    lda saveStep
    ora talk
    bne .noDinner
    jsr DinnerStep
.noDinner
    lda room
    cmp #ROOM_BELL
    bcc .noTemple
    lda saveStep
    ora talk
    bne .noTemple
    FAR 2, TempleStep
    FAR 1, TempleRooms
    lda room                ; the dungeon's rooms with a puzzle: their steps are in bank 2 (bank 3 was full)
    cmp #ROOM_DUNGEON_INSECT
    bne .notInsect
    FAR 2, InsectRoom
.notInsect
    lda room
    cmp #ROOM_DUNGEON_WALL
    bne .notWall
    FAR 2, WallRoom
.notWall
    lda room
    cmp #ROOM_DUNGEON_SUN
    bne .notSun
    FAR 2, SunRoom
.notSun
    lda room                ; the dungeon's combat rooms (A, B, C, D: every other room from A on): a snake
    sec
    sbc #ROOM_DUNGEON_A
    cmp #7
    bcs .noTemple
    lsr
    bcs .noTemple
    lda saveStep
    ora talk
    bne .noTemple
    jsr SnakeStep
    FAR 2, ExitStep         ; (the way on, in the room the sun room named, once the insect room is solved)
.noTemple
    jsr HudPrep             ; after the steps above: they may take iter and dropR, and give or take an item
    lda #<Display           ; vblank setup and the whole picture, from the bank with this room's maps
    sta farVec
    lda #>Display
    sta farVec+1
    ldx #DISPLAY_BANK
    lda room
    sec
    sbc #ROOM_FOREST1
    cmp #8
    bcs .notForest
    ldx #FOREST_BANK
.notForest
    cmp #ROOM_DINNER-ROOM_FOREST1
    beq .temple
    cmp #ROOM_BELL-ROOM_FOREST1
    bmi .display
    lda room
    cmp #ROOM_BELL
    bcc .display
.temple
    ldx #TEMPLE_BANK
.display
    jsr FARCALL
    jmp OverscanTimed

Overscan subroutine         ; entered on the first line below the picture, VBLANK on
    lda #T_OVER
    sta TIM64T
OverscanTimed               ; (the display has started the timer itself)
    jsr Logic
.wait
    lda INTIM
    bne .wait
    sta WSYNC               ; VSYNC starts on a line boundary: 3 + 37 + 192 + 30 = 262
    lda talk
    beq .noTalk
    bpl .someone
    and #$7F                ; through an exit: first the key hears what he did with the coin, as the room he left ...
    ldy room
    sta room
    sty talk
    lda #1
    sta iter
.flush
    FAR 1, FlushItem
    inc iter
    lda iter
    cmp #N_ITEMS+1
    bcc .flush
    lda talk                ; ... then the new room
    sta room
    lda #0
    sta talk
    jsr LoadRoom
    sta CXCLR
    jmp .noTalk
.someone
    lda npcWho
    and #NPC_PENDING
    beq .talk
    lda #0                  ; a beep is still playing: nobody else talks
    sta talk
    beq .noTalk
.talk
    jsr NpcTalk
.noTalk
    lda room
    sec
    sbc #ROOM_FOREST1
    cmp #N_ROOMS-ROOM_FOREST1        ; the forest and the temple
    bcs .alive
    lda hp
    cmp #$C0
    bcc .alive
    lda sfxT
    bne .alive
    jmp ZoneOver            ; (a jump: loading a room is deep enough in the stack as it is)
.alive
    lda saveStep
    beq .noSave
    lda noKey
    beq .save
    FAR 1, PasswordShow     ; returns below the picture of its last frame: that frame is finished like a game frame
    sta CXCLR
    jmp Overscan
.save
    FAR 1, SaveGame         ; GAME SAVED screens, back to back with the frames around them
    sta CXCLR               ; their text is not a wall hit
    jmp MainLoop
.noSave
    lda npcWho
    and #NPC_PENDING        ; the answer was given: the beep plays to its end, and then the screen changes
    beq .next
    lda sfxT
    bne .next
    jsr NpcFinish
.next
    jmp MainLoop

LiftScene subroutine        ; the easter egg: a lift raises the hero to the ark (bank 3 draws it, bank 5 has the climb and the march)
    lda #LIFT_TOP
    sta lhy
    lda #LIFT_STEP
    sta lsub
    lda #0
    sta lfl
    sta lnote
    sta ltun
    sta lwait
    sta lcnt
    sta sel
    lda #4
    sta AUDC0
    lda #12
    sta AUDC1
.frame
    FAR 3, LiftFrame
    FAR DIALOG_BANK, LiftLogic
.over
    lda INTIM
    bne .over
    sta WSYNC
    bit INPT4
    bpl .leave              ; fire: back to the title at once
    lda lfl
    cmp #LIFT_FLASH
    bcc .frame
.leave
    lda #0
    sta AUDV0
    sta AUDV1
    rts

MineRoom subroutine         ; the mine cart: the same, and winning it is the end
    FAR 3, MineCart
.back
    bcc .won
    lda SWCHB
    lsr
    bcc .reset              ; RESET: from the title. Else it was SELECT: the mine cart goes on after it
    FAR 1, PauseShow
    FAR 3, MineResume
    jmp .back
.reset
    jmp ColdStart
.won
    lda #DLG_BRIDGE         ; the bridge: saved first, so a game over starts it again
    sta msg
    FAR DIALOG_BANK, DialogShow
    lda #ROOM_BRIDGE
    sta room
    lda #1
    sta saveStep
    jsr EnterAt             ; (it ends with an RTS: this was a jump from the main loop)
    jmp MainLoop

BridgeRoom subroutine       ; the bridge: the picture is bank 6's, the game bank 5's. Won is the end
    lda #0                  ; (the sound of the dialog or the mine cart stops)
    sta sfxT
    sta AUDV0
    sta AUDV1
    FAR DIALOG_BANK, BrInit
.frame
    FAR 6, BrFrame
    FAR DIALOG_BANK, BrLogic
    bcs .leave
    lda SWCHB
    and #2
    bne .over
    FAR 1, PauseShow
.over
    lda INTIM
    bne .over
    sta WSYNC
    jmp .frame
.leave
    lda #0
    sta AUDV0
    sta AUDV1
    lda bres
    beq .won
    jmp ColdStart
.won
    FAR 4, EnInit           ; the ending: the temple far away crumbles
.ending
    FAR 4, EnFrame
    lda esun
    cmp #EN_SUNEND
    bcs .hold               ; the sun is up
    FAR DIALOG_BANK, EnLogic
.endOver
    lda INTIM
    bne .endOver
    sta WSYNC
    jmp .ending
.hold                       ; it stays until fire: let go of it first (he has been mashing it), press, and let go again
    lda INPT4
    bmi .up
    lda ehi
    beq .endOver
    lda #2
    sta ehi
    bne .endOver
.up
    lda ehi
    cmp #2
    beq .theEnd
    lda #1
    sta ehi
    bne .endOver
.theEnd
    lda #DLG_ESCAPE
    sta msg
    FAR DIALOG_BANK, DialogShow
    jmp ColdStart

RiverRoom subroutine        ; the river runs its own frames until it is won or RESET
    FAR 3, River
.back
    bcc .won
    lda SWCHB
    lsr
    bcc .reset
    FAR 1, PauseShow
    FAR 3, RiverResume
    jmp .back
.reset
    jmp ColdStart
.won
    lda #NPC_RIGHT
    sta npcWho
    jsr NpcFinish           ; the next room, saved
    jsr BuildRows
    jsr HudPrep
    sta CXCLR
    jmp MainLoop

; ------------------------------------------------------------------ logic
Logic subroutine
    inc frame
    jsr Collide             ; what the TIA saw of the frame just drawn (moving still holds what was tried)
    lda #0
    sta moving
    jsr ReadInput
    lda grace               ; Stella holds RESET (and SELECT) for a few frames after launch. Taken for a
    beq .armed              ; restart it would start a new game and erase the save, so for the first
    dec grace               ; second RESET is ignored
    jmp .noReset
.armed
    lda SWCHB
    and #1
    bne .notReset
    jmp ColdStart           ; RESET restarts
.notReset
    lda SWCHB
    and #2
    bne .noReset
    FAR 1, PauseShow        ; SELECT pauses
    sta CXCLR               ; (the text is not a wall hit)
.noReset
    lda npcWho
    and #NPC_PENDING        ; the beep or the buzz of an answer is playing: the game is paused until it has ended
    bne .paused
    beq .play
.paused
    jmp .done
.play
    lda buttons
    and #BTN_FIRE
    beq .fireUp
    lda pressed             ; ---- fire held
    and #BTN_FIRE
    beq .held
    lda #0
    sta cancel
.held
    lda pressed
    and #BTN_LEFT
    beq .noLeft
    FAR 2, SelPrev
.noLeft
    lda pressed
    and #BTN_RIGHT
    beq .noRight
    FAR 2, SelNext
.noRight
    lda pressed
    and #BTN_DOWN
    beq .after
    FAR 2, DropItem
    jmp .moved              ; no pickup this frame: the TIA has not seen the dropped item yet
.fireUp
    lda prev                ; ---- released this frame, and nothing else was done with it
    and #BTN_FIRE
    beq .move
    lda cancel
    bne .move
    FAR 2, UseItem
.move
    jsr MovePlayer
.after
    FAR 2, ShotTick
    FAR 2, Pickup
    lda room
    cmp #ROOM_PLANE
    bne .moved
    FAR 2, PlaneStep
    jmp .after2
.moved
    cmp #ROOM_MAZE
    bne .notMazeStep
    FAR 2, MazeStep
    jmp .after2
.notMazeStep
    cmp #ROOM_NIGHTCLUB
    bne .zones
    FAR 2, Walkers
    jmp .after2
.zones
    cmp #ROOM_BELL
    bcs .exitsToo
    sec
    sbc #ROOM_VILLAGE
    cmp #17                 ; the village, the forest and the dinner room
    bcs .after2
.exitsToo
    lda room
    pha
    FAR 2, VillageStep
    pla
    cmp room
    beq .after2
    ora #$80                ; he walked through an exit: the room is loaded at the frame boundary (Overscan), where
    sta talk                ; the stack is empty. talk = $80 | the room he left
.after2
.done
    jsr FluteTick
    jsr BuildRows
    jsr HudPrep
    jsr IsRat               ; the dungeon's rats: did player 1 end a step in a wall? (see SnakeStep)
    bcc .noRatHit
    lda CXP1FB
    and #$80
    tax
    lda snakePose
    and #$7F
    sta snakePose
    txa
    ora snakePose
    sta snakePose
.noRatHit
    sta CXCLR               ; both latches (CXP0FB, CXPPMM) were read above; they now collect the next frame
    jmp SfxTick

ReadInput subroutine
    lda buttons
    sta prev
    lda SWCHA
    eor #$FF
    and #$F0
    sta buttons
    bit INPT4
    bmi .noFire
    lda buttons
    ora #BTN_FIRE
    sta buttons
.noFire
    lda prev
    eor #$FF
    and buttons
    sta pressed
    rts

; ---- inventory
; ---- movement
; Walls are the TIA's job. He moves one pixel on each held axis per frame; the frame is drawn there; the next Logic
; reads CXP0FB (player 0 over playfield, pixel exact) and, if it hit, puts him back where the last free frame had him.
; No wall tables, no probes: a few cycles instead of ~700. Costs: one frame of latency, and when pushing at a wall
; he is drawn one pixel into it for that frame. A single axis that hit stays off until released (so a wall does not
; flicker) and is retried every 16th frame (so he walks into a gap that slid under him, or a gate that opened).
; A DIAGONAL that hit does not say which axis it was, so the next frames try the horizontal part alone, then the
; vertical part alone (`probe`), and only the axis that hit is blocked: he slides along the wall at full speed.
Collide subroutine
    lda room
    cmp #ROOM_BELL
    bcs .ball
    sec
    sbc #ROOM_VILLAGE
    cmp #17
    bcc .ball               ; in the zones the ball is a wall too (it plugs a closed exit)
    lda CXP0FB
    and #$80
    jmp .withBall
.ball
    lda CXP0FB
.withBall
    and #$C0
    beq .free
    lda room
    sec
    sbc #ROOM_FOREST1
    cmp #7
    bcs .notBush
    jsr InBush              ; he is in a bush: that is what he touched (no wall is near enough to a bush)
    bcs .free
    bcc .wall
.notBush
    lda room                ; the gallery has nothing but pits inside its walls, and pits do not stop anybody
    cmp #ROOM_GALLERY
    bne .wall
    lda px
    sec
    sbc #6
    cmp #143
    bcs .wall
    lda py
    sec
    sbc #9
    cmp #127
    bcc .free
.wall
    lda opx
    sta px
    lda opy
    sta py                  ; back to the last free spot
    lda probe
    bne .probeHit
    lda moving
    and #BTN_UP|BTN_DOWN
    beq .single
    lda moving
    and #BTN_LEFT|BTN_RIGHT
    beq .single
    lda #1                  ; a diagonal hit: which part was it?
    sta probe
    rts
.single
    lda blocked
    ora moving              ; moving = the direction(s) that were tried
    sta blocked
    rts
.probeHit
    lda blocked
    ora moving
    sta blocked
    ldx probe
    lda #2                  ; the horizontal part hit: the vertical one is tried next
    cpx #1
    beq .setProbe
    lda #0                  ; the vertical part hit as well (a corner): done
.setProbe
    sta probe
    rts
.free
    lda px
    sta opx
    lda py
    sta opy
    lda probe
    beq .rts
    cmp #1
    bne .end
    lda buttons             ; the horizontal part alone was free: the vertical one was the wall
    and #BTN_UP|BTN_DOWN
    ora blocked
    sta blocked
.end
    lda #0
    sta probe
.rts
    rts

MovePlayer subroutine
    lda buttons
    and blocked
    sta blocked             ; released: free again
    lda frame
    and #15
    bne .try
    sta blocked             ; every 16th frame everything gets another go
.try
    lda buttons
    eor blocked             ; blocked is a subset of buttons: what is held and not blocked
    and #$F0
    bne .some
    sta probe
    rts
.some
    sta tmp
    lda probe
    beq .all
    cmp #1
    bne .vert
    lda tmp                 ; probing: the horizontal part alone ...
    and #BTN_LEFT|BTN_RIGHT
    bne .pick
    beq .all
.vert
    lda tmp                 ; ... then the vertical part alone
    and #BTN_UP|BTN_DOWN
    bne .pick
.all
    lda tmp
.pick
    sta moving
    and #BTN_RIGHT
    beq .noRight
    lda face
    and #$F7
    sta face
    inc px
    jmp .vertical
.noRight
    lda moving
    and #BTN_LEFT
    beq .vertical
    lda face
    ora #8
    sta face
    dec px
.vertical
    lda moving
    and #BTN_UP
    beq .down
    lda py
    bne .up
    lda moving
    and #~BTN_UP
    sta moving              ; top of the screen
    jmp .step
.up
    dec py
    jmp .step
.down
    lda moving
    and #BTN_DOWN
    beq .step
    inc py
.step
    lda moving              ; face: bit 3 mirrors the sprite; the high nibble keeps the last direction he moved
    and #$F0                ; (standing still keeps it)
    beq .keep
    sta tmp
    lda face
    and #$0F
    ora tmp
    sta face
.keep
.rts
    rts

; ---- tables the kernel reads
BuildRows subroutine
    ldx #20
    lda #0
.clear
    sta rowItem,x
    dex
    bpl .clear
    ldx #0                  ; the two spare slots, x 0: what the lower halves in this room look like, plain and lit
    lda room
    sec
    sbc #ROOM_STORE
    cmp #3
    bcs .notThree
    tax
    inx
    bne .legs
.notThree
    lda room
    cmp #ROOM_VILLAGE
    beq .hole
    cmp #ROOM_FOREST1
    bne .legs
.hole
    ldx #4
.legs
    lda LowerA,x
    sta fid+SLOT_LOW
    lda LowerB,x
    sta fid+SLOT_LOW+1
    ldx #N_SLOTS
.slot
    lda fid,x
    beq .next
    ldy fr,x
    txa
    sta rowItem,y
    lda fid,x
    and #$1F
    cmp #ID_BARTENDER
    bcc .next               ; an item, the save point, the bonfire: one row
    cmp #ID_SLOT
    bcs .next               ; a stone's place, a snake
    lda room
    cmp #ROOM_DINNER
    bcc .person
    cmp #ROOM_TESTROOM
    bne .next               ; everything in the temple
.person
    iny                     ; a person: the lower half is another object, on the row below, with x = 0: it is
    lda fid,x               ; drawn where the upper half put player 1. One of two spare slots, by colour
    and #LIT
    beq .normal
    lda #SLOT_LOW+1
    bne .low
.normal
    lda #SLOT_LOW
.low
    sta rowItem,y
.next
    dex
    bne .slot
    rts

LowerA:                     ; anywhere, the store, the cemetery, the square, the two rooms with the passage
    .byte ID_LOWER, ID_BIGWHIP_LO, ID_GHOST_LO, ID_LOWER, ID_LOWER
LowerB:
    .byte ID_LOWER|LIT, ID_BIGFLUTE_LO|LIT, ID_GHOST_LO|LIT, ID_STATUE_LO|LIT, ID_HOLE_LO|LIT

HudPrep subroutine
    ldx #0
.icon
    txa
    asl
    tay
    lda inv,x
    and #$0F
    asl
    asl
    asl
    sta icon,y
    lda #>Icons
    sta icon+1,y
    inx
    cpx #MAX_INV
    bcc .icon
    lda nInv
    beq .none
    lda sel                 ; the ball goes under the selected glyph (glyphs 2-5 of the six)
    asl
    asl
    asl
    clc
    adc #HUD_X+16+CURADJ
    bne .setX
.none
    lda #0
.setX
    sta ulX
.colour
    lda buttons
    and #BTN_FIRE
    beq .idle
    lda cancel
    bne .cancelled
    lda #COL_ARMED
    bne .set
.cancelled
    lda #COL_CANCEL
    bne .set
.idle
    lda #COL_SEL
.set
    sta ulCol
    rts

; ---- the forest. Five stones are under five of the 28 bushes, which ones follows from `seed`. Walking under one takes
; it. In the last room they go into the five slots, left to right, and with the fifth the door opens.
ForestStep subroutine
    lda prog
    cmp #PR_TEMPLE
    bcc .notDone
    lda #$BF                ; the door is open: all five found, all five in
    sta stones
.notDone
    lda seed
    bne .seeded
    lda INTIM
    eor frame
    ora #1
    sta seed
.seeded
    lda room
    cmp #ROOM_FOREST8
    beq .door
    cmp #ROOM_FOREST1
    beq .noSnake            ; no snakes where he comes in, nor in the man's room (nor at the temple door, above)
    cmp #ROOM_FOREST5
    beq .noSnake
    jsr SnakeStep
.noSnake
    jsr InBushMiddle
    bcc .rts
    sta tmp                 ; the bush, 0-3
    lda room
    sec
    sbc #ROOM_FOREST1
    asl
    asl
    clc
    adc tmp
    sta tmp                 ; of the 28
    lda seed
    lsr
    lsr
    lsr
    cmp #28
    bcc .first
    sbc #28
.first
    sta tmp2                ; where stone 0 is
    ldx #0
.stone
    lda tmp2
    cmp tmp
    bne .next
    lda stones
    and StoneBit,x
    bne .rts                ; he has had this one
    lda stones
    ora StoneBit,x
    sta stones
    jmp .beep               ; in RAM only: the game saves when he walks through the open door
.next
    lda seed
    and #3
    tay
    lda tmp2
    clc
    adc StoneStep,y         ; steps that share nothing with 28: five different bushes
    cmp #28
    bcc .in
    sbc #28
.in
    sta tmp2
    inx
    cpx #5
    bne .stone
.rts
    rts

.door
    lda stones
    lsr
    lsr
    lsr
    lsr
    lsr
    sta tmp                 ; how many are in
    ldx #5
.paint
    lda #ID_SLOT|$80
    cpx tmp
    beq .empty              ; slot x is the x-th: the ones up to tmp are filled
    bcc .full
    ldy tmp
    iny
    sty tmp2
    cpx tmp2
    bne .empty
    lda frame               ; the next one to fill blinks
    and #16
    beq .dark
.full
    lda #ID_SLOT|LIT|$80
    bne .empty
.dark
    lda #ID_SLOT|$80
.empty
    sta fid,x
    dex
    bne .paint
    ldx tmp
    cpx #5
    bne .closed
    lda prog
    cmp #PR_TEMPLE
    bcs .open
    lda #PR_TEMPLE
    sta prog
.open
    lda #1
    sta gate
    rts
.closed
    lda #0
    sta gate
    inx                     ; the slot that takes the next stone
    lda px
    sec
    sbc fx,x
    sec
    sbc #BIAS-5
    cmp #13
    bcs .rts
    lda fr,x
    asl
    asl
    asl
    sec
    sbc py
    clc
    adc #7
    cmp #23
    bcs .rts
    lda stones              ; does he carry one? found, less what is in already
    ldy #0
    ldx #5
.count
    lsr
    bcc .zero
    iny
.zero
    dex
    bne .count
    cpy tmp
    beq .rts
    lda stones
    clc
    adc #$20
    sta stones
.beep
    lda #SFX_OK
    jmp PlaySfx

StoneBit:
    .byte 1, 2, 4, 8, 16
StoneStep:
    .byte 3, 5, 9, 11

; Is he in a bush of this room? InBush: any part of him; InBushMiddle: the middle of him. C=1: yes, and A = which of the
; four (two in the left half, each followed by its mirror image).
InBushMiddle subroutine
    lda px
    clc
    adc #3
    sta tmp
    sta tmp2
    lda py
    clc
    adc #8
    tay
    sty dropR
    jmp BushTest
InBush subroutine
    lda px
    sta tmp                 ; his first pixel ...
    clc
    adc #PW-1
    sta tmp2                ; ... and his last
    lda py
    clc
    adc #PH-1
    tay                     ; Y: his last line
    lda py
    sta dropR               ; dropR: his first
BushTest subroutine
    lda room
    sec
    sbc #ROOM_FOREST1
    asl
    asl
    asl
    tax
    jsr .one
    bcs .zero
    txa
    clc
    adc #4
    tax
    jsr .one
    bcs .two
    rts
.zero
    cmp #1                  ; A = 0 the bush, 1 its mirror image
    bne .is0
    sec
    rts
.is0
    lda #0
    sec
    rts
.two
    clc
    adc #2
    sec
    rts
.one                        ; bush at Bushes,x: C=1 if the box meets it, with A = 0, or its mirror image, with A = 1
    tya
    cmp Bushes+2,x
    bcc .no
    lda Bushes+3,x
    cmp dropR
    bcc .no
    lda tmp2
    cmp Bushes,x
    bcc .mirror
    lda Bushes+1,x
    cmp tmp
    bcc .mirror
    lda #0
    sec
    rts
.mirror
    lda #159
    sec
    sbc Bushes,x            ; the image's last pixel
    cmp tmp
    bcc .no
    lda #159
    sec
    sbc Bushes+1,x          ; and its first
    sta iter
    lda tmp2
    cmp iter
    bcc .no
    lda #1
    sec
    rts
.no
    clc
    rts

    include "../gen/bush.inc"

; ---- the dinner room. The doors are shut until the key is found under one of the six lids. `seed` picks one of 16 ways
; the dishes can be laid, 0 = not laid yet.
DinnerStep subroutine
    lda hp                  ; bitten: he blinks for a while
    and #$3F
    beq .calm
    lda frame
    lsr
    bcc .calm
    dec hp
.calm
    lda prog
    cmp #PR_DINNER
    bcc .closed
    lda #1
    sta gate
    rts
.closed
    lda #0
    sta gate
    lda py
    cmp #8
    bcs .inside
    lda #8                  ; he came in through the door that has just shut
    sta py
    sta opy
.inside
    ldx #N_SLOTS
.beetle                     ; the beetle lives here, but on the floor only once the meal is over
    lda seed
    bne .laid
    lda fid,x
    and #$1F
    cmp #ID_BEETLE
    bne .notIt
    lda #0
    sta fid,x
.notIt
    dex
    bne .beetle
    lda INTIM
    eor frame
    adc px
    ora #$10
    sta seed
    rts
.laid
.dish
    lda fid,x
    and #$1F
    cmp #ID_DISH
    bne .next
    lda fx,x                ; is he touching it?
    clc
    adc #BIAS+7
    sec
    sbc px
    cmp #PW+7
    bcs .next
    lda fr,x
    asl
    asl
    asl
    adc #7
    sec
    sbc py
    cmp #PH+5
    bcc .lift
.next
    dex
    bne .dish
    rts

.lift
    lda fr,x                ; which dish, from its row
    ldy #5
.which
    cmp DishRow,y
    beq .found
    dey
    bne .which
.found
    tya
    lsr
    php                     ; C: the high nibble
    sta tmp
    lda seed
    and #15
    sta tmp2
    asl
    adc tmp2
    adc tmp
    tay
    lda DishLay,y
    plp
    bcc .low
    lsr
    lsr
    lsr
    lsr
.low
    and #3
    beq .empty
    cmp #2
    beq .key
    bcs .found3
    ; -- a snake
    lda #ID_DISHSNAKE|$80
    sta fid,x
    lda face
    lsr
    bcs .beep               ; the flute is playing: it does not bite
    lda hp
    clc
    adc #$40+55
    sta hp
    lda #SFX_WRONG
    jmp PlaySfx
.found3                     ; -- the beetle, unless he has it already
    ldy #MAX_INV-1
.own
    lda inv,y
    and #$0F
    cmp #ID_BEETLE
    beq .empty
    dey
    bpl .own
    lda #ID_BEETLE|$80      ; a floor item, once he has stepped off it
    sta fid,x
    bne .beep
.empty
    lda #ID_PLATE|$80
    sta fid,x
    lda #SFX_NO
    jmp PlaySfx
.key
    lda #ID_DISHKEY|$80
    sta fid,x
    ldy #N_SLOTS            ; the meal is over: the other lids go
.clear
    lda fid,y
    and #$1F
    cmp #ID_DISH
    bne .kept
    lda #0
    sta fid,y
.kept
    dey
    bne .clear
    lda #PR_DINNER
    sta prog
    lda #1
    sta saveStep
.beep
    lda #SFX_OK
    jmp PlaySfx

DishRow:
    .byte 5, 7, 9, 11, 13, 15
DishLay:                    ; two dishes a byte. 0 nothing, 1 a snake, 2 the key, 3 the beetle
    .byte $03, $01, $21
    .byte $13, $21, $00
    .byte $01, $30, $12
    .byte $00, $31, $12
    .byte $03, $10, $12
    .byte $30, $12, $10
    .byte $12, $01, $30
    .byte $01, $21, $03
    .byte $30, $01, $21
    .byte $30, $11, $20
    .byte $13, $20, $10
    .byte $20, $13, $10
    .byte $20, $03, $11
    .byte $13, $02, $01
    .byte $20, $11, $30
    .byte $01, $32, $01

; ---- the snake. snakeY is in lines (its top is 2 lines further down), about two lines every three frames; from 160 up it is out
; of the room, waiting to come in. It takes the top three object slots, one per room row it touches, all with the same
; id: the display draws that id from the snake's own graphics, on whatever line it is. Only the first slot has an x.
SnakeStep subroutine
    lda snakeX
    bne .have
    jsr .fresh
    jsr IsRat
    bcc .snakeIn
    FAR 2, RatSpot          ; (a rat is in the room when he comes in)
    jmp .have
.snakeIn
    lda room                ; ... and a snake is on its way down: from the top, but not over the door he comes in by
    cmp #ROOM_DUNGEON_A
    bcc .have
    ldy #0
    cmp #ROOM_DUNGEON_C
    bcc .startY
    ldy #56
.startY
    sty snakeY
.have
    jsr IsRat
    bcc .crawl
    FAR 2, RatStep          ; rooms B and D: a rat, which follows him (bank 3)
    jmp .body
.crawl
    lda frame               ; a line on 21 of every 32 frames: 5 of every 8, and one more
    and #31
    cmp #1
    beq .move
    and #7
    tax
    lda SnakePace,x
    beq .body
.move
    inc snakeY
    lda snakeY
    cmp #160
    bne .body
    jsr .fresh              ; it has left by the bottom: again, from the top, somewhere else
.body
    jsr .freeAll
    lda snakeY
    cmp #160
    bcc .inRoom
    jmp .wear               ; not in the room (yet)
.inRoom
    sta tmp                 ; its top line
    lda fid+N_SLOTS
    ora fid+N_SLOTS-1
    ora fid+N_SLOTS-2
    beq .slots
    jmp .wear               ; something he dropped has one of the slots: no snake until it is gone
.slots
    lda fid+1               ; no x: the display places it in vblank. Unless something was dropped in the room, which
    ora fid+2               ; moves player 1 to draw itself: then the snake's first row moves it back
    ora fid+3
    ora fid+4
    beq .alone
    lda snakeX
.alone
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
    sta rowItem,y           ; at once: it is drawn this frame, and BuildRows only comes after that
    lda #ID_SNAKE
    sta fid,x
    dex
    iny
    cpy #20
    beq .placed             ; the rest of it is below the room
    cpx #N_SLOTS-2
    bcs .rows
.placed
    ; -- the shot
    lda shn
    beq .bite
    lda shd
    and #SH_BACK
    bne .bite
    lda shx
    sec
    sbc snakeX
    sec
    sbc #BIAS-2
    cmp #11
    bcs .bite
    lda tmp
    sec
    sbc shy
    clc
    adc #16
    cmp #18
    bcs .bite
    jmp .killed
.bite
    lda hp
    and #$3F
    bne .wear               ; he was just bitten
    lda face
    lsr
    bcs .wear               ; the flute is playing: snakes leave him alone
    lda px
    sec
    sbc snakeX
    sec
    sbc #BIAS-4
    cmp #11
    bcs .wear
    lda tmp
    sec
    sbc py
    clc
    adc #13
    cmp #25
    bcs .wear
    lda hp
    clc
    adc #$40+55
    sta hp
    lda #SFX_WRONG
    jsr PlaySfx
.wear
    lda hp                  ; the time he can't be bitten runs out
    and #$3F
    beq .rts
    lda frame
    lsr
    bcc .rts
    dec hp
.rts
    rts

.freeAll
    ldx #N_SLOTS
    jsr .free
    ldx #N_SLOTS-1
    jsr .free
    ldx #N_SLOTS-2
.free                       ; slot X, if it is the snake's: empty, to be filled in again
    lda fid,x
    and #$1E
    cmp #ID_SNAKE
    bne .kept
    ldy fr,x
    txa
    cmp rowItem,y
    bne .noRow
    lda #0
    sta rowItem,y
.noRow
    lda #0
    sta fid,x
.kept
    rts

.killed
    lda shd
    and #SH_BOOM
    beq .bullet
    lda shd
    ora #SH_BACK
    sta shd
    lda #$FF
    sta shn
    bne .gone
.bullet
    lda #0
    sta shn
.gone
    lda #SFX_OK
    jsr PlaySfx
    ; fall through: a new one, after the wait
.fresh
    jsr .freeAll
    lda #161
    sta snakeY
    lda INTIM               ; a new x, 14..108 as the objects count it. Not from the frame counter alone: a trip down
    eor frame               ; the room always takes the same time, so it would come back next to where it was
    clc
    adc px
    adc py
    eor snakeX
.roll
    sta tmp                 ; x*5 + 37 mod 128 goes through all 128 values, so this always lands in range
    asl
    asl
    clc
    adc tmp
    clc
    adc #37
    and #127
    cmp #14
    bcc .roll
    cmp #109
    bcs .roll
    sta snakeX
    rts


SnakePace:
    .byte 1, 0, 1, 1, 0, 1, 1, 0

IsRat subroutine            ; C = 1: this is a room with a rat in it (the dungeon's B and D)
    lda room
    cmp #ROOM_DUNGEON_A
    bcc .no
    sbc #ROOM_DUNGEON_A
    and #2
    cmp #2
.no
    rts

; ---- out of hearts: GAME OVER, and the zone from the start. Stones are lost, unless the door is already open.
ZoneOver subroutine
    lda #DLG_GAMEOVER
    sta msg
    FAR DIALOG_BANK, DialogShow
    lda prog
    cmp #PR_TEMPLE
    bcs .door
    lda #0
    sta stones
    sta seed
.door
    lda face
    and #$FE
    sta face
    lda room
    cmp #ROOM_DINNER
    bcc .forest
    lda prog
    cmp #PR_IDOL
    bcc .toDoor
    lda #ROOM_DUNGEON       ; the door is shut for good: from the foot of the ladder
    ldx #32
    ldy #72
    bne .put
.toDoor
    lda #ROOM_FOREST8       ; the temple: back to the jungle door
    ldx #77
    ldy #32
    bne .put
.forest
    lda #ROOM_FOREST1
    ldx #HOLE_X-22
    ldy #HOLE_ROW*8
.put
    sta room
    stx px
    stx opx
    sty py
    sty opy
    lda #0
    sta seed
    sta AUDV0
    sta hp
    sta shn
    sta blocked
    sta probe
    sta talk
    lda #1
    sta cancel              ; the press that closed the message is not a use of the item
    jsr LoadRoom
    jsr BuildRows
    jsr HudPrep
    sta CXCLR
    jmp MainLoop

; ---- sound
; The flute, on voice 1 while bit 0 of `face` is on: 32 notes of 16 frames. The place in the tune is the frame counter,
; with bit 1 of `face` on top of it for the second half.
FluteTick subroutine
    lda face
    lsr
    bcc .off
    ldx #MAX_INV-1
.have
    lda inv,x
    and #$0F
    cmp #ID_FLUTE
    beq .play
    dex
    bpl .have
    lda face                ; he has put it down
    and #$FE
    sta face
.off
    lda #0
    sta AUDV1
    rts
.play
    lda frame
    bne .note
    lda face                ; the counter came round: the other half of the tune
    eor #2
    sta face
.note
    lda face
    and #2
    asl
    asl
    asl
    sta tmp
    lda frame
    lsr
    lsr
    lsr
    lsr
    ora tmp
    tax
    lda FluteTune,x
    cmp #$FF
    beq .off                ; a breath
    ldx #4
    cmp #$80
    bcc .voice
    ldx #12
.voice
    stx AUDC1
    and #$1F
    sta AUDF1
    lda frame               ; the reed's wobble
    and #4
    clc
    adc #3
    sta AUDV1
    rts

; Phrygian dominant, on the notes the TIA has in tune. Bits 0-4 AUDF, bit 7: AUDC 12 instead of 4, $FF: silence.
FN0 = $1F
FN1 = $89
FN2 = $18
FN3 = $17
FN4 = $86
FN5 = $13
FN6 = $11
FN7 = $0F
FluteTune:
    .byte FN4, FN4, FN3, FN2, FN3, FN4, FN5, FN4
    .byte FN3, FN2, FN1, FN2, FN0, FN0, FN0, $FF
    .byte FN4, FN5, FN6, FN7, FN6, FN5, FN4, FN5
    .byte FN3, FN2, FN1, FN2, FN1, FN0, FN0, $FF

PlaySfx subroutine          ; A = effect; keeps X
    tay
    lda SfxC,y
    sta AUDC0
    lda SfxF,y
    sta AUDF0
    lda SfxLen,y
    sta sfxT
    lda #8
    sta AUDV0
    rts

SfxTick subroutine
    lda sfxT
    beq .off
    dec sfxT
    rts
.off
    lda #0
    sta AUDV0
    rts

; ---- the nightclub. Talk to the bartender: he says who the seller is (that person's colour changes). Talk to the
; seller: a beep, and the plane. Talk to anybody else: buzz, GAME OVER, back to the title.
NpcTalk subroutine          ; `talk` = the id of what was touched, and its slot in the high nibble
    lda room
    cmp #ROOM_RITUAL
    bne .notRitual
    lda #DLG_WHIP_NEEDED    ; the altar: with the idol the door shuts for good, and the whip is bought in the village
    sta msg
    FAR DIALOG_BANK, DialogShow
    jmp .noCoin
.notRitual
    lda room
    cmp #ROOM_DUNGEON_A
    bcc .notDungeon
    lda #ROOM_MINE          ; the dungeon: the ladder in the room the sun room named leads to the mine cart, saved first
    sta room
    lda #1
    sta saveStep
    lda #0
    sta talk                ; (the ladder's slot would stay in it, and the bridge would send him back to the mine: any room from the
    jmp EnterAt             ; dungeon on is this ladder)
.notDungeon
    lda room
    cmp #ROOM_FOREST5
    bne .notForest
    lda #DLG_STONES
    sta msg
    FAR DIALOG_BANK, DialogShow
    inc msg                 ; and its second page
    FAR DIALOG_BANK, DialogShow
    jmp .noCoin
.notForest
    sec
    sbc #ROOM_VILLAGE
    cmp #8
    bcs .club
    asl                     ; room * 6 + slot - 1: what this person says
    sta tmp
    asl
    clc
    adc tmp
    sta tmp
    lda talk
    clc
    adc tmp
    tax
    lda VilTalk-1,x
    beq .silent
    sta msg
    FAR DIALOG_BANK, DialogShow
    lda msg
    cmp #DLG_MAYOR
    bne .said
    inc msg                 ; he has a second page
    FAR DIALOG_BANK, DialogShow
.said
    lda #0
    sta AUDV0
    FAR 2, CoinTalk
    bcc .noCoin
    FAR 1, CoinElsewhere
    bcs .noCoin
    FAR 2, CoinSpawn
.noCoin
    sta CXCLR
.silent
    lda #0
    sta talk
    rts
.club
    ldx talk
    lda #0
    sta talk
    lda fid,x
    and #$1F
    cmp #ID_BARTENDER
    beq .bartender
    cmp #ID_GUARD
    beq .caught
    sec
    sbc #ID_PATRON
    and #3                  ; patron 0-3
    sta tmp
    lda npcWho
    and #3
    cmp tmp
    beq .right
.caught                     ; ---- wrong patron, or the guard: the buzz (NpcFinish follows when it has ended)
    lda #SFX_WRONG
    jsr PlaySfx
    lda npcWho
    ora #NPC_WRONG
    sta npcWho
    rts
.right                      ; ---- right: the beep (NpcFinish then changes the room once it has ended)
    lda #SFX_OK
    jsr PlaySfx
    lda npcWho
    ora #NPC_RIGHT
    sta npcWho
    rts
.bartender                  ; ---- "THIS IS THE SELLER", and the seller changes colour
    lda #DLG_SELLER
    sta msg
    FAR DIALOG_BANK, DialogShow
    lda #0
    sta AUDV0
    lda npcWho
    ora #$80
    sta npcWho
    and #3
    clc
    adc #ID_PATRON
    sta tmp                 ; his id
    ldx #N_SLOTS
.find
    lda fid,x
    and #$1F
    cmp tmp
    bne .nextSlot
    lda fid,x
    ora #LIT                ; the same glyph in another colour
    sta fid,x
.nextSlot
    dex
    bne .find
    sta CXCLR
    rts

VilTalk:                    ; the village: 6 slots per room
    ds 6, 0
    .byte DLG_CURSE_TOWN, DLG_FORGET, DLG_DAMN, DLG_FORGET, DLG_DAMN, 0
    .byte DLG_PRIEST, DLG_PRAY, DLG_REPENT, DLG_PRAY, DLG_REPENT, DLG_PRAY
    .byte 0, DLG_COZY, DLG_AFRAID, DLG_COZY, DLG_AFRAID, 0
    .byte DLG_MAYOR, DLG_EVIL, DLG_WHERE, 0, 0, 0
    ds 12, 0
    .byte 0, DLG_WELCOME, DLG_GOOD_PLACE, DLG_PEACE, 0, 0

NpcFinish subroutine        ; the beep or the buzz is over
    lda room
    cmp #ROOM_MAZE
    bne .notMaze
    lda mazeStep
    cmp #4
    beq .advance            ; four right in a row: out of the forest
    FAR 2, MazeCentre       ; otherwise the next clearing, or the first one again
    rts
.notMaze
    lda npcWho
    and #NPC_WRONG
    beq .advance
    lda room
    bne .restart            ; caught by the guard: the room starts again
    lda #DLG_GAMEOVER       ; the nightclub: GAME OVER, until fire, and back to the title
    sta msg
    FAR DIALOG_BANK, DialogShow
    lda #0
    sta AUDV0
    pla                     ; not to the frame that called us
    pla
    jmp ColdStart
.restart
    jmp EnterAt
.advance                    ; the right person, the boat: the next room, and the game is saved there
    lda #0
    sta hp                  ; (the plane's guard used this byte: the forest starts with all its hearts)
    inc room
    lda #1
    sta saveStep
    jmp EnterAt

EnterAt subroutine          ; the player at the start of room `room`
    lda #76
    ldx room
    cpx #ROOM_PLANE
    bne .startX
    lda #29                 ; the plane: tile 3 of the bottom row (the middle one is a seat)
.startX
    ldy #152-PH
    cpx #ROOM_VILLAGE
    bne .start
    ldy #72                 ; the village entrance: in the middle
.start
    sta px
    sta opx
    sty py
    sty opy
    lda #0
    sta shn
    sta blocked
    sta probe
    sta CXCLR
    jmp LoadRoom

NewGame subroutine          ; defaults into RAM and into the key. Bank 0 drives, banks 1 and 7 do the parts.
    FAR 1, NewResetRam
    lda noKey
    bne .rts
    lda #1
    sta iter
.item
    jsr CopyDefault
    FAR 1, PutEntry
    inc iter
    lda iter
    cmp #N_ITEMS+1
    bcc .item
    FAR 1, NewSave
.rts
    rts

LoadRoom subroutine         ; fixed objects and the world items of room `room` (the walls are tables the kernel reads)
    lda #0
    sta talked
    sta ghostT
    sta tombs
    ldx #N_SLOTS
.clear
    sta fid,x
    dex
    bne .clear
    jsr LoadStatic
    FAR 1, LoadItems
    lda frame               ; who the seller is, which slot has the boat: decided by nothing but the moment
    and #7
    sta npcWho              ; (bits 0-2: the seller / the slot with the boat, 5-6: an answer is playing, 7: the seller was pointed out)
    lda room
    cmp #ROOM_PLANE
    bne .noPlane
    FAR 2, PlaneInit
.noPlane
    lda room
    cmp #ROOM_MAZE
    bne .noMaze
    FAR 2, MazeInit
.noMaze
    rts


