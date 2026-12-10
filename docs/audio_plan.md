# Audio plan (built 2026-12-02; not yet heard by anyone)

Goal: sparse and physical. Wind, cloth, steel. Long quiet, then one loud thing. The place is the terrace
above the town at dusk (`world/dusk_town.gd`), not the meadow this plan was first written for.

State: every sound below exists, is wired and is traced. Files are measured (`tools/audio/check.py`), triggers
are counted in scripted fights (`tools/audio/trace_report.py`). **Nobody has listened to any of it.** The mix,
the character of each sound and the music are unverified by ear; see "Listening script" at the end.

## How it is made

All sound is synthesised by `tools/audio/synth.py` (numpy + scipy, seeded, about 25 s to run). No recordings,
no third-party samples. 77 files, 28 events, 44.1 kHz 16 bit, 31 MB, in `assets/audio/` (list: `docs/audio_assets.md`).

    PY=/c/Users/galwi/Projects/_tools/hunyuan3d/.venv/Scripts/python.exe
    $PY tools/audio/synth.py            # all files (or: synth.py clash hit  for some groups)
    $PY tools/audio/check.py            # the table, PASS / FAIL per file and per event
    "$G" --headless --path . --import   # after changing files

| Family | Recipe |
|---|---|
| Whoosh (light, medium, heavy) | noise through a band-pass whose centre rises to the swing's fastest point and falls again; a thinner band above it; heavy adds low body and an edge flutter |
| Steel (clash, parry, ward break) | contact click, two blades each ringing on free-bar modes (1, 2.76, 5.40, 8.93 ...) plus stray modes, every mode a slightly detuned pair so it beats; a second small contact a few hundredths later; a low thunk for the arms; short comb / all-pass reverb. Parry: higher, longer, almost no thunk. Ward break: lower, with a thud |
| Scrape | stick-slip grain (faster as the blades part) through five narrow rising resonances |
| Cuts (touch, cut, heavy) | cloth rip = band noise chopped into grains that come faster; a dry falling low thud; the heavy cut adds a crack and a sub that drops from about 75 to 31 Hz. No wet layer, on purpose |
| Glass | one crack, then about 130 tiny decaying chimes thinning out, stereo |
| Steps | low heel knock, sole slap, a few grains of grit, a softer toe |
| Drum, wood, bell | drum head whose pitch sags, with head modes; wood clack on four fast partials; bell with slowly beating low partials, low-passed for distance |
| Plucked notes | Karplus-Strong string with a tuned fractional delay; our own five-note scale on D (D Eb G A Bb) |
| Loops | periodic by construction: noise shaped in the frequency domain, envelopes that fit the loop a whole number of times, events wrapped round the end, reverb run twice. They carry a `smpl` chunk and are also set to loop in code |

## Where it hooks in (as built: nothing in `grid/` was edited)

`DuelFx` makes one `DuelAudio` (`audio/duel_audio.gd`) as its child and forwards its own effect calls; the lines
are marked `# AUDIO` in `fx/duel_fx.gd` (12 marked lines) and `fx/hem_fire.gd` (2 lines). Events of one tick are
collected and settled once in `DuelAudio.update()`, so a wound that draws a flare, sparks, a slash and a shatter
is one sound, started on the frame the picture changes.

| Moment | What DuelAudio hears | Sound |
|---|---|---|
| Block, clash | `DuelFx.sparks(at, amount)`; amount is `10 + loud * 16` in `_guarded()`, so `loud` is recovered | `clash`, level and pitch from `loud` |
| Parry | `flare(kind 1)` (the parry ring) in the same tick as the sparks | `clash_parry` |
| Ward broken (loud 1.3) | sparks with `loud >= 1.25` | `clash_heavy` |
| Beaten aside, thrust turned (loud <= 0.6) | sparks with `loud < 0.61` | `scrape` |
| Touch / cut / heavy cut | `flare(kind 2)`: its size is `0.7 + power * 0.7`, so `power` is recovered; `slash()` and `shatter()` confirm | `hit_touch` / `hit_cut` / `hit_heavy` + `glass` (with the screen break) |
| Swing | `DuelFx._trail()`: the point's speed crossing 12 m/s, sized by its peak (20 m/s medium, 30 heavy), re-armed after 0.08 s under 5 m/s | one `whoosh_*` per swing |
| Sword carried to another stance | point speed 4.5 to 12 m/s, at most every 0.6 s per fighter | `cloth` |
| Footsteps | `DuelSkin.stepped` (polled) and `DuelFx.dust()` (fast steps: louder, lower); at most one per 0.16 s per fighter | `step` |
| Burning hems | `HemFire.sound_at`, `intensity` | `loop_fire`, one 3D loop per hem |
| Round intro / begin / resume after a wound | polled from the match node: `_bout.phase` INTRO / FIGHT (from INTRO) / FIGHT (from BREAK) | `round_intro` / `round_start` / `round_resume` |
| Round won / lost, match won / lost | `_bout.phase` ROUND_END + `last_round`; MATCH_END + `winner`. The round that ends the match gets only the match stinger | `sting_round_won` / `_lost`, `sting_victory` / `sting_defeat` |
| Last cut (sudden death) | `_bout.sudden` | the drum again, quieter and tighter |
| Last five seconds of a round | `_bout.clock` | `ui_tick` each second |
| Title closed, pause on / off | `_title`, `_paused` on the match node | `ui_confirm`, `ui_pause` |

