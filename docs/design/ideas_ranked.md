# Candidate additions, ranked by value for effort

Sixteen ideas. Read `game_overview.md` first; the measurements quoted here are explained there.
Every mechanic had to pass the owner's test: it must combine with the existing verbs (stance, cut, feint, ward,
thrust, footwork) in at least three ways, and add no "ability with a cooldown". Sizes: S is one to two days,
M about a week, L two weeks or more, for one programmer.

## The five to build first

| Order | Idea | Size | Why now |
|---|---|---|---|
| 1 | 2. Rules core and bot matrix | M | Every other item is tested through it, and it is the only way to check tonight's two worrying measurements (block-then-cut-back, wound chains) before a person wastes a play session on them. |
| 2 | 1. The bout | S-M | Smallest step from sandbox to game. It also fixes wound chains by resetting after each wound. |
| 3 | 3. The rival | L, in phases | There is no opponent. Phase 1 (a rival that both attacks and defends) is M and is enough to play a bout. |
| 4 | 4. Notched guard | S-M | The one new mechanic I would add before play-testing: it gives the held ward a clock that the attacker steers with line choice, using nothing but the grid. |
| 5 | 5. The steps (drills) | M | The owner is the only tester and the HUD is ten lines of text. Drills also produce the first human data (feint timing, flick speed). |

Build order differs from value rank on purpose: the harness goes first because the bout's and the rival's
acceptance tests run on it. Borrowed time (6) is the first thing after these five; see `open_questions.md` Q6.

---

## 1. The bout: rounds, a win condition, restart (S-M) — spec: `spec_match_structure.md`

**Pitch.** Three wounds lose a round, three rounds win the match, and after every wound the fighters step
apart and start again. A heavy cut counts double, so the long committed line is worth its risk.

- **Combines with:** stance (the opening stance is chosen in plain sight during the round intro), footwork (ground
  lost is kept after a wound within a round), posture (carried between exchanges, so a turtle starts the next
  one worn), cut length (heavy = two wounds).
- **Risk:** low. The reset distance and heavy-counts-double need tuning.
- **Needs:** code: a pure `Bout` state machine, a reset method on `GridSwordsman`, HUD marks. Art: none (text
  first). Audio: none now; emits the round events the audio plan wants.

## 2. Rules core and bot matrix (M) — spec: `spec_grid_harness.md`

**Pitch.** Not player-facing: the blocking and contact rules move out of the scene into a class with no
rendering, so bots can play thousands of rounds headless. It answers "does the turtle win?" in minutes.

- **Combines with:** everything; each later idea lists a matrix target.
- **Risk:** the refactor touches `_contacts`, `_guarded`, `_body_hit`. Guarded by a byte-identical `--matrix`
  check before and after.
- **Needs:** code only. Fixes `--auto` under `--headless` on the way.

## 3. The rival: an opponent that reads and adapts (L, phased) — spec: `spec_rival_ai.md`

**Pitch.** An opponent that sees what you could see, a fifth of a second late, with a hand as slow as yours, and
learns which of your lines keep working. Three temperaments instead of difficulty sliders that cheat.

- **Combines with:** all verbs, because it plays through the same `Inp` as the player.
- **Risk:** medium. Scripted opponents feel robotic unless their errors are human ones (late, wrong height,
  fooled by a feint). Phase 1 is deliberately plain.
- **Needs:** code: `grid/rival.gd`, the harness. Art: none. Audio: none.

## 4. Notched guard: the grid remembers where it was hit (S-M) — spec: `spec_notched_guard.md`

**Pitch.** Each of your nine ward cells wears separately; block in the same place too often and that cell cracks
and stops guarding for a few seconds. Cells mend only while your sword is somewhere else.

- **Combines with:** line choice (`threat()` lets the attacker pick which cell a cut lands on, so working one
  cell is a plan); height (under SIDE a defender who leaves a worn cell pays wrong-height cost in its
  neighbour); parry (a parry mends the cell, so skill repairs the guard); stance (the cell you rest your sword
  in does not mend, so your favourite attacking stance is your thinnest ward); footwork (a cracked cell is
  answered by giving ground until it returns).
