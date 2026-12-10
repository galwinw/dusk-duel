# Spec: the rival (opponent AI)

## Goal

An opponent worth playing a bout against: it attacks and defends, it can be read and can be fooled, it gets
better at stopping what you keep doing, and it never does anything a person could not. Today's `_dummy()` in
`grid/grid_duel.gd` has four drill partners and none of them both attacks and defends.

## Principles

1. **Same body.** The rival produces a `GridSwordsman.Inp` each tick and nothing else. Its sword has the same
   weight (4.2 cells/s stance, 7.5 ward), its cuts the same timing. It cannot set state.
2. **Sees late.** It reads the player only through a delay buffer. No access to the player's `Inp`.
3. **Human errors, not dice.** It loses because it was late, guessed the wrong height, or bought a feint, and
   the banner already names each of those. No random "let the player win" rolls.
4. **Difficulty is reaction, hand and memory**, never extra damage or speed.
5. **Seeded.** Same seed and same player inputs give the same fight.

## Layers

    senses (delayed view) -> read (what are they doing, what do they like) -> plan (one intent) -> hand (Inp)

### Senses

A ring buffer of snapshots of the opponent, one per tick: `mode`, `cell`, `p`, `structure`, `posture`,
`cut_from`, `cut_dir`, `cut_len`, `wind_w`, `pos`, `vel`, `wounds`. The rival acts on the snapshot `lag` ticks old.
`lag` is redrawn for each new stimulus (the opponent's mode or cell changed) from a normal distribution, floor 0.18 s:

| Level | Reaction (mean, sd) | Hand, stance / flick (cells/s) | Height misread | Parry timing error (sd) | Memory |
|---|---|---|---|---|---|
| novice | 0.30 s, 0.05 | 6 / 10 | 35 % | does not parry | none |
| adept | 0.24 s, 0.04 | 8 / 14 | 15 % | 60 ms | this match |
| master | 0.20 s, 0.03 | 9 / 18 | 5 % | 35 ms | this match, faster learning |

What is visible when: a stance is known once the sword is within 0.3 of a cell centre; in transit the rival
knows the cell it left. A cut's start cell is visible from the wind-up, its line only once `cut_s > 0` (the
strike has begun). If idea 7 (the hidden stance hides) is built, snapshots taken while the player is in a
bottom corner cell carry no `p` and no line until the strike begins.

Measured facts the rival is built around (probe, see `game_overview.md`): a cut reaches the guard 0.11-0.18 s
after it starts, so no level can ward a cut it did not expect; standing reach is about 1.6 m, stepping reach 2.4 m.

### Read

- **Threat now:** from the delayed stance, the column a cut would come from (`GridSwordsman.threat` mirrors x).
- **Height habit:** a table `habit[start cell][arrival height: low / mid / high]` of how often this player's cuts
  from each stance arrived at each height. Prior: the stance's own height, weight 2. Each seen cut adds 1
  (adept) or 2 (master).
- **Plan habit:** counts of the player's last eight attacks by (start cell, feint or not).
- **Openings:** player in RECOVERING or OPEN and in reach; player's `structure < 0.35` in READY (a loose sword);
  player's posture below 0.35; player warding for more than 1.5 s (a turtle).

### Plan

One intent at a time, re-chosen when it ends or an opening appears.

**Guarding intents**
- `cover`: hold a ward in the threatened column at the most likely height (`habit` row, with the level's misread
  chance of taking the second most likely). Follow stance changes.
- `catch`: instead of sitting in the right cell, wait one cell away and arrive as the cut starts, aiming for the
  0.20 s parry window. The arrival is fired when the delayed view shows a wind-up, plus the timing error. A feint
  therefore burns it (`PARRY_COOL` 0.6 s), which is the intended counter. Used only against a player whose
  recent attacks were not feints (adept: if 0 of the last 3 were; master: weighted by the feint rate).
- `yield`: step back out of standing reach (to 1.9-2.2 m) with the ward up; used at posture below 0.3.

**Attacking intents** (each: take a stance and settle until `structure > 0.9`, be in reach, act)
- `line(from, to)`: one of the 14 `LINES` in `grid_duel.gd`.
- `off_height(from, to)`: a line chosen so that its arrival height, by `threat()`, differs by more than 0.6 from
  the height of the ward it sees. The answer to a turtle under SIDE and STANCE.
- `feint_then(from, to, from2, to2)`: release in the wind-up, then a real cut in the other column.
- `thrust`: from MIDDLE or LOW, when the player's seen ward is in a side column or the sword is loose.
- `beat`: any fast two-cell cut at a loose sword in reach.
- `step_heavy`: from a corner stance at 2.2-2.4 m, hold forward and cut corner to corner (power about 1.2: a
  heavy cut, two wounds in a bout).
- `answer`: after its own block lands, a two-cell cut from the ward cell; only when the block was clean.
- `punish`: the player is OPEN or RECOVERING in reach: the shortest line that wounds from where the sword is.

**Choosing.** Each attacking intent has a learned value, start 0.3, updated like `DuelBot._score` with rate 0.25
(adept) or 0.4 (master): +1.0 for a wound, +0.6 x posture taken, -0.4 parried, -0.3 blocked clean and answered,
-1.0 wounded during it. Score = value x temperament weight - 0.3 per use in the last three attacks + situation
bonuses (turtle seen: `off_height` +0.4; posture below 0.35: any attack +0.3; loose sword: `beat` +1.0;
opening: `punish` +1.5). Take the best with probability 0.88, a random one otherwise (as `DuelBot._pick`).

