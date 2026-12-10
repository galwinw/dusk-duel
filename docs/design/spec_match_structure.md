# Spec: the bout (rounds, win condition, restart)

## Goal

Turn the sandbox into a match: something starts, somebody wins, and one key plays it again. Also end wound
chains (one hit becoming three because the victim is OPEN) by separating the fighters after every wound.

## Rules

| Constant | Value | Note |
|---|---|---|
| `WOUNDS_TO_LOSE` | 3 | as `DuelSim.RULES["wounds_to_lose"]`; `ui/duel_hud.gd` already draws three marks |
| `HEAVY_WOUNDS` | 2 | a heavy cut (power 1.15 or more) counts as two wounds (owner decision, Q2) |
| `ROUNDS_TO_WIN` | 3 | best of five |
| `ROUND_TIME` | 60 s | counts only during FIGHT; as `ROUND_LIMIT` in `sim_run.gd` |
| `INTRO_TIME` | 1.6 s | "ROUND 2" for 1.0 s, then "BEGIN" |
| `BREAK_TIME` | 1.1 s | from the wound to the restart |
| `ROUND_END_TIME` | 2.4 s | |
| `START_GAP` | 3.2 m | today's `_reset` distance |
| `EDGE_MARGIN` | 0.6 m | nobody is restarted closer than this to the arena limit (`ARENA` = 8.4 m) |
| `POSTURE_FLOOR` | 0.5 | the wounded fighter restarts with at least this much posture |

1. A cut with power 0.60 or more is a wound. A touch (below 0.60) changes nothing.
2. Three wounds lose the round. Three rounds win the match.
3. After a wound that does not end the round, there is a break: blades are dead, then both fighters are put
   `START_GAP` apart on the line they were on, about their midpoint, and the fight resumes. Ground gained is kept.
4. Posture is kept across breaks (the wounded fighter gets at least 0.5). It is full again at each round start.
5. When the clock runs out: fewer wounds wins the round; if equal, the fighter with more posture by at least 0.1;
   if still equal, the clock is switched off and the next wound wins ("LAST CUT").
6. A new round starts from the centre: positions as `_reset`, wounds 0, posture 1.

## States

    INTRO --(1.6 s)--> FIGHT --wound, round not over--> BREAK --(1.1 s)--> FIGHT
                         |                                
                         +--wound that ends the round, or time out--> ROUND_END --(2.4 s)--> INTRO (next round)
                                                                          |
                                                                          +--someone has 3 rounds--> MATCH_END --confirm--> INTRO (round 1, scores 0)

| State | Blades can wound | Player input allowed | Clock | On entry |
|---|---|---|---|---|
| INTRO | no | cursor (stance) and ward only; no move, dash, jump, cut, thrust | stopped | place fighters; banner |
| FIGHT | yes | all | runs | banner "BEGIN" on first entry of a round |
| BREAK | no | cursor only | stopped | wound banner (exists) |
| ROUND_END | no | cursor only | stopped | banner "ROUND TO YOU" / "ROUND LOST" / "DRAWN" |
| MATCH_END | no | confirm, change opponent | stopped | banner "VICTORY" / "DEFEAT", the round score |

The stance cursor stays live in every state on purpose: both fighters choose their opening stance in plain sight
during INTRO, which is the first read of each round.

"Blades can wound: no" means `GridRules._contacts` returns at once; swords still move and animate.

## Restart after a wound (end of BREAK)

    mid   = (pos0 + pos1) / 2, y = 0
    axis  = (pos1 - pos0) flattened and normalised; if shorter than 0.01, use (0, 0, -1)
    limit = ARENA - EDGE_MARGIN - START_GAP / 2
    if mid.length() > limit: mid = mid.normalized() * limit
    pos0 = mid - axis * START_GAP / 2,  pos1 = mid + axis * START_GAP / 2

For each fighter, a new `GridSwordsman.recover(at, toward)`: as `place()` but it keeps `cur`, `cell`, `posture`
and `wounds`; sets `p = Vector2(cell)`, `mode = READY`, `structure = 1`, `vel`, `fling`, `fling_v`, `pv` to zero,
`e`, `th`, `ww`, `wind_w`, `hold`, `mode_t` to 0, `landed = true`, `dash_t = 0`, `dash_cool = 0`, `jumps = 0`,
`grounded = true`, `pos.y = 0`. Then `skin.snap()` and `_fx.clear_trails()` as `_reset()` does. The camera
already eases to its new place (`_camera`, 9/s).

## Edge cases

- **Both wounded in the same tick.** Both wounds count. If both reach three together, the round is drawn: nobody
  scores, the round is replayed, and the round number does not advance.
- **A second hit during the hit-stop or BREAK.** Impossible: entering BREAK kills blades on the same tick the
  wound is recorded. `Bout.wound()` ignores calls outside FIGHT.