- **Risk:** medium. Nine values is a lot to read; it must show on the grid the player already watches.
- **Needs:** code: nine floats per fighter, one branch in `_answer`, grid drawing. Art: a crack mark. Audio:
  later, block pitch falls as the cell wears.
- **Original?** Positional guard wear on a stance grid is my own; I know of no game it is taken from.

## 5. The steps: ten drills instead of ten lines of text (M) — spec: `spec_onboarding_drills.md`

**Pitch.** One sentence on screen, one thing to do, a dummy scripted for exactly that, and the next drill opens
when the event log shows you did it. The last step is a one-round bout.

- **Combines with:** every verb gets a drill; pass conditions are the `_note()` events that already exist.
- **Risk:** low. The feint drill may show the 0.08-0.13 s window is too short for people; that is a finding.
- **Needs:** code: a drill table, dummy scripts, prompt HUD, progress file. Art: none. Audio: a pass chime.

## 6. Borrowed time on the grid (M)

**Pitch.** Hold Q and the fight runs at 0.28 speed for up to 0.7 s, long enough to see the line and move your
ward. Afterwards you see your opponent a quarter of a second late for 1.6 times what you borrowed.

- **Combines with:** ward and parry (a cut that takes 0.15 s becomes readable, and the parry timeable); feint
  (bait the borrow, then attack into the debt); cut (in slow time a person can reach the further cell and bend
  the end, which today needs a 1,100 px/s flick); stance (while they are in debt, your stance change is unseen
  for 0.25 s, so SIDE and STANCE reads fail).
- **Risk:** medium-high. It is the owner's own hook and it already works in prototype 3, but there the cuts
  took 0.20-0.42 s; here a 0.25 s sight delay may be decisive rather than costly. Needs the harness
  (always-borrow and never-borrow bots, still owed from prototype 3).
- **Needs:** code: port `meter / borrowed / debt` from `duel.gd`, a delayed snapshot of the opponent for
  drawing. `DuelFx.grade()` and the HUD colours exist. Audio: the time-stretch is half the effect.

## 7. The hidden stance hides (S)

**Pitch.** In the two bottom corner cells your blade is behind your body and the opponent's view of it is
switched off. A cut from there shows its line only when the strike begins.

- **Combines with:** cut (the only stance whose line is unreadable, paid for with the longest path to any
  ward); feint (a feint from HIDDEN is a pure bluff); ward (wards from HIDDEN arrive last, about 0.2 s per
  cell); the rival (its senses must obey the same rule).
- **Risk:** low. May make HIDDEN the only attacking stance; the matrix target is that no start cell produces
  more than 25 % of wounds.
- **Needs:** code: skip `_xrays[1]` and mask the cell in the rival's senses. Art: the cape should cover the blade.

## 8. The terrace edge: ground is a resource (S)

**Pitch.** The duel is on a terrace above the town; being driven to its edge costs you. At the edge you
cannot back off, and a wrong-height block or a wound that would push you over counts as a wound.

- **Combines with:** wrong-height blocks (2.6 m/s pushback) and wounds (2.5 / 5 m/s) already move the defender;
  dash (trade places); circling (slower than advancing, so escaping costs time); the bout (ground is kept
  between exchanges).
- **Risk:** low-medium. Today the arena is an invisible 8.4 m circle; the camera must show the edge.
- **Needs:** code: an edge test in `GridSwordsman._body`. Art: a visible edge on `world/dusk_town.gd`.

## 9. Steel pass: the first twelve sounds (M)

**Pitch.** Block, parry, clash, cut, heavy cut, whoosh, feint, ward break, step, dash, round start, round end.
Long quiet, then one loud thing, as `docs/audio_plan.md` describes.

- **Combines with:** not a mechanic. It makes parry and clean-block timing learnable by ear.
- **Risk:** low. Sourcing good sword rings takes longer than the code.
- **Needs:** code: `DuelAudio` fed from the event list (after idea 2 it is one subscriber). Audio: about 40 CC0 files.

## 10. The hem and the blade tell the state (S-M)

**Pitch.** Your cape's burning hem is your posture: it burns high and bright when fresh and gutters as your
guard wears. Your blade's glow is your grip. The bars can then leave the screen.

