# Development log

A rules-only test bed for a symmetric 1v1 blade duel (everyone has the same kit). Nothing here is
playable by hand yet: `duel_sim.gd` is the rule set as a 60-tick simulation, `duel_bots.gd` holds test
players, `sim_run.gd` plays them against each other.

    godot --headless --path . --script res://sim_run.gd -- --rounds=200 [--only=counter,reader] [--set=rule:value,rule:index:value]

The design's north star: avoid the two ways duel games fail, (1) defence that is reactive and safe,
(2) offence that is a coin flip.

## v0 rules (2026-11-23) and verdict: NOT it

Three cuts (thrust / slash / cleave, visible wind-ups 0.33 / 0.40 / 0.65 s), three answers (block costs
guard, parry, evade), bends (feint, delay, switch) that cost tempo, three wounds lose a round.

Bot matrix, row's round win %, 200 rounds each:

| | turtle | counter | masher | reactor | mixer | reader |
|---|---|---|---|---|---|---|
| counter (blocks, punishes recoveries) | draw | draw | 100 | 100 | 100 | 53 |
| reactor (textbook answers after 0.25 s) | 100 | 4 | 100 | draws | 100 | 53 |
| mixer (random cuts and bends) | 100 | 2 | 52 | 2 | 46 | 5 |
| reader (learns what works on this opponent) | 81 | 58 | 95 | 58 | 95 | 49 |

- The pure turtle never wins: good.
- Block-and-punish beats every offence except the adaptive one, which only breaks even. Three rounds
  of tuning (safer chain ends, dearer blocks, shorter whiff and feint recoveries) moved the reader
  between 50 and 55 % against it. That is failure mode 1.
- Most wounds are thrusts landing on an opponent's wind-up: the fastest cut dominates.
- Limits of this evidence: the bots are crude, the reactor reacts perfectly every time (no human does),
  and no person has played it.
- It is also a conventional design: a competent footsies-and-punish fighter, not a new idea.

## Prototype 2: blade-drawing toy (2026-11-23)

`play.bat` (or `godot --path .`) opens `main.tscn` / `main.gd`: you steer the sword tip directly with
the mouse; holding the left button draws a burning line that hangs in the air; right button or Space
sends every hanging line at the locked dummy. The dummy draws its own lines in plain sight and sends
them at you; swinging your blade across an incoming line returns it (fast, square crossing), stops it
(sloppy crossing, costs guard) or blocks it (still blade, costs more guard). `2` adds a second dummy,
`Tab` switches lock: a returned line goes to whoever you are locked on.

Self-check: `godot --path . -- --auto --shot=C:/path/prefix` (scripted cursor; draws, sends, saves two
screenshots, prints the counters). The automated run exercises drawing, sending and being hit; it does
not exercise returning, stopping or blocking.

Design notes agreed with the owner: one verb (the cut) for attack and defence; lines linger; force is
redirected, not blocked; peeling in team fights is positional (stand between), not a duel lock.

## Prototype 3: time-debt duel (2026-11-23), `main.tscn` / `duel.gd`

Playable against a bot (`play.bat`). DuelSim's three cuts and three answers, sped up so that watching
and answering is not enough on its own (wind-ups 0.20 / 0.26 / 0.42 s, and every wind-up looks the
same for its first 0.09 s). On top:
- Borrow (hold Q): the whole fight runs at 0.28 speed and a red ghost blade shows the opponent's real
  cut. Up to 0.7 s per full meter; the meter refills in about 11 s.
- Pay back: afterwards you see the opponent 0.25 s late for 1.6x the time you borrowed (at least 0.5 s).
  The screen darkens; the bot attacks sooner while you are in this state.
- The bot borrows too (turns gold; you can switch or feint your cut during its slow motion), then is
  blind (turns dark; the banner says so).
The drawing toy is still there as `draw_toy.tscn`.

Self-check: `godot --path . -- --auto --shot=C:/path/prefix`. Not yet done: a bot matrix for the
always-borrow and never-borrow players.

## Graphics pass (2026-11-24)

The time-debt duel now has real fighters, a place and effects. Rules and bot are unchanged.

- `skin/duel_skin.gd`: the fighter. Posed straight from the fight state (no animation player): key
  poses from `skin/duel_poses.gd` are blended by the state's clock, cross-faded on a state change,
  then legs and both arms are solved by IK every frame (hands stay on the hilt, feet plant and step
  while walking). `skin/katana.gd` builds the sword and scabbard. The character model and cel shader
  (`art/character_look.gd`) come from the paused elemental project; the rival is a recolour.
- `arena/arena.gd`: the dais, lanterns, banners, trees, painted sky. `fx/duel_fx.gd`: blade trails,
  sparks, stars and rings, dust, and the screen grade (borrowing, paying back, impact frames).
  `ui/duel_hud.gd`: the HUD. `duel.gd`: rules on top of DuelSim, bot, camera, glue.
- New keys: P pauses.
- Check poses without playing: `godot --path . res://pose_view.tscn -- --poses=guard,block --angles=30,110 --out=C:/x.png`
  or `--cut=1 --steps=6` for a whole cut. It prints any pose whose limbs cannot reach.
- Check the game: `godot --path . -- --auto --seed=9 --shot=C:/out/d --shots=3.7,26 [--cam=orbit]`;
  it prints the score and how many frames a limb was out of reach (and in which state).

Not done yet: the tutorial (next), sound, a bot matrix for always-borrow / never-borrow.
Only checked from stills and the automated run: nobody has judged the motion in play yet.

## Prototype 4: free sword (2026-11-24), `free/blade.tscn` (now the main scene)

The owner found time-debt-on-three-cuts "too simple" (block, then slash at the right time). New rule:
the sword is only ever where you put it. Mouse = where the sword is held (a disc; `free/swordsman.gd`),
the sword follows on a spring (weight), left mouse makes the edge live, right mouse braces. A hit is
the swept blade really meeting a body or the other blade (`free/blade.gd`); power is blade speed at
contact (body motion included). A brace stops what meets it unless the cut is heavy. Locked-on
movement with dash, jump, double jump. G cycles the dummy: holds guards / mirrors your sword / attacks.
The time-debt duel is still `main.tscn` (`godot --path . res://main.tscn`).
Self-check: `godot --path . -- --auto --mode=0|1|2 --shot=C:/out/b --shots=0.6,9` (prints what landed).
Open questions: does stroking feel good or mushy; can a mirroring brace turtle; are the speed
thresholds (8 / 13 / 26 m/s) right for a human hand. Only the scripted player has swung it so far.

### Prototype 4, version 2 "form" (2026-11-24)

The owner's verdict on version 1: "I'm just wiggling my mouse around and I'm just kind of cutting";
wants wiggling punished ("the enemy can hit your sword away if it's not being held properly"), more
keys, and a mechanic that is three-dimensional. Version 2 takes its rules from sword practice:
- GRIP (structure): a sword held still in a guard is firm; a moving sword is loose and a sharp rap
  beats it aside, leaving its owner open (harai). Rapping a firm sword only costs your own grip.
- CUT is one committed stroke from where the sword is wound, through the centre. Only mouse travel
  along that line advances it (capped rate, so mouse speed is not the skill). Power = how far it was
  wound + body momentum; landing with the inner blade (too close) halves it. Letting go early = feint.
- WARD (right mouse): the mouse places the hands and the blade lies across that side. A still ward
  blocks and pays posture (more if caught on its weak end); a ward moved into the cut parries.
- THRUST (F / middle mouse) from the middle guard: fast and long; a firm middle guard turns it aside.
- Dummy modes (G): holds wards / reads your wind-up and wards it (the turtle test) / attacks /
  punishes a loose or wide-open sword.
Scripted results (14 s each, crude script): the turtle dummy blocked 6 of 6 plain cuts; the punisher
beat a waved sword aside 3 times. Nobody has judged the feel. If free form cannot be made to work,
the owner's fallback idea is a nine-cell grid of positions with free mouse inside each cell.

### Prototype 5: the nine-grid (2026-11-24)

