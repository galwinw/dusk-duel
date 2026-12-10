# Audio assets

Every file in `assets/audio/` is made by `tools/audio/synth.py` in this repository (numpy + scipy synthesis,
seeded). Source: none; author: this project; licence: ours; edits: none. No recording and no third-party sample is
used. Regenerate with `python tools/audio/synth.py`, measure with `python tools/audio/check.py`.
44.1 kHz, 16 bit PCM. `manifest.json` beside the files lists each one with its length.

| File(s) | Variants | Seconds | Channels | What it is |
|---|---|---|---|---|
| `clash_01..07.wav` | 7 | 0.68 to 0.86 | mono | steel on steel: click, two blades ringing, thunk |
| `clash_heavy_01..03.wav` | 3 | 1.03 to 1.14 | mono | ward broken: ring plus a low thud |
| `clash_parry_01..04.wav` | 4 | 1.48 to 1.62 | mono | parry: higher, longer, cleaner ring |
| `cloth_01..05.wav` | 5 | 0.28 to 0.41 | mono | sleeve / cloak rustle |
| `far_bell_01..02.wav` | 2 | 10.05 to 10.05 | stereo | temple bell far off |
| `far_knock_01..03.wav` | 3 | 0.71 to 0.95 | stereo | wood knocked down in the town |
| `glass_01..03.wav` | 3 | 0.95 to 1.08 | stereo | the picture breaking: crack and a rain of chimes |
| `hit_cut_01..05.wav` | 5 | 0.40 to 0.47 | mono | wounding cut: cloth rip, dry low thud, blade leaving |
| `hit_heavy_01..03.wav` | 3 | 1.47 to 1.49 | mono | heavy cut: crack, long rip, thud, sub drop |
| `hit_touch_01..04.wav` | 4 | 0.18 to 0.20 | mono | light touch: cloth slap, small thud |
| `loop_ambience.wav` | 1 | 48.00 | stereo | rooftop at dusk: wind and gusts, town murmur, insects (loop) |
| `loop_fire.wav` | 1 | 6.00 | mono | burning hem: roar, hiss, crackles (loop) |
| `loop_music.wav` | 1 | 64.00 | stereo | the bed: low drone, breath, four plucked phrases (loop) |
| `round_intro.wav` | 1 | 1.02 | stereo | two clacks of wood (the call to the round) |
| `round_resume.wav` | 1 | 0.55 | stereo | one clack (play resumes after a wound) |
| `round_start.wav` | 1 | 2.35 | stereo | drum stroke with a clack (begin) |
| `scrape_01..04.wav` | 4 | 0.54 to 0.59 | mono | blade sliding on blade (bind, beaten aside) |
| `step_01..07.wav` | 7 | 0.14 to 0.16 | mono | soft sole on stone tile |
| `sting_defeat.wav` | 1 | 6.67 | stereo | four slow notes down, low D, dark held tone |
| `sting_round_lost.wav` | 1 | 2.75 | stereo | falling notes onto a low D, dull drum |
| `sting_round_won.wav` | 1 | 2.39 | stereo | three plucked notes rising, soft drum |
| `sting_victory.wav` | 1 | 6.01 | stereo | rising five-note line, held D and A, two drums |
| `ui_confirm.wav` | 1 | 0.58 | mono | two plucked notes up |
| `ui_pause.wav` | 1 | 0.46 | mono | two plucked notes down |
| `ui_tick.wav` | 1 | 0.09 | mono | short wooden tick |
| `whoosh_heavy_01..04.wav` | 4 | 0.47 to 0.53 | mono | blade through air, big cut, low body |
| `whoosh_light_01..05.wav` | 5 | 0.20 to 0.26 | mono | blade through air, quick cut |
| `whoosh_medium_01..05.wav` | 5 | 0.32 to 0.34 | mono | blade through air, full cut |

Melodic material (stingers, `ui_confirm`, `ui_pause`, `loop_music`) is composed for this game on a five-note
scale on D (D Eb G A Bb); it quotes nothing.
