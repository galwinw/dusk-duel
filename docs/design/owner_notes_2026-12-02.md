# Owner's notes after the first play session (2026-12-02)

Taken down as said. All of these are for LATER: the owner's priority right now is graphics (the characters look
smeared). Turn each into a spec before building; none is started.

1. **Blocking feels unfair.** Under the SIDE rule a ward on the wrong side is punished although height is ignored,
   "and essentially those are the same dimensions just switched". Find a middle ground and try several: for
   example a ward stops a cut whose line passes within one or two adjacent cells of it (distance on the nine-cell
   grid), with the quality of the block falling off by distance. The owner wants to try different blocking methods
   side by side, so keep rules switchable (the B key already cycles three) and measure each with the matrix and bots.
2. **Keep watching alternative ways the game could play.** Blocking is one example; the owner expects to try other
   variants of the core rules too.
3. **Double jump does nothing useful: replace it** with something that matters in a duel (to be designed).
4. **Add sprint.**
5. **End goal: 5v5 in an arena**, five to a side, moving around and fighting. This changes camera, targeting,
   the stance grid's assumption of one opponent, AI and netcode. Needs its own design document before any code.
6. **Loose grip is tuned too loose**: "right now it seems like you really need to be too loose with it". Revisit how
   grip firms up and what a loose sword can and cannot do, especially with several opponents.

What the owner liked: the sounds, the play area ("crisp"), the sun's lighting, the review process.
What the owner rejected: the characters are "very, very smeared and smudgy" and look nothing like the concept image.

## Follow-up 2026-12-04: NEAR blocking rule built for trial
Rule 3, "NEAR" (`--rule=3`, B cycles to it; `play.bat` now starts on it): the ward's cell compared with the cell the
blow arrives in. Same cell = clean block. One cell off along one axis (sideways OR in height) = blocked at the heavy
posture cost. Diagonal or two cells off = hit ("TOO FAR"). Thrust: centre column, middle or low = clean; one column
off, or one row too high = heavy. Code: `_answer` in `grid/grid_duel.gd`; the matrix knows the rule (0 disagreements).
Measured: 4.14 of 9 ward cells block a reaching cut on average, against 3.00 under SIDE. Rival-vs-rival bouts under
NEAR stall: 17 of 23 adept-v-novice rounds ran out the clock (the bots were tuned for SIDE). Human-proxy bout wins
over 12 bouts each: novice 100 %, adept 33 %, master 42 %. If the owner keeps NEAR: raise the one-cell-off posture
cost or make it leave an opening, then retune the rival's attack choice for this rule.

## Direction 2026-12-04: health bars, continuous fights
Owner: "I want this game to be more than just round based ... ultimately I want it to be health bars, and
ultimately ... a 5v5 game mode. The farthest thing I want it to be from is the standard: you get a cut, you restart,
and then you keep going. I want this to be dynamic." Health bars are the chosen direction because they give more
levers. Touches as they are today (land, do nothing) are to go: they must do something or be removed.
Not built yet: waits for the combat-feel revision in grid/ to land (same files).

## Follow-up 2026-12-04 (later): the easy win and the loose stance, changed as agreed
The owner's two findings after playing NEAR: holding the ward in the top cell and cutting down the moment the master's
ward left won every time; and any change of stance made the next cut a touch, so waiting in one cell beat moving.
Built (README "Combat feel revision (2026-12-04)", rules in `grid/grid_swordsman.gd`):
- A cut or thrust out of a ward waits 0.20 s for the guard to come down, at full strength; not for 0.45 s after your own
  block or parry (the earned counter; the grid says COUNTER NOW).
- One step to a neighbouring cell keeps the grip (0.70) and can cut for real as the sword arrives. Two cells at once,
  turning back, or back and forth inside 0.35 s is a flail: loose. After your own cut the grip is loose as before.
- Two cuts flow: one follow-up on another line within 0.7 s is a full cut. A third in a row, or the same line again, is
  a touch until a second has passed.
- NEAR is the default rule; `play.bat` passes nothing.
Measured, 30 bouts each, the exploit played by a script that reacts in 0.20 s: before 100 % of bouts against novice,
adept and master; after 100 % / 17 % / 0 %. Out of a ward a cut now lands 0.35 s after release (was 0.175 s); straight
after a block 0.175 s. Cut spam went from 100 / 100 / 97 % to 0 %.
To watch when playing (all in the README section): the earned counter is very strong in fast hands; "step one cell and
cut round the ward" beats every level when done perfectly (it did before as well); against the adept the old exploit
still works about half the time for someone who reacts in 0.16 s (a 0.25 s lowering time closes that; left at 0.20
as agreed). Not played by a person yet.
