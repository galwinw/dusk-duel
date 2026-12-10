# Dusk Duel (prototype)

A katana duel for one player against a rival, built in Godot 4.7. Your mouse moves the sword over a
nine-cell grid of stances; you cut by dragging from one cell to another, block by holding a cell, and
parry by pressing F as a blow arrives. The aim is a fight you win by outthinking the other swordsman,
not by reflexes alone. Working title; everything is unfinished.

## Play it

1. Install Godot 4.7 or newer (standard build, not .NET) from https://godotengine.org .
2. Clone this repository (about 630 MB, mostly textures), open Godot, choose Import and pick `project.godot`.
   The first open takes a few minutes while Godot converts the textures; wait for it to finish.
3. Press F5. You start in the home court: walk to the red gate for CUT BY CUT (rounds), the dark gate for LAST STAND (health), or the training post for
   PRACTICE (six short lessons; start there).

`play.bat` only works if Godot 4.7.2 was installed with winget (`winget install GodotEngine.GodotEngine`); otherwise
use the editor as above. Working with a coding agent? `CLAUDE.md` opens with setup notes for a fresh clone.

Controls (Esc or P in a fight shows them all):

| Key | What it does |
|---|---|
| Mouse | move the sword over the nine cells |
| Left hold + drag | cut along the line you drag; let go early for a feint |
| Right hold | block the cell you are in |
| F | parry: locks your block for 0.3 s; move the mouse to choose where their sword is pushed |
| E / middle | thrust |
| W A S D, Shift, Space | move, dash, jump |

## Make your own version

Fork it and change what you like: the code is MIT-licensed (`LICENSE`) and every third-party asset is CC0
(`CREDITS.md`). Where to start:

- `grid/grid_swordsman.gd`: the rules of the fight. Every timing and strength is a named constant at the top
  (`PARRY_WINDOW`, `PARRY_SPENT`, `PUSH`, ...).
- `grid/rival.gd`: the computer opponent. `grid/drill.gd`: the practice lessons.
- `grid/grid_duel.gd`: the fight scene, camera, HUD and effects. `hub/`: the home court.
- `bash tools/checks/run_checks.sh <output folder>` runs the automatic rule tests (set the `GODOT` environment variable to your Godot executable).

A few generated town props are not included for licence reasons (see `CREDITS.md`); the game runs without them.

The development log (every rule tried, measured and changed, oldest first) is `docs/devlog.md`.
