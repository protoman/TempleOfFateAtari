    IF MAPSET == 2
TemplePF:                   ; bells, gallery (pits and walls alike), ritual, dungeon, library, hall, and the dungeon's rooms
    COLB $28
    COLB $00
    COLB $36
    COLB $23
    COLB $F4
    COLB $08
    COLB $43
    COLB $A3
    COLB $63
    COLB $13
    COLB $83
    COLB $24
    COLB $C3
TempleBG:
    COLB $00
    COLB $F4
    COLB $00
    COLB $00
    COLB $00
    COLB $00
    COLB $00
    COLB $00
    COLB $00
    COLB $00
    COLB $00
    COLB $00
    COLB $00
    ENDIF

; (after the sprites: ahead of them there is no room to spare before their page)
; Karmapore, by room: walls, ground, and the closed side exit to plug (0 none, 1 left, 2 right)
    IF MAPSET == 2
VilPF:                      ; (the dinner room's; what follows is read for the other rooms, and set again further down)
    COLB $06
VilBG:
    COLB $00
VilBall:
    .byte 1, 0, 2, 0, 0, 1, 2, 1                        ; dinner, test room, bells, gallery, ritual, dungeon, library, hall
    .byte 0, 0, 2, 1, 0, 0, 2                           ; the dungeon: A, insect, B, wall, C, sun, D
    ELSE
VilPF:
    COLB $C6
    COLB $24
    COLB $1A
    COLB $28
    COLB $64
    COLB $A6
    COLB $06
    COLB $0C
    REPEAT 7
    COLB $C4
    REPEND
    COLB $18
    COLB $06
VilBG:
    COLB $E2
    COLB $00
    COLB $42
    COLB $F2
    COLB $00
    COLB $00
    COLB $D0
    COLB $E4
    REPEAT 8
    COLB $D0
    REPEND
    COLB $00
VilBall:
    .byte 1, 0, 0, 2, 1, 0, 0, 2
    .byte 1, 0, 0, 2, 1, 0, 0, 2, 0
    ENDIF


