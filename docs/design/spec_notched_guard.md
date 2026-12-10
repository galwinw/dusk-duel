# Spec: notched guard (the grid remembers where it was hit)

## Goal

Give a held ward a clock that the attacker steers and the defender manages, using only the grid. Today one
posture bar drains wherever the block happens and refills at 0.04/s; a defender who mirrors the attacker's column
can sit behind it, and a feint does nothing to a ward that is simply held. With this change, where you block matters.

Player-facing rule, in one sentence: **each ward cell wears on its own, cracks if you lean on it, and mends only
while your sword is somewhere else.**

This replaces the single `posture` value. It adds no button and no new state for the player to enter.

## Rules

Each fighter has nine cell values, `notch[c]`, 0..1, starting at 1, and nine crack timers.
Cell index `c = (y + 1) * 3 + (x + 1)`.

| Constant | Value | Meaning |
|---|---|---|
| `NOTCH_SCALE` | 1.5 | block costs below are today's costs times this |
| `CRACK_TIME` | 5.0 s | how long a cracked cell guards nothing |
| `CRACK_RETURN` | 0.5 | a cell's value when its crack ends |
| `MEND_RATE` | 0.06 /s | for every cell the sword is not in |
| `PARRY_MEND` | 0.25 | added to the cell a parry was made in |

1. **Wear.** When a ward (or, under the STANCE rule, a settled stance) holds, the cost is taken from the cell that
   held: `d.cell`. Cost = today's cost (`_guarded`: 0.12 / 0.26 / 0.52 by power, thrust 0.14; times 0.4 clean,
   1.7 wrong height, 1.0 under EXACT) times `NOTCH_SCALE`.
