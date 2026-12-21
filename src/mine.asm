; ==============================================================================
; The mine cart (bank 3): the last mini-game, with its own kernel and frame loop like the river. The cart sits at the
; bottom and steers left and right while the track scrolls down it: walls in a reflected playfield (a wall hit loses
; all three hearts and starts it again), enemy carts riding in the track (touching one costs a heart) that the shot,
; fired straight up, kills. After MC_SECONDS it is won. Bank 0 calls MineCart and gets C=0 (won) or C=1 (RESET).
;
; The picture is the river's status (16 lines) and 176 lines of track: 23 rows of 8 lines, scrolled by ms (0-7) one
; line at a time, so the first row shows only its last ms lines and the last one its first 8-ms. Per row, the
; playfield comes out of a dictionary by the row's id (mT), and three pointers into one page of patterns (MtPage), one
; per sprite, are made ahead in the row's own lines: the cart (player 0) and the shot (missile 0) by where their top
; line is to this row's, the enemy (player 1) by whether the row has one. A row with an enemy spends its lines 1 and 2
; putting player 1 at its x, like the floor items of the rooms.
; The room's RAM is free meanwhile: the rows' ids and enemies live where the floor objects do.
; ==============================================================================

RESMP0      = $28           ; (the missile is not tied to the player)
RESMP1      = $29
MC_SECONDS  = 90
MC_STEER    = 13            ; the cart moves 1 pixel a frame plus this many 256ths: 1.05 (it was 1.5: 30% less)
MC_MAXX     = 152
CART_T      = 150           ; the cart's top line in the track, and its height
CART_H      = 12
SHOT_H      = 6
    PCOL $44
COL_FOE     = PCV           ; the enemies, the zig-zagger and the one that waits
    PCOL $CA
COL_LURK    = PCV
EXADJ       = 24            ; mE and the lanes hold an enemy's x minus this (what the divide loop of its line 1 wants: never 0)
LURK_ROW    = 9             ; a lurker starts to zig-zag when its row gets this far down

mT          = fid           ; the 23 rows' ids, row 0 the newest (top). Bit 7 is never set
mE          = rowItem       ; and the x of the enemy riding in each, 0 = none

mlife       = mk
msec        = mk+1
mfc         = mk+2
mrng        = mk+3
mpause      = mk+4
ms          = curX          ; the scroll
mx          = nCurX         ; the cart's x
macc        = nId           ; the fraction of its movement
mwon        = row
mcp         = row8          ; where the chunk being laid is
mfire       = shd           ; the button was down last frame
macs        = fr0+4         ; the fraction of the track's speed
mrail       = fr0+5         ; the joystick up or down is held: frames, for the chunk-chunk of the rail gaps
mshot       = shy           ; the shot's top line + 1, 200 = no shot
mshx        = shx

cptr        = pptr          ; the cart's, the enemy's and the shot's pattern for the row being drawn (the page is fixed)
eptr        = iptr
sptr        = nIptr
nC          = icon          ; the same, low bytes, of the next row
nE          = icon+1
nM          = icon+2
nid         = icon+3        ; the next row's id and enemy (x - EXADJ, 0 = none)
nex         = icon+4
pk          = icon+5        ; the row being made ready, and its distance from the top of the screen (8 * row + ms)
mq          = icon+6
ncl         = icon+7        ; the next row's enemy colour
mPF0        = iter          ; the first row's playfield and entry, worked out in the vblank
mPF1        = dropR
mPF2        = msg
mY0         = curId
mEl         = npcWho
mEh         = fr0+3

MineCart subroutine
    jsr MtInit
    lda #0
    sta sfxT
    sta AUDV0
    sta AUDV1
MineLoop:
MineResume = MineLoop
    lda #2
    sta VBLANK
    sta VSYNC
    sta WSYNC
    sta WSYNC
    sta WSYNC
    lda #0
    sta VSYNC
    lda #T_VBLANK
    sta TIM64T
    jsr MtSetup
