# Duel prototype: read this first

State of the game on 2026-12-01, taken from the code, not from the README. Where the two differ, it says so.
Companion files: `ideas_ranked.md` (what to add), `spec_*.md` (the first five, build-ready), `open_questions.md`.

## What it is

A zoomed-in, over-the-shoulder 1v1 katana duel. The mouse does not aim a camera; it moves a cursor over a
3 x 3 grid, and each cell is a sword stance. Where the sword is held decides what it can block and which line
it cuts on. Both fighters have the same kit. Main scene: `grid/grid_duel.tscn` (`project.godot`).

    L. SHOULDER   HIGH     SHOULDER
    L. SIDE       MIDDLE   SIDE
    L. HIDDEN     LOW      HIDDEN

## The verbs

| Verb | Input | Rule, as implemented |
|---|---|---|
| Stance | move the mouse to a cell | The sword follows the cursor at 4.2 cells/s, 30 cells/s² (about 0.35 s per cell). Settled = firm grip, moving = loose. `GridSwordsman._sword`, `_follow` |
| Cut | hold LEFT, cross into another cell | Wind-up 0.08-0.13 s (letting go here is the feint), strike 0.10-0.13 s that cannot be stopped, recovery 0.32-0.43 s. The dragged line is the blade's line. `_start_cut`, `CUT` branch of `_sword` |
| Feint | release LEFT during the wind-up | Sword recovers in 0.12 s, grip capped at 0.5. Same branch |
| Ward | hold RIGHT | Covers the cell the cursor is in; moves at 7.5 cells/s. Arrived in the last 0.20 s = parry (one arrival per 0.6 s counts). `_arrive`, `PARRY_WINDOW` |
| Thrust | F or MIDDLE button, from MIDDLE or LOW | Live from 0.05 to 0.20 s, power 0.72 x grip x momentum. A firm MIDDLE stance turns it aside with no button. `THRUST` branch; `_guarded` in `grid_duel.gd` |
| Move | WASD (locked on), SHIFT dash, SPACE jump x2 | Run 3.0 m/s (0.7x backing off, 0.85x circling, 0.6x warding), dash 9.5 m/s for 0.18 s with 0.9 s cooldown, every cut and thrust adds a 3.2 m/s step-in. `GridSwordsman._body` |

## The shared physical rules

All in `grid/grid_swordsman.gd` (one fighter) and `grid/grid_duel.gd` (what blades meet). Simulation at 120 ticks/s.

- **Grip (`structure`, 0..1).** Rises 4/s while settled, falls 12/s when not. Below 0.35 (`LOOSE`) a sword or
  ward is beaten aside by any cut that reaches it, and its owner is OPEN for 0.5 s.
- **Power** (`GridSwordsman.power`): `(0.30 + 0.25 x line length) x lerp(0.45, 1, grip at launch) x (1 + clamp(closing speed / 10, -0.2, 0.4))`,
  times 0.55 if it lands with the inner 38 % of the blade. Thresholds in `grid_duel.gd`: 0.30 touch, 0.60 cut
  (a wound), 1.15 heavy cut.
- **Where a cut arrives** (`GridSwordsman.threat`): the column it starts in, mirrored, and the height at which the
  line crosses into the body. A cut that starts in the centre column arrives in the centre at its starting height.
- **Blocking** (`_answer`, `_guarded`): checked when a live blade comes within body radius + 0.24 m. Three rules,
  switched live with B (`--rule=0|1|2`, default 1):
  - EXACT: ward in the arrival column and within 0.6 of the arrival height.
  - SIDE: the right column always holds; right height is a clean block (0.4x posture cost, may parry), wrong
    height costs 1.7x, cannot parry and drives the defender back at 2.6 m/s.
  - STANCE: as SIDE, and a settled READY stance (grip above 0.6) guards its own cell with no button.
  A failed guard names its reason: NO WARD, WRONG SIDE, WRONG HEIGHT, TOO LATE, NOT SETTLED, LOOSE GRIP.
- **Posture** (0..1): a block costs 0.12 / 0.26 / 0.52 by power (thrust 0.14) times the factor above. At zero the
  ward breaks: OPEN for 0.75 s, posture back to 0.5. Regenerates at 0.04/s (25 s for a full bar).
- **Parry**: the attacker is OPEN for 0.6 s. **Two cuts meet**: within 0.2 power they clash and both stop;
  otherwise the heavier knocks the lighter away (OPEN 0.45 s) and carries on.
- **A wound** (`_body_hit`): power of 0.60 or more adds one to `wounds`, knocks the victim OPEN for 0.35 s (0.6 s
  for a heavy cut) and shoves them back. A touch does nothing but flash.

## What a match looks like today

