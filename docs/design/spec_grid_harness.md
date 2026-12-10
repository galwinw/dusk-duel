# Spec: rules core and bot matrix (build first)

## Goal

Run the nine-grid rules with no window, no models and no effects, fast and repeatably, so that:
1. bots can play thousands of rounds and print a win table, as `sim_run.gd` does for the prototype 1 rules;
2. `--auto` reports under `--headless` (today it hangs: see `game_overview.md`);
3. every later feature has a headless acceptance test.

No rule changes in this work. Play must be identical before and after.

## The problem in the code

`grid/grid_swordsman.gd` is already free of engine nodes. The rules about what blades meet are not: `_contacts`,
`_answer`, `_guarded` and `_body_hit` live in `grid/grid_duel.gd` and call `_fx`, `_skins`, `_cam`, `_say`,
`_stop` and `_shake` in the middle of deciding outcomes. `_body_hit` reads the camera to compute an effect angle.

## Design

### `grid/grid_rules.gd` (`class_name GridRules extends RefCounted`)

Owns the two fighters and decides everything. Must not reference `Node`, `Input`, `Meadow`, `DuelFx`, `DuelSkin`
or a camera.

    var who: Array[GridSwordsman]
    var rule := 1                      # 0 EXACT, 1 SIDE, 2 STANCE
    var bare := false                  # test: nobody guards
    var why: Array[String]             # last reason each guard failed
    var events: Array[Dictionary]      # filled during step(), cleared at its start
    var time := 0.0
    static var TUNE := {...}           # see below

    func reset(gap := 3.2) -> void
    func step(inputs: Array, dt: float) -> void   # both fighters, body push, contacts
    func answer(d, a) -> String                    # today's _answer, unchanged

`step()` is today's loop body from `_physics_process` lines 254-271: `who[i].step`, clear the press inputs, the
0.9 m body push, then `_contacts(dt)`.

**Events.** Each is `{"t": time, "who": i, "what": String, "at": Vector3, "power": float, "loud": float,
"travel": Vector3, "ans": String, "victim": int}`. `what` uses the strings `_note()` uses now, unchanged:
`feint`, `parry`, `blocked`, `blocked (off height)`, `ward broken`, `beat a loose ward`, `beat a loose sword`,
`thrust turned aside`, `clash`, `touch`, `cut`, `heavy cut` (with ` (too close)` where it applies),
`past your guard: <reason>`.

**Tunables.** `TUNE` holds the numbers now written inline in `_guarded` and `_body_hit`, so the runner can
override them with `--set=name:value`:

| Key | Value today | Where |
|---|---|---|
| `touch`, `cut`, `heavy` | 0.30, 0.60, 1.15 | consts |
| `loose` | 0.35 | `LOOSE` |
| `guard_r` | 0.24 | `GUARD_R` |
| `block_cost` | [0.12, 0.26, 0.52], thrust 0.14 | `_guarded` |
| `clean_factor`, `heavy_factor` | 0.4, 1.7 | `_guarded`, `HEAVY_COST` |
| `rest_blocked`, `rest_hit`, `rest_clash`, `rest_turned` | 0.32, 0.26, 0.30, 0.36 | `a.stop(...)` calls |
| `open_parried`, `open_broken`, `open_loose_ward`, `open_loose_sword`, `open_outcut` | 0.60, 0.75, 0.50, 0.55, 0.45 | `knocked(...)` calls |
| `open_wound`, `open_wound_heavy` | 0.35, 0.60 | `_body_hit` |
| `push_wrong_height` | 2.6 | `_guarded` |
| `clash_band` | 0.2 | `_guarded` |

Numbers inside `GridSwordsman` (cut timing, `SHIFT`, `PARRY_WINDOW`) stay `const` for now; making them
overridable is ticket H10.

### `grid/grid_duel.gd` after the change

Keeps input, dummies, camera, HUD, flags. Each physics tick: fill `inp`, call `rules.step(inp, dt)`, then
`_present(rules.events)` turns each event into the banner, flare, sparks, `jolt`, `flash`, slash and shatter,
hit-stop and shake that the old functions produced inline. The banner text table moves to `_present`. Hit-stop
stays here: it freezes both fighters equally and is not a rule.

### `grid/grid_bots.gd` (`GridBot extends RefCounted`)

`func act(rules: GridRules, me: int) -> GridSwordsman.Inp`. A bot may read the opponent only through a delay
buffer of `lag` ticks (default 25 ticks = 0.208 s, the same lag the reading dummy uses via `_p_log`), and moves
its cursor with the existing `_hand` rule (`stroke = (target - cur).limit_length(rate * dt)`): 9 cells/s for
stance and ward, 18 for a cut flick, 12 in the "human hand" profile.

Each bot is one failure mode, or its cure, in person:

