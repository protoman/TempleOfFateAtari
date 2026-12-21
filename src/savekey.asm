; ==============================================================================
; SaveKey (24LC256 on the RIGHT port: SDA = pin 3, SCL = pin 4). Optional: without one the game uses passwords.
; I2C primitives from Rockbot (the author's S.A.V.I.O.R. kernel). A line is pulled low by
; making its SWACNT bit an output (the SWCHA latch stays 0), released otherwise.
;
; Layout at SK_BASE (one 64 byte page = never crosses a write page):
;   +0  header, 8 bytes: 'T' 'D' version, room, px, py, flags (bit 0 gate, bits 4-7 progress), checksum
;   +8  carried items, MAX_INV bytes: id | uses << 4 (uses 7 = no limit), compact, 0 = empty
;   +16 world items, 4 bytes each, by item id 1..N_ITEMS: id|uses, room, x, row
;       room ROOM_INV = carried, ROOM_GONE = used up. x is screen x minus BIAS.
; Items are read into the 4 floor slots when you enter a room (LoadRoom), only those whose room
; is this one. FlushItems writes the slots and the inventory back, header last.
; $7E00 does not clash with Rockbot ($7F40) or S.A.V.I.O.R. ($7F80/$7FE0). Before a public release
; ask for a slot in the AtariVox/SaveKey address list.
; ==============================================================================

SK_SDA      = $04
SK_SCL      = $08
SK_BOTH     = SK_SDA|SK_SCL
SK_CTRL_W   = $A0
SK_CTRL_R   = $A1

SK_BASE     = $7E00
SK_HDR      = SK_BASE
SK_INV      = SK_BASE+8
SK_ITEMS    = SK_BASE+16
SK_VER      = 4        ; 4: progress is in the flags. An older save is not read
N_ITEMS     = 8
ROOM_INV    = $FE
ROOM_GONE   = $FF

; scratch: dead outside the picture and vblank (see ram.inc)
SkBuf       = icon      ; 8 bytes
SkB         = row
SkT         = row8
SkL         = curId
SkN         = curX

SkStart subroutine
    lda #SK_SDA
    sta SWACNT
    lda #SK_BOTH
    sta SWACNT
    rts

SkStop subroutine
    lda #SK_BOTH
    sta SWACNT
    lda #SK_SDA
    sta SWACNT
    lda #0
    sta SWACNT
    rts

SkRestart subroutine
    lda #SK_SCL
    sta SWACNT
    lda #0
    sta SWACNT
    jmp SkStart

SkSend subroutine           ; send A, C=0 when the chip ACKed
    sta SkB
    ldx #8
.bit
    asl SkB
    ldy #SK_BOTH
    bcc .out
    ldy #SK_SCL
.out
    sty SWACNT
    tya
    and #SK_SDA
    sta SWACNT
    sty SWACNT
    dex
    bne .bit
    lda #SK_SCL
    sta SWACNT
    lda #0
    sta SWACNT
    lda SWCHA
    and #SK_SDA
    sta SkT
    lda #SK_SCL
    sta SWACNT
    lda #SK_BOTH
    sta SWACNT
    lda SkT
    cmp #1
    rts

SkRecv subroutine           ; receive into A; C=1 on entry: NACK (last byte)
    lda #0
    rol
    sta SkT
    lda #SK_SCL
    sta SWACNT
    ldx #8
.bit
    lda #0
    sta SWACNT
    lda SWCHA
    and #SK_SDA
    cmp #1
    rol SkB
    lda #SK_SCL
    sta SWACNT
    dex
    bne .bit
    ldy #SK_BOTH
    lda SkT
    beq .ack
    ldy #SK_SCL
.ack
    sty SWACNT
    tya
    and #SK_SDA
    sta SWACNT
    sty SWACNT
    lda #SK_SCL
    sta SWACNT
    lda SkB
    rts

; Open a transfer at address A (high), X (low). The chip does not answer while it finishes a
; write (a few ms), so the control byte is retried. C=1: no key.
    MAC SKOPENW             ; A, X = address: start a write at it. C=1: the chip did not answer. A macro: one level less on the stack of a save.
    sta tmp
    stx tmp2
    lda #250
    sta SkL
.try
    lda #0
    sta SWCHA
    sta SWACNT
    lda #SK_SDA             ; SkStart, inline: one level less on the deepest stack path
    sta SWACNT
    lda #SK_BOTH
    sta SWACNT
    lda #SK_CTRL_W
    jsr SkSend
    bcc .acked
    jsr SkStop
    dec SkL
    bne .try
    sec
    jmp .opened
.acked
    lda tmp
    jsr SkSend
    lda tmp2
    jsr SkSend
    clc
.opened
    ENDM

SkGet subroutine            ; A, X = address, Y = length (<= 8) -> SkBuf. C=1: failed
    sty SkN
    SKOPENW
    bcs .rts
    jsr SkRestart
    lda #SK_CTRL_R
    jsr SkSend
    ldy #0
.read
    sty SkL
    tya
    clc
    adc #1
    cmp SkN                 ; C=1 on the last byte: NACK it
    jsr SkRecv
    ldy SkL
    sta SkBuf,y
    iny
    cpy SkN
    bne .read
    jsr SkStop
    clc
.rts
    rts

SkPut subroutine            ; A, X = address, Y = length (<= 8, inside one page) <- SkBuf
    sty SkN
    SKOPENW
    bcs .rts
    ldy #0
.write
    sty SkL
    lda SkBuf,y
    jsr SkSend
    ldy SkL
    iny
    cpy SkN
    bne .write
    jsr SkStop
    clc
.rts
    rts

; Never run. Stella plugs a SaveKey into the right port only when the ROM holds the opening
; bytes of the usual i2c.inc driver, which this one does not use.
    .byte $a9,$08,$8d,$80,$02,$a9,$0c,$8d,$81

SkDetect subroutine         ; C=1: no SaveKey
    lda #>SK_HDR
    ldx #<SK_HDR
    SKOPENW
    bcs .rts
    jsr SkStop
    clc
.rts
    rts

EntryAddr subroutine        ; iter (1..) -> A, X = address of that item's world entry
    lda iter
    sec
    sbc #1
    asl
    asl
    clc
    adc #<SK_ITEMS
    tax
    lda #>SK_ITEMS
    rts

EntryRoom subroutine        ; A = where item `iter` is (its entry's room byte). C = 1: the key could not be read
    jsr EntryAddr
    ldy #4
    jsr SkGet
    lda SkBuf+1
    rts

; ---- header and inventory
SaveHeader subroutine
    lda #'T
    sta SkBuf
    lda #'D
    sta SkBuf+1
    lda #SK_VER
    sta SkBuf+2
    lda room
    sta SkBuf+3
    lda px
    sta SkBuf+4
    lda py
    sta SkBuf+5
    lda prog
    asl
    asl
    asl
    asl
    ora gate
    sta SkBuf+6
    lda face                ; (bit 2: the insect room is solved)
    and #FACE_INSECT
    ora SkBuf+6
    sta SkBuf+6
    ldx #6
    lda #$A5
.sum
    eor SkBuf,x
    dex
    bpl .sum
    sta SkBuf+7
    lda #>SK_HDR
    ldx #<SK_HDR
    ldy #8
    jmp SkPut

SaveInv subroutine
    ldx #MAX_INV-1
.copy
    lda inv,x
    sta SkBuf,x
    dex
    bpl .copy
    lda #>SK_INV
    ldx #<SK_INV
    ldy #MAX_INV
    jmp SkPut

; Write what the floor slots and the inventory say back to the world entries. An entry is only
; touched if it said "this room" or "carried" (the RAM knew about it); if such an item is in
; neither place any more it was used up.
FlushOne subroutine         ; write back the world entry of item `iter`
    jsr EntryRoom
    bcs .next
    cmp room
    beq .mine
    cmp #ROOM_GONE          ; used up once: it went home, and may have been picked up again since
    beq .mine
    cmp #ROOM_INV
    bne .next
.mine
    ldx #N_SLOTS
.floor
    lda fid,x
    and #$1F
    cmp iter
    beq .onFloor
    dex
    bne .floor
    ldx #MAX_INV-1
.carried
    lda inv,x
    and #$1F
    cmp iter
    beq .inInv
    dex
    bpl .carried
    lda #ROOM_GONE          ; in neither: used up
    sta SkBuf+1
    jmp .write
.onFloor
    lda fid,x
    and #$7F
    sta SkBuf
    lda room
    sta SkBuf+1
    lda fx,x
    sta SkBuf+2
    lda fr,x
    sta SkBuf+3
    jmp .write
.inInv
    lda inv,x
    sta SkBuf
    lda #ROOM_INV
    sta SkBuf+1
    lda #0
    sta SkBuf+2
    sta SkBuf+3
.write
    jsr EntryAddr
    ldy #4
    jsr SkPut
.next
    rts

; The checkpoint saves one step per message frame (the I2C work of all of it at once is ~570 lines and
; would roll the picture): steps 1-4 the world items, 5 the inventory, 6 the header that makes it valid.
SaveStepRun subroutine      ; each last call is a jmp: the RTS of the routine returns to our caller (saves 2 bytes of stack)
    lda saveStep
    beq .none
    cmp #N_ITEMS+1
    bcs .rest
    sta iter
    inc saveStep
    jmp FlushOne
.rest
    bne .hdr
    inc saveStep
    jmp SaveInv
.hdr
    lda #0
    sta saveStep
    jmp SaveHeader
.none
    rts

SaveGame subroutine         ; the checkpoint: GAME SAVED for a second and a half, the saving happens in its frames
    lda #MSG_SAVED
    sta msg
    ldy #90
    jmp MessageFrames

NewResetRam subroutine      ; the RAM side of a new game (bank 0 then writes the items with PutEntry)
    lda #START_ROOM         ; the nightclub (the tests of the plane start in the plane)
    sta room
    lda #0
    sta gate
    sta prog
    sta seed
    lda face
    and #~FACE_INSECT
    sta face
    sta stones
    sta nInv
    sta sel
    ldx #MAX_INV-1
.clear
    sta inv,x
    dex
    bpl .clear
    lda #76
    sta px
    lda #152-PH
    sta py
    rts

PutEntry subroutine         ; SkBuf[0..3] -> the key, as the entry of item `iter`
    jsr EntryAddr
    ldy #4
    jmp SkPut

NewSave subroutine          ; inventory and header of the new game
    jsr SaveInv
    jmp SaveHeader

; Continue from the key. Hold SELECT while resetting (or no valid record) for a new game.
LoadGame subroutine          ; RAM state from the key (room, position, flags, inventory). C=1: start a new game
    lda SWCHB
    and #2
    beq .new
    jsr SkHasSave
    bcs .new
    lda SkBuf+3
    sta room
    lda SkBuf+4
    sta px
    lda SkBuf+5
    sta py
    lda SkBuf+6
    lsr
    lsr
    lsr
    lsr
    sta prog
    lda SkBuf+6
    and #1
    sta gate
    lda face
    and #~FACE_INSECT
    sta face
    lda SkBuf+6
    and #FACE_INSECT
    ora face
    sta face
    lda #>SK_INV
    ldx #<SK_INV
    ldy #MAX_INV
    jsr SkGet
    bcs .new
    ldx #MAX_INV-1
.inv
    lda SkBuf,x
    and #$0F                ; (older saves have a use count in the high bits)
    sta inv,x
    beq .empty
    inc nInv
.empty
    dex
    bpl .inv
    clc
    rts
.new
    sec
    rts

SkHasSave subroutine        ; C=0: the key holds a valid save, its header is in SkBuf
    lda #>SK_HDR
    ldx #<SK_HDR
    ldy #8
    jsr SkGet
    bcs .new
    lda SkBuf
    cmp #'T
    bne .new
    lda SkBuf+1
    cmp #'D
    bne .new
    lda SkBuf+2
    cmp #SK_VER
    bne .new
    ldx #6
    lda #$A5
.sum
    eor SkBuf,x
    dex
    bpl .sum
    cmp SkBuf+7
    bne .new
    clc
    rts
.new
    sec
    rts

CoinElsewhere subroutine    ; C=1: the key says the coin is lying in another room
    lda noKey
    bne .no
    lda #ID_COIN
    sta iter
    jsr EntryRoom
    bcs .no
    cmp room
    beq .no
    cmp #N_ROOMS            ; carried, gone
    bcs .no
    sec
    rts
.no
    clc
    rts

; Leaving a room of a zone: if item `iter` was dropped, picked up or spent here, the key has to know. Writes only on
; a change. Bank 0 calls it for every item.
FlushItem subroutine
    lda noKey
    bne .rts
    jsr EntryAddr
    ldy #4
    jsr SkGet
    bcs .rts
    ldx #N_SLOTS
.floor
    lda fid,x
    and #$1F
    cmp iter
    beq .here
    dex
    bne .floor
    ldx #MAX_INV-1
.inv
    lda inv,x
    and #$0F
    cmp iter
    beq .carried
    dex
    bpl .inv
    lda SkBuf+1             ; neither: it matters only if the key still has it here or with him
    cmp room
    beq .write
    cmp #ROOM_INV
    beq .write
.rts
    rts
.carried
    lda SkBuf+1
    cmp #ROOM_INV
    beq .rts
    bne .write
.here
    lda SkBuf+1
    cmp room
    bne .write
    lda SkBuf+2
    cmp fx,x
    bne .write
    lda SkBuf+3
    cmp fr,x
    beq .rts
.write
    jsr FlushOne
    jsr .wait
    jsr SaveInv
.wait                       ; the EEPROM takes 5 ms over a write, and the next thing is a read
    lda #100
    sta TIM64T
.spin
    lda INTIM
    bne .spin
    rts

; The floor slots of room `room` from the world items in the key. (Fixed objects and the walls: bank 7.)
LoadItems subroutine        ; the items lying in room `room`, into free floor slots. With a key: where its entries say
    lda #1                  ; (ROOM_GONE = at home). Without: every item that lives here and is not carried.
    sta iter
.item
    ldx #MAX_INV-1
.carried
    lda inv,x
    and #$1F
    cmp iter
    beq .next
    dex
    bpl .carried
    lda noKey
    bne .home
    jsr EntryRoom
    bcs .next
    cmp #ROOM_GONE
    beq .home
    cmp room
    beq .place
    bne .next
.home
    lda iter
    sec
    sbc #1
    asl
    asl
    tax
    ldy #0
.copy
    lda HomeTab,x
    sta SkBuf,y
    inx
    iny
    cpy #4
    bne .copy
    lda SkBuf+1
    cmp room
    bne .next
.place
    jsr SkFreeSlot
    cpx #0
    beq .next
    lda SkBuf
    and #$0F
    sta fid,x
    lda SkBuf+2
    sta fx,x
    lda SkBuf+3
    sta fr,x
.next
    inc iter
    lda iter
    cmp #N_ITEMS+1
    bcc .item
    rts

HomeTab:
    ITEM_TABLE

SkFreeSlot subroutine         ; X = first free floor slot, 0 if all five are taken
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
