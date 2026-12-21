; ==============================================================================
; TEMPLE OF FATE 2600 - 32K, F4 bankswitching (8 banks of 4K), NTSC
;   code first:  bank 0  kernel, game logic and what the kernel reads (PF0/PF1, sprites, HUD)
;                bank 1  SaveKey, text screens (called with FAR from bank 0)
;   free:        banks 2-6
;   last:        bank 7  the room display again, with the Temple's maps
; Every bank has the boot stub: a real 2600 may power up in any bank, so reset in any of them
; must reach bank 0. Calls into banks 1 and 7 go through FAR and always return through bank 0,
; so those banks never call each other.
; ==============================================================================
    processor 6502
    IFNCONST TV
TV = 0                  ; NTSC; the Makefile builds the others with -DTV=1 (PAL) and -DTV=2 (PAL60)
    ENDIF
    include "vcs.inc"
    include "../gen/room.inc"
    include "ram.inc"
    include "macros.inc"
    include "bridge.inc"

; ---- buttons, as ReadInput builds them
BTN_FIRE    = $01
BTN_UP      = $10
BTN_DOWN    = $20
BTN_LEFT    = $40
BTN_RIGHT   = $80

; ---- timer values for the blank areas (NTSC: 37 lines above the picture, 30 below). The picture is 192 lines in every
; standard: PAL (312 lines, 50 Hz) has 25 more blank lines above it and 25 below, which are 30 more timer ticks of 64 cycles
; each. FPS is the frames in a second: the "seconds" of the mine cart and of the river count them.
    IF TV == 1
PAL_EXTRA   = 30            ; (above the picture; below it one tick less, as the lines are not a whole number of ticks)
PAL_EXTRA_O = 29
PAL_FIX     = 1             ; (the bridge's and the ending's frames come out a line short with it)
FPS         = 50
    ELSE
PAL_EXTRA   = 0
PAL_EXTRA_O = 0
PAL_FIX     = 0
FPS         = 60
    ENDIF
T_VBLANK    = 44 + PAL_EXTRA
T_OVER      = 36 + PAL_EXTRA_O

HEART_X     = 100       ; the forest's HP, in the HUD
BIAS        = 24        ; items are positioned from inside a line, 9 cycles (27 pixels) later than
                        ; the textbook routine, which lands 3 pixels right of its x.
                        ; Item x in RAM is screen x - BIAS, so that 0 can mean "no item".
POSADJ      = 3         ; PosObj puts the sprite this many pixels right of x, so it takes x-3
PW          = 6         ; player width in pixels, the first PW columns of the 8 bit sprite
PH          = 16        ; player height in lines (art/sprites.txt)
MAX_INV     = 4
REARM_X     = 24        ; a checkpoint or dropped item is live again this far (pixels) from it,
REARM_Y     = 16        ; left/right and up/down
GRACE_FRAMES = FPS     ; RESET is ignored this long after boot
CURADJ      = 1         ; the ball strobe lands a pixel left of a player's: the cursor x is adjusted
TX_TITLE1   = 5         ; string ids of the title screen (text.asm TxLo)
TX_TITLE2   = 6
TX_COPY1    = 7
TX_COPY2    = 8
    PCOL $1E
COL_TITLE   = PCV
    PCOL $0A
COL_COPY    = PCV
    PCOL $2C