- **Heavy cut at two wounds.** Goes to three: the round ends; the extra wound is not carried over.
- **Wound at the clock's last tick.** The wound is processed first, then the clock.
- **Time out in sudden death.** There is no clock in sudden death. To prevent an endless stand-off, after 30 s
  of sudden death the fighter nearer the arena centre wins the round (it rewards holding ground).
- **Pause (P) and hit-stop.** The bout advances on the fight's `dt` (zero while paused or stopped), not on real time.
- **R.** In a bout: restart the match from round 1. In practice: today's `_reset`.
- **G (change opponent).** Restarts the match.
- **Practice.** Dummy modes 0, 1 and 3 never attack or only thrust; the bout is off for them and everything
  behaves as today. The bout runs when the opponent can fight back: dummy mode 2 now, the rival later.
  `--practice` forces it off; `--auto` and `--matrix` imply `--practice` so their output does not change.
- **`who[i].wounds`.** Kept as the per-round count and zeroed by the bout at round start; the HUD's "cut them N" reads it.

## Code shape

`grid/bout.gd` (`class_name Bout extends RefCounted`), no engine nodes:

    enum { INTRO, FIGHT, BREAK, ROUND_END, MATCH_END }
    var phase, t, clock, round_no, rounds: Array[int], wounds: Array[int], sudden: bool
    var events: Array[Dictionary]        # round_start, begin, wound, break_end, round_end, match_end, sudden
    func step(dt: float, posture: Array[float], pos: Array[Vector3]) -> void
    func wound(victim: int, heavy: bool) -> void
    func blades_live() -> bool
    func may(action: String) -> bool      # "move", "cut", "thrust", "ward", "cursor"
    func confirm() -> void                # from MATCH_END

`grid_duel.gd` owns one `Bout`, zeroes forbidden inputs before `rules.step`, calls `bout.wound()` on `cut` /
`heavy cut` events, performs the restart on `break_end` and `round_start`, and shows the banners. The same
`Bout` drives `grid_sim_run.gd`. Bout events are the hooks `docs/audio_plan.md` asks for (round start, round end).

HUD, first version, one text line at the top centre in the existing serif: `YOU ●●○   2 — 1   ●○○ RIVAL   0:42`
(filled = wounds taken; middle = rounds). Marks in the style of `DuelHud._plate` come later.

## How to test headless

1. `grid/bout_test.gd` (`extends SceneTree`): drives a `Bout` with synthetic time and wounds, prints one
   `PASS` / `FAIL` line per case, exits non-zero on a failure.

       timeout 60 "$G" --headless --path . --script res://grid/bout_test.gd

   Cases: three plain wounds end a round; heavy then plain ends it; heavy at two wounds ends it without
   carry-over; double wound; double wound to three is a draw and replays; time out with 1-0 wounds; time out
   level on wounds with posture 0.8 against 0.5; time out fully level enters sudden death; sudden death ends on
   the next wound; 30 s of sudden death ends by position; three rounds end the match; `wound()` during BREAK is
   ignored; `may("cut")` false outside FIGHT; `confirm()` returns to round 1 with scores cleared; restart
   positions stay inside `ARENA - EDGE_MARGIN` when the midpoint is at the edge.
2. Through the harness: `grid_sim_run.gd --rounds=200` with `liner` against `liner` and `reader` against
   `riposter`: every round ends; mean round length printed; no round has a wound landing on an OPEN fighter
   within 1.1 s of the previous wound.
3. `--auto --mode=2 --until=40` (headless, after ticket H5): the result line includes rounds and prints no script error.

## Acceptance criteria

- All `bout_test.gd` cases pass.
- A match against dummy mode 2 can be played from "ROUND 1" to "VICTORY" or "DEFEAT" and restarted with one key,
  without touching R.
- No wound can be scored outside FIGHT (harness tally: zero).
- After a wound both fighters are READY, 3.2 m apart, facing, inside the arena, with the player's cursor cell unchanged.
- `--matrix` goldens unchanged; `--auto` output unchanged in practice mode.
- Bot matrix: mean match (best of five) between 60 s and 240 s for `reader` against `reader`. Outside that
  range, change `WOUNDS_TO_LOSE` or `ROUND_TIME`, not the fight rules.

## Tasks

| # | Ticket | Size |
|---|---|---|
| M1 | `Bout` class with states, clock, scoring, events | 1 d |
| M2 | `bout_test.gd` with the cases above | 0.5 d |
| M3 | `GridSwordsman.recover()` and the restart placement | 0.5 d |
| M4 | Wire into `grid_duel.gd`: input gating, dead blades, wound forwarding, restart, R / G / confirm, `--practice` | 1 d |
| M5 | HUD line and banners (ROUND n, BEGIN, ROUND TO YOU, LAST CUT, VICTORY, DEFEAT) | 0.5 d |
| M6 | Use `Bout` in `grid_sim_run.gd`; print match length | 0.5 d |
| M7 | Tune `START_GAP`, `BREAK_TIME`, `HEAVY_WOUNDS` from the matrix and one play session | 0.5 d |

Depends on H2 (rules core) for M4 and M6; M1-M3 can start at once.