| Bot | Behaviour | What it proves |
|---|---|---|
| `still` | stands in MIDDLE, does nothing | sanity: everyone must beat it |
| `turtle` | holds a ward mirroring the seen stance's column, corrects to the true line when a cut is seen; never attacks | must never win |
| `riposter` | turtle, plus a two-cell cut the moment it sees its block land | must not dominate (failure mode 1) |
| `masher` | cut held, cursor waved (today's `_auto_player` phase 3) | must lose to anything that thinks |
| `liner` | settles, cuts one of the 14 `LINES` at random, never wards (today's dummy mode 2) | baseline offence |
| `heighter` | liner that picks a line arriving at a height the seen ward does not cover | tests the wrong-height drain |
| `feinter` | liner with 30 % feints followed by a cut in another column; wards like the turtle between attacks | tests feint against parry |
| `reader` | turtle's defence; offence is a bandit over (start cell, end cell, feint) plans, scored as `DuelBot._score` does | should beat everyone else |

### `grid/grid_sim_run.gd` (`extends SceneTree`)

    godot --headless --path . --script res://grid/grid_sim_run.gd -- --rounds=200 --rule=1
          [--only=turtle,reader] [--seed=1] [--hand=12] [--lag=25] [--set=rest_blocked:0.2] [--csv=C:/out/m.csv]

A round: both placed 3.2 m apart; first to three wounds; after each wound both are reset 3.2 m apart
(`Bout` from `spec_match_structure.md` once it exists; until then the runner does it inline); 60 s limit, then
fewer wounds wins, else a draw. Use `preload` for every script, as `sim_run.gd` does: global class names are not
reliable under `--script`.

Output, same shape as `sim_run.gd`: one row per bot, each cell `win % / draw % / mean seconds`, then tallies:
wounds by event kind, by start cell, by line, by the defender's state (READY, WARD, RECOVERING, OPEN), and the
failure reasons.

### `--auto` under `--headless`

In `grid_duel.gd`: add `--until=<seconds>` (default: the last `--shots` time, else 20). When the time is
reached, print the existing `grid best=... log=...` line and quit, whether or not a shot was asked for. Skip the
screenshot when `DisplayServer.get_name() == "headless"`.

## Edge cases

- **Order of fighters.** `_contacts` processes fighter 0 first inside each sub-step. Keep that order exactly;
  add a mirrored-seat check to the runner (each pairing is played both ways and the two results reported
  separately). A difference above 3 points at 500 rounds is a bug to file, not to fix here.
- **Randomness.** The only RNG in rules today is the flare rotation; it moves to `_present`. Bots take a seed.
  Two runs with the same seed must print the same table.
- **Hit-stop** is not simulated in the runner. Human timing differs from bot timing by design; say so in the output header.
- **`_touch_cool`** is decremented and never read; `GridSwordsman.progress()` is never called. Delete both in H2.

## How to test headless

    G="$LOCALAPPDATA/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.7.2-stable_win64_console.exe"
    timeout 120 "$G" --headless --path . -- --matrix --rule=1 --gap=1.45
    timeout 120 "$G" --headless --path . -- --auto --mode=2 --until=20
    timeout 600 "$G" --headless --path . --script res://grid/grid_sim_run.gd -- --rounds=100 --rule=1

Always under `timeout`; grep the log for `SCRIPT ERROR`.

## Acceptance criteria

1. Golden check: the output of `--matrix` for rules 0, 1, 2 at gaps 1.0, 1.45 and 1.6 (nine logs, captured before
   the refactor into `tests/golden/`) is byte-identical after it, engine banner lines excluded. Tonight's
   values at 1.45: 648 trials, 0 disagree, 0 unblockable, 14 lines out of reach, for each rule.
2. `--auto --mode=0..3 --until=20` prints its result line and exits 0 under `--headless` within 60 s.
3. `grid_rules.gd` and `grid_bots.gd` load and run under `--script` with no scene.
4. Same seed, same table, twice.
5. The eight-bot table at 100 rounds finishes in under 10 minutes on the dev machine. If not, report the
   ticks-per-second figure and cut the default to 30 rounds.
6. First table delivered with these targets marked pass or fail (they are design targets, so a fail is a
   finding, not a defect in this work):
   - `turtle` wins 0 % against every bot that attacks; `still` loses to all.
   - `masher` wins at most 10 % against `liner`, `heighter`, `feinter`, `reader`.
   - `riposter` wins at most 55 % against `reader` and `heighter`.
   - `heighter` beats `liner`'s result against `turtle` and `riposter` by 15 points or more.
   - `reader` wins 60 % or more against every other bot.
   - Mean round 15-45 s; time-outs under 5 % outside turtle pairings.
   - No single start cell above 25 % of wounds; thrusts at most 35 % (in the v0 rules the fastest cut took most wounds).

## First experiments (run as soon as the table exists)

| Question | Runs |
|---|---|
| Is block-then-cut-back dominant? | `riposter` row under each `--rule`; then `--set=rest_blocked:0.20`, `:0.26` |
| Does a wound chain? | wounds by defender state: share landing on OPEN, with the reset after a wound switched off |
| Which blocking rule is healthiest? | full table x 3 rules; compare turtle draws, riposter row, round length |
| Is the short cut worth anything? | `--set=cut:0.55`; watch wounds by line length |
| Does hand speed gate the game? | `--hand=6`, `9`, `12`, `18` for `liner` against `turtle` |

## Tasks

| # | Ticket | Size |
|---|---|---|
| H1 | Capture nine golden `--matrix` logs and a script that diffs them | 0.5 d |
| H2 | Create `GridRules`; move `_closing`, `_contacts`, `_answer`, `_guarded`, `_body_hit` with events instead of effects; delete dead code | 1.5 d |
| H3 | `_present(events)` in `grid_duel.gd`; visual check that banners, sparks, hit-stop and shatter still fire (needs a window: do it when the GPU is free) | 1 d |
| H4 | `TUNE` dictionary and `--set` | 0.5 d |
| H5 | `--until` and headless-safe `--auto` | 0.5 d |
| H6 | `GridBot`: delay buffer, hand, `still` / `turtle` / `masher` / `liner` | 1 d |
| H7 | `riposter`, `heighter`, `feinter`, `reader` | 1.5 d |
| H8 | `grid_sim_run.gd`: table, tallies, seats, `--csv`; README section | 1 d |
| H9 | Run the first experiments; write results into the README | 0.5 d |
| H10 | (later) make `GridSwordsman` timing constants overridable | 0.5 d |