COL_RING    = PCV       ; the player and the items around him
SHOT_W      = $10       ; NUSIZ0 bits 4-5: the missile is 2 pixels wide
SH_BOOM     = 1         ; shd: a boomerang (the whip's), comes back
SH_BACK     = 2         ; shd: on its way back
SHOT_STEPS_W = 18       ; frames out for the whip (at 2 pixels: 36)
SHOT_SPEED_W = 2
SHOT_STEPS_G = 80       ; frames for a bullet (at 3 pixels: 240, so the wall or the edge ends it)
SHOT_SPEED_G = 3
SHOT_MAXX   = 142       ; x - 8 below this: inside the room
SHOT_MAXY   = 154       ; y - 2 below this
HUD_X       = 48        ; left edge of the first of the six HUD glyphs

; ---- colours (NTSC)
    PCOL $3E
COL_PLAYER  = PCV
    PCOL $1E
COL_ITEM    = PCV
    PCOL $1E
COL_HUD     = PCV
    PCOL $0C
COL_SEP     = PCV
    PCOL $0E
COL_SEL     = PCV       ; underline: idle
    PCOL $1E
COL_ARMED   = PCV       ; fire held, will use the item on release
    PCOL $42
COL_CANCEL  = PCV       ; fire held, but you changed the item: release does nothing

; ---- item ids
ID_BEETLE      = 1
ID_WHIP     = 2
ID_CAMERA    = 3
ID_REVOLVER = 4
ID_COIN     = 5         ; earned in the village, spent in the store
ID_FLUTE    = 6
ID_SHOVEL   = 7
ID_COMPASS  = 8
; a floor object's byte: bits 0-4 the id, bit 5 walking left, bit 6 LIT, bit 7 disarmed
ID_BONFIRE  = 9         ; one row, and nothing happens when he touches it ...
ID_CHECK    = 9         ; ... except in the test room, where this object is a save point
ID_LOWER    = 10        ; the lower half of a person
ID_BARTENDER = 11       ; ids from here on are two rows tall: this is the upper half, the lower one is drawn on the
ID_PATRON   = 12        ; row below by a spare slot (SLOT_LOW, or the one after it when LIT)
ID_GUARD    = 16        ; the guard of the plane
ID_PRIEST   = 17
ID_MAYOR    = 18
ID_STATUE   = 19
ID_GHOST    = 20
ID_BIGWHIP  = 21        ; what the store shows
ID_BIGFLUTE = 22
ID_HOLE     = 23        ; the passage between the village and the forest
ID_STATUE_LO = 24       ; the lower halves that are not a person's legs
ID_GHOST_LO = 25
ID_BIGWHIP_LO = 26
ID_BIGFLUTE_LO = 27
ID_HOLE_LO  = 28
ID_SNAKE    = 30        ; a room row with (part of) the snake in it
ID_SLOT     = 29        ; a place for a stone at the temple door (one row)
    PCOL $E2
COL_FOREST  = PCV       ; the maze: olive brown ground
    PCOL $C6
COL_TREES   = PCV
    PCOL $26
COL_CABIN   = PCV       ; the plane's walls and seats, and its slot markers (the ball can only be the playfield's colour)
MK_LX       = 12        ; x of the left slot markers (missile 1) and of the right ones (the ball): a tile inside the walls
MK_RX       = 140
NPC_WRONG   = $40       ; in npcWho: the buzz is playing, GAME OVER follows
NPC_RIGHT   = $20       ; in npcWho: the beep is playing, the plane follows
NPC_PENDING = $60
N_SLOTS     = 7         ; floor object slots 1..N_SLOTS
SLOT_LOW    = 8         ; the spare slots of the lower halves (never scanned for pickup: x is always 0)
LIT         = $40       ; or-ed into a floor object's byte: the patron the bartender has pointed out (another colour)

; ---- sound effects
SFX_PICK    = 0
SFX_SWAP    = 1
SFX_USE     = 2
SFX_OK      = 3
SFX_NO      = 4
SFX_DROP    = 5
SFX_WRONG   = 6

; ---- progress (prog). It only goes up: a door is open and a puzzle is off if prog has reached its number.
PR_PASSAGE  = 1         ; the compass opened the passage from the village to the forest
PR_TEMPLE   = 2         ; the five stones opened the temple door
PR_DINNER   = 3         ; found the key in the dinner room
PR_BELL     = 4         ; finished the bells, and has the camera
PR_HALL     = 5         ; turned the statues: the way down to the gallery is open
PR_GALLERY  = 6         ; crossed the dark gallery
PR_IDOL     = 7         ; took the idol: the ladder to the dungeon is open
PR_CLOCK    = 8         ; took the clock from the vault (kept in the game, not in a password: those keep three bits)
PR_MAX      = 7

