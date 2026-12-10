# Animation plan (not built yet)

Goal: movement that looks like kenjutsu, not like a cartoon. Economy, stillness, then one committed action.

## What is wrong now
- Poses are solved from two points (hilt, blade direction) with generic arm IK. Elbows, shoulders and hips do not do what a swordsman's do.
- Feet follow the body; in real cutting the feet and hips lead and the sword arrives last.
- Nothing settles: no zanshin (the held finish), no breath, no weight shift before a step.
- The base body's proportions are cartoon (big head, short limbs). The hat, sleeves and trousers now hide most of it, which is why the new outfit was built as a silhouette.

## Principles to build to
1. **The cut comes from the hips.** Order of motion in every cut: rear foot drives, hips turn, shoulders follow, arms extend, wrists snap (tenouchi) at contact. Each link starts about 2 frames (at 60 fps) after the one before.
2. **Left hand powers, right hand steers.** Left hand at the pommel end pulls down and in; right hand near the guard guides. Elbows stay in; at the end of a straight cut both arms are extended and the left fist is at navel height.
3. **Stillness is the default.** In stance the only motion is breath (chest, 0.25 Hz) and the blade tip's slight float. No idle bobbing.
4. **Sliding feet.** Suri-ashi: feet stay near the ground and never cross in normal stepping; the front foot leads forward, the rear foot leads back. Hakama hems hide the knees, so hip height must stay level while moving.
5. **Zanshin.** Every cut ends in a held, balanced position (0.08 s now) with eyes on the opponent, then returns through a real stance, not by reversing the cut.
6. **Stances read at a glance.** Each of the nine cells needs a distinct whole-body shape (feet, hip angle, shoulder line), not just a sword position.

## The nine stances as real postures (targets for key poses)
| Cell | Name here | Classical counterpart | Body |
|---|---|---|---|
| centre mid | MIDDLE | chudan / seigan | right foot forward, hips square, tip at the opponent's throat |
| centre high | HIGH | jodan | sword overhead at 45 degrees, left foot may lead, chest open |
| centre low | LOW | gedan | tip at knee height, slight forward weight |
| right mid | SIDE | waki-gamae | body turned half away, blade hidden behind the hip, left shoulder to the opponent |
| right high | SHOULDER | hasso | hilt by the right shoulder, blade vertical, left foot forward |
| right low | HIDDEN | sha-no-kamae / rear gedan | blade trailing low behind, weight back |
| left column | mirrors | hidari variants | the same with feet and grip crossed over, as the schools do |

## How to build it (order)
1. **Key poses, full body, for nine stances and nine wards** in `skin/duel_poses.gd` (the pose compiler already supports bone eulers plus IK goals). Check with `grid/stance_view.gd` contact sheets, front and side.
2. **Cut arcs as curves, not two-pose blends.** For each of the main lines author three keys: loaded, contact, finish. Drive hips, chest and arms on offset timelines from `wind_w` and `cut_s` (principle 1).
3. **Foot work layer.** Replace follow-the-body stepping with planned steps: on cut start, plant and drive; on stance change across columns, a pivot.
4. **Secondary motion.** Sleeves, cloak and trousers already react to wind; add reaction to body acceleration (the cloak already takes `drag`).
5. **Reference pass.** Compare against filmed kata (iaido seitei, kendo kata) frame by frame for the centre-line cuts first.
6. **Later, if hand-keying is not enough:** motion capture of real kenjutsu, retargeted. The skeleton is a standard humanoid, so this stays possible.

## Hooks that already exist
`GridSwordsman` exposes everything a better animation layer needs: `mode`, `p` (sword on the grid), `pv`, `wind_w`, `cut_s`, `cut_from`, `cut_dir`, `hold`, `structure`, `e`, `th`. `DuelSkin.drive_free()` is the single entry point; a new layer replaces what it does inside without touching game rules.

## Reference data and measured targets (2026-11-27)

Motion data, kept in `../_assets_dl/mocap_sword` (reference only; do not ship the clips):
- SFU mocap subject 0015 (research-only licence): BasicKendo001, Kirikaeshi001, KendoKata001; 120 fps, 25 joints, no sword joint.
- CMU subject 02 trials 07-09 "swordplay" (free use), not Japanese style.
- Bandai Namco slash_normal 001/002 (CC BY-NC).
- Already in Avatar_game: UAL2 Sword_* (CC0, stylised), ACCAD guard_advance / retreat / sidestep (CC BY) for step timing.
- `kendo_measure.py` prints hand heights and stance widths from the SFU clips with `Avatar_game/tools/character/mocap/bvhlib.py`.

Rules to pose by (kendo kata manual, suburi guides, SFU measurements):
- Stance: upright spine, hips square, feet nearly parallel and pointing at the opponent, right foot forward, left heel
  slightly raised, weight centred. Ankle-to-ankle about 0.33 m for a 1.5 m head joint (our old guard was 0.56 m with the
  left toe out 38 degrees: about 1.7x too wide).
- Chudan (middle): left fist one fist in front of the navel, tip on the line to the opponent's throat or eyes.
  Jodan (high): overhead, 30-45 degrees back from vertical. Gedan (low): chudan with the tip at knee height.
  Hasso: left foot forward, sword upright by the right shoulder. Waki: right foot back, right hand over the right hip,
  blade hidden behind the body.
- Heights as a fraction of head-joint height: hips 0.57, left hand 0.62 and right hand 0.68 in stance, left hand 1.19 at
  the top of a big cut, 0.73-0.77 at the end of a head cut.
- The cut: never more than about 45 degrees past vertical behind the head, elbows do not open, the tip never drops down
  the back. Extension runs shoulders, elbows, wrists, then the squeeze of the grip; the left arm powers it and ends
  straight; the blade stays 5-10 degrees off the arm line. Tension lets go right after impact.
- Feet move first and slide; never lift and step, never cross.
- Timing of a full practice cut: up 0.33-0.41 s, down 0.39-0.49 s. Match cuts are more compact.
- What makes it look fake: arms-only chopping, huge wind-ups, tip below horizontal behind the head, opened elbows,
  crossed feet, stiff raised shoulders, a deep wide crouch.