**Tempo.** Between attacks the rival guards for a "think" time drawn from its temperament's range. It keeps the
gap at 1.9-2.2 m when guarding: outside the player's standing reach, inside its own stepping reach.

### Temperaments

Weights on the same machine; all three exist at each level.

| Name | Think time | Guard mix (cover / catch / yield) | Favoured intents | Teaches the player |
|---|---|---|---|---|
| The Still One | 1.4-2.4 s | 0.8 / 0.1 / 0.1 | `answer`, `punish`, `thrust` | wrong-height pressure, feints, not attacking into a set guard |
| The Storm | 0.5-1.0 s | 0.5 / 0.1 / 0.4 | `line`, `step_heavy`, `off_height` | warding by stance, clean blocks, the answering cut |
| The Liar | 0.8-1.6 s | 0.4 / 0.5 / 0.1 | `feint_then`, `off_height`, `beat` | holding a ward instead of chasing, parrying less |

### Hand

The existing `_hand()` rule: `stroke = (target - cur).limit_length(rate * dt)`. Cut: hold `cut`, move to the far
cell at the flick rate. Feint: release `cut` on the first tick `mode == CUT`. Ward: hold `ward`. One addition,
because tonight's probe showed a medium-speed drag from an off-centre cursor launches with grip 0.2: before a
cut the hand first brings the cursor to within 0.1 of the cell centre.

## Phases

- **Phase 1 (M): a plain fighter.** Senses with fixed lag 0.24 s, `cover`, `line`, `punish`, `answer`, tempo and
  spacing. One temperament. Enough to play a bout.
- **Phase 2 (M): reading.** `habit` table, `off_height`, `feint_then`, `catch`, `beat`, `thrust`, the bandit.
- **Phase 3 (S-M): three temperaments, three levels,** selection key, names on the HUD.

## Edge cases

- **Knocked OPEN mid-intent:** drop the intent; on recovery choose `yield` or `cover`, never an attack for 0.4 s.
- **Player out of reach for 4 s:** walk in; never stand still at long range (two rivals must not stall).
- **Player jumps:** ignore height; hold `cover`. (Jump has no rule role yet: Q7.)
- **Both in guarding intents:** think time still runs, so someone attacks within 2.4 s.
- **Blocking rule changed with B:** `cover` under EXACT must be at the right height or it is no block, so the
  rival takes the `habit` best guess; under STANCE it may `cover` without the ward button by settling in the
  cell (uses the READY guard), freeing it to cut sooner.
- **Bout states:** the rival obeys `Bout.may()`; during INTRO it picks an opening stance at random from its
  favoured intents' start cells, in plain sight.
- **Notched guard (if built):** `cover` avoids a cracked cell; attack scores add +0.3 for lines arriving on the
  opponent's most worn cell in the threatened column.

## How to test headless

All through `grid_sim_run.gd` (see `spec_grid_harness.md`), `--only=` taking `rival:<temperament>:<level>`.

1. **Table:** the rival against the eight harness bots and against itself, 200 rounds, each blocking rule.
2. **Scripted students** (small bots that stand for one player habit):
   - `one_line` (always SHOULDER to L. HIDDEN): the rival's block rate on it in exchanges 6-10 against 1-5.
   - `turtle`: time until its ward first breaks.
   - `fisher` (waits one cell off and parries every attack it sees): the rival's feint share in its last ten
     attacks against its first ten.
   - `waver` (keeps the sword moving): share of the rival's attacks that are `beat`.
3. **Reaction audit:** the runner records, for every rival ward arrival and intent change caused by the player,
   the time since the stimulus. Print the minimum.
4. **Determinism:** two runs, same seed, identical output.

## Acceptance criteria

Phase 1
- Beats `still`, `masher` and `liner` in 80 % of rounds or more; loses fewer than 60 % to `reader`.
- Never stalls: time-outs under 5 % against every bot except `turtle`.
- Reaction audit minimum is 0.18 s or more.
- No rule code changed; `--matrix` goldens unchanged.

Phase 2
- `one_line`: block rate in exchanges 6-10 is 80 % or more (adept), from below 60 % in 1-5.
- `turtle`: ward broken within 30 s in 90 % of rounds.
- `fisher`: feint share at least doubles.
- `waver`: more than half of attacks are `beat`.

Phase 3
- Level order holds: master beats adept, adept beats novice, each in 65 % of rounds or more, for each temperament.
- No temperament beats another in more than 65 % at the same level.
- One play session by the owner: can name which temperament they are facing without the HUD. (Not headless.)

## Tasks

| # | Ticket | Size |
|---|---|---|
| R1 | `grid/rival.gd`: senses buffer, per-stimulus lag, snapshot rules | 1 d |
| R2 | Hand: centre-then-flick cut, feint release, ward follow | 0.5 d |
| R3 | Intents `cover`, `line`, `punish`, `answer`; spacing and think timer | 1.5 d |
| R4 | Hook into `grid_duel.gd` as dummy mode 4 "THE RIVAL" and into the runner; reaction audit | 1 d |
| R5 | Phase 1 table and tuning to acceptance | 1 d |
| R6 | `habit` table and `off_height` | 1 d |
| R7 | `feint_then`, `catch`, `beat`, `thrust`, `step_heavy`, `yield` | 1.5 d |
| R8 | Bandit scoring and novelty penalty | 0.5 d |
| R9 | Scripted students `one_line`, `fisher`, `waver`; phase 2 acceptance | 1 d |
| R10 | Temperament and level tables; selection; HUD name; phase 3 table | 1.5 d |

Depends on H2, H6, H8 (rules core, bot base, runner) and M1 (bout) for round structure.