.vblank
    lda INTIM
    bne .vblank
    jsr MtPicture
    lda #RV_T_OVER
    sta TIM64T
    jsr MtLogic
    bcs .leave
.over
    lda INTIM
    bne .over
    sta WSYNC
    jmp MineLoop
.leave                      ; X = 0: won, else RESET
    lda #0
    sta AUDV0
    sta AUDV1
    sta shn
    cpx #1
    rts

MtInit subroutine
    lda #0
    sta ms
    sta msec
    sta mfc
    sta mpause
    sta mwon
    sta macc
    sta mfire
    sta mcp
    sta macs
    ldx #22
.clear
    sta mE,x
    sta mT,x
    dex
    bpl .clear
    lda #3
    sta mlife
    lda #76
    sta mx
    lda #200
    sta mshot
    rts

MtRand subroutine           ; A = a random byte
    lda mrng
    eor frame
    bne .seed
    lda #$5B
.seed
    lsr
    bcc .noTap
    eor #$B8
.noTap
    sta mrng
    rts

MtNewRow subroutine         ; row 0 gets the next row of the chunk being laid
    ldy mcp
    lda MtChunk,y
    cmp #$FF
    bne .have
    jsr MtRand              ; the chunk is done: another, by chance
    and #3
    tax
    ldy MtStart,x
    lda MtChunk,y
.have
    iny
    sty mcp
    tax
    and #$1F
    sta mT
    lda #0
    sta mE
    txa
    bpl .rts
    and #$40                ; a bat: its row says so, with bit 6 for good (it stays a bat) and bit 7 while it waits
    sta tmp2
    asl
    ora tmp2
    ora mT
    sta mT
    txa
    and #$1F
    tax
    jsr MtRand
    and #1
    bne .right
    lda MtEnL,x
    jmp .store
.right
    lda MtEnR,x
.store
    sta tmp
    lda mrng                ; and a way to go first, by chance (bit 7)
    asl
    and #$80
    ora tmp
    sta mE
.rts
    rts

; ---- vertical blank: registers, the three sprites in place, the first rows made ready
MtSetup subroutine
    lda #0
    sta GRP0
    sta GRP1
    sta ENAM0
    sta ENAM1
    sta ENABL
    sta REFP0
    sta REFP1
    sta VDELP0
    sta VDELP1
    sta NUSIZ1
    sta PF0
    sta PF1
    sta PF2
    sta COLUBK
    lda #$10                ; the shot is 2 pixels wide
    sta NUSIZ0
    sta RESMP0
    sta RESMP1
    lda #1
    sta CTRLPF
    PCOL $2C
    lda #PCV
    sta COLUP0
    PCOL $44
    lda #PCV
    sta COLUP1
    lda mx
    ldx #0
    jsr RvPos
    lda mshx
    ldx #2
    jsr RvPos
    lda mE                  ; the first row's enemy, if it shows
    and #$7F
    beq .none
    clc
    adc #EXADJ
    bne .put
.none
    lda #80
.put
    ldx #1
    jsr RvPos
    sta WSYNC
    sta HMOVE
    sta WSYNC
    sta HMCLR
    lda #>MtPage
    sta cptr+1
    sta eptr+1
    sta sptr+1
    lda ms
    beq .noHead
    sta mq                  ; row 0 is the first on the screen, shown from its line 8 - ms
    lda #0
    sta pk
    jsr MtPrep
    jsr MtCopy
    lda ms
    clc
    adc #8
    sta mq
    lda #1
    sta pk
    jsr MtPrep
    jmp MtFirst
.noHead                     ; row 1 is the first, from its line 0
    lda #8
    sta mq
    lda #1
    sta pk
    jsr MtPrep
    jsr MtCopy
    lda #16
    sta mq
    lda #2
    sta pk
    jmp MtFirst