- **Combines with:** not a mechanic. It keeps eyes on the fighters (the owner's call for the grid HUD) and makes
  the opponent's posture and loose sword readable, which the feint and the beat depend on.
- **Risk:** low. Depends on the art engineer's burn shader exposing one parameter.
- **Needs:** art: burn height uniform in `art/ronin_look.gd`. Code: two lines in `grid_duel.gd` (`set_glow` exists).

## 11. Telling wounds (M)

**Pitch.** A wound stays where it landed: cut on the left and stance changes into your left column slow by a
quarter; cut low and you run and dash slower; cut high and your grip settles slower.

- **Combines with:** line choice (aim wounds to shape the next exchange); stance (the hurt side is where your
  ward is late); feint (they must guard their slow side early); footwork (a leg wound changes spacing).
- **Risk:** medium-high: the leader gets stronger. Only worth it if rounds are longer than three wounds.
- **Needs:** code: wound records with the arrival cell, three multipliers. Art: a visible mark. Bout first.
- **Original?** Wounds mapped to the stance grid's columns and rows is my own.

## 12. The last exchange, replayed with its reason (M)

**Pitch.** After a wound, tap a key to watch the last two seconds at quarter speed with the arrival cell and
the reason ("WRONG HEIGHT") drawn on the grid. It answers "why did that hit me?".

- **Combines with:** not a mechanic. Recorded inputs also give exact regression tests.
- **Risk:** low once inputs are recorded; the rules are already tick-stepped.
- **Needs:** code: input recording (harness), a playback mode. Idea 2 first.

## 13. A second swordsman on a gamepad stick (M)

**Pitch.** The right stick has nine natural positions, so a second player can hold a pad. Two people at one
screen is the cheapest way to find out whether the duel is fun.

- **Combines with:** all verbs. The stick snaps to a cell where the mouse drags to it, so the two inputs will
  differ in feel.
- **Risk:** medium. The camera is over one shoulder; a shared side view (`--orbit` exists) reads worse.
- **Needs:** code: a second input source, a side camera. Art and audio: none.

## 14. Bind and wind (L)

**Pitch.** A blocked cut does not bounce: the blades stay crossed for up to half a second. Whoever moves the
cursor to a neighbouring cell with the firmer grip carries both swords there and opens the line.

- **Combines with:** grip (firmer wins); stance (the cell you wind to is your next stance); thrust (out of a
  bind through MIDDLE); footwork (stepping back breaks it); feint (start a wind, stop).
- **Risk:** high. A new state with two-sided input and new animation. It would replace block-then-cut-back
  with a contest, so it is the fallback if the harness shows that problem cannot be tuned away.
- **Needs:** code: a BIND mode in `GridSwordsman`. Art: crossed-blade poses for nine cells. Audio: a grinding loop.
- **Original?** Binding is fencing vocabulary (a genre convention); resolving it by grid moves is my own.

## 15. Stepping off the line (M-L)

**Pitch.** Fighters stop turning to face each other instantly. Dash to the side and for a moment your cuts
arrive one column over from where their ward expects.

- **Combines with:** dash (gets a second purpose); cut (`threat()` gains an angle term); ward (answered by
  turning or by shifting a column); OPEN (a knocked fighter turns slowly).
- **Risk:** high. It breaks the assumption behind `--matrix` and the over-the-shoulder camera.
- **Needs:** code: turn rate in `GridSwordsman.step`, `threat()` change, camera work. Not before PvP.

## 16. The draw (M)

**Pitch.** Each round opens with swords sheathed. The first cut is drawn straight out of the scabbard along a
line you choose, faster than any other cut but with nothing to ward with until it is out.

- **Combines with:** line choice; distance; feint (a hand to the hilt). Only three, and only at round start.
- **Risk:** medium. A one-moment mini-game beside the grid rather than inside it; it fails the spirit of the
  combination test and is listed for completeness.
- **Needs:** code: a SHEATHED mode. Art: draw poses (the scabbard exists in `skin/katana.gd`).

---

## Not ideas, but owed

Two tuning problems found tonight belong in the harness's first experiments, not in a feature list:
the attacker's 0.32 s recovery after a block against a 0.15 s counter-cut, and a one-cell cut being unable to
wound from a standstill. Both are in `spec_grid_harness.md` (first experiments) and `open_questions.md`.
