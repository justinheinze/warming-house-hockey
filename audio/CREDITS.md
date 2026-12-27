# Audio Credits & Sources

All outdoor pond hockey Foley, ice, snow, wood, skate, crowd, wind, and horn recordings in `audio/` are sourced from **CC0 1.0 Universal (Public Domain Dedication)** field recordings, trimmed, onset-aligned, and mastered at 44.1 kHz PCM WAV. Clubhouse soundtrack tracks and stadium hockey organ fanfares are royalty-free **Creative Commons Attribution** works credited below.

## Clubhouse Soundtrack (CC BY 4.0)

All tracks in `audio/music/` (and the seamless menu groove loop `audio/organ.wav`) are by **Kevin MacLeod** ([incompetech.com](https://incompetech.com/)), licensed under [Creative Commons: By Attribution 4.0](https://creativecommons.org/licenses/by/4.0/), loudness-normalized to −14 LUFS at 44.1 kHz stereo:

| Game File | Track Title | Composer | License |
| --- | --- | --- | --- |
| `audio/music/cool_rock.mp3` | *Cool Rock* | Kevin MacLeod (`incompetech.com`) | CC BY 4.0 |
| `audio/music/hustle.mp3`, `audio/organ.wav` | *Hustle* | Kevin MacLeod (`incompetech.com`) | CC BY 4.0 |
| `audio/music/hotrock.mp3` | *Hotrock* | Kevin MacLeod (`incompetech.com`) | CC BY 4.0 |
| `audio/music/delay_rock.mp3` | *Delay Rock* | Kevin MacLeod (`incompetech.com`) | CC BY 4.0 |
| `audio/music/octoblues.mp3` | *OctoBlues* | Kevin MacLeod (`incompetech.com`) | CC BY 4.0 |

## Stadium Hockey Organ Fanfares (CC BY 3.0)

| Game Sounds | Source Recording | Creator | Freesound ID | License |
| --- | --- | --- | --- | --- |
| `organ_sting_1` | *Hockey fanfare 2e.wav* (F-major drawbar arena organ excerpt) | `jobro` | [156516](https://freesound.org/s/156516/) | CC BY 3.0 |
| `organ_sting_2` | *Hockey fanfare 2d.wav* (G-major arena organ excerpt) | `jobro` | [156517](https://freesound.org/s/156517/) | CC BY 3.0 |

## CC0 Field Recordings (Freesound)

| Game Sounds | Source Recording | Creator | Freesound ID | License |
| --- | --- | --- | --- | --- |
| `slap_1..4`, `wrist_1..4`, `pass_1..4`, `catch_1..4`, `saucer_1..2`, `bounce_1..3`, `block_1`, `cannon` (crack layer) | *ice hockey outside field recording with zoom h2n* | Freesound user `2061858` | [422610](https://freesound.org/s/422610/) | CC0 1.0 |
| `stick_clack_1..3`, `tick` (stick layer) | *Hockey_ball_hit_with_hockey_stick_1* | TheGreenEyedGhost | [707784](https://freesound.org/s/707784/) | CC0 1.0 |
| `stick_clack_1..3` (wood shaft layer) | *Wood Hitting wood.wav* | Freesound user `3443504` | [319213](https://freesound.org/s/319213/) | CC0 1.0 |
| `wood_1..4`, `tick` (wooden click layer) | *Impact: Wood 1 - Small Box* | Freesound user `3248005` | [475193](https://freesound.org/s/475193/) | CC0 1.0 |
| `goal_box_1..2` (goal pocket rattle) | *hitting wood box from inside.wav* | Freesound user `10247258` | [541543](https://freesound.org/s/541543/) | CC0 1.0 |
| `bank_1`, `boom_1`, `cannon` (sub layer) | *snow block put down crunch or hit* | kyles | [450848](https://freesound.org/s/450848/) | CC0 1.0 |
| `bank_2..3`, `boom_2` (snow layer) | *Walking in hard snow (crunching).WAV* | Freesound user `7414526` | [639269](https://freesound.org/s/639269/) | CC0 1.0 |
| `bump_1`, `boom_1` (body impact) | *hockey outdoor player checked into boards +stick fall.flac* | kyles | [450716](https://freesound.org/s/450716/) | CC0 1.0 |
| `stop_2..3`, `block_2`, `bump_2`, `boom_2` | *skate fx.mp3* | Freesound user `2490377` | [249833](https://freesound.org/s/249833/) | CC0 1.0 |
| `stride_1..4`, `stop_1` | *Skates on Ice.wav* | Freesound user `12589944` | [593623](https://freesound.org/s/593623/) | CC0 1.0 |
| `edge`, `puck_slide` | *Skating.wav* | Freesound user `7020229` | [379329](https://freesound.org/s/379329/) | CC0 1.0 |
| `wind`, `power` & `cannon` (air shimmer) | *Howling Wind Ambience* | DBlover | [405601](https://freesound.org/s/405601/) | CC0 1.0 |
| `ice_1..2` (singing lake ice) | *Iron Lake Ice Echoes - Short Clip* | Freesound user `10252694` | [716136](https://freesound.org/s/716136/) | CC0 1.0 |
| `ship` (Duluth freighter horn) | *Long Distant Foghorn.aiff* | Danjocross | [507471](https://freesound.org/s/507471/) | CC0 1.0 |
| `horn` (outdoor goal horn) | *Loud boat horn* | SamsterBirdies | [437687](https://freesound.org/s/437687/) | CC0 1.0 |
| `buzzer` (end-of-regulation arena horn) | *Hockey arena goal horn with crowd applause* | SEF7 | [702099](https://freesound.org/s/702099/) | CC0 1.0 |
| `crowd_1`, `gasp_1` | *Crowd reaction at ice hockey match* | icmusic | [268932](https://freesound.org/s/268932/) | CC0 1.0 |
| `crowd_2`, `gasp_2` | *131102 ice hockey game, kids house league...* | TRP | [717438](https://freesound.org/s/717438/) | CC0 1.0 |

## Studio-Rendered Broadcast & UI Cues

Short musical broadcast cues are rendered at 44.1 kHz 16-bit PCM WAV via `audio/build_cues.swift` (macOS CoreAudio `AVAudioUnitSampler`) and mastered with `ffmpeg`, layering CC0 field recordings where appropriate:

- `tick.wav` (damped organic wooden hockey-stick UI click sculpted from CC0 `wood_1` + `stick_clack_1`)
- `chime.wav` (studio vibraphone & celesta drill rep-complete chime)
- `countdown.wav` (broadcast marimba & woodblock final-10-second clock pip)
- `power.wav` (stadium brass section, timpani & crash cymbal Arcade special activation layered with CC0 `wind`)
- `gasp_1.wav`, `gasp_2.wav` (near-miss reactions sculpted from CC0 `crowd_1` & `crowd_2`)
- `cannon.wav` (layered from CC0 `slap_1`, pitched `boom_1`, `wind` air rip + timpani sub-impact)

## Announcers

- The lines spoken by the two announcers (`audio/announcer/*.mp3`) were written for this game (`audio/announcer/manifest.json`) and rendered with [ElevenLabs](https://elevenlabs.io) text-to-speech by `tools/generate_announcer.py`.