2. **Crack.** When a cell reaches 0, the ward breaks exactly as today (sword knocked away, OPEN 0.75 s, "WARD
   BREAKS"), and that cell is cracked for `CRACK_TIME`. A ward or stance in a cracked cell stops nothing; the
   reason shown is `NOTCHED`. When the timer ends the cell returns at 0.5.
3. **Mend.** Every tick, each cell that is not cracked and is not the cell the sword is in (the cell nearest `p`,
   in any mode) gains `MEND_RATE x dt`, up to 1. The cell the sword rests in does not mend.
4. **Parry mends.** A parry costs nothing (as today) and adds `PARRY_MEND` to that cell.
5. **Unchanged:** a loose ward beaten aside costs nothing; a thrust turned by a firm MIDDLE stance costs
   nothing; clash rules; all blocking geometry (`_answer` up to the new `NOTCHED` check).
6. **Bout:** all cells are 1 and no cell is cracked at each round start. The break after a wound changes
   nothing (wear and crack timers carry on; the clock is stopped during BREAK, so timers are too). This replaces
   `POSTURE_FLOOR` in `spec_match_structure.md`.

Blocks needed to crack a fresh cell at `NOTCH_SCALE` 1.5:

| Incoming | Clean (0.4x) | Plain, EXACT rule (1x) | Wrong height (1.7x) |
|---|---|---|---|
| power below 0.60 | 14 (0.072 each) | 6 (0.18) | 4 (0.306) |
| a cut, 0.60-1.15 | 7 (0.156) | 3 (0.39) | 2 (0.663) |
| a heavy cut | 4 (0.312) | 2 (0.78) | 1 (1.326) |
| a thrust | 12 (0.084) | 5 (0.21) | 3 (0.357) |

For comparison, today's single bar takes 10 clean blocks of an ordinary cut. One cell takes 7, but a column has
three cells, the other two guard at wrong-height cost under SIDE and STANCE, and a cell left alone for 17 s is
whole again.

## How it combines (the three-combinations test)

1. **Cut line.** `GridSwordsman.threat()` gives the attacker control over which cell a cut arrives on: the start
   stance sets the column, the line sets the height (from SHOULDER the far-side cells arrive at heights 1.0, 0.75,
   0.5 and 0.0). Repeating a line works one cell; changing height spreads the wear. That is a plan, not a button.
2. **Height under SIDE / STANCE.** A defender who leaves a worn cell for its neighbour in the same column still
   blocks, at 1.7x cost in the neighbour. So the attacker's question changes from "which side" to "which of
   their cells can I afford to let rest".
3. **Parry.** The only active repair. It rewards the risky defence (arrive in the last 0.2 s) over sitting.
4. **Stance.** Your sword is always in some cell, and that cell does not mend. Resting in your favourite
   attacking stance keeps that ward cell thin; where to idle becomes a decision.
5. **Feint.** A feint toward a worn cell pulls the defender's ward into it (no mending there), or shows that
   they dare not go there, which tells you the line is open.
6. **Footwork.** For the 5 s a cell is cracked the cure is distance: back out of reach (cuts do not reach beyond
   about 1.6 m standing, 2.4 m stepping) or circle. It gives retreat a purpose without a new rule.
7. **Thrust.** Always arrives centre, low or middle, so thrusts work the MIDDLE and LOW cells specifically.

## State changes

`GridSwordsman`:

    var notch := PackedFloat32Array()    # 9, filled with 1.0 in place()
    var crack := PackedFloat32Array()    # 9 timers, 0 = sound
    func wear(c: int, cost: float) -> bool    # returns true if it cracked
    func sound(c: int) -> bool                # crack[c] <= 0
    func _mend(dt: float)                     # called from _sword(); replaces `posture = minf(1.0, posture + 0.04 * dt)`

`posture` remains as a derived read-only value for the HUD and the skin: `notch` of the current cell.

`GridRules.answer()` (today `_answer`): after the column and `TOO LATE` checks, `if not d.sound(c): return "NOTCHED"`.
`GridRules._guarded()`: replace `d.posture -= cost` and the `d.posture <= 0.0` branch with
`if d.wear(c, cost * NOTCH_SCALE):` break as today, without `d.posture = 0.5`. In the parry branch add the mend.

Cell lifecycle: `SOUND (0 < v <= 1) --wear to 0--> CRACKED (5 s, guards nothing) --timer--> SOUND at 0.5`.

## What the player sees

- **Own grid (bottom right, `_draw_grid`).** Each cell's border and name fade from paper to dull red as it wears
  (alpha by value). A cracked cell is drawn with a diagonal break and an arc counting down. No numbers.
- **Opponent.** The owner ruled that no threat is drawn on the grid, and this is not threat, it is their
  guard's condition. First version: sparks from their block shift from pale to orange to red with the wear of the
  cell that blocked, and "THEIR WARD BREAKS" names the cell ("THEIR HIGH WARD BREAKS"). A 3 x 3 set of pips by
  the opponent's name is the fallback if play shows that is not enough (Q10).
- **Reason banner.** `NOTCHED` joins the existing reasons: "YOU ARE CUT: NOTCHED".

## Edge cases

- **Ward in transit when the cut lands.** The cell charged is `d.cell` (the cursor's cell); the rule already
  demands the sword be within 0.6 of it (`TOO LATE` otherwise).
- **Warding into a cracked cell.** Allowed; it guards nothing. The player learns from the grid drawing and the banner.
- **All three cells of a column cracked.** That side is open until the first returns. Intended; at most 5 s.
- **Cost larger than what is left.** The block still holds this time (as today: the breaking block stops the cut),
  then the cell cracks.
- **EXACT rule.** Only one cell blocks a given line, so a crack leaves that line open for 5 s. Harsh but
  legible; EXACT is not the recommended rule (Q1).
- **STANCE rule, no button.** A settled stance guards with its own cell and wears it the same way, and since the
  sword rests there it never mends: a passive guard runs out. That is the point.
- **Sword knocked OPEN.** `p` is flung; the cell "the sword is in" is the nearest cell to `p`, so one cell still
  does not mend. Acceptable.
- **`--matrix`.** Each trial calls `place()`, which resets `notch` and `crack`, so results must not change.

## How to test headless

1. Goldens: `--matrix --rule=0|1|2` byte-identical to before.
2. `--matrix --cracked=<x>,<y>`: the same matrix with that defender cell cracked. Expect every trial warded in
   that cell to give `H`, and under SIDE / STANCE the other two cells of the column to still give `B`.
3. `grid/notch_test.gd` (`extends SceneTree`), using `GridRules` directly:
   - the same ordinary cut, clean, into one ward: cracks on the 7th block, not the 6th;
   - wrong height: cracks on the 2nd;
   - crack lasts 5.0 s of fight time, returns at 0.5;
   - a cell not held mends from 0.4 to 1.0 in 10 s; the held cell does not change;
   - a parry adds 0.25 and takes nothing;
   - a new round resets all 18 cells.
4. Bot matrix (`grid_sim_run.gd`), before and after, 200 rounds, rule 1. Add one bot: `worker`, a `liner` that
   repeats lines arriving on the defender's most worn sound cell.

## Acceptance criteria

- Tests 1-3 pass.
- `turtle` still never wins, and its mean time to first broken ward against `liner` falls (report both numbers).
- `worker` beats `liner`'s result against `turtle` and `riposter` by 10 points or more: choosing where to hit is worth something.
- `riposter` does not gain against `reader` (its row moves by no more than +3 points).
- Round length for `reader` against `reader` stays within 15-45 s.
- A defender bot that alternates between two heights in a column outlasts one that holds one cell by 30 % or
  more against `worker`: managing wear is worth something too.
- The own-grid display shows a crack within one frame of the break (screenshot check when the GPU is free).

If the `worker` and alternating-defender criteria both fail, the mechanic adds bookkeeping without decisions:
remove it and keep the single bar.

## Tasks

| # | Ticket | Size |
|---|---|---|
| N1 | `notch`, `crack`, `wear`, `sound`, `_mend` in `GridSwordsman`; `posture` derived | 0.5 d |
| N2 | `NOTCHED` in `answer()`; wear, crack and parry mend in `_guarded()`; constants in `TUNE` | 0.5 d |
| N3 | `notch_test.gd`; `--matrix --cracked=` | 0.5 d |
| N4 | Own-grid drawing (wear tint, crack, countdown) | 0.5 d |
| N5 | Opponent feedback: spark colour by wear, cell named in the break banner | 0.5 d |
| N6 | `worker` and alternating-defender bots; before / after tables | 1 d |
| N7 | Bout integration (reset at round start, timers frozen in BREAK); drop `POSTURE_FLOOR` | 0.25 d |
| N8 | Tune `NOTCH_SCALE`, `CRACK_TIME`, `MEND_RATE` from the tables and one play session | 0.5 d |

Depends on H2 and H8. N1-N3 can be done on the current code if the harness is late.
