# Spec: the steps (onboarding drills)

## Goal

A new player can win a round against the novice rival within 15 minutes of first launch, without reading a
paragraph. Today the rules are taught by ten lines of HUD text (`_hud()` in `grid/grid_duel.gd`) and four
dummies cycled with G.

Second goal: collect the first human numbers. Nobody has played this; the drills log what people can and
cannot do (flick speed, feint timing, parry timing).

## Rules of the format

- One drill on screen at a time: a title, one sentence of at most 14 words, and progress pips.
- The dummy is scripted for that drill only.
- A drill is passed by events from the rules (`GridRules.events`, today's `_note()` strings), never by a timer.
- After three failures of the same kind, one hint line appears, chosen by the failure reason the game already
  computes (`WRONG SIDE`, `loose grip`, `too close`, ...).
- The full reference text stays available on H. The grid stays on screen in every drill.
- Progress is saved to `user://steps.cfg`. T opens the list; finished drills can be replayed; Esc returns to practice.
- Drills run with the bout off, the blocking rule fixed to the shipping rule (SIDE unless Q1 says otherwise),
  and jump disabled.

## The drills

| # | Title | Prompt | Dummy | Pass when | Hints (reason: text) |
|---|---|---|---|---|---|
| 1 | Stances | "Move the mouse to a cell. Hold still until the dot fills." | stands, sword low, does nothing | `structure > 0.8` reached in 3 different cells, one of them a corner | still moving after 10 s: "Small movements. The sword is heavier than your hand." |
| 2 | The cut | "Hold LEFT and flick across two cells." | stands, unguarded (`bare`) | 2 events `cut` or `heavy cut` | line shorter than 1.5: "Faster: reach the far cell before the blade leaves." grip at launch below 0.6: "Settle first. A moving sword only touches." `too close`: "Step back: cut with the outer blade." |
| 3 | Step into it | "Hold W as you cut, corner to corner." | stands at 2.4 m, steps back to 2.4 m after each hit | 1 event `heavy cut` | power below 1.15 with a line under 2.5: "Start in a corner, end in the far corner." |
| 4 | Firm beats loose | "Their sword is moving. Cut now." | waves its sword between cells without settling | 2 events `beat a loose sword` | blocked or missed: "Wait until their dot is small." |
| 5 | Ward the side | "Hold RIGHT on the side their sword is on." | every 2.5 s: takes a stance in plain sight, holds 1.0 s, cuts a line from that side | 4 events `blocked` (any height) | `WRONG SIDE`: "Their right is your left: mirror them." `NO WARD`: "Hold RIGHT before they cut." |
| 6 | Read the height | "Same side, and the height the cut arrives at." | as 5, lines chosen to arrive high, middle and low in turn | 3 clean blocks | `off height`: "It held but it cost you. Watch where the line ends." |
| 7 | The parry | "Bring your ward in just as they cut." | metronome: stance, 1.2 s, cut; same line three times, then another | 2 events `parry` | blocked without parry: "Wait one cell away. Arrive late." |
| 8 | The feint | "Tap LEFT across a cell and let go. Then cut the other side." | the reading turtle (dummy mode 1) | a `feint`, then within 1.5 s a `cut` on the dummy | no `feint` event after 5 cuts: "Let go sooner: as the sword draws back." |
| 9 | The centre | "From MIDDLE, press F." then "Stand in MIDDLE and let them thrust." | part A: holds a side ward. Part B: thrusts every 2 s | A: 1 thrust lands. B: 1 `thrust turned aside` | A blocked: "They are covering the middle. Wait for a side ward." |
| 10 | Break a guard | "They block everything. Hit where their ward is not." | the reading turtle | 1 event `ward broken` | 6 clean blocks in a row: "Same side, different height." |
| 11 | First bout | "First to three wounds." | novice rival (dummy mode 2 until the rival exists), one round | the round ends, win or lose | none |

Order rationale: sword before body, attack before defence (it is more fun), defence in the order the blocking
rule is layered (side, height, timing), then the two answers to a good defence (feint, drain), then a real fight.

If notched guard is built, drill 10 becomes "Hit the same place until it cracks" and passes on the crack.

## States

    LIST --choose--> BRIEF (prompt shown, dummy placed, 1.0 s) --> ACTIVE --pass condition--> PASSED (banner 1.2 s, chime) --> BRIEF of the next
                                                                     |
                                                                     +--Esc--> LIST          +--R--> BRIEF (same drill)

First launch (no `steps.cfg`) starts at BRIEF of drill 1. After drill 11: "THE STEPS ARE DONE", then practice.

Each drill is a row in `grid/steps.gd`:

    {"id": "ward_side", "title": "...", "prompt": "...", "dummy": Callable, "setup": {"gap": 1.8, "bare": false, "rule": 1},
     "pass": Callable (events, state) -> int progress, "need": 4, "hints": {"WRONG SIDE": "...", "NO WARD": "..."}}

## Telemetry (owner's machine only, a local file)

`user://steps_log.csv`, one row per attempt event: drill, time since drill start, event, power, line length, grip
at launch, cursor speed in the 50 ms before the cut started (cells/s), time between cut start and LEFT release
(for feints and near-feints), time between ward arrival and the cut reaching it (for parries and near-parries),
failure reason. This answers Q4 and Q8 with data instead of opinion.

## Edge cases

- **Player wounds the dummy outside the drill's point** (e.g. cuts in the ward drill): allowed, not counted.
- **Dummy wounds the player in drills 5-7:** no penalty beyond the banner; drills cannot be lost.
- **Drill 2 and hand speed.** Tonight's probe: a two-cell drag slower than about 9 cells/s becomes a one-cell cut
  (power 0.54-0.62, a touch or barely a cut). Many first attempts will fail this way; the first hint targets it.
  If more than half of logged attempts in drill 2 are short lines, that is evidence for changing the rule (Q4),
  not for a better hint.
- **Drill 8 and the feint window.** The wind-up is 0.08-0.13 s. If the owner cannot pass drill 8 in ten tries,
  record it and widen the window (Q8) rather than lowering the drill.
- **Blocking rule switched with B during a drill:** B is disabled in drills.
- **Player in a cracked / OPEN state when the drill passes:** pass anyway.
- **Mouse not captured** (Esc pressed): the drill clock pauses; the prompt says "click to continue".

## How to test headless

Each drill gets a scripted student: a function that produces `Inp` at human limits (stance hand 8 cells/s, flick
12 cells/s, reactions 0.25 s after the stimulus) and is expected to pass.

    timeout 120 "$G" --headless --path . -- --steps=all --auto --until=120

prints one line per drill, `step 5 ward_side PASS 9.8 s (4/4)`, and exits non-zero if any fails. Also:

- `--steps=all --auto --student=idle`: a student that does nothing must pass none (no drill passes by waiting).
- `--steps=2 --auto --student=slow` (flick at 5 cells/s): must fail drill 2 and trigger the "Faster" hint; the
  log line names the hint shown.
- `--steps=8 --auto --student=late` (releases 0.2 s after the cut starts): must not produce a `feint`.
- Save file: run `--steps=1 --auto`, then start again and check the run begins at drill 2 (use
  `--stepsfile=C:/out/steps.cfg` so tests do not touch the owner's progress).

This needs the headless-safe `--auto` (ticket H5) and the events list (H2).

## Acceptance criteria

- Every scripted student passes its drill within 30 s of fight time; the idle student passes none.
- Each hint in the table is shown by at least one failing student in tests.
- During a drill the screen shows at most: the title, one sentence, pips, one optional hint line, the grid, and
  the event banner. The ten-line reference is hidden unless H is pressed.
- Progress survives a restart.
- `--matrix` goldens and the bot table are unchanged (drills change no rule).
- Not headless: the owner, starting from drill 1, reaches drill 11 in 15 minutes or less, and the log from that
  session is attached to the README with the flick-speed and feint-timing figures.

## Tasks

| # | Ticket | Size |
|---|---|---|
| S1 | `grid/steps.gd`: drill table format, state machine, pass counters from events | 1 d |
| S2 | Drill dummies: still, stepping-back, waver, announced cutter (side / height variants), metronome, thruster | 1.5 d |
| S3 | Prompt HUD (title, sentence, pips, hint line); hide the reference text behind H; pass banner | 1 d |
| S4 | Hint selection from failure reasons, after three of a kind | 0.5 d |
| S5 | Save and load `user://steps.cfg`; T list screen; first-launch start | 0.5 d |
| S6 | Scripted students (pass, idle, slow, late) and `--steps`, `--student`, `--stepsfile` flags | 1.5 d |
| S7 | Telemetry file | 0.5 d |
| S8 | Drill 11 hook to the bout and the novice rival | 0.5 d |
| S9 | Owner session; write up the log; adjust prompts | 0.5 d |

Depends on H2, H5 (events, headless `--auto`); S8 on M4 and R4.