MtFirst subroutine          ; what the picture's first line needs: the playfield of the row it starts in, and where
    lda ms
    beq .r1
    lda mT
    jmp .pf
.r1
    lda mT+1
.pf
    and #$1F
    tax
    lda MtPF0,x
    sta mPF0
    lda MtPF1,x
    sta mPF1
    lda MtPF2,x
    sta mPF2
    lda #8
    sec
    sbc ms
    and #7
    tay
    sty mY0
    lda MtEntHi,y
    sta mEh
    lda MtEntLo,y
    sta mEl
    rts

MtCopy subroutine           ; the next row's pointers are the ones to draw
    lda nC
    sta cptr
    lda nE
    sta eptr
    lda nM
    sta sptr
    rts

MtPrep subroutine
    jsr MtPrepE
    jsr MtPrepK
    jsr MtPrepC
    jmp MtPrepM

MtPrepE subroutine          ; the row pk: its playfield id, and its enemy (this runs in the picture: only A and X, Y is the line)
    ldx pk
    lda mT,x
    sta nid                 ; (bits 7 and 6: a bat's row, taken off by MtPrepK, a few lines on)
    lda mE,x
    beq .none
    and #$7F
    sta nex
    lda #<MtFoe
    sta nE
    rts
.none
    sta nex
    lda #<MtZero
    sta nE
    rts

MtPrepK subroutine          ; the kind of enemy: the zig-zagger is a red crab, the one that waits (and goes on, once it moves) a green bat
    lda nid
    cmp #$40
    bcs .lurk
    lda #COL_FOE
    sta ncl
    rts
.lurk
    and #$1F
    sta nid
    lda #COL_LURK
    sta ncl
    lda nex
    beq .rts
    lda #<MtLurk
    sta nE
.rts
    rts

MtPrepC subroutine          ; the cart's pattern, read from where its top line is to this row's
    lda mq
    sec
    sbc #CART_T+1
    cmp #CART_H+7
    bcs .none
    adc #<MtCart+1
    sta nC
    rts
.none
    lda #<MtZero
    sta nC
    rts

MtPrepM subroutine          ; and the shot's
    lda mq
    sec
    sbc mshot
    cmp #SHOT_H+7
    bcs .none
    adc #<MtShot+1
    sta nM
    rts
.none
    lda #<MtZero
    sta nM
    rts

; ---- the picture: the river's status, then the track. What its first line needs was worked out in the vblank: the
; status' last line is all there is for these few instructions
MtPicture subroutine
    ldx mlife
    lda #MC_SECONDS+7
    sec
    sbc msec
    lsr
    lsr
    lsr
    tay
    jsr RvStatus
    PCOL $F2
    lda #PCV                ; brown walls, a dark floor
    sta COLUPF
    PCOL $02
    lda #PCV
    sta COLUBK
    lda mPF0                ; the playfield of the first row
    sta PF0
    lda mPF1
    sta PF1
    lda mPF2
    sta PF2
    ldy mY0                 ; the line of the row where the picture starts (0 = the row's start)
    lda mEh
    pha
    lda mEl
    pha
    lda (eptr),y
    tax
    lda (cptr),y
    rts                     ; into the row

MtEntLo:    .byte <(MtRow-1), <(MtL1p-1), <(MtL2p-1), <(MtL3-1), <(MtL4-1), <(MtL5-1), <(MtL6-1), <(MtL7-1)
MtEntHi:    .byte >(MtRow-1), >(MtL1p-1), >(MtL2p-1), >(MtL3-1), >(MtL4-1), >(MtL5-1), >(MtL6-1), >(MtL7-1)

    MAC MTLINE              ; a line of a row: the graphics of this one are in A (cart) and X (enemy), the next one's are got
        sta WSYNC
        sta GRP0
        stx GRP1
        lda (sptr),y
        sta ENAM0
        iny
        lda (eptr),y
        tax
        lda (cptr),y
    ENDM

    MAC MTLINEC             ; the same, with a routine {1} called once they are written (it keeps Y): the next rows' pointers
        sta WSYNC
        sta GRP0
        stx GRP1
        lda (sptr),y
        sta ENAM0
        jsr {1}
        iny
        lda (eptr),y
        tax
        lda (cptr),y
    ENDM

MtRow                       ; line 0 of a row: its playfield
    sta WSYNC
    sta GRP0
    stx GRP1
    ldx nid
    lda MtPF0,x
    sta PF0
    lda MtPF1,x
    sta PF1
    lda MtPF2,x
    sta PF2
    iny
    lda nex
    bne MtFoeRow
    lda (eptr),y
    tax
    lda (cptr),y
MtL1p MTLINE
MtL2p MTLINE
    jmp MtL3
MtFoeRow                    ; line 1: player 1 to the enemy (the row after a row that had one is cleaned up by the glyph)
    lda (eptr),y
    tax
    lda (cptr),y
    sta WSYNC
    sta GRP0
    stx GRP1
    lda nex
    sec
MtDiv
    sbc #15
    bcs MtDiv
    eor #7                  ; the rest, in pixels, by the fine movement (it blanks 8 pixels on the left of the next line:
    asl                     ; the walls are dark enough for that not to show)
    asl
    asl
    asl
    sta HMP1
    sta RESP1
    sta WSYNC               ; line 2
    sta HMOVE
    lda ncl
    sta COLUP1
    iny
    lda (cptr),y
    sta GRP0
    lda (eptr),y
    sta GRP1
    lda (sptr),y
    sta ENAM0
    iny
    lda (eptr),y
    tax
    lda (cptr),y
MtL3 MTLINEC MtPrepE
MtL4 MTLINEC MtPrepC
MtL5 MTLINEC MtPrepM
MtL6 MTLINEC MtPrepK
MtL7                          ; the last line: the next row's pointers, and on to it
    sta WSYNC
    sta GRP0
    stx GRP1
    lda (sptr),y
    sta ENAM0
    lda nE
    sta eptr
    lda nC
    sta cptr
    lda nM
    sta sptr
    inc pk
    lda mq
    clc
    adc #8
    sta mq
    lda pk
    cmp #23
    beq .tail
    ldy #0
    lda (eptr),y
    tax
    lda (cptr),y
    jmp MtRow
.tail                       ; the last row (22): its playfield, and as many lines as the first one left out
    sta WSYNC
    lda #0
    sta GRP0
    sta GRP1
    sta ENAM0
    ldx nid
    lda MtPF0,x
    sta PF0
    lda MtPF1,x
    sta PF1
    lda MtPF2,x
    sta PF2
    lda #7
    sec
    sbc ms
    tax
    beq .end
.l
    sta WSYNC
    dex
    bne .l
.end
    sta WSYNC
    lda #2
    sta VBLANK
    lda #0
    sta PF0
    sta PF1
    sta PF2
    sta COLUBK
    rts

; ---- overscan. C=1: leave (X = 0 won, X = 1 RESET)
MtLogic subroutine
    inc frame
    lda grace
    beq .armed
    dec grace
    jmp .noReset
.armed
    lda SWCHB
    and #3                  ; RESET or SELECT: out (the caller reads which, and the game goes on or starts again)
    eor #3
    beq .noReset
    ldx #1
    sec
    rts
.noReset
    lda sfxT
    beq .quiet
    dec sfxT
    jmp .sounded
.quiet
    sta AUDV0
.sounded
    lda mpause
    beq .play
    dec mpause
    bne .idle
    lda mwon
    beq .again
    ldx #0
    sec
    rts
.again
    jsr MtInit              ; three hearts gone, or a wall: from the start
.idle
    jmp .out
.play
    bit CXP0FB
    bpl .free
    lda #0                  ; a wall: all of them
    sta mlife
    beq .dead
.free
    bit CXPPMM
    bpl .steer
    jsr MtCartHit
    bcc .steer
    lda #1                  ; the crash
    jsr MtSfx
    dec mlife
    bne .steer
.dead
    lda #1
    jsr MtSfx
    lda #90
    sta mpause
    jmp .out
.steer
    ldx #1                  ; pixels this frame: 1, or 2 when the fraction overflows
    lda macc
    clc
    adc #MC_STEER
    sta macc
    bcc .one
    inx
.one
    stx tmp
    lda SWCHA
    bmi .notRight
    lda mx
    clc
    adc tmp
    cmp #MC_MAXX+1
    bcc .putR
    lda #MC_MAXX
.putR
    sta mx
    jmp .fire
.notRight
    asl
    bmi .fire
    lda mx
    sec
    sbc tmp
    bcs .putL
    lda #0
.putL
    sta mx
.fire
    lda INPT4
    bmi .up
    lda mfire
    bne .shot
    lda #1
    sta mfire
    lda mshot
    cmp #200
    bcc .shot
    lda mx                  ; a new one, from the cart's middle
    clc
    adc #4
    sta mshx
    lda #CART_T-SHOT_H+1
    sta mshot
    lda #0                  ; the blip
    jsr MtSfx
    jmp .shot
.up
    lda #0
    sta mfire
.shot
    lda mshot
    cmp #200
    bcs .scroll
    sec
    sbc #4                  ; four lines up a frame; gone at the top
    beq .gone
    bcs .moved
.gone
    lda #200
.moved
    sta mshot
    jsr MtShotHit
.scroll
    jsr MtFoes
    lda msec                ; the track: a line a frame, and a little more every 8 seconds (up to 1.6)
    lsr
    lsr
    lsr
    tax
    lda #1                  ; lines a frame, and (in 256ths) the rest
    sta tmp
    lda SWCHA               ; up: 20% faster, down: 20% slower
    and #$30
    cmp #$30
    beq .rolling
    sta tmp2
    inc mrail               ; the gaps in the rail: chunk-chunk, a pair every 16 frames
    lda mrail
    and #15
    beq .chunk
    cmp #5
    bne .nochunk
.chunk
    lda #2
    jsr MtSfx
.nochunk
    lda tmp2
    and #$10
    beq .faster
    cpx #5                  ; (the slow ones start under a line a frame)
    lda #0
    rol
    sta tmp
    lda MtSlow,x
    jmp .speed
.faster
    lda MtFast,x
    jmp .speed
.rolling
    lda #15                 ; (the next pair starts at once)
    sta mrail
    lda MtSpeed,x
.speed
    clc
    adc macs
    sta macs
    lda ms
    adc tmp
    sta ms
    cmp #8
    bcc .time
    sbc #8
    sta ms
    ldx #22
.shift
    lda mT-1,x
    sta mT,x
    lda mE-1,x
    sta mE,x
    dex
    bne .shift
    jsr MtNewRow
.time
    inc mfc
    lda mfc
    cmp #FPS
    bcc .out
    lda #0
    sta mfc
    inc msec
    lda msec
    cmp #MC_SECONDS
    bcc .out
    lda #1
    sta mwon
    lda #90
    sta mpause
    lda #3
    jsr RvSfx
.out
    sta CXCLR
    clc
    rts

MtFoes subroutine           ; the enemies keep to the open part of their row (the left one of two, if they are in it, else the
    ldx #21                 ; right one). Zig-zaggers go a pixel every other frame between its two ends, bit 7 of mE being the
.row                        ; way (left). A lurker (bit 7 of its row's id in mT) waits, then turns into one of them, going first to the cart's side
    lda mE,x
    bne .some
    jmp .next
.some
    sta tmp2                ; x and its way
    lda mT,x
    sta mPF0
    and #$1F
    tay
    lda tmp2
    and #$7F
    cmp MtH1,y
    beq .one
    bcs .two
.one
    lda MtL1,y
    sta mPF1
    lda MtH1,y
    jmp .range
.two
    lda MtL2,y
    sta mPF1
    lda MtH2,y
.range
    sta mPF2
    lda mPF0
    bmi .lurk
    lda frame
    and #1
    bne .next
    lda tmp2
    bmi .toLeft
    clc                     ; right: a pixel, and at the end of the row it turns
    adc #1
    cmp mPF2
    bcc .put
    lda mPF2
    ora #$80
    bne .put
.toLeft
    and #$7F
    cmp mPF1
    beq .turn
    bcc .turn
    sbc #1
    ora #$80
    bne .put
.lurk
    cpx #LURK_ROW
    bcc .next               ; (not near enough yet)
    lda mT,x                ; near: it zig-zags from now on (still a bat: bit 6 stays)
    and #$7F
    sta mT,x
    lda mx                  ; and starts toward the side the cart is on (bit 7: left)
    sec
    sbc #EXADJ
    cmp tmp2
    lda tmp2
    bcs .put                ; (right, or straight above it)
    ora #$80
    bne .put
.turn
    lda mPF1
.put
    sta mE,x
.next
    dex
    bmi .rts
    jmp .row
.rts
    rts

; the generated tables, and in them the page of patterns, which has to start on a page: it goes here, right after the last of the code
; that fits before one (the routines after it are not in the way of its alignment)
    include "../gen/mine.inc"

MtSfx subroutine            ; A = 0 the shot, 1 a crash (a wall, or an enemy), 2 a gap in the rail
    tay
    lda MtSfxC,y
    sta AUDC0
    lda MtSfxF,y
    sta AUDF0
    lda MtSfxT,y
    sta sfxT
    lda MtSfxV,y
    sta AUDV0
    rts

MtSfxC:     .byte 4, 8, 6           ; the shot, a crash, a gap in the rail
MtSfxF:     .byte 6, 18, 20
MtSfxT:     .byte 5, 24, 4
MtSfxV:     .byte 6, 12, 12
MtSpeed:    .byte 0, 14, 28, 42, 56, 70, 84, 98, 112, 126, 140, 154     ; the track's speed above a line a frame, in 256ths, by every 8 seconds
MtFast:     .byte 51, 68, 85, 102, 118, 135, 152, 169, 186, 202, 219, 236      ; and with the joystick up: 20% more
MtSlow:     .byte 205, 216, 227, 238, 250, 5, 16, 27, 38, 50, 61, 72      ; and down: 20% less (under a line a frame for the first five)

MtCartHit subroutine        ; C=1: an enemy is at the cart: it is gone
    lda #CART_T+8
    sec
    sbc ms
    lsr
    lsr
    lsr
    tax                     ; the first row the cart is in, and the next two
    ldy #3
.row
    lda mE,x
    beq .next
    and #$7F
    clc
    adc #EXADJ
    sta tmp2
    lda mx
    sec
    sbc tmp2
    clc
    adc #7
    cmp #15
    bcs .next
    lda #0
    sta mE,x
    sec
    rts
.next
    inx
    dey
    bne .row
    clc
    rts

MtShotHit subroutine        ; the shot against the rows its top and its bottom are in
    lda mshot
    clc
    adc #7
    sec
    sbc ms
    lsr
    lsr
    lsr
    tax
    ldy #2
.row
    lda mE,x
    beq .next
    and #$7F
    clc
    adc #EXADJ
    sta tmp2
    lda mshx
    sec
    sbc tmp2
    clc
    adc #2
    cmp #10
    bcs .next
    lda #0
    sta mE,x
    lda #200                ; the shot stops
    sta mshot
    lda #3                  ; SFX_OK
    jmp RvSfx
.next
    inx
    dey
    bne .row
    rts


