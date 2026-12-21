; the rope bridge (bridge.asm, brlogic.asm): numbers and the room's RAM, which is the room's own and free while it runs
BR_SKY      = 28            ; pairs of lines: of sky, of posts, of the ropes (the figures come next, 8 pairs)
BR_POST     = 8
BR_ROPE     = 2
BR_TOP      = BR_SKY+BR_POST+BR_ROPE    ; the pair the figures' top rows are on
BR_DECK     = BR_TOP+8      ; the deck (2 pairs), and the cliffs below it
BR_END      = 88
BR_MIDDLE   = 148           ; the player's x
BR_FROM     = 40            ; the pack's x at the start (the first of three, 16 apart), and where it has got to to be on him
BR_TO       = 104
BR_STEP     = 28            ; frames for the pack to go a pixel: 64 pixels, about 30 seconds
BR_CUT      = 128           ; the ropes are cut when the high byte of what has been cut gets here
BR_POWER    = 128           ; the most power; a press is 16, and one is lost a frame

    PCOL $84
COL_SKY     = PCV
    PCOL $F4
COL_WOOD    = PCV
    PCOL $08
COL_ROCK    = PCV
    PCOL $44
COL_TIMER   = PCV
    PCOL $1E
COL_POWER   = PCV

bpow        = fid           ; the power
bcl         = fid+1         ; what has been cut of the ropes (16 bits, 128 * 256 cuts them)
bch         = fid+2
bex         = fid+3         ; the pack's x
btic        = fid+4         ; frames to its next pixel
bst         = fid+5         ; 0 the game, 1 the bridge falling, 2 won (waiting), 3 lost (waiting)
bpause      = fid+6
bfire       = fid+7         ; the button was down
bfall       = fid+8         ; pairs of lines the bridge has fallen
bswing      = fid+9         ; 0 or 9: the machete's picture
bfc         = fid+10        ; frames
tn          = fid+11        ; the bars: time, power, ropes, in cells
pn          = fid+12
rn          = fid+13
g0          = fid+14        ; the next pair's pictures
g1          = fid+15
btop        = fid+16        ; the pair the pack's top row is on
bdk         = fid+17        ; the deck's playfield (it is gone when the ropes are cut) and its colour
bdc         = fid+18
bres        = fid+19        ; how it ended: 0 won, 1 RESET
; the ending (ending.asm, in the forest's display bank at a fixed place) uses the room's RAM: the castle, 23 rows of 8 cells
en          = fid
EN_ROWS     = 23
ef          = fr0+3         ; (en takes fid's 10 bytes, fx's 10, and fr0's first 3)
ehi         = fr0+4         ; frames, 256 at a time, and which of those
ern         = fr0+5         ; a random number
esun        = fr0+6         ; 0 = the castle's time; then the sun's steps (a step is 16 frames: a row up)
EN_SUNEND   = 19            ; the steps (+1) until it is up and has stayed a moment: 8 rows come in, 7 more up, 3 of stillness
EN_CALM     = 60            ; frames of calm before it starts to crumble; it goes on for 3 * 256
EN_BASE     = $FE80         ; where the ending is in bank 4: EnInit, EnFrame, EnLogic as three JMPs

; the lift, the easter egg on the title screen (lift.asm in bank 5, liftpic.asm in bank 3, the driver in bank 0): it uses the
; room's RAM, which nobody has on the title screen
lhy         = fid           ; the top line of the hero
lsub        = fid+1         ; frames to his next line up
lfl         = fid+2         ; 0 while he rises, then the frames the ark has glowed
lnote       = fid+3         ; the melody note that is playing ($FF = a rest)
ltun        = fid+4         ; where it is in LiftTune
lwait       = fid+5         ; frames left in the note
lcnt        = fid+6         ; frames shown (for the blinking)
lseq        = fid+7         ; how much of the code has been pressed
lheld       = fid+8         ; the directions held in the last frame
lcol        = fid+9         ; the lift's colour in this frame

LIFT_TOP    = 144           ; the hero's top line on the base (which starts at line 160), and at the ark
LIFT_END    = 64
LIFT_STEP   = 6             ; frames to a line up: 80 lines in 480 frames, the length of the tune
LIFT_FLASH  = 120           ; frames the ark glows
    PCOL $44
COL_LIFT    = PCV
    PCOL $48
COL_LIFT2   = PCV

