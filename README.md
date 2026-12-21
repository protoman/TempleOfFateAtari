# Temple of Fate 2600

Sequel idea to *Raiders of the Lost Ark* for the Atari 2600: item based puzzles, one controller.
32K ROM, F4 bankswitching, NTSC (and PAL, PAL60: see Build). Code is in the first banks, the maps and object data in the last ones:

| Bank | Contents |
|---|---|
| 0 | boot, frame loop, game logic |
| 1 | SaveKey, passwords, GAME SAVED |
| 2 | items and weapons, the plane and maze logic |
| 3 | the river mini-game (its own kernel) |
| 4 | the room display again, with the second set of maps (the forest) |
| 5 | the dialogs and the title screen |
| 6 | the room display: kernel, sprites and the wall maps it draws |
| 7 | the room display again, with the third set of maps (the temple) |

This is the skeleton: one room, a player, four items to pick up and use.

## Controls (one joystick)

| Action               | Input                                                       |
|----------------------|-------------------------------------------------------------|
| Walk                 | stick                                                       |
| Use the selected item| tap the button (it happens on **release**)                  |
| Change item          | hold the button + left / right                              |
| Drop the item        | hold the button + down                                      |
| Pause / go on        | SELECT                                                      |
| Restart              | RESET                                                       |

Changing or dropping an item cancels that hold: letting go afterwards does nothing. You do not
walk while the button is held. The cursor (a TIA ball) under the inventory is white when idle, gold while
the button is held (it will use the item on release) and red once the hold was cancelled.

## The room

Walk over an item to take it (four slots). The gate at the top is locked: stand under it and use
the key. The torch lights the room, the whip cracks, the gem does nothing yet. Walk out of the
open gate to finish.

## Build

The three builds are the same game: the picture is 192 lines in each. PAL has 25 more blank lines above it and 25 below
(312 lines, 50 Hz: the "seconds" of the river and the mine cart count 50 frames), PAL60 keeps the NTSC timing with the PAL
colours. Colours are written in NTSC and turned into PAL ones when assembling (`PCOL`/`COLB` in src/macros.inc: the same
luminance, the PAL hue that looks most like it; the table is `PALHUE0-3`).

    make            # bin/temple.bin (needs dasm and python3)
    make pal        # bin/temple_pal.bin (312 lines, 50 Hz) and bin/temple_pal60.bin (262 lines, 60 Hz), both in PAL colours
    make run-pal    # stella -format PAL (the 50 Hz one: Stella finds it by itself); make run-pal60 needs -format PAL60
    make run        # stella -bs F4
    make test       # headless tests, needs .venv with py65 and pillow (tests/pal.py compares the three builds)
    make test-pal60 # the whole suite on the PAL60 build
    tools/snap.sh out.png 8 "ram \$ce \$04"    # picture from real Stella

`.venv`: `python3 -m venv .venv && .venv/bin/pip install py65 pillow`.
Art is ASCII in `art/` (room and sprites), `tools/gen.py` turns it into `gen/*.inc`.

## Layout

    src/main.asm    banks, constants, boot stub in every bank
    src/kernel.asm  display kernel (room, floor items, HUD)
    src/game.asm    boot, frame loop, input, inventory, movement
    src/data.asm    tables
    tools/emu.py    headless 2600 (from Rockbot), tools/test.py tests, tools/shot.py pictures

Kernel and timing notes are in the header comments of `kernel.asm`; general 2600 notes shared
between projects are in `../2600_NOTES.md`.

## SaveKey (optional) and passwords
With a SaveKey (or AtariVox) in the right port, progress and dropped items are saved in it.

Without one, the game shows a 6 character password at checkpoints and when you finish a room. To continue later: press fire on the title, choose PASSWORD, then left/right picks a character, up/down changes it, fire confirms. The screen opens with `000000`, which starts the game from the beginning (fire + down goes back to the title). A password holds the room and the inventory; all other items are at their initial position.

Stella plugs a SaveKey in by itself for this ROM. To play without one: `stella -bs F4 -rc JOYSTICK bin/temple.bin`.

Layout and rules: see `src/savekey.asm` and `../2600_NOTES.md`.