The owner chose the nine-grid over free form ("the 9 grid is the most creative because it still
allows freeform mouse... within the grid") and asked for real stances to be studied first. Now the
main scene (`grid/grid_duel.tscn`, `grid/grid_swordsman.gd`); prototype 4 is `res://free/blade.tscn`.
- The mouse moves a cursor over a 3 x 3 grid. Each cell is a stance: centre column HIGH (jodan),
  MIDDLE (chudan), LOW (gedan); right column SHOULDER (hasso), SIDE, HIDDEN (waki); left column
  mirrors the right. Changing cell changes stance and takes time (6.5 cells a second).
- GRIP: settled in a cell = firm; in transit = loose. A cut launched loose is only a touch, and a
  loose sword is beaten aside by a cut that meets it. So flicking between cells loses.
- CUT: left mouse held while the cursor crosses into another cell. The grid is also the plane in
  front of the fighter, so the dragged line is the line the blade travels. Committed, fixed speed
  (0.23 s for one cell, 0.36 s corner to corner). Reaching a further cell in the first 60 % of
  the stroke lengthens it; the cursor's place inside the last cell bends the end. Power = line
  length x grip at launch x closing speed; inner blade halves it. Release before 40 % = feint.
- WARD: right mouse, covers the cell the cursor is in. A waiting ward blocks and pays posture; one
  that arrived in the last 0.2 s parries (one arrival per 0.6 s counts, so a waggled ward does not).
- THRUST: F / middle mouse from MIDDLE or LOW. Free mouse inside a cell leans the sword toward the
  neighbouring stance (a tell, or a bluff).
- Checks: `godot --path . -- --auto --mode=0..3 --shot=C:/out/g --shots=3,20`;
  `godot --path . res://grid/stance_view.tscn -- --kind=stance|strike|ward --angle=180 --out=C:/x.png`
  (3 x 3 sheet) or `--kind=cut --line=0,1,0,-1 --angle=70` (one stroke, nine frames).
Scripted results (20 s each): against the stance-reading turtle 11 of 16 strokes were blocked, 1
cut landed, its ward broke once. A cut arrives from the side its stance is on, so warding the
stance you see blocks most plain cuts; what is meant to beat that is posture drain, the feint
against a timed parry, and the HIDDEN stance. None of that has been tested by a human yet.

#### Nine-grid, revision 2 (2026-11-25)

Owner's verdict on the first build: movement "way too fast", wards that were in the right place
still let hits through ("the hitbox is just off"), animation "slow and sloppy", and the body hides
the katana in left-side stances.
- `--matrix` test (`godot --path . --headless -- --matrix --gap=1.45`): every cut line against every
  ward cell with the real contact code. The first build's correct ward held in only 12 of 29 lines.
- Blocking is now a rule, not thin blade-on-blade contact: when a live blade reaches the defender's
  guard (body radius + 0.24 m), a ward holds if its cell lies within about 35 degrees of the
  direction the cut comes from, seen from the defender (`covers()` in `grid_duel.gd`). MIDDLE and
  LOW wards cover thrusts; a firm MIDDLE stance also turns a thrust. A ward or sword with grip below
  0.35 is beaten aside and the cut carries on. Incidental "stopped by guard" contacts are gone.
  Matrix now: 261 trials, 0 disagree, at gaps 1.0 / 1.45 / 1.6 m. Cuts reach to about 1.65 m.
- Nine ward poses re-keyed as bars across the incoming line (`WARD_MID` / `WARD_SIDE`).
- Every cut and thrust adds a step-in (3.2 m/s). Cuts gather then snap (same total time).
- Movement: run 3.0 m/s (was 5.2), slower backing off and circling, dash 9.5 m/s with 0.9 s
  cooldown, jump 5.6. Stance change 9 cells a second.
- Camera higher and more central; the player's own blade is drawn through the body.

#### Nine-grid, revision 3 (2026-11-25)

Owner: "the slashes are just super slow... and you can just swing the sword around super fast",
some lines "unblockable" (top row and bottom row swipes); asked for research and a real upgrade.
- Timing inverted. Stance changes have weight: the sword follows the cursor at 4.2 cells/s with
  30 cells/s^2 acceleration (about 0.35 s per cell), so a wiggled mouse leaves the sword behind.
  A cut is wind-up 0.09-0.13 s (draws back; letting go here is the feint) then a committed strike
  of 0.11-0.13 s (measured kendo strikes: roughly 0.09-0.15 s), the finish held 0.08 s, then a
  0.3-0.4 s recovery. Simulation runs at 120 ticks/s; the strike pose is unsmoothed.
- Blocking rule (`GridSwordsman.threat`, `covers()`): a ward holds if it is in the column the cut
  comes in from and within 0.6 of the height at which the line reaches the body. So a top-row
  swipe from your left needs the upper-left ward, a bottom-row swipe the lower one, a diagonal is
  covered by the corner or the side. A cut that starts in the centre column is covered at its
  starting height. `--matrix` now runs all 72 lines x 9 wards: 648 trials, 0 disagree, 0 lines
  without a working ward, at gaps 1.0 / 1.45 / 1.6 m.
- The turtle dummy wards the stance it sees and corrects to the true line 0.2 s after a cut
  starts. Scripted: it blocked 13 of 16; the 2 cuts that landed were SHOULDER > LOW, which arrives
  lower than the stance suggests. The attacking dummy now uses 14 lines including the row swipes.
- Not found in research: a sourced table of which guard stops which cut; the mapping is my own.

## Nine-grid, revision 4 (2026-11-26): blocking versions

B switches the blocking rule live (`--rule=0|1|2` on the command line, default 1):
- EXACT: ward on the side the cut comes in from and at the height it arrives.
- SIDE: the right side always blocks; right height = clean block (0.4x posture cost, can parry),
  wrong height = 1.7x cost and pushed back.
- STANCE: as SIDE, and a settled READY stance guards its side with no button.
Every cut that lands on a guard names the reason (WRONG SIDE, WRONG HEIGHT, TOO LATE, NOT SETTLED,
LOOSE GRIP, NO WARD). The opponent's blade is drawn through bodies in cyan; no threat is drawn on
the grid (owner's call: eyes stay on the fighters). Grid is 45 % of the screen height.
`--matrix --rule=N` checks each rule: all three give 0 disagreements over 648 trials.

## Look, revision 1 (2026-11-27): the meadow at sundown

Owner's brief: sleek, old, quiet samurai; a dark figure in a wide hat against a huge low sun, in a
landscape that is mostly colour and air (references: lone silhouettes in flower fields, red maples
with light coming through, fog, drifting embers). Not the earlier cel-cartoon look.

- `world/meadow.gd` (`Meadow`) replaces `Arena` in the grid duel: painted sky with a giant sun and three
  hazed ranges, AgX tonemap, volumetric + aerial fog, 150k grass blades, 15k red flowers, tall plumes,
  procedurally branched maples with leaf cards that glow when backlit, a far gate toward the sun,
  falling leaves, motes, vignette + grain. One wind (`WIND`) drives all of it. `set_fighters()` parts the grass.
- `art/ronin_look.gd` (`RoninLook`) dresses the base body: face and hair hidden, wrapped head, straw hat,
  shoulder and waist plates, skinned wide trousers and sleeves, ragged cloak (takes `drag`). Player is
  black with crimson, rival charcoal with pale steel.
- Sword is PBR steel, no outline. HUD text is a serif face. H cycles: all text / grid only / clean picture.
- Test views: `--nohud`, `--orbit=<deg>,<dist>,<height>`.
- Rules: the sun stays low and in one place; shade is violet, never grey; red, black and straw only;
  nothing in the scene is still. Near haze must stay thin or the fighters wash out
  (`volumetric_fog_density`, `anisotropy`).
- Not done: real character model (still the old body under the clothes), proper tree bark and roots,
  more arenas (moonlit, snow + red flowers, purple field), sound, kenjutsu animation.
  Plans: `docs/audio_plan.md`, `docs/animation_plan.md`.

## Look, revision 2 (2026-11-27): the figure

Owner: the landscape is right, the figure was "blocky, like Roblox"; wants flowing, finely detailed,
film-like characters (references: layered robes, laced armour, woven hats, streaming cloth).

- `art/cloth_sim.gd` (`ClothSim`): position-based cloth pinned to bones, colliding with body capsules,
  blown by the meadow's wind. Used for the coat back and front panels, hanging sleeves, scarf ends,
  hair (wanderer) and the long ragged cloak (retainer).
- `art/ronin_look.gd` rewritten: two distinct figures (wanderer in an indigo coat; retainer in laced
  plate armour with a pale cloak), 44-sided pleated trousers, bound forearms and shins, piled scarf,
  lathe-built woven hat with cords, second sword. One shader cuts weave, folds, plate rows, lacing and
  straw into the normals (height to normal by screen derivatives, no textures).
- Cloth is two-sided: the shader flips the normal toward the eye first. Without that, back faces glow.
- Render settings in `project.godot`: MSAA 4x + FXAA, 8192 sun shadow map.
- Engine verdict: Godot is not the limit. The limit is that the figure is generated by code on top of a
  cartoon base body. Film-grade needs a sculpted, textured character (bought, commissioned, or made in
  Blender / a character tool) imported as glTF; the cloth, lighting and shader work here carries over.

## Look, revision 3: modelled figures (Blender)

The user rejected the code-generated figure as blocky ("like Roblox") and asked for film-level detail,
staying in Godot. The figures are now modelled in Blender by script and imported as glTF.

- Blender 4.5 LTS (portable) lives in `../_tools/blender-4.5.10-windows-x64/blender.exe`.
- `tools/ronin/make_textures.py` computes the tileable surface textures (weave, hemp, twill, coiled straw,
  thatch, laced armour plates, braid, wrapping, hide, hair) into `assets/characters/ronin/tex`
  (`_n` normal map, `_a` brightness / second-colour mask / cavity).
- `tools/ronin/build_ronin.py <base body> <out.glb> wanderer|retainer` builds a fighter on the CC0 base
  skeleton: every garment is dense real geometry (about 180-200k vertices per fighter) with folds, pleats,
  collars, hems, plate rows and cords modelled, plus baked sky-occlusion in the vertex colours.
  - wanderer (you): wide sedge hat with ribs and chin cords, scarf wound to the eyes with two flying ends,
    hair tail, heavy open coat with lapel band and great hanging sleeves over a rust robe with layered
    collars, sash, pleated trousers bound into wrapped gaiters, hand wraps, straw sandals.
  - retainer (rival): peaked straw hat, laced plate cuirass with chest and back boards, shoulder guards,
    hanging armour skirts, splinted forearms and shins, wide magenta sleeves, long weathered cloak,
    red cloth at the back, loose hair.
- Flowing pieces are skinned to grids of extra bones `cl_<piece>_<row>_<col>`; `art/bone_cloth.gd`
  (`BoneCloth`) simulates those bones as cloth (gravity, the meadow's wind, capsule collisions) so the
  modelled detail rides on real cloth motion. Tuning per piece is in `RoninLook.dress()`.
- `art/ronin_look.gd` maps each named surface to a textured material (table `WANDERER`, overrides in
  `RETAINER`). Fighters ignore the fog and are lit by two extra lights that only touch render layer 2
  (`world/meadow.gd`: a warm reflector and a cool kicker), as a film crew would light an actor against the sun.
- `skin/katana.gd` rebuilt: ridged blade with temper line, brass collar, rimmed iron guard, ray skin under
  crossed silk wrap, fittings, lacquered scabbard with knob and cord.
- Camera moved in and to the side (`_camera` in `grid/grid_duel.gd`), lens narrowed to 46 degrees.
  Hit flashes are soft sparks instead of cartoon stars. The blade highlights drawn through bodies are thin lines.
- Rebuild + import: `./build_ronin.sh wanderer` (deletes the stale import so the bone map is re-applied).
  Look at a model: `./shot.sh C:/out/x.png <angles> <distance> <aim x,y,z> --poses=guard [--rival] [--turn=180]`
  (the pose viewer with `--meadow`), or in Blender: `blender -b C:/out/wanderer.blend --python tools/ronin/preview.py -- C:/out/p front,bq body`.
- Known weak points: heads are wrapped hoods (no face), base-body hands and shoes, thumbs do not close
  round the hilt, animation is unchanged (see docs/animation_plan.md).

## Look, revision 4: realistic body, cleaner figures, upright stance

User feedback on revision 3: proportions still read as a toy ("Roblox"), the figures are messy, and the motion needs real
reference. Research was done first (see docs/animation_plan.md, "Reference data and measured targets").

- Base body is now a realistic adult male from MPFB2 (MakeHuman, CC0 mesh/rig), made by `tools/ronin/mpfb_body.py`:
  generated with the game-engine rig, posed into a T, scaled to 1.72 m, saved as `C:/out/base_body.blend`.
  MPFB is installed in an isolated Blender user folder; every run needs
  `BLENDER_USER_RESOURCES=C:\Users\galwi\Projects\_assets_dl\mpfb\blender_user` (zip kept beside it).
  Bone map for Godot: `assets/characters/bonemaps/bonemap_mpfb.tres`.
- `build_ronin.py` keeps its original garment numbers as a "canonical" space and maps every point onto the real body's
  landmarks (`warp`, modes body / arm / real). Trunk cross-sections (`RZ, RA, RF, RB`) are measured on the real body.
  Hands and bare feet come from the body; sandals are fitted to the feet.
- Design cleaned up toward the references: hats about 52 cm across instead of 69, coat to mid-calf, slimmer trousers,
  calmer scarf, no hair bundle on the wanderer, one dark colour family with a single muted red accent per fighter.
- Stance (`skin/duel_poses.gd` RF / LF / LTOE, `DuelSkin.drive_free`): feet about 0.4 m apart and nearly parallel,
  hips square, knees soft instead of a deep wide crouch.
- Not done yet: cut and guard poses re-measured from the kendo mocap; left heel raise; faces (heads are still wrapped).
- Frame rate about 70 fps at 1600x900 on this machine (two fighters of about 180k vertices each).

## Look, revision 5: lean and fitted

User on revision 4 (from a play screenshot): "super goofy", "indented", "doesn't even look like a normal body", wants it
"much leaner and cleaner". The body was fine; the clothes buried it. Changes:
- No hanging sleeves: fitted upper sleeves, wrapped forearms. Coat fitted to the trunk, belted by the sash (the waist
  shows), only its skirt below the sash is cloth. Straight slim trousers. Fold, pleat and crease depths cut to a third.
- Hats about 47 cm across; the retainer's is a low cone with a small peak. Cloak narrower. Armour sits closer.
- Cloth colliders shrunk to the real body (they were pushing the coat out into a bell).
- Cut pose: less trunk twist, less forward pitch, less sink (`DuelSkin.drive_free`).
Rule learned: garments must follow the body's line; bulk and surface noise read as "blocky" to this user.

## Look, revision 6: ink (the current direction)

The user dropped realism: "a more minimalistic version... shadowy, minimalistic, with cool effects... sleek and lean"
(references: black brush silhouettes on pale paper, red sun, red blossom, long flowing ribbons).
- `Meadow.ink` (default true; `-- --sunset` brings back the painted sunset): ink sky (`SKY_INK`: paper, grey washes,
  one red sun, hills as flat washes), colourless light, thin mist, no flower field.
- `INK_GRADE` (full-screen, `Meadow._lens`): tone falls into five washes between ink black and paper with brushed edges;
  only true red (r > 1.75 x g and b) survives as colour. So anything meant to be red must be a saturated red at source.
- Fighters (`RoninLook.mat`): cloth becomes black or grey, surface relief nearly off, reds stay red. Two long ribbons
  stream from the head (`ClothSim`): red for the player, black for the opponent. Hats are steeper cones.
- Effects are ink, not light (light does not show on paper): blade trails are dry-brush strokes (black for you, red for
  the opponent), clashes throw red and black flecks, flashes are red strokes. The "open" wash turns a fighter red.
- Revision 6b (user: wants the "sleek long cape look" of the ink reference, and "a massive indent where the hip is" gone):
  the wanderer's coat is now a robe that falls straight from the chest to the ankle (`trunk(column=True)`: never narrower
  than the chest below it, sash worn underneath, torn hem), with a long cape from the shoulders over it.

## Look revision 7: dusk over the town (2026-12-01)

Direction from a gameplay video the owner supplied (style only; figures, town and motifs are our own).
Default look is now `Meadow.dusk` (`world/dusk_town.gd`): a tiled terrace above a town of coloured roofs, yellow
sun, pink-to-blue sky, pink haze, saturated grade. `-- --ink` and `-- --sunset` bring back the earlier looks.

- Both fighters use `assets/characters/ronin/drifter.glb` (`./build_ronin.sh drifter`): wide pale hat with two
  ribbons, long hair, masked face, pale jacket over a long robe, long cape. Palettes `DRIFTER` / `DRIFTER_RIVAL`
  in `art/ronin_look.gd`: yours has gold scroll-work and a red-gold burning hem, the opponent's silver on crimson
  with a blue burning hem. Vertex colour g holds rest height / 2 m (used for the robe's colour split and the burn).
- Effects (`fx/duel_fx.gd`): pale sword streaks; a wound writes a brush slash across the picture (`slash`), a heavy
  cut adds a crossing stroke and cracks the picture like glass (`shatter`). `-- --fxtest` fires them at 1.8 s.
- `tools/ronin/turnaround.py` renders the four-view design sheet from a saved blend.

## Match structure (2026-12-02)

The grid duel is now a bout (`grid/bout.gd`, spec in `docs/design/spec_match_structure.md`). A plain launch
(`play.bat`) shows the title ("Dusk Duel", placeholder) and the controls, then plays a bout against the attacking
opponent: three wounds lose a round (a heavy cut, power 1.15 or more, counts as two), three rounds win, 60 s per
round. After each wound the blades are dead for 1.1 s and both fighters are stood back up 3.2 m apart. On time out
the fighter with fewer wounds takes the round, then the one with more posture (by 0.1), else "LAST CUT": the next
wound wins. The HUD (`grid/bout_hud.gd`) is a strip at the top centre: wounds taken, rounds won, posture, clock.

Keys: any key closes the title. Esc or P pauses and shows the controls (Esc, P or a click resumes). ENTER or SPACE
on the end screen plays again. R restarts the match. G changes opponent (the other three are practice dummies with
no score, as before) and restarts. H, B and the fight keys are unchanged.

Flags (after `--`):
- `--practice`: no bout (old behaviour). `--auto` and `--matrix` imply it, so their output is as before.
- `--bout`: with `--auto`, the scripted player fights a bout; the result line gains `bout rounds=a-b round=n phase=... winner=...`.
- `--auto` now works under `--headless`: it plays the scripted fight straight through, prints `fps=` and the
  `grid best=...` line and quits (no pictures). It ends at `--until=<s>`, else at the last `--shots` time, else
  (with `--bout`) at the end of the match. Windowed, `--until=<s>` gives `--auto` an end without `--shot`.
- `--bout-test` (headless): scripted rounds through the real fight; prints `PASS` / `FAIL` lines, exit 1 on a failure.
  `--headless --script res://grid/bout_test.gd` runs the unit cases on `Bout` alone.
- `--hudtest[=lose]`: deals wounds by the clock to walk the HUD through a match in about 35 s (for screenshots);
  `--title` and `--pause-at=<s>` show the two overlays in a scripted run.
- `tools/checks/run_checks.sh` runs all of the above plus the matrix; the former KNOWN lines now fail the run.

Also fixed the same night (QA report M1-M4): the fight is limited to 6.8 m from the centre (`GridSwordsman.ARENA`,
inside the terrace); a fighter knocked open while holding the end of a cut no longer keeps the pose; a cut launched
with grip under 0.6 is capped at power 0.58 and can never wound; `--rule`, `--mode`, `--orbit`, `--gap` with bad
values print one warning and carry on with a valid value.

## Look revision 8: town (2026-12-02)

Owner: the environment is "very blocky" (box houses, prism roofs, sphere trees, flat colours). First steps of
`docs/art/environment_realism_plan.md` are in; the pink / violet / blue sunset is kept, but the colour now comes
from light and haze over neutral, textured materials. Nothing in the town has collision; the duel floor is
unchanged (flat, y = 0, 15 x 15 m).

- `tools/world/fix_imports.py`: writes `.import` settings for everything under `assets/world` (VRAM compression,
  mipmaps, normal-map flag for `_nor_gl` / `NormalGL`, roughness filtered from the normal map for `_arm`, HDR
  clamp) and deletes the stale imported files. Run it, then `--headless --import`. A headless import never
  detects these by itself.
- `world/town_surface.gdshader` + `world/town_mats.gd` (`TownMats`): one surface shader, one material per CC0
  texture set (roof tiles, plaster, timber, lacquer, stone, brick, paving, bark). UVs in metres, tint through
  vertex colour, large-scale tone drift, moss on up-facing parts, grime at wall feet, relief and gloss faded with
  distance, tangent frame worked out per pixel (meshes store no tangents).
- `world/town_geo.gd` (`TownGeo`): batches quads / boxes / swept bars into one mesh per 110 m chunk, one surface
  per material.
- `world/roof_builder.gd` (`RoofBuilder`): gable, hip-and-gable, hip, pyramid and skirt roofs from one function:
  sagging slope, overhanging eaves with fascia and soffit, lifted corners, raised ridge with upturned ends, hip
  ridges, verges, tile-aligned UVs, three levels of detail.
- `world/house_builder.gd` (`HouseBuilder`): plinth, plaster walls in a timber frame (posts per bay, beams),
  doors, lattice windows (some lit), verandas, walls with tile coping, `tiered()` for halls, gate towers and the
  beacon tower.
- `world/tree_builder.gd` (`TreeBuilder`): broadleaf, willow, pine and shrub meshes (bent trunk, limbs, lobed
  crown of leaf cards cut out in the shader, back-lit, one wind), instanced by `MultiMesh`, lighter meshes far off.
- `world/dusk_town.gd` (`DuskTown`): our own town plan in a frame that follows the sun: harbour basin with an
  island under the sun, canal past the foot of the terrace with three humped bridges, avenue, the seven-storey
  beacon tower in a walled precinct, blocks split into row houses / courtyard compounds / temples / markets /
  gardens, a ring wall with gate towers. Ground shader with a painted street mask; hand-shaded water with a
  sun road of glints. Light: sun shadows over the whole town (420 m, 4 splits), sky-tinted ambient, SSAO, thin
  pink haze, sharper far focus. About 950 buildings, 435 trees, 0.64 million triangles, built in about 0.65 s.
- `tools/world/town_view.tscn`: composition shots without the duel:
  `godot --path . res://tools/world/town_view.tscn -- "--cam=x,y,z,yaw,pitch[,fov];..." --out=C:/out/env/x.png [--fps]`.
- Flags: `-- --townstats` prints counts; `-- --hdrisky[=0..1]` maps the Poly Haven sunset panorama's clouds onto
  our sky ramp (tried, left off: it washes the violet out); env `TOWN_NOTREES=1` skips the trees.
- Measured at 1600x900 on the RTX 5070, vsync off, scripted fight: 151 fps before, 105 fps after (about 60 while
  the model generator holds the GPU at 99 %).
- Not done: SDFGI / volumetric fog, SSR on the water, real window recesses, cover-tile ribs as geometry, props,
  lanterns and boats, baked tree impostors, a backdrop beyond the wall.

## Effects revision (2026-12-02, after art reviews A and B: effects 4 and 3 of 10)

Everything lives in `fx/` behind the unchanged `DuelFx` calls; `grid/`, `skin/`, `art/` were not touched.
Dusk look only; the `--ink` and `--sunset` looks keep their flat versions and still run clean. Rule: dark ink
plus one hot colour, hot parts are HDR (the environment's glow picks them up), nothing is additive white.

- **Slash** (`slash()`, also `flare(kind 3)`): no longer a billboard of straight lines. A ribbon mesh is built
  at the event along an arc: anchored where the cutting blade's point is, heading and curvature fitted to the
  path the registered trail has just recorded (a stroke at another angle, the heavy cut's second, crosses it
  bent the other way; with no path, as in `--fxtest`, a default arc). Shader: pressed-down head, long taper,
  ragged edges, dry-brush streaks that open toward the tail and with age, an off-centre hot core that flares
  white then cools to pigment, flecks of ink flung off it. Drawn over the picture (no depth test), 4 pooled.
- **Blade**: a sheen ribbon along the steel, turned to the camera (the sword has width at any distance,
  brighter while a cut is live), and a trail from 30 % of the blade to the point: Catmull-Rom smoothed, tapers
  toward the point's line, white-hot leading edge, ink under-shadow so it reads on a bright sky.
- **Sparks**: 220 simulated in script and drawn by one MultiMesh: stretched along their flight, they arc under
  gravity, skip on the floor (y = 0) up to three times and cool from white through the fighter's colour to coal.
  Clash star, ring and streak flares got an ink shadow and HDR light. Dust is a soft billboard puff, not spheres.
- **Shatter**: nine wedges from the impact point with jittered straight cracks, one or two chords across each
  (some wedges stay one long shard); each shard slides out and turns, samples the picture mirrored at the screen
  edge, has a lit refraction line on one side, a dark hairline, a band of sheen and its own tilt. Out in 0.05 s,
  drifts for 0.25 s, back in place by 0.5 s, cracks gone at 0.66 s.
- **Hem fire** (`fx/hem_fire.gd`, `HemFire`): toon flame tongues and embers born along the cloak's lowest
  `cl_cape_<row>_<col>` bones (they trail when the cloth moves), an OmniLight and an additive pool on the floor,
  both flickering. Colours are the cloak material's `ember_a` / `ember_b`. `DuelFx.add_trail()` attaches it for
  the duel; elsewhere (pose viewer): `HemFire.attach_auto(model)` or `HemFire.attach(sk, color_a, color_b)`.
  Attaching twice is harmless. `intensity` (0 = out) and `floor_y` are public.
- Self-test without the match code: `--fxdemo=clash|wound|heavy|all [--fxdemo-at=1.8]`; env `FX_LOG=1` prints
  when slashes and sparks fire. Add `--auto` to `--fxtest`, or the title screen covers the shot.
- Measured at 1600x900, vsync off, scripted fight plus `--fxdemo=all` in the measured second, model generator
  holding the GPU at 100 %: 88 fps, against 89 fps with the previous `duel_fx.gd`. (The `fps=` line reads low
  when several `--shots` fall in the last second: saving a screenshot stalls the frame.)
- Weak or not done: flames are hard-edged cartoon tongues (stylised, not film fire); the blue fire is pale on
  the pale cloak; sparks go nearly white through the tone map; the floor is assumed flat at y = 0; the slash's
  curvature is the path's as seen by the camera, so a cut straight away from the camera gets the minimum bend;
  motion, timing and flicker were judged from stills only; no sound hooks.

## Rival AI (2026-12-02)

The opponent in a bout is now the rival (`grid/rival.gd`, spec `docs/design/spec_rival_ai.md`), no longer the
scripted attacker. It writes the same `GridSwordsman.Inp` the mouse and keys write, once per tick, and nothing
else, so every rule applies to it. It sees the other fighter only through a buffer of snapshots read late
(a new delay per thing noticed, never under 0.18 s) and hears the fight's banner events equally late.

- Guarding: it wards the side your sword's stance threatens, at the height it expects (your stance's own height
  until it has seen where your cuts from that stance arrive), and keeps 1.9 to 2.2 m away. Low on posture it
  stands further off.
- Attacking, after a think time: a cut straight from its ward, or after moving the sword (as a stance in plain
  sight when you are behind a ward or out of reach, otherwise slid there under its ward), a thrust from MIDDLE
  or LOW, a feint and then the real cut. Lines are scored against the ward it sees: an open side first, else a
  line that arrives at the wrong height (it costs posture; a broken ward is punished), and it calls an attack
  off if your ward is set for everything from where it stands. It answers its own clean blocks, punishes an
  open opponent and beats a loose sword in reach.
- Three levels, differing only in reaction, hand speed, misreads, memory and tempo: NOVICE (0.30 s, no memory),
  ADEPT (0.24 s; the default until the tuning pass below made it the novice), MASTER (0.20 s, learns faster, answers on seeing the wind-up, which is what a
  feint takes in). Keys 1 2 3 on the title or the pause screen choose it (the duel starts over); the name is on
  the score strip. `--rival=novice|adept|master`; `--rival=drill` brings back the old scripted attacker.
- `--seed=<n>` seeds the rival and the drill. Scripted runs default to 7; a played game takes the clock.
- `--ai-test [--bouts=N] [--rule=N] [--ai-only=<text>] [--ai-log]` (headless) plays whole bouts through the real
  fight loop: each level against the four dummies, against itself and against the other levels. It prints win
  counts, mean fight time, wounds per minute, attacks per minute, the share of cuts blocked / landed / touched
  / missed, time-outs, the longest lull, the youngest news the rival ever acted on (the reaction audit) and
  PASS / FAIL bounds (bouts end, no wound chains, nobody idle for 12 s, level order holds, same seed = same bout).
  `--ai-log` prints the first bout of each pairing as a timeline of plans and events.

Not built from the spec: the three temperaments, the parry by timed arrival (`catch`), `step_heavy` as its own
intent, the scripted students and the eight-bot harness table. The same night: bodies now keep 1.15 m apart
(was 0.9), `--nohud` also hides the banner and the through-body blade bars, and `--sideview[=<m>]` is a review
camera that holds both fighters in profile.

## Audio (2026-12-02): first sound, synthesised, not yet heard by anyone

The game was silent; it now has a full first pass of sound. Everything is wired, measured and traced, and
**nobody has listened to it**: the mix and the character of the sounds are unverified by ear (listening script
and the likely faults: end of `docs/audio_plan.md`).

- **Assets**: 77 WAV files, 28 events, all made by `tools/audio/synth.py` (numpy + scipy, seeded, no samples):
  whooshes (light / medium / heavy), steel (clash x7, parry x4, ward break x3, scrape x4), cuts (touch, cut,
  heavy with a sub drop), glass for the screen break, steps on stone x7, cloth, a fire loop, the rooftop
  ambience loop (wind and gusts, town murmur, insects) with a far bell and knocks on timers, UI ticks, round
  clacks and drum, four stingers, and a sparse 64 s music bed (low drone, four plucked phrases of our own).
  List: `docs/audio_assets.md`.
- **`audio/duel_audio.gd` (`DuelAudio`)**: made by `DuelFx`, fed from its effect calls (`# AUDIO` lines in
  `fx/duel_fx.gd`, two in `fx/hem_fire.gd`); `grid/` is untouched. It reads the bout by polling the match
  node (`_bout.phase`, `last_round`, `winner`, `clock`, `_title`, `_paused`). Pools of 16 positional and 6 flat
  players, no variant twice running, pitch jitter, music ducked under hits, buses Master (limiter) <- Music,
  SFX, Ambience, built in code.
- **Flags and keys**: `--mute`, `--volume=0..1`, `--music=0..1`; M mutes, `-` / `=` change the volume.
- **Checks**: `python tools/audio/check.py` (77 files, 0 failed);
  `AUDIO_LOG=1 ... -- --auto --mode=2 --until=20 > log` then `python tools/audio/trace_report.py log`.
  Scripted 20 s fight: 8 cuts, 8 touches, 1 clash, 6 scrapes in the trace against the same numbers in the
  fight's own log; 28 whooshes, 48 steps; busiest second 15 sounds. Scripted bout: round calls, drums and
  stingers once each per round, defeat stinger at the end. Fight results are identical with audio on and off.
  Headless without `AUDIO_LOG` the node does nothing; headless with it is a dry run (nothing is started).
- **Not done**: slow-motion pitch is written but nothing slows time yet, so it never ran; no sound for
  wind-up, feint, dash, jump or landing; the wind does not follow the cloth's wind function; no held note at
  low posture; no settings screen (flags and keys only); the HUD does not show "muted" (console line only).

## Look revision 9: town, round two (2026-12-02, night)

After art reviews A and B (environment 5, lighting 5). Owned files only: `world/`, `tools/world/`; `grid/`, `skin/`,
`art/`, `fx/` untouched. The duel floor is still flat at y = 0 (the inlaid ring is 4 mm of visual lift, no collision
anywhere).

- **The town now fills the frame.** The terrace is 10 m above the waterside, not 15 (`DROP`), and the land is a height
  field (`DuskTown.H(u, v)`): flat along the canal, the avenue and round the basin, climbing to the west, the east and
  behind the far quay, then running on into wooded hills (lowest under the sun). `P()` and `XF()` put everything on
  it; buildings stand at the lowest ground under them. The ground is one mesh (`_ground_mesh`: 5 m lines in town,
  widening to 3.4 km), the painted "far ranges" are gone from the sky.
- **Generated, sculpted props** (`assets/world/gen/<name>_hi.glb` / `_lo.glb`, see `docs/art/generation_pipeline.md`):
  `world/town_props.gd` (`TownProps.place(parent, name, xf, near, opts)`) places one as two MeshInstance3D that hand
  over by distance. `world/prop_surface.gdshader` dresses buildings: the material is chosen per pixel from the shape
  (up-facing above 30 % of the height = roof tile with rows down the slope, lowest band and low up-facing = stone,
  under-sides = timber) and from how dark the projected vertex colour is (timber against plaster; the split is
  measured per mesh), mapped along the dominant object axis from the CC0 texture sets, times the baked occlusion;
  some dark panels become lit lattice windows; `roof_tint`, `wall_tint`, `seed` are instance uniforms.
  `world/prop_foliage.gdshader` dresses trees: coloured = leaf (leaf-sized cut-out, per-leaf tone, crown lit as one
  volume, light through from the sun, wind; `hang` makes willow strands), grey = bark; `leaf_tint` + `recolor` per
  instance. Env `TOWN_PROPTEST=1` lines every prop up at (x -40.., z -40) for inspection.
  Used: house_0, house_1, house2_0 (62 % of row houses within 110 m, 30 % to 170 m, and as the hill temple),
  gate_0, gate_1 (the eight wall gates, the island pavilion, the west drum tower, hill lookouts), tower_1 (the new
  beacon on a stone mole at the mouth of the basin, beside the setting sun in the duel's view), tower_0 (precinct
  tower, hill pagoda; the coded seven-storey tower is gone), maple_0, maple_1, willow_1 (within 290 m: round the
  terrace, along the canal and the basin, the island), lantern_0 (terrace corners with a small warm light each, the
  avenue and the quays), boat_1 (15 on the canal and basin).
  Rejected: pine_0, pine_1 (a flat backdrop sheet with a twisted trunk, no crown), bridge_1 (a barrel-vault fragment,
  not a bridge). Coded houses, roofs and trees remain for the far rings and where a prop file is missing.
- **Terrace**: stone-slab border, an inlaid duelling ring (two bands and a centre stone), piers along the parapet,
  stone lanterns on the corners, moss and tone drift on the paving. Built broadleaves stand nearest the walls
  (the sculpted maples are faceted at arm's length), kept to the sides of the duel's view.
- **Bridges**: stone curb, lacquered posts, two rails, end pillars. **Town floor**: paler, greyer earth (the sun
  makes it orange instead of the material being red), worn lane centres, weeds and grass in yards, green fields with
  wandering hedged edges, forest on the hills, copses outside the wall (none straight under the sun).
- **Sky**: two decks of cloud from a smooth noise texture, shaded by the cloud between them and the sun (dark
  violet bodies, hot undersides, thin edges that glow), combed high streaks, a smaller hotter sun in its glare with
  the cloud opening round it, the anti-sun side darker and bluer.
- **Light**: sun more gold than red, ambient and fill bluer (shade is blue-violet, not magenta), haze thinner and
  taking the sky's colour by direction (rose under the sun, blue away), grade's dark point kept, vignette bluer.
- **Frame rate**: sun shadows were about two thirds of the frame (8192 px atlas, 420 m, high soft filter). Now 4096 px,
  260 m, low soft filter, set at run time in `_lens_and_shadows`. Scripted fight at 1600x900, vsync off, RTX 5070:
  54 fps before tonight (the same 53 with the GPU idle: the shadows were the limit, not the generator), 59 fps
  mid-way with the generator at 99 %, 110 to 143 fps at the end with the GPU idle (the generator had finished;
  not re-measured under load). Town viewer: 280 to 500 fps. About 980 buildings, 770 trees, 0.77 million built
  triangles plus the props.
- Not done / weak: mainly the sculpted maples up close, towers and
  gates that are still dark silhouettes against the sun without rim light, no people or street clutter, fields are
  a shader pattern, water has no reflections of the banks.

## Look revision 10: generated fighters (2026-12-02)

The fighters are no longer built from coded tubes and sheets. Each is one sculpted mesh generated from our own concept
image, rigged onto the existing skeleton, with only the cloak kept as simulated cloth. Pipeline, commands and limits:
`docs/art/generation_pipeline.md`. Sheets: `docs/art/sheets/` (concept, sculpt from four sides, both fighters in game).

- `assets/characters/ronin/figure.glb` (both fighters; the opponent is recoloured in the shader). Built by
  `tools/gen/rig_figure.py ... lean` from `C:/out/hy/l/lean_500.glb` and its cut-out. Per-sculpt measurements live in
  the `CFG` table at the top of that script.
- The base body's real hands replace the sculpt's fingerless ones; the sculpt's arms are stretched to the skeleton's
  arm length; the face is masked by colour.
- The cloak is a neck-gathered back cloak (`mantle()` in `tools/ronin/build_ronin.py`, variant `drifter`) with our own
  wheel crest drawn in the shader (`crest` in `art/ronin_look.gd`): indigo with pale gold for the player, bone with
  black for the opponent. The earlier all-over gold pattern on black was dropped: a reviewer found it too close to
  the reference footage's character.
- Known weak points: colour is a soft per-vertex projection of the concept (no real textures: the generator's
  texture stage needs the CUDA Toolkit), sleeves stretch in extreme arm poses, the long robe follows the legs
  approximately, feet are the sculpt's own.
- Review gate: two independent art-director reviews per round in `docs/studio/reviews/`.

## Effects revision 2 (2026-12-02, after round-2 art reviews A and B: effects 5 of 10, originality open)

- **Nothing burns any more.** The burning cloak hem (the reference character's signature) is replaced by our own
  idea: the cloak's hem sheds petals. `fx/hem_petals.gd` (`HemPetals.attach(skeleton, color, piece := "cape")`)
  follows the lowest `cl_cape_<row>_<col>` bones; the player sheds deep red five-lobed leaves, the opponent
  bone-white petals (shape is chosen by the colour's brightness). About 2 a second at rest, up to 26 a second when
  the cloth moves fast; they tumble on `Meadow.WIND` in gusts, light up with the sun behind them (emission, no
  light, nothing on the floor), land, slide and are gone in 2.6 to 4.6 s. One 84-instance MultiMesh per fighter.
  `DuelFx` attaches it in `add_trail` (dusk look only) and throws a handful from the nearer cloak on a wound
  (`slash`, `flare` kind 2) and a couple on a hard step (`dust`); petals slow down with borrowed time and hit-stop.
  `fx/hem_fire.gd` stays in the repo, unused. The red and blue floor discs were its light and are gone with it.
- **Audio**: the fire-crackle loop is dropped (`DuelFx` no longer calls `audio.fire`; `DuelAudio.fire()` and the
  `loop_fire` file are left in place, unused). A wound's petal burst plays one soft `cloth` rustle at the hem.
- **Shatter**: one sharp break at the hit. 7 wedges, fine one-pixel bright cracks of uneven length, shards move
  only near the impact and nothing at all past a third of the screen's height, no colour fringe, no sheen bands,
  no doubled picture; over in 0.45 s.
- **Blade sweep**: a narrow streak along the path of the last fifth of the edge, tapering to the point's line,
  brightest just behind the steel, gone in 0.12 s (`STREAK_LIFE`, `STREAK_FROM`). The ink look keeps its brush.
- **Parry / clash**: no ring. A parry (`flare` kind 1) is a contact star plus sparks flying every way; every
  clash star lights the fighters for a few frames from one pooled light.
- **Slash**: thinner, about 2.1 m, laid through the target with 85 % of it behind the hit, pressed down where it
  lands. Its body is the colour it is given (callers pass each fighter's own); ink only on the brush's edge. The
  second stroke of a heavy cut is a shorter one across the first.
- **Sparks**: amber to orange to a red coal, a third wider and longer.
- Self-test: `--fxdemo=clash|parry|petals|wound|heavy|all`. Shots: `C:\out\vfx2\final_*.png`.
- Weak / not done: petals are small at game distance and mostly near the floor (the hem is low); the leaf shape
  only reads close up; the shatter's cross breaks join into a web-like ring; the slash wipes on from its far end,
  so its first frame is a streak away from the target; sparks do not light surfaces individually.

## Rival tuning (2026-12-02, late): fair to a person

The rival passed its bot tests but its author judged it "likely unfair to a human". This pass changes how it attacks,
not the rules, and proves each promise by measurement in `--ai-test` (an audit of the fighters' states and the fight's
events, tick by tick, independent of the rival's own numbers). A plain launch now starts against the NOVICE
(`--rival=` default, keys 1 2 3 on the title and pause screens as before).

What the rival now does (`grid/rival.gd`, table `LEVELS`):
- **Shows every attack.** The sword goes to the stance the cut starts from, the ward comes down, and it stands there,
  settled, before the cut may go. Held to: time from the sword's first move toward that stance to the cut landing
  (the tell), and from the ward coming down in that stance to the cut landing (the settle). The only attack thrown
  without this is the punish of a sword it knows to be knocked open (parried, ward broken): none occurred in the run below.
- **Grace.** No attack is launched after a round starts or the fight resumes after a wound: 2.5 / 1.8 / 1.2 s.
  It wards and moves, and stands guard already during the announcement, so nobody is cut for standing wrong at "BEGIN".
- **A lull after its own cut.** The ward stays down for 0.6 / 0.45 / 0.35 s after its strike ends (the novice's is the
  window to cut back in), and then still has to travel back.
- **The novice** attacks about half as often as before (11 to 17 a minute against the dummies and itself, was 19 to 33;
  6 against the drill attacker, which keeps cutting it), never feints, keeps the line it
  first thought of, guards the wrong height 45 % of the time, and misses one change of stance in ten for about a second
  (its ward is then on the wrong side, in plain sight). Adept and master re-choose the line at the last look, take a stance
  shown to them for a coming cut and guard instead of attacking into it, and show their own from further off (2.45 / 2.5 m).
- **No first mover.** `_contacts` in `grid_duel.gd` used to answer fighter 0's blade first. Both blades are now judged from
  the same state (`_reach`, then `_meet` when both arrive in the same instant: within 0.2 power a clash, else the heavier
  knocks the lighter away and carries on). Both fighters also turn toward where the other stood at the start of the tick.
  A second asymmetry went with it: fighter 1's wounds sent the rivals an extra event, which cost each a random draw.

Measured (`--ai-test --fair`, seed 7, rule SIDE, 822 s; seconds, least / median over every rival attack that met something):

| | novice | adept | master |
|---|---|---|---|
| tell: sword first moves toward the stance, to contact (target at least 0.85 / 0.60 / 0.42) | 0.88 / 0.98 | 0.63 / 0.82 | 0.45 / 0.69 |
| settle: ward down in the stance, to contact | 0.88 / 0.97 | 0.51 / 0.65 | 0.37 / 0.46 |
| feint to the real cut landing | never feints | 0.47 / 0.50 | 0.47 / 0.49 |
| restart to first launch (grace 2.5 / 1.8 / 1.2) | 2.68 / 4.02 | 2.32 / 3.02 | 1.52 / 2.31 |
| ward down after a strike that did not wound | 0.61 / 0.62 | 0.46 / 0.47 | 0.36 / 0.37 |
| attacks counted | 3155 | 5877 | 4379 |

The human proxy (`HumanProxy` in `grid/rival_test.gd`): a simulated person on the player's side, writing the same inputs
as mouse and keys. It sees 0.25 to 0.32 s late, its hand needs 0.12 to 0.20 s to reach another cell or to begin a cut, it
wards the side the rival's sword is on (at the shown stance's height once the ward comes down), cuts only into an opening
it has seen (the rival recovering, or the rival's ward still on the other side when it looks after taking a new stance), and
errs (12 % of side changes not followed, 20 % of tells met at a wrong height, 20 % of impatient moments a cut at nothing).
The "slow" proxy is the same on a bad day (0.33 to 0.45 s, 0.18 to 0.30 s, twice the errors). Share of bouts the proxy wins:

| against | target | 30 bouts (`--fair`) | 150 bouts | slow proxy, 30 bouts |
|---|---|---|---|---|
| novice | 55 to 70 % | 100 % | 100 % | 73 % |
| adept | 35 to 50 % | 47 % | 49 % | 3 % |
| master | 15 to 30 % | 30 % | 24 % | 17 % |

The novice is **above its band, on purpose left there**: a 0.85 s tell is blocked by anything that wards what it is shown,
and the lull after each blocked cut is an opening by design, so it cannot win one bout in three from this proxy without
breaking one of those promises. Against the slow proxy it wins about one bout in four.

Side fairness: a mirror match replayed with the two rivals' seeds changed over is now its exact mirror image (the other
side wins, to the tick) in 360 of 360 bouts (three levels, seeds 7, 11 and 23, 40 bouts each); with the old order of
answering, 4 of 40 adept mirrors were not. Bout wins by side over those 40-bout mirrors: novice 22-18, 20-20, 12-28;
adept 25-15, 20-20, 21-19; master 15-25, 26-14, 24-16; all together 185-175 (51 %).

Test bounds changed because of this pass (all in `grid/rival_test.gd`): the novice may attack as seldom as 3 times a minute
(was 6); rounds that run out of time are no longer held against the dummy that wards whatever it is shown (the rival now
wins those on the clock) and are held to 50 % (was 34 %) when one of two rivals is the novice; a 40-bout mirror must stay
within 25 to 75 % by side and every mirror bout must replay as its mirror image. New: the tell, settle, grace and lull
minimums, and with `--fair` the proxy bands (adept, master: within 12 points; novice: 55 % or more).

Flags: `--ai-test` now also plays the proxy (12 bouts a level) and prints the fairness block, about 5 min; `--fair` is the
long run above (40-bout mirrors, 30-bout proxy and slow proxy, bands held), about 14 min, `timeout 1800`;
`--mirror-bouts=N`, `--proxy-bouts=N`; `--ai-only=slow` plays the slow proxy alone.

Known, not fixed: (1) the step from novice to adept is steep for a slower player (slow proxy 73 % then 3 %); the adept's
`tell` and `settle` are the dials. (2) Constant attacking beats the novice (the drill attacker wins 12 of 12): it is cut
while its own attack is on show. (3) A person is not held to any tell: the ward slid across and cut at once lands in about
half a second, which no level follows reliably. (4) Under the other blocking rules only the tells and grace were checked:
with EXACT the master lost 9 of 12 to the novice, with STANCE over half of level-against-novice rounds ran out of time.
(5) Nothing here was played by a person or looked at on screen; the run was headless.

## Look revision 11: painted fighters (2026-12-02, evening)

The generator's texture stage now runs locally (see `docs/art/generation_pipeline.md`, "Textures work"). The fighters'
figure is `C:/out/hy/paint_lean/textured_mesh.obj` (the same lean sculpt, painted from its concept in six views)
rigged by `tools/gen/rig_figure.py ... lean`; `art/ronin_look.gd` `FIGURE` uses the painted albedo and roughness.
Open faults: the cloth mask over the lower face is not showing (the painted face is bare), the sculpt's own hands
still hang at the hips beside the real hands on the hilt, sleeve ends are ragged, town props still use projected
vertex colour. Not yet put through the art review.

## Look revision 12: adopted public-domain fighters (2026-12-02, night)

The owner found the generated figure still smeared, so the fighters are now two ready-made CC0 characters from
Grab3D (see `docs/art/credits_pending.md`): a hooded, masked swordsman for the player (`ninja.glb`) and an armoured
samurai for the opponent (`samurai.glb`). `tools/gen/adopt_rigged.py` converts a Mixamo-named rigged glb (metres, no
helper meshes or bundled clips, material `painted`, triangle budget); bone map
`assets/characters/bonemaps/bonemap_mixamo_like.tres`; `art/ronin_look.gd` `PAINTED` shader uses their albedo,
normal and roughness/metal maps. `skin/duel_skin.gd` picks them in the dusk look, skips finger poses when a figure
has no finger bones and hides our own scabbard. No cloak, crest or hem petals on these figures (no cloth bones).
Checks pass; 119 fps at 1600x900 in a scripted fight. Not yet through the art review. `figure.glb` (the generated
figure) is kept but unused.

## Look revision 14: anime swordsmen (2026-12-02, late)

The owner chose a cel-shaded anime look for the fighters (realism kept coming out smeared). `Meadow.anime` is now
true by default; `play_realistic.bat` or `-- --realistic` shows the adopted realistic figures.

- `tools/anime/build_swordsman.py <flipped Base_Male.glb> <out.glb> drifter|rival` (a copy of the earlier game's
  `build_character.py` with two palettes, a wide striped straw hat, and a cloak): CC0 VRoid base body
  (`C:/Users/galwi/Projects/_assets_dl/vroid_cc0_oga/flipped_glb/Base_Male.glb`), outputs
  `assets/characters/anime/drifter.glb` (player: hat, indigo tunic, rust cloak with an ivory wheel crest) and
  `rival.glb` (white hair, red headband, charcoal tunic, bone cloak with a dark crest). Import with
  `bonemap_vroid.tres` (delete `.godot/imported/<name>.glb-*` first).
- Shading is `art/character_look.gd` (`CharacterLook.dress`): two-tone ramp, tinted shadow, outline.
- The cloak is one sheet on seven spring chains `CloakA..G` (five bones each) simulated by `SpringBoneSimulator3D`
  in `skin/duel_skin.gd` `_build_springs`, with capsule colliders on chest, spine, hips and thighs.
- Open: the tunic is still the earlier game's sleeveless one (no robe sleeves), the crest's edge is stair-stepped
  (it is painted per face), the scabbard passes through the cloak, hem petals are not attached to these figures.

## Look revision 13: anime touch on the town (2026-12-02, late)

A test the owner asked for: does the town sit better behind the cel-shaded fighters with a slight anime touch? It is a
switchable variant of the world's own shaders, on whenever `Meadow.anime` and `Meadow.dusk` are true (so it is on by
default since revision 14) and never otherwise: `--realistic`, `--ink`, `--sunset` compile the same shader text as
before. (Numbered 13 as ticketed; written after revision 14.)

- `world/town_toon.gd` (`TownToon`): `on()`, `code()` / `shader()` hand back a world shader with `#define TOON` and
  `TOON_K` (strength) put in; `outline()` adds the ink-line pass. Every world shader (`town_surface`, `prop_surface`,
  `prop_foliage`, the tree leaf shader, ground, water, grade) keeps its toon parts inside `#ifdef TOON`.
- `world/toon.gdshaderinc`: the shared `light()`: three flat tones with a crisp edge (shade, half light for ground
  under the low sun, full light), a violet share of the light left in shade, hard-edged cast shadows, a highlight as
  two flat shapes; plus `toon_post()` (tone in soft steps, hue kept).
- Albedo: the texture sets are read three mip levels softer and stepped, so tile rows and plank lines stay and the
  photographic grain goes. Relief a quarter flatter, gloss and sky reflection halved, contact shadow (SSAO) halved.
- Outline: one full-screen quad drawn before the other transparent things, multiplying a thin line of the fighters'
  ink colour where depth or normals break; full to 22 m, gone by 150 m. It works with the project's 2x MSAA. Pixels
  with ROUGHNESS 1.0 (the fighters, who have their own hull outline) are skipped; leaf masses (tagged 0.92) get a
  line round the mass only. World roughness is therefore capped at 0.86 in the variants.
- Foliage: sculpted crowns close up into masses with fewer, larger openings, two flat tones in clumps, lit as one
  volume with a warm rim on the sunward edge; built trees' leaf cards become scalloped blobs with one tone each.
- Water: the mirrored sky in flat bands, the sun road as crisp flecks of one colour.
- Light and grade (toon only): sun a touch paler (1.0, 0.68, 0.41 at 3.3), ambient 0.6, grade saturation 1.28 (was
  1.32), dark point 1.12 (was 1.22), contrast 1.09, weaker vignette. Cel skin no longer burns orange. The fighters
  are on render layer 1 only, so the layer-2 reflector lights do not reach them; their values are lowered anyway in
  case the fighters move to layer 2.
- Switches (env): `TOWN_PLAIN=1` off (the "before"), `TOWN_TOON=0..1` strength, `TOWN_LINES=0..2` line weight.
- Evidence: `C:/out/toon/compare_game.png`, `compare_town.png`, `compare_town_canal.png`, `compare_town_roofs.png`,
  `compare_close.png`, `compare_strength.png`. Scripted fight at 1600x900, vsync off, RTX 5070, GPU otherwise idle:
  about 282 fps off, 247 to 274 on (two runs read 180); town viewer the same on and off (223 to 363).
  `tools/checks/run_checks.sh` passes.
- Lost with the touch on: some of the wide golden glow on the terrace floor and the water (the sheen is now a
  flat-edged pool), and a little saturation at the horizon. Weak: willows still show dark openings, the paving in
  shade carries a lot of line, far houses beyond 150 m have no line at all, the sky is untouched (soft painted
  cloud behind hard-edged shapes). Not put through the art review.

## Look revision 15: sleek swordsmen (2026-12-02, late)

Owner: the first anime figures read too young; wanted clean, sleek, mature figures in a long high-collared coat.
Taken as a register, not a copy of any existing character. `tools/anime/build_swordsman.py` (`SLEEK` for `drifter`
and `rival`): legs 10.5 % longer and head 11.5 % smaller (meshes, shape keys and bones warped together at the end),
wide sleeves (`Sleeves` shell), a standing collar, the coat's skirt on thirteen spring chains `CloakA..M` round the
hips (open at the front), straight long hair, a plain dark straw hat (player only), muted two-colour palettes
(charcoal-indigo with ivory edge and a rust sash; bone with charcoal edge and a slate sash). `skin/duel_skin.gd`: a
level half-lidded expression, the scabbard moved out to the coat's surface with a collider so the cloth lies over it.
The back cloak and its crest are gone (the coat replaced them).

## Combat feel revision (2026-12-04)

The owner played the bout and found two things. (1) An easy win: hold the ward in the top cell, and the moment the
master's ward leaves that line, cut straight down; it won every time, because a cut left a held ward at once, at full
strength, and arrived 0.11 to 0.18 s later. (2) "Loose stance is annoying, no combos": any change of stance dropped the
grip, so the fighter who waited in one cell cut first and the one who moved to set up an angle only touched. A fix was
agreed and is built as agreed; the numbers were starting values and the ones that moved are marked "tuned".

### The rules (all in `grid/grid_swordsman.gd`; constants at the top, the header comment says the same)

- **A. Slower out of a block.** The guard needs `WARD_LOWER` = 0.20 s to come down. A cut or thrust launched sooner
  after the ward was up waits out the rest of that time before its ordinary wind-up (`lower`; the cut button can be
  pressed at once). It is not weakened, the step in goes with the blade, and the wait can be seen: the ward comes off,
  then the sword is drawn back (the skin reads the same `ww` / `wind_w` as before; `skin/` is untouched). **The earned
  counter:** for `EARNED` = 0.45 s after this fighter's ward stopped an attack (clean, plain or costly block, or a parry;
  `guarded()`, called from `GridDuel._guarded`) there is no wait.
- **B. One step keeps the grip.** The sword remembers the cell it last stood in (`home`). While it travels to a
  neighbouring cell (orthogonal or diagonal) the grip is held at up to `SHIFT_GRIP` = 0.70, above `SETTLED` (0.60), so a
  cut launched as it arrives is a real cut. It is a flail, and the grip drops at once to `FLAILED` = 0.30 and on to 0.15,
  when the cursor is two cells or more from `home`, turns back mid-way, or goes back toward the cell it came from within
  `REVERSE` = 0.35 s of arriving. A cut drawn back along the way the sword came (step up, cut down) is not a waggle. A
  step holds the grip, it does not build it: after the fighter's own cut, a parry or being beaten aside, the grip is
  loose until the sword has settled, as before.
- **C. Two cuts flow.** One follow-up launched within `FLOW` = 0.7 s of the last cut ending (tuned from 0.6: the first
  0.26 to 0.38 s are recovery, in which nothing can be launched), from where that cut ended or, if it was blocked, from
  the cell it was going to, is made with the first cut's grip. A third cut of the run, or a second along the same line
  or straight back along it, is capped like a loose cut (0.58: a touch). The run is over after `CHAIN_RESET` = 1.0 s
  without cutting, when the fighter blocks or parries, and when it is parried, beaten aside or wounded. A feint is not
  a cut of the run; a thrust is. Added, not in the agreed text: a follow-up drawn up to 0.15 s before the recovery ends
  is kept and goes when the sword answers (`FLOW_BUFFER`), or the timing is too tight for a hand.
- **D. NEAR is the default blocking rule** in code for every mode (`_rule := 3`; `--rule=N` and B still give all
  four; a bad `--rule` value falls back to NEAR). `play.bat` passes nothing.

HUD: the title and pause controls (twelve rows now) and the practice help say it in three lines: one step keeps your
grip, flailing loses it; two cuts flow, a third is weak; a cut out of a ward is slower unless you have just blocked.
The word under the grid is what a cut launched now would be (`GridSwordsman.next_cut()`): FIRM, FOLLOW UP (gold), and
in red only LOOSE (grip under 0.60) or SPENT: WAIT (the run is used up); while warding it reads WARD: SLOW TO CUT, or
COUNTER NOW for the 0.45 s. A touch names its reason: loose grip, third cut in a row, the same line twice.

### Measured (headless, from per-tick state; `--ai-test --feel`, now also in `tools/checks/run_checks.sh`)

| | before | after |
|---|---|---|
| ward released, cut HIGH to LOW at once, 1.45 m: release to contact | 0.175 s | 0.350 s (the strike begins at 0.325), power 0.80 as before: a wound |
| the same cut the tick after blocking a cut (earned) | 0.175 s | 0.175 s |
| the same cut 0.55 s after the block | 0.175 s | 0.350 s |
| ward down 0.25 s first, then the cut: button to contact | 0.175 s | 0.175 s |
| thrust out of the ward: release to contact (earned) | 0.075 s | 0.267 s (0.075 s) |
| one step (up, sideways, diagonal), cut as the sword arrives: lowest grip on the way, grip at launch | 0.15, 0.15: a touch | 0.70, 0.70: power 0.65 to 0.83, a wound |
| two cells in one movement, then cut | 0.15: touch | 0.15 to 0.18: touch |
| there and straight back / waggled, then cut | 0.15: touch | 0.15 / 0.28: touch |
| there, half a second, and back, then cut | 0.15: touch | 0.70: wound |
| cut, follow-up on another line, third cut (power standing) | 0.75, 0.49, 0.53 | 0.75, 0.81, 0.58 (capped) |
| cut, then the same line back | 0.75, touch | 0.75, 0.58 (capped) |
| third cut after a pause of 1.1 s | wound | wound |
| cut button held, cursor flailing 6 s | 15 cuts, 1 of wounding power | 15 cuts, 2 (the first, and its follow-up); nothing later above 0.41 |
| blocked at HIGH, sword on down to LOW, follow-up LOW to SHOULDER | a touch past the ward (0.45, loose) | a wound past the same ward (0.84) |

Scripted ways of playing (`Scripted` in `grid/rival_test.gd`, run by `--ai-test --strategies`): share of BOUTS won
against novice / adept / master, 30 bouts each, fixed seeds, rule NEAR. "Before" is the build of this morning with the
same test (kept outside the project while measuring). The waiter is the owner's exploit: ward held in the top-centre
cell, cut straight down the instant the rival's sword is seen (0.20 s late, a quick person) not to be in a ward that
covers that line; "mirror" holds the ward at the top on the rival's side instead.

| player | before | after |
|---|---|---|
| waiter, top centre | 100 / 100 / 100 | 100 / 17 / 0 |
| waiter, mirror | 100 / 100 / 0 | 100 / 3 / 0 |
| human proxy (below) | 100 / 43 / 23 | 100 / 43 / 20 |
| mover: lowers the ward, one cell over, cuts 0.05 to 0.15 s after the sword arrives | 57 / 33 / 3 (half its cuts loose) | 100 / 100 / 77 |
| the same, waiting for a firm grip (how the old rules had to be played) | 100 / 100 / 97 | 100 / 100 / 77 |
| flow: the mover plus one follow-up | 7 / 33 / 3 | 100 / 100 / 100 |
| spammer: cut after cut, each as soon as the grip reads firm, never guards | 100 / 100 / 97 | 0 / 0 / 0 |
| blocker: only guards (rounds that ran out the clock) | 0 / 0 / 0 (89 / 91 / 99 %) | 0 / 0 / 0 (80 / 54 / 13 %) |
| waiter reacting in 0.16 s / 0.12 s / at once (faster than a person; shown, not held) | 100 / 100 / 100 each | 100 / 53 / 3, 100 / 77 / 3, 100 / 7 / 90 |

Targets were: the waiter no more than about 40 % against the adept and 25 % against the master, and not the best
scripted way to play. Met (17 % and 0 %; the mover and the flow are far better). The novice is not held: it shows every
attack for 0.85 s and cannot be made to beat anything that cuts into that (as before).

### The rival under the new rules (`grid/rival.gd`)

It only writes inputs, so A to C bind it as they bind the player. What changed in how it plays:
- It scores lines for NEAR (how far the ward is from the cell the blow arrives in), so it goes round a held ward. This
  also ended the stalls measured this morning (adept v novice rounds on the clock: 63 %, now 41 %; held to 50 %).
- Adept and master give a shown attack up when they see a cut coming, and ward where the sword stands if that cell
  already stops it; all levels read a cut's line from the wind-up (in time only against a cut that had to lower its
  guard) and take a sword to be going to a stance once it is within 0.45 of it (was 0.30).
- **The flow:** when its cut is blocked, adept (35 %) and master (60 %) follow up once on another line from where the
  cut was going; the follow-up lands no sooner than 0.60 / 0.45 s after the block (measured: least 0.63).
- **Rule A does not slow it** (0 of 24,498 launches in the fair run): every attack it shows stands with the ward down
  longer than the guard takes to lower. It uses the earned counter only for the one attack it never showed, the punish
  after its own parry (about 200 launches a level in the fair run).
- **After a cut that was blocked its ward stays down** `stopped` = 0.60 / 0.47 / 0.53 s from the block (tuned), so the
  blocker's earned counter can be taken at every level. Before, the master's ward came back 0.35 s after the block
  and parried a counter thrown with a person's timing by accident.
- A latent side asymmetry is fixed: two fight events of one tick were taken in by the rivals in the order the duel
  named them, so once in about eighty mirror bouts the replay was not the mirror image. Events are now taken in at the
  next think in a fixed order. `place()` and `recover()` also clear what was left of the last cut.

Fairness (`--ai-test --fair`, seed 7, rule NEAR, 945 s, `ai test: 0 failed`; least / median seconds). The minimums
held are the same as on 2026-12-02; the flow line is new.

| | novice | adept | master |
|---|---|---|---|
| tell: sword first moves toward the stance, to contact (at least 0.85 / 0.60 / 0.42) | 0.88 / 1.00 | 0.63 / 0.87 | 0.45 / 0.68 |
| settle: ward down in the stance, to contact (at least 0.85 / 0.48 / 0.34) | 0.88 / 0.97 | 0.51 / 0.65 | 0.37 / 0.46 |
| feint to the real cut landing | never feints | 0.47 / 0.57 | 0.47 / 0.49 |
| restart to first launch (grace 2.5 / 1.8 / 1.2) | 3.29 / 4.03 | 2.15 / 3.04 | 1.31 / 2.32 |
| ward down after a strike that did not wound | 0.61 / 0.62 | 0.46 / 0.47 | 0.36 / 0.44 |
| flow: a cut meeting something, to its follow-up landing (at least 0.60 / 0.45) | makes none | 0.66 / 0.72 (49) | 0.63 / 0.70 (151) |
| attacks counted | 4164 | 4402 | 3036 |

Human proxy, share of bouts won, 30 bouts a level: novice 100 % (band 55 to 70, above it as before and left there),
adept 50 % (35 to 50), master 27 % (15 to 30). Slow proxy: 80 % / 3 % / 0 % (no target; was 73 / 3 / 17). Mirror bouts
replay as their mirror image in 120 of 120 (40 a level); bout wins by side 22-18, 17-23, 24-16. Level against level:
adept beats novice 12-0, master beats adept 12-0 and novice 10-2.

### The human proxy moved with the rules

`HumanProxy` is the measuring stick the levels are tuned against, so this is said plainly. It now lets the ward go when
its hand sets off for a cut (a person does, since the guard has to come down; before it held the ward until the cut
began), and when its own ward stops a cut it cuts back: the hand sets off 0.15 to 0.25 s after the block (`FELT`) and
needs its usual 0.12 to 0.20 s, so the cut starts 0.27 to 0.45 s after the block, inside the earned window. It misses
that moment as often as it misses a change of side (12 %). `--proxy-old` gives the proxy as it was.

### Test expectations changed, and why

- `--ai-test` and `--fair` now run under NEAR by default (D). The bounds are unchanged.
- New in `--fair` and `--ai-test`: no flow follow-up lands sooner than 0.60 s (adept) / 0.45 s (master) after the cut
  before it met something; a failed mirror check prints the bout's seed, and `--ai-test --mirror-debug=<seed>` compares
  that bout and its replay tick by tick.
- `tools/checks/run_checks.sh` has one more line, "combat feel" (22 PASS lines from `--ai-test --feel`).
- `tools/checks/probe.gd`'s "unit loose" is unchanged and still passes: a two-cell flick with the button pressed late
  is a flail (grip 0.30 at launch, was 0.15 to 0.20), still a touch.
- Not changed: the matrix (0 disagreements under all four rules), `--bout-test`, the bout unit test.

### What is wrong or thin on paper

1. **The earned counter is the strongest thing in the game.** A cut 0.12 to 0.20 s after a block cannot be stopped
   (the blocked sword recovers for 0.32 s): in the proxy's hands at that speed it wounded on 75 to 84 % of blocks and
   won 30 of 30 bouts against the adept and half against the master (an experiment, not the proxy as shipped). At a person's felt timing (0.27 to 0.45 s) the balance sits on when the rival's
   ward returns: master `stopped` 0.50 s gave the proxy 7 to 10 % of bouts, 0.53 s gave 17 to 30 %, 0.56 s gave 43 to
   63 %. That is a knife-edge, and "block, then cut at once" is the old "defence that is reactive and safe" in a
   narrower form. Dials: `EARNED`, the 0.32 s recovery after a block (`GridDuel._guarded`), `stopped`.
2. **Step-and-cut with a perfect read beats every level** (mover 100 / 100 / 77, flow 100 / 100 / 100). The rival's
   ward follows a change of stance about 0.5 s after it starts and the cut lands at about 0.5 s. This was already so
   (the patient mover won 100 / 100 / 97 before; "known, not fixed" item 3 of the rival tuning); B only took away the
   0.11 s wait for the grip. A person reads lines far slower than the script, but this is the next easy win to look for.
3. **The waiter's result depends on its reaction time against the adept**: 17 % at 0.20 s, 53 % at 0.16 s, 77 % at
   0.12 s (the adept's own cut lands 0.51 to 0.65 s after its ward comes down; the waiter's lands 0.37 s after it
   reacts). Against the master it is 0 to 3 % at any of those. With `WARD_LOWER` = 0.25 the adept row reads 0 / 3 / 57 %
   but the proxy then took 40 % of bouts from the master (one 30-bout sample). Left at the agreed 0.20.
4. **Pure blocking cannot win but can run a round to the clock**: the blocker lost every bout, with 80 / 54 / 13 % of
   rounds ending on time (89 / 91 / 99 % before). Against the novice a bout of pure blocking is three minutes of nothing.
5. The slow proxy now wins 80 % / 3 % / 0 % (was 73 / 3 / 17): the step from novice to adept is as steep as it was, and
   the master is out of a slower player's reach.
6. A follow-up after a BLOCKED cut starts where the sword was stopped, in the middle of the grid, so its line is short
   and from the centre column it arrives where the first did. It pays to carry the sword on to the cell it was going
   to (allowed, about a quarter second) and cut from there. This is fiddly and nobody has tried it by hand.
7. Under STANCE (rule 2) a settled stance guards with no button, so rule A never applies there. EXACT, SIDE and STANCE
   were only run through the matrix and the bout tests, not through `--ai-test`, after this change.
8. Nothing here was played by a person. The lowered guard was not looked at in motion (the pose comes from the same
   state as before); the title, the pause screen and the HUD words were looked at in screenshots.
9. `CLAUDE.md` still says `--rule=0|1|2` and "all three rules"; it was not in this change's scope.

### Flags

`--ai-test --feel` (seconds): the timing and grip audit, PASS / FAIL lines, ends `feel test: 0 failed`.
`--ai-test --strategies [--strat-bouts=N] [--strat-only=<text>] [--proxy-old]` (about 16 min at 30 bouts): the audit, then
the table above. `--ai-test --mirror-debug=<bout seed>`. The `--ai-test` rows for the human proxy now also print how the
proxy was wounded (the rival's attack, the proxy's guard, what it was doing).

## Hub (2026-12-04)

The owner asked for "a proper home screen and an interactive one ... I can literally have a character that I can run
around". The project's main scene is now `res://hub/hub.tscn`: a place inside the duel's own world, with the menu built
into it. Only the idea of a walkable home space is taken from elsewhere; the place, its layout and its plates are ours.

**The place** (`hub/hub_court.gd`, `HubCourt`): a walled water court, 26 x 24 m, on its own stone island in the harbour
basin north-east of the duel terrace (town frame u -19..7, v 89..113, floor 0.5 m above the quays). It is built by the
hub with the town's parts (`TownGeo`, `HouseBuilder.wall`, `RoofBuilder.roof`, `TownMats`, `TownProps`) and is not part of
`DuskTown`, so the duel's picture is unchanged (the terrace can be seen from the court, not the court from the terrace).
Local space: -z looks at the sun. North a low parapet over open water (sun road, island pavilion left, the beacon tower
35 m off to the right); east the red gate and a causeway to the quay; west the dark gate, a jetty and a boat; south the
high back wall where the player arrives. Two paths of pale slabs cross under a turned square; a gravel bed with a maple
and three stones fills the north-west. Collision (the duel has none): one floor box, four boundary boxes 6 m high set at
the walls' inner faces, boxes and cylinders for the bed, post, lantern and bench; the figure is a `CharacterBody3D`.

**Stations**: the red gate CUT BY CUT (`Session` mode "rounds"), the dark gate LAST STAND ("health"), the training post
PRACTICE, the stone lantern SETTINGS. Each carries its name as a `Label3D` in the HUD serif; within 2.7 m a plate fades in
beside it (`hub/hub_ui.gd`, drawn by hand in `grid/bout_hud.gd`'s colours): the name, `Session.MODE_BLURB`, the rival
(NOVICE / ADEPT / MASTER), "E enter". E plays the walk-through (the gate's leaves swing out, the camera pushes in, the
picture fades, 1.25 s) and calls `Session.start(tree, mode, level, practice)`. Back from a fight (`Session.last_result`)
the figure stands at the station he used, facing the court, with a line such as "LAST STAND  ·  ADEPT  ·  WON" on its plate.

**Keys**: W A S D move relative to the camera, Shift sprint, Ctrl walk, mouse orbits, E use. At a gate 1 2 3 or Left / Right
pick the rival. Tab or Esc opens the compact menu (the same four entries and Quit; W S choose, A D or 1 2 3 the rival, E go):
every option in two or three keys without walking. At the lantern (or from the menu): master volume, music on / off, mouse
sensitivity, fullscreen; kept in `user://hub_settings.cfg` and applied on launch (`hub/hub_settings.gd`).

**The figure** (`hub/hub_player.gd`, `HubPlayer`): `drifter.glb` dressed by `CharacterLook.dress(model, "fire", false)`,
scabbard at the left hip in the duel's seat with a sword in it (the blade's mesh hidden), the duel's spring-bone set-up
copied (coat on thirteen chains, hair, sash; calves and feet added as colliders for running). Speeds 1.55 / 4.3 / 6.7 m/s,
acceleration 13 and braking 12.5 m/s2, the body turns toward its travel, banks into turns and leans its spine into speed
changes. Locomotion without an AnimationTree: `assets/characters/anim/hub_anims.res` (idle, walk, jog; built by
`tools/hub/build_hub_anims.gd` from the earlier project's library, CC0 clips only, see `docs/art/credits_pending.md`) is
sampled bone by bone; weights come from the real ground speed (walk alone to 1.9 m/s, the long run alone from 6.4, the
ordinary run is the two mixed in step); the stride phase advances by DISTANCE, using a table stored in each clip of the
speed its planted foot needs at each point of the stride, so the foot on the floor moves with the floor. `hub/hub_pose_fix.gd`
(a `SkeletonModifier3D` ahead of the springs): the left hand holds the scabbard's mouth (two-bone IK, fingers closed), the
right arm is carried off the coat, the chest breathes.

Two things paid for: (1) position tracks of retargeted clips are per unit of hip height; Godot's player multiplies them
by `Skeleton3D.motion_scale` (1.148 here), and code that samples a track by hand must too, or the feet stand 15 cm in the
floor. (2) `Skeleton3D.get_bone_global_pose` is stale right after poses are set from script; measure with your own
forward kinematics. A second run clip (Mesh2Motion "run_anime") was tried and dropped: its heels came up through the back
of the coat.

**Sound**: the hub plays the game's ambience and music loops and step / UI sounds through its own players on the duel's
buses (made the way `DuelAudio` makes them if the hub runs first). `audio/` is untouched. Master volume is an
`AudioEffectAmplify` on the Master bus (DuelAudio resets the bus's own volume when a fight starts, so the saved level has
to live somewhere it does not write); music on / off is the Music bus's mute. `--mute` is respected.

**Launchers and flags**: `play.bat` opens the hub; `play_duel.bat` (new) opens the duel directly; `play_realistic.bat` and
`play_town_before.bat` name the duel scene. Any command line that carries a flag other than the hub's (`--hub-*`, `--mute`,
`--volume=`, `--music=`) is sent straight on to `res://grid/grid_duel.tscn`, so older duel command lines still work without
naming the scene. Hub test hooks are listed at the top of `hub/hub.gd`: `--hub-shot=<prefix> --shots=..`, `--hub-walk=<script>`
(goto / to / dir / hold / gear / wait / key / level / enter / orbit / cam / free / face / return / shot / print / title),
`--hub-cam=`, `--hub-free=`, `--hub-title`, `--hub-fps`, `--hub-return=<mode>,<level>,<won>`, `--hub-e2e[=s[,back]]`, `--hub-test`.

**Measured** (2026-12-04, RTX 5070, 1600x900, vsync off, GPU otherwise idle): about 395 fps standing and walking the
stations. `--hub-test` (headless, `--fixed-fps 60`, about 5 s; block 6 of `tools/checks/run_checks.sh`): 55 PASS lines:
held in at every wall, corner and gate at a sprint; planted foot slides 8.3 % of the distance at a walk, 2.4 % at a run,
0.5 % at a sprint (lowest foot point 1.4 cm into the floor); stations and menu hand the right mode / level / practice
(the call to `Session.start` is intercepted there); settings saved, read back and found on the buses; the return line.
End to end, windowed: hub, walk to the dark gate, ADEPT, E; six seconds later the running scene is
`res://grid/grid_duel.tscn` with mode=health level=1 from_hub=true (`C:/out/hub/final_8_handoff.png`). With
`--hub-e2e=5,back` the watcher then leaves the fight the way the duel does (a result, `Session.to_hub()`): the hub comes
back without the title card, the figure at the red gate, "CUT BY CUT  ·  MASTER  ·  WON" on its plate (`C:/out/hub/shots/loop_back.png`).

**Not done or weak**: nobody has walked it by hand (feel of the camera, the mouse, the turn rate and the three speeds is
untested by a person); no turn-in-place clip (a standing turn slides the feet round); stopping is a 0.3 s blend into the
idle, not a planted stop; no strafe or back-pedal (the body always turns to its travel); the run is a mix of two clips and
its toes dip up to 1.4 cm; the left sleeve bulges where the arm bends to the sword; the sunlit part of the floor is a
strip between the maple's and the tower's shadows; A / D do not change the rival at a gate (they walk; 1 2 3 and the arrow
keys do, A / D work in the Tab menu); saved master volume and music-off reach a fight started from the hub but not one
started with `play_duel.bat`; not put through the art review.

## Game modes (2026-12-04)

The owner's direction (docs/design/owner_notes_2026-12-02.md, "Direction 2026-12-04"): health bars, one dynamic fight
instead of "you get a cut, you restart", and touches that do something. Both modes now exist side by side. The hub
(`hub/`, the project's main scene since tonight) chooses one and starts the duel; `game/session.gd` (`Session`) is the
contract between the two.

- **CUT BY CUT** (`"rounds"`): the bout of "Match structure (2026-12-02)", unchanged in rules. `--auto --bout` plays the
  same match to the tick as before this change (3 - 0 at 67.6 s), and the matrix, the bout tests, `--ai-test` and
  `--ai-test --feel` pass as they did.
- **LAST STAND** (`"health"`): one continuous fight. No rounds, no clock, no break after a hit, nobody is stood back up.

### LAST STAND: the rules

| | value | where |
|---|---|---|
| health | 100 each | `Bout.HEALTH` |
| damage: real cut / heavy cut (power 1.15 or more) / thrust / touch (under 0.60) | 25 / 40 / 30 / 5 | `Bout.DAMAGE` |
| a real hit: the sword is knocked away (nothing can be done) for | 0.35 s / 0.60 s / 0.40 s | `Bout.STAGGER` |
| ... and the victim is knocked back | 0.50 m / 0.8 m / 0.6 m (measured 0.50 for a cut) | `Bout.KNOCK` |
| a touch: a stumble of 0.18 s (30 % speed, grip held under 0.50 so nothing launched then cuts for real, pushed 0.18 m) and 0.10 off the posture bar | | `Bout.STAGGER`, `GridSwordsman.stumbled`, `Bout.TOUCH_POSTURE` |
| after any hit the victim cannot be hit again for the stagger and | 0.10 s more | `Bout.MERCY` |
| posture empty: the guard breaks as before (posture back to 0.5, open for 0.75 s); the next hit landed in that opening does | 1.5 times (37.5 / 60 / 45 / 7.5) | `Bout.BREAK_MULT`, `GridDuel.GUARD_OPEN` |
| the fight ends when a bar is empty; the end screen comes up | 1.2 s after the last blow | `Bout.END_BEAT` |
| both bars emptied in the same tick | nobody wins ("DRAWN"; never seen in about 3,000 measured fights) | `Bout._step_health` |

The intro is the rounds mode's (1.6 s, cursor and ward only, the rival's grace runs from "BEGIN"), then one unbroken
fight. A touch is a stumble and not a sword knocked away on purpose: with the sword knocked away by every touch, a
player who only threw touches pinned the rival for whole fights (below).

Three rules exist only in this mode, each because a measurement demanded it (the damage numbers themselves are the
ones asked for and were not tuned):

1. **Posture pressure.** Posture recovers (0.04 a second, as before) only while the ward is down, and not for 2.5 s
   after the guard stopped a blow or a touch rattled it (`GridSwordsman.tiring`, `POSTURE_REST`). Without it a novice
   against a novice traded blocked cuts for 212 s on average and 755 s at the longest (12 fights); with it 77 s and
   136 s (40 fights).
2. **A weak cut that meets a guard is turned aside.** A cut too weak to wound (power under 0.60: a loose grip, a third
   cut in a row, the same line twice) that is blocked costs the blocker no posture and leaves the one who threw it open
   for 0.70 s (`GridDuel.WEAK_OPEN`; the banner says "WEAK CUT TURNED: they are open"). A touch that lands is worth
   something in this mode, so a touch that is stopped has to cost something.
3. **A used-up run of cuts stays used up through a hit.** In the rounds mode being parried, beaten aside or wounded ends
   the run of cuts (and the break follows). Here somebody who cut without pause got two real cuts back for every hit he
   took. `GridSwordsman.keeps_run`: a run of two or more survives a knock, and its second of rest is counted from when
   the sword answers again. After a single cut a knock still gives a fresh start.

The scripted spammer (cut after cut, never guards) against novice / adept / master, share of fights won, 30 fights
each, as these went in: touch = sword knocked away 100 / 100 / 27 %; touch = stumble 90 / 97 / 3 %; plus rule 2
87 / 87 / 17 %; plus rule 3 and the rival's answer to it (below) **0 / 3 / 0 %**. In the rounds mode it is 0 / 0 / 0.

### The rival in LAST STAND (`grid/rival.gd`, `health_mode`)

It only writes inputs, so every rule above binds it too. What it does differently, and only in this mode:
- **No break to wait for.** The grace (2.5 / 1.8 / 1.2 s) is spent once, after "BEGIN". Tells, settle, flow and the
  lull after a blocked or missed strike are as in the rounds mode and are measured the same way.
- **The respite.** After a blow of its own lands it begins no new attack for 1.2 / 0.8 / 0.5 s (`RESPITE`), and what
  it then begins is shown as ever. Measured, hit to its next launch, least / median: novice 1.34 / 3.54, adept 1.29 / 2.70,
  master 0.59 / 0.92 s.
- **Its guard comes straight back after its own hit** (the lull stays after a strike that was blocked or missed):
  the one it hit is on its feet again in a third of a second, and standing there with the guard down handed every
  hit straight back.
- **It does not give up an attack for a cut that can only touch**: it counts the other's cuts in a row (the rule is
  public) and takes the 5 to land its own cut. Low on posture and out of reach it lowers its guard to recover.
- It punishes a weak cut it has turned aside the way it punishes a parried sword (unshown, like every punish of a
  sword knocked open).

### Measured (headless; `--ai-test --game=health`, `--fair --game=health`, `--ai-test --strategies --game=health`; seed 7, rule NEAR)

Rival against rival, whole health fights (seconds of fighting):

| pairing | fights | result | mean | longest |
|---|---|---|---|---|
| novice v novice | 40 | 18 - 22 by side | 77 | 136 |
| adept v adept | 40 | 22 - 18 | 42 | 88 |
| master v master | 40 | 27 - 13 | 22 | 34 |
| adept v novice | 12 | 12 - 0 | 77 | 146 |
| master v adept | 12 | 11 - 1 | 22 | 33 |
| master v novice | 12 | 7 - 5 | 60 | 139 |

(The rounds mode's bouts, same pairings and seeds: 128 / 106 / 66 s for the mirrors, 138 / 46 / 170 s for the others.)

Every fight in every run ended; the longest of all was 146 s (adept against novice; the blocker's longest was 142 s). Mirror fights replay as their mirror image with the
seeds changed over (120 of 120). Least time between two hits on the same fighter in any fight: 0.74 s (a touch's
stumble and mercy are 0.28 s, a cut's stagger and mercy 0.45 s).

Scripted ways of playing (`--ai-test --strategies --game=health`, 30 fights each), share of FIGHTS won against
novice / adept / master, beside the rounds mode's share of bouts from "Combat feel revision":

| player | rounds mode | LAST STAND | mean fight, longest (s) |
|---|---|---|---|
| waiter, top centre | 100 / 17 / 0 | 70 / 0 / 0 | 15 / 11 / 7, longest 19 |
| waiter, mirror | 100 / 3 / 0 | 100 / 17 / 0 | 12 / 14 / 9, longest 19 |
| mover (one cell over, cut as the sword arrives) | 100 / 100 / 77 | 80 / 67 / 23 | 19 / 27 / 25, longest 56 |
| flow (the mover plus one follow-up) | 100 / 100 / 100 | 87 / 90 / 60 | 15 / 14 / 16, longest 34 |
| spammer (never guards) | 0 / 0 / 0 | **0 / 3 / 0** | 14 / 11 / 7, longest 19 |
| blocker (never cuts) | 0 / 0 / 0 (80 / 54 / 13 % of rounds on the clock) | **0 / 0 / 0**, every fight ends | 70 / 56 / 31, longest 142 |
| human proxy | 100 / 43 / 20 | 97 / 27 / 23 | 32 / 28 / 14, longest 59 |
| waiter reacting in 0.16 s / 0.12 s / at once (shown, not held) | 100 / 53 / 3, 100 / 77 / 3, 100 / 7 / 90 | 73 / 0 / 0, 77 / 10 / 0, 100 / 57 / 0 | |

The pure blocker loses every fight: its guard is broken 7 to 11 times a fight and it is hit in the opening.

Human proxy (`HumanProxy`, unchanged: it holds its ward up nearly all the time, which this mode's posture pressure
punishes), share of fights won, 30 fights a level (`--fair --game=health`): novice 93 %, adept 33 %,
master 27 % (the strategies run, other seeds: 97 / 27 / 23; the rounds mode: 100 / 50 / 27). Slow proxy: 70 / 17 / 7 %
(rounds mode 80 / 3 / 0). The rounds mode's bands (55-70 / 35-50 / 15-30 %) are not held in this mode;
the test holds only that the novice is the easiest level.

Fairness, measured in the health mode (`--fair --game=health`, 287 s, `ai test: 0 failed`; least / median seconds):

| | novice | adept | master |
|---|---|---|---|
| tell: sword first moves toward the stance, to contact (at least 0.85 / 0.60 / 0.42) | 0.88 / 1.15 | 0.63 / 0.90 | 0.45 / 0.69 |
| settle: ward down in the stance, to contact (at least 0.85 / 0.48 / 0.34) | 0.88 / 0.99 | 0.51 / 0.65 | 0.37 / 0.47 |
| feint to the real cut landing | never feints | 0.48 / 0.63 | 0.48 / 0.51 |
| "BEGIN" to first launch (grace 2.5 / 1.8 / 1.2) | 3.53 / 4.08 | 2.50 / 3.18 | 1.63 / 2.35 |
| ward down after a strike that did not land | 0.61 / 0.62 | 0.46 / 0.47 | 0.36 / 0.53 |
| flow: a cut meeting something, to its follow-up landing (at least 0.60 / 0.45) | makes none | 0.65 / 0.73 (118) | 0.64 / 0.72 (133) |
| respite: its blow landing, to its next launch (at least 1.2 / 0.8 / 0.5) | 1.34 / 3.54 | 1.29 / 2.70 | 0.59 / 0.92 |
| unshown punishes of a sword knocked open (parried, guard broken, weak cut turned) | 119 | 143 | 267 |
| shown attacks counted | 3986 | 2400 | 1897 |

The punishes are the one kind of attack the rival has never shown first (rival tuning, 2026-12-02); in the rounds mode
they were rare (about 200 a level in a fair run), here a turned weak cut and a broken guard make more of them.

### HUD (`grid/bout_hud.gd`)

In the health mode the top of the screen is two health bars, you on the left and the rival (its level name) on the
right, what is left standing against the centre. A hit drains the bar in about a fifth of a second and leaves a pale
trail of the damage for 0.45 s before it follows; the number ("-25", "-37.5" with "guard broken x1.5") stands for a
second under the bar where the health went, never over the fighters. Under each bar is the posture bar ("guard"),
red under 30 %, flashing "GUARD BROKEN" while the opening lasts. Under a quarter of health the bar pulses and the number
turns red. No round pips, no clock; the centre says LAST STAND. The rounds mode keeps its strip. The end screen is
the same in both ("VICTORY" / "DEFEAT", then "62 health left" or "3 - 1"). Pictures, looked at:
`C:/out/health/fight_0.png`, `fight_1.png` (the check run), `hud_0..5.png` (`--hudtest --game=health`: a cut, a heavy
cut, the guard breaking, the 1.5 times hit, the last blow, the end screen), `master_0..2.png`, `hud43_0.png` (4:3),
`hub_start_0.png`, `hub_pause_0.png`, `hub_end_1.png` (from the hub), `rounds_0.png` (the rounds strip, as before).

### From the hub and back

The duel reads `Session.mode`, `Session.level`, `Session.practice` and `Session.from_hub` in `_ready`; `--game=`,
`--rival=`, `--practice` and `--from-hub` overrule them and write them back. When `from_hub` is true: no title overlay
(the hub is the title), the end screen reads "ENTER fight again    ESC return", and ESC there, or ESC on the pause screen
("ESC return to the grounds    P or a click back to the duel"), calls `Session.to_hub(get_tree())`.
`Session.last_result` is `{"mode", "won", "level", "detail"}`: filled when a match ends (`detail`: "62 health left",
"both fell", or "3 - 1"), and on walking out of an unfinished fight `won` is false and `detail` is "left the fight"
("practice" from practice). Launched directly, everything is as before (ESC pauses, ESC resumes, the title comes up).
`game/session.gd` was not changed.

### Flags and tests

- `--game=rounds|health` (a bad value: one warning, rounds). `--from-hub`. Environment `DUEL_LEAVE_AT=<s>`: a fight the
  hub started walks out by itself (for the round-trip check; a flag would make the hub send the run back to the duel).
- `--health-test` (headless, 4 s, 62 PASS lines): the rules through the real fight (damage by kind, the stumble, the
  step back, no break, the broken guard and its 1.5, weak cut turned, posture pressure, the kept run, the end, ENTER
  and R clearing everything) and the hub round trip (title skipped, ESC on the end and pause screens, `last_result`,
  practice), ending with a real `Session.to_hub()`. `--headless --script res://grid/bout_test.gd` has 33 more cases on
  `Bout` alone ("health: ..." lines).
- `--ai-test --game=health` (2 min), `--ai-test --fair --game=health`, `--ai-test --strategies --game=health` (5 min).
  New bounds there: no two hits on one fighter closer than 0.27 s; the respite; the spammer and the blocker win at most
  one fight in ten and every fight ends. Not held in the health mode: rounds on the clock (there is none), the wound
  chain bound (the break it measured does not exist), the proxy bands.
- `--auto --bout --game=health [--rival=master]` plays a scripted fight to an empty bar and prints
  `bout health=a-b hits=.. fight=..s phase=MATCH_END winner=..`. `--hudtest[=lose] --game=health` walks the HUD through a fight.
- `tools/checks/run_checks.sh` names the duel scene before `--` in every run (the main scene is the hub) and has seven
  more lines: a bad `--game=` value, the health unit cases, `--health-test`, a scripted health fight against the novice
  and one against the master, `--game=rounds` equal to the default bout, and the round trip hub -> health duel -> hub
  with both real scenes.

### What is wrong or thin on paper

1. **Fights are short.** Four cuts end one: the proxy's fights last 28 / 24 / 15 s on average against novice / adept /
   master, the rivals' mirrors 77 / 42 / 22 s (a rounds-mode bout: 128 / 106 / 66 s). A whole fight against the master is over in a quarter of a
   minute. The numbers are the ones asked for; 150 health or 20 a cut would be the dial.
2. **The novice and novice-against-anything fights are the long ones** (novice mirror: 77 s on average, 136 s at the longest): both show every
   attack for 0.85 s and block each other's. Posture pressure ends them; nothing stalls, but a minute of blocked cuts is dull.
3. **Holding the ward up all the time is now a way to lose**, on purpose (rule 1), and the game does not say so
   anywhere but in the pause screen's one line. The proxy, which plays that way, wins 93 / 33 / 27 %; a person who lowers
   the guard between attacks should do better against the adept than the proxy does. The adept and the master are
   within sampling of each other for the proxy in this mode.
4. **A third cut in a row into a guard now gets you hit** (rule 2: open for 0.70 s, and the rival's punish of an open
   sword is the one attack it does not show). That is harsher than the rounds mode, where the same cut just stops.
   The grid already says SPENT: WAIT in red; whether that is warning enough nobody has tried.
5. **Rule 3 is invisible.** Being hit no longer refreshes a spent run of cuts; the grid's word (SPENT) is right, but
   a player used to the rounds mode will expect a fresh start after taking a hit.
6. **Step-and-cut is still the best script** (flow 87 / 90 / 60 %), as in the rounds mode, and for the same reason.
7. **The drill attacker beats the novice here too** (9 of 12; in the rounds mode 12 of 12): constant attacking into
   a rival that shows every attack for 0.85 s. Known since the rival tuning.
8. A real hit has 0.45 s of safety after it (stagger plus mercy), a touch 0.28 s; the least time between two hits on
   one fighter measured in a fight was 0.74 s (the master's next attack after its own hit can land that soon; it is shown, but the
   tell overlaps the stagger). A follow-up cut can land right after that if the victim does not
   guard: one opening can cost 50. Not a bug, but nobody has felt it.
9. **The master beat the novice only 7 - 5** in this mode (10 - 2 in the rounds mode; 12 fights, so part of it may be
   chance). Two things are behind it: the novice's late ward parries a quarter of the master's attacks by accident (as in
   the rounds mode), and the novice broke the master's guard 30 times in those 12 fights (twice in 12 rounds-mode bouts),
   because a rival holds its ward up between attacks and posture no longer recovers behind it. Each is a punish worth a
   quarter of a bar or more. The rival lowers its guard to recover only when under 30 % posture and out of reach
   (`rival.gd`, `_guard`); teaching it to breathe earlier is the dial.
10. Double knock-out is a draw ("DRAWN", nobody wins). It needs both blows in the same 1/120 s and was never seen.
11. Nothing here was played by a person. The HUD was looked at in screenshots only (no motion: the drain, the trail
    and the damage number's fade were not watched moving). The 5v5 direction is not touched by this.

## The parry on a key (2026-12-09)

Agreed with the owner in discussion first; numbers tuned with `--parry-test`.

- **Keys:** `F` is the parry (it was the thrust). The thrust is `E` or the middle mouse button. `V` switches how the
  push is aimed; `--parry=freeze|flick|lean` starts in one.
- **The parry:** out of a held ward, press `F`. A blow that reaches *that very cell* within `PARRY_WINDOW` (0.22 s) of
  the press is caught. One cell off it is the ordinary costly block. A ward that merely arrives in time no longer
  parries. No second parry for `PARRY_LOCK` (0.75 s) from the press.
- **The push:** the caught sword is pushed along a direction the parrier chooses (any angle), `PUSH` cells (a thrust
  `PUSH_THRUST`), on the attacker's grid (mirrored). It answers nothing for `PUSH_STUN` (0.12 s; a thrust 0.24 s), then
  carries the push as momentum for `MOMENTUM` (0.42 s): moving with it the sword is 1.5 x as fast and firm, straight
  against it 0.34 x and too loose to hold a ward, by the cosine in between. The parrier's own blade ends one cell the
  way it pushed and carries the same momentum. A dash while carrying a push costs 0.25 posture.
- **Aiming the push** (three options, for the owner to choose between):
  `FREEZE` time stops 0.15 s on the parry and the mouse travel in it is the push; a missed parry sweeps inward.
  `FLICK` the mouse travel from the press to the contact is the push; no flick = straight back; a miss sweeps that way.
  `LEAN` where the cursor leans inside the cell at the press is the push (visible to the other); a miss sweeps that way.
  No direction given = straight back along the line the blow came on.
- **A parry that catches nothing:** after the 0.22 s the sword is carried `SWEEP` cells for 0.14 s with no guard, then
  the ward is back, with the sweep as momentum.
- **Thrust:** 12 damage in LAST STAND (was 30), the arm is out for 0.50 s after it (was 0.36 s).
- **Rival:** parries blows it can see in time (slow ones: out of a ward) by level (0 / 45 / 80 %), is drawn by feints,
  chooses a push by level, counters after it. Against a sword on the centre line in MIDDLE or LOW within 2.7 m it no
  longer shows a stance with the ward down: the cut comes from under the ward (slower, so it can be parried).
- **Tests:** `--parry-test [--table=short|full|none]` (rules as PASS / FAIL, then the table of what each side can do
  after a push, and the feint that draws a parry); `--ai-test --strategies --strat-only=thruster` (the scripted
  "thrust at a shown stance" player); `--auto --parrydemo` (pictures). `tools/checks/run_checks.sh` runs the rules.

## Practice: the parry school (2026-12-09)

Practice (the hub's PRACTICE station, or `--practice`) now opens on one menu instead of a wall of options: six parry
lessons and the three old dummies (`grid/drill.gd`, `Drill.LIST`). `TAB` brings the menu back, `T` is slow motion
(half speed), `V` switches the push aiming, `H` still shows every control.

- Lessons: the cut from above; push and counter (it defends after your parry in three ways); any line; the thrust;
  feints; you are parried (it parries every cut of yours, pushes, counters).
- After every repetition the panel says what happened and why: how long before the blow landed F came against the
  0.22 s window, too early / too late / wrong cell, where the push went, what came of the counter. A bar at the bottom
  shows the blow coming, the part where F counts, and where the last F fell. The cell the blow will arrive in is lit.
- A lesson is a pilot of fighter 1 (the same input struct as the rival). `--drill=<id>` starts one directly,
  `--student` lets the test's scripted student play (pictures), `--drill-test` checks the menu and all six.

## The parry locks the block; it no longer sweeps (2026-12-09)

Owner's change. Pressing F never carries the block out of its cell any more:

- From the press the block is held in its cell for `PARRY_BEAT` (0.36 s). It is a block all that time (a parry in the
  first `PARRY_WINDOW`, a plain block after), but it cannot be moved, lowered or cut out of. Mouse movement in that time
  is the push direction (FREEZE and FLICK), never a move of the block. A feint that draws the key therefore pins the
  block where it is while the real cut goes round it. Measured (`--parry-test`, the feint table): with the key 0.2 s
  after the feint, a cut switched to the next cell lands 0.13 s after the block is free, two cells off 0.19 to 0.32 s
  after: a block that already knows where to go gets there clean, one that stays is hit or pays guard.
- Shown: the blade tips a short way over and back where it stands and glints pale, a few sparks; a parry that caught
  nothing leaves the blade red while it is locked, and the state line says PARRY MISSED: LOCKED.
- After a parry that DID catch, the parrier's blade still ends one cell along its push by default (`parry_follow`).
  `N` in the fight, or `--parry-stay`, keeps it home instead, to compare. Measured with `--table=short`: with the blade
  staying home, a counter at once is a HIT after 5 of 9 pushes whatever the parried fighter does, a perfect read
  included (the counter comes down the line their sword was just pushed off); with the blade following, a fighter who
  holds where pushed or reads the line blocks all 9. That is why following stayed the default.

## Parry: 0.30 s, locked throughout, push queued (2026-12-09, owner's numbers)

`PARRY_WINDOW` = `PARRY_BEAT` = 0.30 s: from the press the block is live as a parry and locked in its cell for the same
0.30 s. Mouse movement in that time is the queued push (default aim is now FLICK; it can be steered until the catch,
`AIM_FULL`), used only if a blow is caught. The grid shows the cell framed, the time left as a bar, and an arrow to
where their sword will go (a ring: no direction given, straight back).

## Parry: the stance reads, a miss is spent for 2 s, firm grip after a catch (2026-12-09)

- Shown for the whole 0.30 s: the blade thrust out at them and tipped over, knees bent, the blade white, the fighter
  washed pale, a burst of pale sparks at the press (`guard_k`, `beat`).
- A parry that caught nothing: no new parry for `PARRY_SPENT` (2.0 s) from the end of its lock. A red draining bar says
  so, over the rival's head (THEIR PARRY IS SPENT) and over your own grid. After a parry that caught it stays 0.75 s.
- After its own parry the grip is firm wherever the sword is taken for `QUICK` (0.55 s): no loose grip from a long drag
  or from going against its own push (`sure`). Speed against the push is still slow. The one-step exchange table is
  unchanged by it.

## The test yard: one against several (2026-12-15, branch `yard`)

The owner wants the game to grow past the duel (teams, later a 5 v 5), with the duel as what happens whenever two
fighters lock onto each other. Before any map: what does a fight of more than two need? `yard/yard.gd`
(`play_yard.bat`, `res://yard/yard.tscn`) is the test bed. The terrace is widened to 24 m (`DuskTown.terrace`),
everything inside a locked pair is the duel unchanged (NEAR rule, the health mode's damage).

- **Lock.** Q locks on / switches to the next enemy, R lets go. An attack always goes at the fighter you are locked
  onto. Unlocked you run at 6.3 m/s (enemies close a long gap at 4.8), the mouse turns the view, the sword does nothing.
- **A blow from the side** (from somebody you are not locked onto) cannot be guarded: FLANK x its damage (F9: 100 / 50 /
  25 %, default 50) and only a stumble. Unlocked, a blow in the back does all of it. Nobody can be hit twice in the
  same moment (the health mode's mercy), so two enemies cannot land together.
- **Hobbled.** A heavy cut from the one you are fighting pins its victim for 3 s: it guards and cuts, it cannot move.
- **Papers.** Three slips, written at the start (WALL, DECOY, ROOT). A written one is used with its number (the sword
  is busy 0.3 s). An empty one is written unlocked: its number, then hold left and draw three cells: a row = WALL, a
  column = ROOT, a diagonal = DECOY.
- **Forms.** WALL: 6 m of ink for 7 s between you and the enemy you are not fighting (never across the line to the one
  you are); nobody walks or cuts through it, enemies walk round. ROOT: the one you are locked onto (unlocked: the one you
  look at, within 10 m) cannot move for 3.5 s. DECOY: a copy stands where you stood and you slip back; everybody after
  you goes for it for 4 s or until a blade touches it.

Measured (`--yard-sim=20`, the computer playing you at MASTER, standing and duelling, never running or rewriting a
paper; enemies NOVICE): against ONE it wins 20 / 20 in 35 s with 90 health left. Against TWO without papers: 0 / 20 at
100 % flank damage, 2 / 20 at 50 %, 5 / 20 at 25 %. With the three papers used once each: 3 / 20 at 50 %, 8 / 20 at
25 %. Reading: standing and duelling one of two is lost whatever the flank number, because killing one takes half a
minute and the other cuts from the side every few seconds; three single-use papers buy about 15 s of that. What a
person adds (running, keeping one enemy behind the other, rewriting papers) is not in these numbers.

Checks: `--yard-test` (40 cases; in `run_checks.sh` as 4j). Not done: nothing here was played by hand; enemies do not
use papers, do not coordinate and do not run away; no online play.