There is no match. Two fighters start 3.2 m apart. The opponent is one of four scripted dummies (G cycles):
holds wards in turn; reads your stance and wards it 0.2 s late; attacks with 14 fixed lines and feints 30 % of
the time but never defends; thrusts when your sword is loose. You cut, banners name what happened ("CLEAN
BLOCK", "PARRIED", "YOUR WARD BREAKS"), two counters go up, and it continues until you press R.

## Measured tonight (headless)

- `--matrix` passes for all three rules at gap 1.45 m: 648 trials, 0 disagreements, 0 unblockable lines. At 1.45 m,
  14 of the 72 lines never reach a centred opponent (the vertical lines inside the side columns, HIGH to either
  shoulder); at 1.0 m all 72 reach. The README does not mention the 14.
- A throwaway probe script stepping two `GridSwordsman` objects with the same contact distances (not kept in the
  repository; the harness spec makes this permanent) gave:
  - A cut reaches the guard 0.11 to 0.18 s after it starts. Nobody reacts to that; defence is positional.
  - Standing reach is about 1.6 m; holding W it lands from 2.4 m.
  - A one-cell cut from a standstill has power 0.54-0.58: a touch, never a wound. Two cells: about 0.8.
    Corner to corner: 0.94 standing, 1.21 (heavy) stepping in from 2.4 m.
  - Hand speed decides line length. A HIGH to LOW drag at 6 cells/s or slower becomes a one-cell cut (power
    0.54-0.62); at 9 cells/s or faster it reaches the second cell (0.78-0.85). At 0.0075 cells per pixel that
    is roughly 1,100 px/s. A medium-speed drag from an off-centre cursor launched with grip 0.20 (power 0.35).
  - Block then cut back: a defender who releases the ward and cuts within 0.15 s of blocking hits an attacker
    who is still RECOVERING and cannot ward. At 0.20 s the attacker's ward is up but too loose (grip 0.32) and
    is beaten aside. Only from 0.25 s does it hold.
- The legacy bot matrix (`sim_run.gd`) still runs.

## Where the code and the README disagree

1. **Borrowed time is not in the grid duel.** Slow motion and its debt exist only in prototype 3 (`duel.gd`,
   `main.tscn`, constants `SLOW`, `BORROW_MAX`, `DEBT_RATE`, `LATE`). Nothing in `grid/` references it.
2. **No win condition in the grid duel.** `wounds` only counts. The three-wound round exists in the old
   `DuelSim.winner()` and in `duel.gd`, and `ui/duel_hud.gd` draws three wound marks, but none is wired to the grid.
3. **`--auto` cannot be used headless.** The result line is printed inside `_save_shot()` after
   `await RenderingServer.frame_post_draw`; under `--headless` it never prints and the process runs until
   killed (confirmed with a 100 s timeout). Without `--shot` it never quits either. Only `--matrix` is headless.
4. **HIDDEN hides nothing.** The README lists the HIDDEN stance as an answer to stance reading. The opponent's
   blade is drawn through bodies at all times (`_xrays[1]`), and the reading dummy takes `p` straight from state.
5. **"Longer drag = harder cut"** (HUD text) is only true for a fast flick; see the hand-speed measurement.
6. The README's opening paragraph ("Nothing here is playable by hand yet") is five prototypes out of date.
7. `project.godot` says 60 physics ticks; `grid_duel.gd` sets 120 at start-up. Harmless, but tools that read
   the project setting will be wrong.

## Design risks visible in the rules

- **Block-and-cut-back is close to guaranteed** (measurement above). This is the failure the README names first
  ("defence that is reactive and safe") and the owner's complaint about prototype 3 ("block, then slash at the
  right time"). Under SIDE a wrong-height block pushes the defender back, which may be enough; nobody has measured.
- **Wounds chain.** By the timings in code, the victim of a heavy cut is OPEN for 0.6 s while the attacker
  recovers in 0.26 s; after a plain cut the victim's grip is still below 0.35 when the next cut can arrive.
  With no reset after a wound, one hit can become three.
- **A held ward has no clock but posture**, and a feint does nothing to a ward that is simply held.
- Jump, double jump and air dash have no rule that gives them a purpose.
- No human-versus-anything data exists. Every result is a scripted player against a scripted dummy.

## What is missing for it to be a game

| Missing | Today | Plan |
|---|---|---|
| Win condition, rounds, restart | none | `spec_match_structure.md` |
| A way to measure balance | `--matrix` only; old bots play the old rules | `spec_grid_harness.md` |
| An opponent | four drill dummies in `_dummy()` | `spec_rival_ai.md` |
| Onboarding | ten lines of HUD text | `spec_onboarding_drills.md` |
| Menus, settings, pause menu | P pauses, Esc frees the mouse | after the first five |
| Sound | none (`docs/audio_plan.md` is a plan) | idea 9 |
| A second human | none | idea 13 |

## File map

- `grid/grid_swordsman.gd`: one fighter's body, sword, stances, cut and ward timing, power. No engine nodes.
- `grid/grid_duel.gd`: the scene. Input, contact and blocking rules, dummies, camera, HUD, `--matrix`, `--auto`.
- `skin/`, `art/`, `world/`, `fx/`: figure, cloth, dusk town, effects. Rules do not depend on them, but
  `grid_duel.gd` calls them from inside the rule functions.
- `duel_sim.gd`, `duel_bots.gd`, `sim_run.gd`: prototype 1 rules and six bots, headless. Different rule set.
- `duel.gd`, `ui/duel_hud.gd`: prototype 3 (time debt). `free/`: prototype 4. `draw_toy.gd`: prototype 2.
