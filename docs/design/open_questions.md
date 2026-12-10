# Open questions for the owner

Each has my recommendation. Where a measurement can settle it, the harness run that would is named
(`spec_grid_harness.md`). Ordered by how much other work waits on the answer.

## Q1. Which blocking rule ships: EXACT, SIDE or STANCE?

Three rules are live behind the B key and every feature must be tested three times while that is so.

**Recommendation: SIDE**, decided after one harness table per rule. Reasons: a cut reaches the guard 0.11-0.18 s
after it starts, so under EXACT a wrong guess at height is a wound with no chance to correct, which makes
defence a coin flip (the README's second failure mode). SIDE keeps the side read as the pass/fail and turns
height into cost, pushback and the right to parry, which is a gradient a player can learn on. STANCE (guarding
with no button) removes a decision. Keep the losing rules behind `--rule` for a month, then delete them.

## Q2. Round and match length; does a heavy cut count double?

**Recommendation:** three wounds lose a round, first to three rounds, 60 s clock, heavy cut = two wounds. The
heavy cut needs a corner-to-corner line with a step from range (measured 1.21 from 2.4 m); it is the most
committed attack in the game and today earns the same as a two-cell cut. If the matrix shows `step_heavy`
deciding more than a third of rounds, drop it to one wound.

## Q3. Is "block, then cut back" meant to be this strong?

Measured: a defender who cuts within 0.15 s of blocking hits an attacker who cannot ward; at 0.20 s the
attacker's ward is up but too loose and is beaten aside. Prototype 3 was dropped for being "block, then slash
at the right time".

**Recommendation:** keep the answering cut only as the reward for a clean block (right height). After a
wrong-height block the defender is already pushed back at 2.6 m/s; check in the harness that this puts the
answer out of reach, and if not, shorten the attacker's recovery after a block from 0.32 s to 0.22 s for
wrong-height blocks only. Decide from the `riposter` row; target at most 55 % against `reader`.

## Q4. Should hand speed decide how hard a cut is?

Measured: a two-cell drag slower than about 9 cells/s (roughly 1,100 px/s) becomes a one-cell cut, because the
further cell must be reached within about 0.12 s of crossing the first border. A slow, deliberate drag gives a
touch. Prototype 4 was built on the opposite principle ("mouse speed is not the skill").

**Recommendation:** make the line's length depend on where the cursor is when the strike begins, and lengthen
the reach window to the whole wind-up plus 60 % of the strike. Speed then affects only how early the cut starts.
Confirm with the drill log (flick speeds in drill 2) before changing it.

## Q5. A one-cell cut cannot wound from a standstill (power 0.54-0.58, threshold 0.60). Intended?

**Recommendation:** yes, keep it, and say so in the game: a short cut needs a step (holding W from range it is
0.72). It gives the short line a role (fast touch, beating a loose sword, drawing a ward) without making it
the safe default that the thrust was in the v0 rules. But the HUD line "Longer drag = harder" should become
"Short cuts need a step".

## Q6. Does borrowed time come to the grid duel?

It is the idea that is most the owner's own, and it exists only in prototype 3 (`duel.gd`). The grid duel has none.

**Recommendation:** yes, as the sixth item, after the bout, the rival and the drills exist to test it against.
Cuts here land in under 0.2 s, so slow time is the one tool that makes a reactive read possible for a person,
and the debt (seeing 0.25 s late) would be severe at these speeds. Start from prototype 3's numbers (0.28 speed,
0.7 s per meter, 1.6x debt) and expect to cut the debt's delay to about 0.12 s.

## Q7. Keep jump, double jump and air dash?

No rule gives them a purpose and no test covers a cut against an airborne body.

**Recommendation:** disable jumping in bouts until it has a job, and keep the dash. Fewer verbs, each one
loaded, is the stated design value. If a job appears (for example clearing a low line at the cost of having no
ward in the air), bring it back with a matrix test.

## Q8. Is the feint window (0.08-0.13 s after the cut starts) usable by a person?

**Recommendation:** measure it in drill 8 before changing anything. If the owner lands fewer than half of
attempted feints, lengthen the wind-up to 0.14-0.18 s and take the same amount off the recovery, so total cut
time is unchanged. A longer wind-up also gives the parry something to time.

## Q9. Should the opponent's blade stay drawn through bodies, and should HIDDEN hide?

The x-ray line was added so that left-side stances are readable. It also cancels the HIDDEN stance, which the
README counts on as an answer to stance reading.

**Recommendation:** keep the x-ray for seven cells, switch it off for the opponent's two bottom corner cells
(idea 7), and watch the matrix for HIDDEN becoming the only attacking stance.

## Q10. May the opponent's guard wear be shown (notched guard)?

The owner ruled out drawing threat on the grid so eyes stay on the fighters.

**Recommendation:** show it on the fighter, not the grid: spark colour on their blocks, the cell named in the
break banner, later the cape hem (idea 10). Add pips beside their name only if play shows people cannot tell.

## Q11. Do touches do anything?

A touch (power 0.30-0.60) flashes and changes nothing.

**Recommendation:** leave it for now. With notched guard, a touch on a guard already matters (it wears the
cell). Revisit only if play shows short cuts are never used.

## Q12. What is the default on launch: practice, drills or a bout?

**Recommendation:** first launch starts the drills; after that, a bout against the last rival chosen, with G
and T reaching practice and drills. `--auto`, `--matrix` and `--practice` stay as they are for tests.

## Q13. Who is the first human opponent?

The game's promise is skill-based 1v1, and every result so far is script against script.

**Recommendation:** a second player on a gamepad stick at the same screen (idea 13) before any network work.
It costs about a week and answers whether two people enjoy this. The parked server code in the elemental
project is a later reference, not a starting point.

## Q14. Rival names and temperaments

The spec uses The Still One, The Storm and The Liar as working names for three temperaments.

**Recommendation:** keep three temperaments; the names are placeholders for the owner to replace with the
town's own characters once the world has names.

## Q15. Retire the old prototypes?

`duel.gd` / `main.tscn` (time debt), `free/` (free sword), `draw_toy.gd`, and the v0 `duel_sim.gd` /
`duel_bots.gd` / `sim_run.gd` all still load. The README's first paragraph describes only the oldest.

**Recommendation:** keep `duel.gd` until borrowed time is ported (it is the reference), move the rest to an
`_old/` folder after the harness exists, and rewrite the README's opening to describe the grid duel.
