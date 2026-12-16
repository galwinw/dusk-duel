# Dusk Duel (working title)

Original zoomed-in 1v1 katana duel in Godot 4.7 (GDScript). The mouse moves the sword over a nine-cell stance
grid; a cut is a drag from one cell to another, a ward (block) covers a cell, F parries, grip is firm only when
settled. `README.md` is the short introduction; `docs/devlog.md` is the full history of every rule tried and
measured, oldest first (its last sections are the current state; older notes in it call themselves "README").

Design goal: a strategic fighter. You win by outsmarting the opponent; if you are not being outsmarted,
defending should be easy. Taste: clean, sleek, mature.

## If this is a fresh clone (read first)

- **Godot**: needs Godot 4.7 or newer, standard build. Find the local Godot console executable (ask the user if
  it is not installed; https://godotengine.org) and use it as `$G`. `tools/checks/run_checks.sh` reads the `GODOT`
  environment variable. `play.bat` and `play_duel.bat` only work with a winget install of Godot 4.7.2; otherwise
  open `project.godot` in the editor and press F5, or run `"$G" --path .`.
- **First run**: `timeout 600 "$G" --headless --path . --import` once (a few minutes: the 2K textures are
  converted into `.godot/`). Until that has finished, other runs fail or show grey surfaces. Then
  `GODOT="$G" bash tools/checks/run_checks.sh <log folder>` must end in `ALL CHECKS PASSED` (verified on a fresh
  clone on 2026-12-09). The scripts assume Git Bash on Windows; other systems are untested.
- **Missing on purpose**: `assets/world/gen/` (sculpted town props) is not in the repository for licence reasons
  (`CREDITS.md`). Everything runs without it: the code checks `TownProps.has()`. The home court then lacks its
  maple, lanterns and boat, and the town behind the duel its buildings and trees. Expected, not a bug.
  `docs/art/generation_pipeline.md` describes how the author made them (`tools/gen/prop_from_image.py`).
- The asset tooling (`tools/anime/`, `tools/gen/`, `tools/hub/`, `tools/world/`, `tools/audio/`) needs sources
  that are not included. The built files are, so nothing has to be rebuilt to play or to change the rules.

## Working rules

- Verify before you report: headless tests you have run, screenshots you have looked at. Say plainly what was
  not tested.
- Stay original. Style may come from references; characters, names, levels and the exact look of an existing
  game or show may not.
- Free or self-made assets only. Every third-party asset goes into `CREDITS.md` with source and licence in the
  same change that adds it.
- Run `tools/checks/run_checks.sh` before reporting a change as done.

## Running

`$G` below is the Godot console executable; run from the project folder. On the author's machine (winget install):

    G="$LOCALAPPDATA/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.7.2-stable_win64_console.exe"

Always run under `timeout`; game flags go after `--`. A script error at startup leaves Godot hanging,
so capture the log and grep it for `SCRIPT ERROR`.

- Play: `play.bat` opens the hub (main scene `hub/hub.tscn`: walk to a gate, E starts a fight); `play_duel.bat` opens the
  duel directly (`res://grid/grid_duel.tscn`). Keys are listed at the top of `hub/hub.gd` and `grid/grid_duel.gd`.
  A command line with any flag that is not the hub's (`--hub-*`, `--mute`, `--volume=`, `--music=`) is sent on to the duel,
  so the duel commands below work with or without naming the scene before `--`.
- Hub self-test, headless, about 5 s: `timeout 200 "$G" --headless --fixed-fps 60 --path . res://hub/hub.tscn -- --hub-test`
  must end `hub test: 0 failed` (walls hold, feet do not slide, stations and menu start the right fight, settings persist).
- Hub pictures (needs a window; ALWAYS `--mute`): `timeout 150 "$G" --path . --resolution 1600x900 -- --mute --hub-shot=C:/out/hub/x "--hub-walk=goto:rounds;orbit:-78,-6;wait:1;shot:gate"`
  saves `C:/out/hub/x_gate.png`. Script commands, `--hub-cam=`, `--hub-free=`, `--hub-title`, `--hub-fps`, `--hub-return=`, `--hub-e2e`
  are listed at the top of `hub/hub.gd`. Points and angles are in the court's own space (-z toward the sun, yaw 0 looks there).
- After changing the hub's clips: `"$G" --headless --path . --script res://tools/hub/build_hub_anims.gd` rebuilds
  `assets/characters/anim/hub_anims.res` and prints each gait's speed and foot height.
- Every automated run of the duel names its scene before `--`: `S=res://grid/grid_duel.tscn` in the lines below (the main
  scene is the hub; it forwards duel flags, but tests must not depend on that). `tools/checks/run_checks.sh` does the same.
- Two game modes, `--game=rounds|health` (default rounds; the hub sets `Session.mode`): "rounds" is the bout (three wounds a
  round, three rounds); "health" is LAST STAND, one continuous fight on health bars (`docs/devlog.md`, "Game modes (2026-12-04)").
  `--from-hub` makes a direct launch behave as if the hub had started it (no title, ENTER fight again / ESC return).
- Health mode test, headless, about 4 s: `timeout 200 "$G" --headless --path . $S -- --health-test` must end `health test: 0 failed`
  (damage by kind, stumble and stagger, guard break x1.5, end, restart, the hub round trip). The rules on `Bout` alone are the
  "health:" lines of `--headless --script res://grid/bout_test.gd`.
- Rule test, headless, about 3 s: `timeout 120 "$G" --headless --path . $S -- --matrix [--rule=0|1|2|3] [--gap=1.0|1.45|1.6]`
  must print `Disagree with the rule: 0` and `lines that hit but no ward stops: 0`. (14 lines "do not reach a
  centred opponent" at the default gap: expected.) Run all four rules after any change to `grid/`.
- Import / script check, headless: `timeout 300 "$G" --headless --path . --import 2>&1 | grep -iE "SCRIPT ERROR|^ERROR"`
  must print nothing. Needed after adding a `class_name` script or any asset.
  `--headless --check-only --script res://path.gd` finds the real parse error in one file.
- Scripted fight with screenshots (needs a window and the GPU; headless cannot render):
  `timeout 120 "$G" --path . --resolution 1600x900 $S -- --mute --auto --mode=0..3 --nohud --shot=C:/out/x --shots=2,4`
  (a bout: `--auto --bout [--game=health] [--rival=master]`; the health HUD walked through a fight: `--hudtest[=lose] --game=health --shots=2.6,4.4,6.6,6.95,7.45,9.6`)
  saves `C:/out/x_0.png`, `x_1.png`, prints `fps=` and a `grid best=... wounds ... reach=...` line, then
  quits. It only quits after the last `--shots` time, so `--auto` without `--shot` runs until the timeout.
- Rival AI test, headless, about 5 min at the default 12 bouts: `timeout 900 "$G" --headless --path . $S -- --ai-test [--game=health] [--fair] [--bouts=N] [--mirror-bouts=N] [--proxy-bouts=N] [--seed=N] [--rule=N] [--ai-only=<text>] [--ai-log]`
  plays whole bouts of the rival against each dummy, itself, level against level and a simulated person (the
  "human proxy" in `grid/rival_test.gd`); prints a table, the measured tells / grace / lull per level and
  `PASS` / `FAIL` lines; must end `ai test: 0 failed`. Run it after any change to `grid/rival.gd` or the rules, in BOTH modes
  (`--game=health`: about 2 min; fights are whole health fights, mean and longest fight are printed, nothing may stall).
  `--ai-test --strategies [--game=health]` (5 to 16 min) plays the scripted ways of playing; in the health mode the spammer
  and the pure blocker must not win.
  `--fair` (about 14 min, `timeout 1800`) is the long fairness run: 40 bouts per mirror, 30 per level for the proxy
  and for the slow proxy, with the win-rate bands and side balance held to their bounds (`docs/devlog.md`, "Rival tuning").
- The opponent in a bout (mode 2) is the rival: `--rival=novice|adept|master` (default novice; keys 1 2 3 on the
  title or pause screen), `--rival=drill` is the old scripted attacker. `--auto` without `--bout` and `--hudtest`
  keep the drill unless `--rival` is given, so their output is as before. `--seed=N` seeds the rival and the drill
  (scripted runs default to 7; a played game takes the clock).
- Other flags: `--fxtest` (fires slash + shatter at 1.8 s), `--orbit=<deg>,<dist>,<height>`, `--sideview[=<m>]`
  (review camera: both fighters in profile from 5 m, follows their line), `--nohud` (no text, no banner, no
  through-body blade bars), `--ink` and `--sunset` (earlier looks), `--rule=N`, `--mode=N` (dummy behaviour).
- Practice and parry: `-- --practice [--drill=<id>]` opens the lessons; headless tests `--drill-test` (must end
  `drill test: 0 failed`) and `--parry-test --table=none|short|full` (`parry test: 0 failed`; the tables print who wins
  the exchange after a parry). Env `BEAT_LOG=1` on a windowed run logs each parry press and takes pictures of it.
- Pose sheets: `"$G" --path . res://pose_view.tscn -- --poses=guard,coil,block --angles=20,110,200 --out=<file.png>`.
- Screenshots go to a folder outside the project (the examples use `C:/out/...`). Look at every image you cite.

## Layout

- `grid/grid_swordsman.gd` (`GridSwordsman`): the rules of one fighter (stance, grip, cut, ward, thrust, parry).
  Every timing and strength is a named constant at the top.
- `grid/grid_duel.gd`: the match: input, dummy, contact and blocking, camera, HUD glue, `--auto`, `--matrix`.
- `grid/rival.gd`: the opponent AI (writes only a `GridSwordsman.Inp`, sees the other fighter 0.18 s or more late,
  shows every attack first; `LEVELS` table; spec `docs/design/spec_rival_ai.md`). `grid/rival_test.gd`: `--ai-test`.
- `grid/bout.gd`, `grid/bout_hud.gd`: the bout in both modes; `grid/drill.gd`: the practice lessons.
  Tests: `bout_test.gd`, `health_test.gd`, `parry_test.gd`, `drill_test.gd`.
- `yard/yard.gd` (branch `yard`): the test yard, one against several: lock switching, the flank rule, hobble, the three
  papers and their forms (wall, decoy, root). `yard/yard_test.gd`: `--yard-test`; `--yard-sim=N --p0=master [--noforms]
  [--flank=0|1|2] [--enemies=N]` measures who wins. Its rules and numbers: the last section of `docs/devlog.md`.
- `game/session.gd` (`Session`): what the hub chose and the way between hub and duel.
- `hub/`: the home screen, a walkable court (`hub.gd`, `hub_court.gd`, `hub_player.gd`, `hub_ui.gd`,
  `hub_settings.gd`, `hub_test.gd`, `hub_e2e.gd`). It loads nothing from `grid/` until a fight starts.
- `skin/duel_skin.gd` (`DuelSkin`): the body, posed from fight state each frame, IK for arms and legs;
  `skin/duel_poses.gd`: key poses; `skin/katana.gd`: sword. `duel_sim.gd` at the root only supplies its state enums.
- `art/character_look.gd` (`CharacterLook`): the cel shader of the two swordsmen (`assets/characters/anime/`).
- `world/meadow.gd` (`Meadow`): environment, lights, grade; `world/dusk_town.gd` and the `town_*` / `*_builder`
  files: the terrace and town. `fx/`: trails, sparks, petals, screen grade. `audio/duel_audio.gd`: sound.
- `docs/design/`: rule specs and idea lists. `docs/animation_plan.md`, `docs/audio_plan.md`.

## Pitfalls already paid for

- New `class_name` script: run the headless import once before anything else.
- A script error at startup leaves Godot hanging: always run under `timeout` and grep the log.
- The simulation runs at 120 ticks/s (set in `grid_duel.gd`); `project.godot` says 60.
- `--shots` times are seconds of fight time; scripted fights are seeded (7, or `--seed=N`) so runs repeat.
  Windowed timing still varies from run to run: for a picture of one moment use `BEAT_LOG=1` or `--pause-at=`.
- After rebuilding a `.glb`, the old `.godot/imported/<name>.glb-*` is stale and its `.import` must keep
  `retarget/bone_map` (`assets/characters/bonemaps/bonemap_vroid.tres`), or poses stop matching the skeleton.
- Fighters ignore fog and are lit by two extra lights on render layer 2; near haze must stay thin.
- Position tracks of retargeted clips are per unit of hip height (`Skeleton3D.motion_scale`).
  `get_bone_global_pose` is stale right after poses are set from script.