; the dinner room's objects (only the temple's display has pictures for them)
ID_DISH     = 20        ; a covered dish
ID_PLATE    = 21        ; the lid is off and there was nothing
ID_DISHKEY  = 9         ; ... there was the key
ID_DISHSNAKE = 10       ; ... there was a snake

ID_BELL     = 11        ; four of them, 11-14: one glyph, each id its colour (LIT: ringing)
ID_IDOL     = 15
ID_LADDER   = 16
ID_STATUE_L = 17        ; a statue looking left, and the same one looking right
ID_STATUE_R = 18
ID_BOOKS    = 19
ID_TILE     = 22        ; the temple: a solid bar (the sun room's lit tile)
FACE_INSECT = 4         ; face bit 2: the insect room is solved (it is saved in bit 2 of the flags)
ID_CLOCK    = 29        ; the dungeon's wall room (the temple's glyph for id 29; the forest has its stone slot there)

FOREST_BANK = 4         ; the display again, with the second set of maps (tools/splice.py)
DIALOG_BANK = 5         ; dialog text and its display (dialog.asm)
    include "../gen/dialogid.inc"
DISPLAY_BANK = 6        ; the room kernel and the wall maps (display.asm)
TEMPLE_BANK = 7         ; the display again, with the third set of maps
HOMESPOT    = $FFF4     ; reading it selects bank 0
FARCALL     = $FFE6     ; X = bank, farVec = routine (ends with RTS), see STUB
FARJMP      = $FFF0
farVec      = nIptr     ; dead outside the picture and the vblank

    MAC BANK
        org {1} * $1000
        rorg $F000
    ENDM

    MAC STUB                ; in every bank, at the same addresses
        org {1} * $1000 + $FE0
        rorg $FFE0
        lda HOMESPOT        ; reset: always continue in bank 0
        jmp ColdStart
        lda $FFF4,x         ; FARCALL: switch to bank X ...
        jsr FARJMP          ; ... whose copy of this runs the routine ...
        lda HOMESPOT        ; ... and the way back is through bank 0 again
        rts
        jmp (farVec)
        org {1} * $1000 + $FFC
        rorg $FFFC
        .word $FFE0, $FFE0
    ENDM

    seg code
    BANK 0
    include "game.asm"
    include "data.asm"
    include "objects.asm"
    echo "bank 0 ends at", .
    IF . > $FFE0
        ERR "bank 0 is full"
    ENDIF
    STUB 0
    BANK 1                  ; SaveKey, text screens and what they read. Called with FAR.
    include "../gen/pwfont.inc"     ; first: it wants a page of its own, and the bank starts on one
    include "savekey.asm"
    include "text.asm"
    include "password.asm"
    include "tbells.asm"
    echo "bank 1 ends at", .
    IF . > $FFE0
        ERR "bank 1 is full"
    ENDIF
    STUB 1
    BANK 2                  ; the inventory and the weapons. Called with FAR.
    include "items.asm"
    include "dungeon.asm"
    include "temple.asm"
    echo "bank 2 ends at", .
    IF . > $FFE0
        ERR "bank 2 is full"
    ENDIF
    STUB 2
    BANK 3                  ; the river mini-game: its own kernel and frame loop
    include "river.asm"
    include "mine.asm"
    include "liftpic.asm"
    echo "bank 3 ends at", .
    IF . > $FFE0
        ERR "bank 3 is full"
    ENDIF
    STUB 3
    BANK 4                  ; replaced after assembly by bank 6 of the MAPSET=1 build
    STUB 4
    BANK 5                  ; the dialogs
    include "dialog.asm"
    include "intro.asm"
    include "lift.asm"
    include "brlogic.asm"
    echo "bank 5 ends at", .
    IF . > $FFE0
        ERR "bank 5 is full"
    ENDIF
    STUB 5
    BANK 6                  ; the room display and the wall maps
    include "display.asm"
    echo "bank 6 ends at", .
    IF . > $FFE0
        ERR "bank 6 is full"
    ENDIF
    STUB 6
    BANK 7                  ; replaced after assembly by bank 6 of the MAPSET=2 build
    STUB 7
