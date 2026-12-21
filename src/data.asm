; ---- what bank 0 reads besides code. Maps, sprites and colours are with the kernel: see display.asm
SfxC:
    .byte 4, 12, 8, 12, 6, 12, 1
SfxF:
    .byte 10, 24, 6, 5, 31, 20, 27
SfxLen:
    .byte 6, 3, 10, 24, 8, 5, 45

; ---- the calls into other banks (FAR bank, routine, see macros.inc): each routine has a number, and FarGo looks up where
; it is. FARROW is the same list read four times: it numbers the routines, then makes the three tables.
    MAC FARLIST
        FARROW 1, SkDetect
        FARROW 1, SkHasSave
        FARROW DIALOG_BANK, IntroScreen
        FARROW 1, PasswordEntry
        FARROW 1, LoadGame
        FARROW 2, TempleStep
        FARROW 1, TempleRooms
        FARROW 2, InsectRoom
        FARROW 2, WallRoom
        FARROW 2, SunRoom
        FARROW 2, ExitStep
        FARROW 1, FlushItem
        FARROW 1, PasswordShow
        FARROW 1, PauseShow
        FARROW 3, MineResume
        FARROW 3, RiverResume
        FARROW 1, SaveGame
        FARROW 3, MineCart
        FARROW DIALOG_BANK, DialogShow
        FARROW DIALOG_BANK, BrInit
        FARROW 6, BrFrame
        FARROW DIALOG_BANK, BrLogic
        FARROW 4, EnInit
        FARROW 4, EnFrame
        FARROW DIALOG_BANK, EnLogic
        FARROW 3, River
        FARROW 3, LiftFrame
        FARROW DIALOG_BANK, LiftLogic
        FARROW 2, SelPrev
        FARROW 2, SelNext
        FARROW 2, DropItem
        FARROW 2, UseItem
        FARROW 2, ShotTick
        FARROW 2, Pickup
        FARROW 2, PlaneStep
        FARROW 2, MazeStep
        FARROW 2, Walkers
        FARROW 2, VillageStep
        FARROW 2, RatSpot
        FARROW 2, RatStep
        FARROW 2, CoinTalk
        FARROW 1, CoinElsewhere
        FARROW 2, CoinSpawn
        FARROW 2, MazeCentre
        FARROW 1, NewResetRam
        FARROW 1, PutEntry
        FARROW 1, NewSave
        FARROW 1, LoadItems
        FARROW 2, PlaneInit
        FARROW 2, MazeInit
    ENDM
FarIdx SET 0
FARPASS SET 0
    FARLIST
FarLo:
FARPASS SET 1
    FARLIST
FarHi:
FARPASS SET 2
    FARLIST
FarBank:
FARPASS SET 3
    FARLIST

FarGo subroutine            ; X = the routine's number: switch to its bank and run it. Keeps carry, loses A and X
    lda FarLo,x
    sta farVec
    lda FarHi,x
    sta farVec+1
    lda FarBank,x
    tax
    jmp FARCALL