Not wired, because the effect calls do not carry them (each would need the gameplay-engineer or a poll of
`who[i]`): wind-up breath, feint (a whoosh cut short), dash, jump and landing, grip settling, the held note at
low posture. No line in `grid/` is required for anything above.

## Ambience: the terrace at dusk

- `loop_ambience` (48 s, stereo): wind with gusts (low body always there, the upper band opens only in gusts),
  three narrow whistles where the wind finds the roof's edge in the stronger gusts, the town far below as
  eleven narrow bands each pulsing at the rate of speech (a murmur, no words), a low valley hum, six crickets
  that sing in bouts and one thin trill. Starts at a random point, fades in over 2.5 s.
- Singles on timers (Ambience bus, flat): `far_bell` every 45 to 90 s (first after 20 to 45 s), `far_knock`
  every 14 to 40 s.
- Not done: the wind loop does not follow the shared wind function in `world/meadow.gd` (gusts are baked into
  the loop, so cloth and sound gusts do not coincide); no water; no positional sources in the town.

## Music

- `loop_music` (64 s, stereo), the owner's brief of 2026-12-02 (this replaces "no music during neutral"): a low
  D with its fifth, breathing; breath noise far back; four short plucked phrases with long gaps (at 5, 20, 36
  and 52 s); a far drum twice. Almost everything is under 300 Hz or sparse, so the fight keeps the middle.
  Comes in after 3.5 s. `--music=0` turns it off, `--music=0.5` halves it.
- Stingers as in the table above. All melodic material is our own.
- Not built: the single held note when a posture bar drops below a third.

## Mixing (as built)

- Buses, made in code if missing: `Master` (hard limiter, ceiling -1 dB) <- `Music` (-12 dB), `SFX` (-2 dB),
  `Ambience` (-8 dB). (The first plan's `World` / `Steel` / `Body` became these on the owner's brief.)
- Fight sounds are `AudioStreamPlayer3D` from a pool of 16 (listener = the camera; unit size 5 m, pan strength
  0.6 because the fighters stand either side of a close camera). UI, drum, stingers, glass, bell: flat, pool of 6.
- Never the same variant twice running; pitch varied by 3 to 10 % per family; variants of one event are matched
  in loudness by the synthesiser (spread under 2 dB, measured).
- Ducking: steel -4 dB / 0.25 s, parry -5, ward break -7, cut -8 / 0.5 s, heavy cut -14 / 0.9 s, round
  stingers -10 / 2 s, match stingers -18 / 5.5 s on `Music`, 40 % of that on `Ambience`; down in a tenth of a
  second, back up at 9 dB/s.
- Slow motion: 3D sounds, the fire and (half as much) the music are pitched down by the fight's time scale
  (`fight_dt / dt` passed to `DuelFx.update`, and `DuelFx.grade()`'s slow amount). Hit-stop does not pitch.
  **Not exercised**: nothing in the match slows time or calls `grade()` today.
- `--mute`, `--volume=0..1`, key M (mute), `-` / `=` (volume). Headless runs make no sound objects at all
  unless `AUDIO_LOG` is set; audio has its own random generator and writes no fight state (scripted results
  are identical with and without it).

## Verification without ears

1. `tools/audio/check.py`: format, length, peak, RMS, LUFS-like loudness, DC, clipped samples, spectral
   centroid, onset time, end level, loop seam and loop chunk, variant count and loudness spread, against the
   per-family bounds in the script. Current result: 77 files, 28 events, 0 failed.
2. Trace: `AUDIO_LOG=1 "$G" --headless --path . -- --auto --mode=2 --until=20 > log; $PY tools/audio/trace_report.py log`
   (also `--auto --bout`). One line per sound; the report gives count, rate, busiest second, shortest gap, and
   fails on spam or an `ERROR` line. Headless is a dry run (decisions and prints, nothing started); run it
   windowed with `--mute` to exercise real playback. `AUDIO_LOG=2` adds each swing's peak speed.
3. `--fxdemo=all` fires clash, heavy cut and glass at 1.8 s without the match code.

## Listening script (one minute, for the first human)

1. `play.bat`, do not touch anything for 15 s on the title: wind with gusts, a far murmur, crickets; the music
   enters after about 4 s. Is the wind a hiss or a wind? Is the low drone too much on your speakers? Any
   click every 48 s (ambience) or 64 s (music)?
2. Press a key: two plucked notes; then two wood clacks ("round"), then a drum ("begin"). Is the drum too loud?
3. Swing without hitting (drag with the left button): one whoosh per cut, none while only changing stance
   (stance changes should be a faint cloth rustle).
4. Let the rival hit your ward, and hit theirs: a bright ring with a thunk, different each time, not harsh,
   not a "ping" from a synthesiser. A parry rings longer and higher.
5. Take a cut and give one: rip and dull thud, the music dips. A heavy cut: crack, sub drop, glass.
6. Walk and dash: quiet steps, louder on a dash. Stand next to the burning cloak: a soft crackle.
7. Lose or win a round and the match: the stingers; they should not sound like any tune you know.
8. Press M (silence), M again, `-` a few times.

What is most likely wrong, in order: steel that sounds synthetic or too bell-like; whooshes too hissy; the
drone or the heavy cut's sub too strong on headphones and absent on a laptop; cloth rustles too frequent;
round clacks too quiet; music too present for a "sparse" fight.
