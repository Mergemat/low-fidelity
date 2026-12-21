# PitchPlease on moving and held notes

**The most useful difference for a singer was setting the scale.**
On 881 written notes, giving all three tuners C major raised PitchPlease
from 65.15% to 83.31% within 15 cents of the score. The difference
between products was under one percentage point in either setting.

The new 0 ms chromatic correction recovered more brief overshoots.
It retained zero fixed delay and reached new notes as quickly as the
[previous build](hard-tuning.md) on the step test. Classic reached
those steps earlier. We also measured more abrupt pitch movements
on real singing than in the previous build. This is a candidate for
fast hard tuning. The default remains 32 ms.

## Where the errors start

On the same 881 scale notes, sending the written MIDI notes to the
kernel recovered 879 within 15 cents. This is a diagnostic with the
answer supplied. It measures the potential of the audio path with
correct targeting. It does not represent automatic performance.
Of the 147 C-major misses, 113 were closer to a different allowed
note in the dry recording. Providing the score recovered 146 misses.

For a separate calibration test on the packaged VST3, we used the
first three measurable written notes of each take to estimate its
median signed offset. We adjusted Reference and compensated with
an opposite Shift, then scored the remaining 722 notes. This is an
exploratory test on recordings already examined. It assumes a known
opening and a stable global tuning offset.

| 0 ms | Original within 15 cents | Calibrated | Over 50 cents before / after | Gained / lost |
| --- | ---: | ---: | ---: | ---: |
| Chromatic | 473 | 557 | 194 / 102 | 169 / 85 |
| C major | 609 | 656 | 93 / 42 | 86 / 39 |

The calibration is optional. Keep normal settings for a singer whose
offset varies across the take. No pitch labels enter ordinary plugin
processing. See the [calibration instructions](README.md#input-calibration).

## What to measure first

| Decision | Primary measurement | What can go wrong |
| --- | --- | --- |
| Can the singer monitor through it? | Fixed delay in samples, envelope lag, attack settling and legato step response | A zero-delay plugin can take time to identify a pitch |
| Does it land on the right note? | Share within 15 cents of the target, centre error and its 90th percentile | A nearby chromatic key can be wrong for the score |
| Does it damage good notes? | Notes displaced beyond 50 cents, lost estimates and jumps inside notes | A pitch meter can also jump octaves on a rough voice |
| Does it preserve the voice? | Matched listening, vibrato depth, upper partials, sibilants and clicks | A steady sine tone cannot reveal artifacts on a consonant |
| Can it run reliably? | Mean callback time, p99.9 as a share of the block and late finishes | Continuous rendering and real-time scheduling give different results |

These measurements are complementary. We use 15 cents as a repeatable
test criterion. Audibility depends on context. For the rationale and
listening research see the [earlier evaluation](results.md).

## The change

For automatic chromatic correction below 5 ms, with Tolerance below
one cent and Vibrato below 1%, PitchPlease keeps the instantaneous
attack. During the first 85 ms of a note or a large pitch movement,
the refined estimate contributes 40% of the decision alongside the
10 ms average. When both indicate a crossing, the tuner can change
keys immediately. A steadier vowel accumulates evidence for holding
the key. If the pitch is already returning during a shallow crossing,
it can wait 28 ms instead of 11 ms. The bend still tracks fine pitch.
Edited scales, MIDI targets and the 20 and 32 ms modes retain their
previous control paths.

The optional [MUD 0.3.5 patch](optimized/mud-0.3.5.patch) now checks
whether the closest note is enabled before searching other octaves.
It also uses the existing mirrored pitch history for the fractional
period estimate. The [build script](../../scripts/package-pitch.sh)
applies the patch to an isolated copy.

## Independent scales

These recordings were kept out of the tuning experiments. We selected
the vowel A scales shared by [VocalSet](https://zenodo.org/records/1193957)
and [Annotated VocalSet](https://zenodo.org/records/7061507). Before
measuring pitch, we excluded three m9 takes whose annotation times were
twice the audio duration. The remaining 53 recordings from 19 singers
contained 901 notes. The [test](scales.py) used the middle half of each
of the 881 notes long enough for five observations. No notes were lost.
Each note counts once. A chromatic tuner cannot know the written score.

| Setting, 0 ms Retune | Within 15 cents | Median absolute error | p90 | Over 50 cents | Newly displaced |
| --- | ---: | ---: | ---: | ---: | ---: |
| Dry | 246 (27.92%) | 28.70 | 80.19 | 252 | — |
| Previous, chromatic | 571 (64.81%) | 1.93 | 99.87 | 242 | 17 |
| PitchPlease, chromatic | 574 (65.15%) | 1.93 | 99.84 | 243 | 19 |
| Classic Low Latency, chromatic | 568 (64.47%) | 1.82 | 99.90 | 256 | 15 |
| Modern Live, chromatic | 567 (64.36%) | 2.30 | 99.76 | 254 | 11 |
| PitchPlease, C major | 734 (83.31%) | 0.46 | 95.39 | 123 | 6 |
| Classic Low Latency, C major | 729 (82.75%) | 0.52 | 93.27 | 125 | 7 |
| Modern Live, C major | 732 (83.09%) | 0.62 | 92.04 | 121 | 3 |

An initially good note is displaced when its absolute centre error
moves from below 50 cents to above 50. Supplying the key recovered
160 more notes within 15 cents for PitchPlease. The previous build
had the same C major results. The second run used the same takes.

In chromatic mode, PitchPlease led Classic by 12 notes on vibrato
and trailed by three on belt and three on straight tone. The apparent
overall lead is inconclusive. With equal weight per singer, the
95% paired bootstrap interval for the difference versus Classic was
−1.61 to +2.53 percentage points. Versus Modern it was −1.03 to +2.15.
Both intervals also included zero for C major. The sample covers a
single vowel and a narrow repertoire.

## Brief turns and real steps

The [paired test](steps.py) specifies a short excursion beyond the
midpoint, then a genuine one-semitone step. Each of 72 cases contributes
16 frames to each window. A musician could intend a different ornament.
The arrival clock starts at the beginning of a 15 ms slide and requires
four consecutive frames within 15 cents. The measurement uses a centred
pitch window and a 10 ms grid, so the timing is approximate.

| 0 ms chromatic | Within 15 cents on turns | Frames at least 50 cents off | Affected turns | Step arrival p50 / p90 |
| --- | ---: | ---: | ---: | ---: |
| Previous | 71.96% | 201 / 1,152 | 64 / 72 | 40 / 50 ms |
| PitchPlease | 85.85% | 123 / 1,152 | 32 / 72 | 40 / 50 ms |
| Classic Low Latency | 74.65% | 241 / 1,152 | 72 / 72 | 20 / 30 ms |

All three reached every sustained step in the window starting
100 ms after onset. On the separate 36-note synthetic melody,
PitchPlease reached 99.72% within 50 cents and Classic reached
91.67% with the same warm-up. This is a development test.

## Recorded singing used during development

The [MIR-1K](https://zenodo.org/records/3532216) test moves steady
passages 30.11 cents in each direction. It uses the 506-file panel
from [the previous evaluation](hard-tuning.md). It measures return to
a known target. Neighbouring frames overlap. Missing results count
against accuracy. The earlier comparison renders were reused.

| 0 ms chromatic | Within 15 cents | Median / p90 absolute cents | Over 50 cents | Missing |
| --- | ---: | ---: | ---: | ---: |
| Previous | 10,703 / 10,770 (99.38%) | 0.50 / 2.27 | 15 | 2 |
| PitchPlease | 10,707 / 10,770 (99.42%) | 0.50 / 2.24 | 15 | 2 |
| Classic Low Latency | 10,446 / 10,770 (96.99%) | 0.35 / 2.82 | 8 | 0 |

The four additional hits do not establish an improvement by singer.
Giving each of 18 singers equal weight, the change was −0.01 percentage
points (95% paired bootstrap −0.15 to +0.13). Versus Classic it was
+2.49 points (+1.34 to +3.66). These intervals do not account for
algorithm selection. At 20 ms all 10,770 estimates matched the previous
build, including missing values, giving [97.28% within 15 cents](recovery.md).

The [vocadito](https://zenodo.org/records/5578807) test uses unshifted
singing. The two transcribers agree on a rounded key. That is a proxy
for the intended note. The dry input and six renders at 0 and 20 ms share
31,570 usable frames in this comparison. Changing which renders enter
the intersection can change counts slightly between reports.

| 0 ms, 1,259 note interiors | Within 15 cents | Median / p90 absolute cents | Over 50 | Displaced | Lost frames | Abrupt jumps |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Previous | 81.33% | 1.41 / 51.92 | 127 | 41 | 29 | 689 |
| PitchPlease | 82.45% | 1.35 / 53.88 | 132 | 38 | 27 | 931 |
| Classic Low Latency | 80.38% | 0.95 / 51.41 | 128 | 18 | 9 | 1,182 |

Jumps count changes over 50 cents across 30,255 adjacent 10 ms frame
pairs inside notes. They are listening cues. They can also be caused
by the performance or pitch measurement. Two octave flags in the
previous version retained their dominant harmonic pattern and did
not sound like clear octave drops. Both stayed in the scores.

At 20 ms, PitchPlease and the previous build both reached 70.53%
within 15 cents with 4.11 cents median centre error. Classic reached
63.22% and 8.52 cents. The response times differ substantially at
the same knob value. See the [matched-response check](recovery.md#does-the-choice-of-retune-setting-change-the-result).

## Monitoring delay and response

The installed AutoTune Advanced 1.0.0.725 was tested in Classic Low
Latency and Modern Live. [Antares](https://help.antarestech.com/hc/en-us/articles/53453475818004-AutoTune-Advanced-FAQ)
lists Low Latency as the configuration for Classic. Modern also has a
separate Low Latency setting. That setting measured 112 samples in the
[earlier comparison](results.md). PitchPlease used Auto range and
AutoTune used Alto/Tenor. The [JUCE host](host_bench.py) ran stereo
VST3 at 48 kHz and 64 samples on an Apple M5 Pro. An impulse confirmed
each plugin's reported delay.

| 0 ms Retune | Fixed delay | Envelope lag | 24 attacks | 96 attacks | Settled on second panel |
| --- | ---: | ---: | ---: | ---: | ---: |
| PitchPlease | 0 samples | 1.81 ms | 9.68 ms | 12.54 ms | 96 |
| Classic Low Latency | 37 samples | 3.37 ms | 16.14 ms | 17.92 ms | 84 |
| Modern Live | 37 samples | 2.80 ms | 11.53 ms | 16.30 ms | 96 |

Envelope lag includes fixed delay. Attack figures exclude fixed delay
and measure the median time until the start of 30 ms within 10 cents.
Unsettled notes count as infinite. Classic missed 12 low E2 attacks.
The [previous range check](results.md) recovered those with Baritone/Bass
at 20 ms. At the same displayed 20 ms, the median on 96 attacks was
18.21 ms for PitchPlease, 49.01 ms for Classic and 66.17 ms for Modern.
The measurements do not include hardware round-trip delay.

## Processing cost

Each callback has a 1,333.33 µs deadline. The stricter engineering target
reserves 5% of it, 66.67 µs, at the 99.9th percentile. Times include
scheduler effects. Other processes were active on the machine, including
two CPU-intensive background build processes. These runs are useful for
local comparisons. They do not establish minimum or worst-case system
requirements.

### Continuous rendering

Medians across six 30,000-callback runs per setting, alternating product
order. No deadline misses. The new build missed the 5% target at both
settings. The change in average cost versus the previous build was
small in the packaged VST3.

| Product | Retune | Mean | p99 | p99.9 | p99.9 share |
| --- | ---: | ---: | ---: | ---: | ---: |
| PitchPlease | 0 ms | 15.70 µs | 33.35 µs | 86.25 µs | 6.47% |
| Previous | 0 ms | 15.81 µs | 33.27 µs | 87.40 µs | 6.55% |
| Classic | 0 ms | 33.97 µs | 136.15 µs | 182.85 µs | 13.71% |
| Modern Live | 0 ms | 51.15 µs | 152.54 µs | 208.54 µs | 15.64% |
| PitchPlease | 20 ms | 15.70 µs | 29.85 µs | 85.29 µs | 6.40% |
| Previous | 20 ms | 15.98 µs | 35.83 µs | 89.44 µs | 6.71% |
| Classic | 20 ms | 33.88 µs | 137.15 µs | 189.48 µs | 14.21% |
| Modern Live | 20 ms | 50.53 µs | 155.27 µs | 211.23 µs | 15.84% |

### Paced playback

The host also requests periodic real-time scheduling and processes one
block every 1.33 ms. Call times cover the plugin. Deadlines include
wake-up and the output copy. No audio device or DAW was connected.

At 0 ms, all 90,000 callbacks finished before the deadline. The median of three runs was 45.97 µs mean and 62.12 µs p99.9 (4.66%). Eight calls exceeded 5%. The 20 ms and paced reference comparisons were interrupted before timing results were collected.

## Listening and timbre

The local listening pack contains three six-second excerpts from
[vocadito v3](https://zenodo.org/records/5578807) at −20 LUFS. It
randomizes the previous and current builds separately for each voice.
Listen near four seconds on take 3 for the transition into the last
vowel. Take 6 has a short note near three seconds where the centre
moved farther from the annotation. Take 25 includes more measured
steps on a sustained vowel. I heard small differences in how sharply
the notes changed, especially at the end of take 3, and no consistent
preference across the three. This was an audition of selected
examples. A blinded listener panel has not rated the results.

On the 48 kHz synthetic checks, the sibilant correlation was 0.9993
and the level ratio was 0.9891. At 20 ms, nine vibrato tests preserved
93–97% of input depth with no target flips. At 32 ms the range was
98–100%. The 0 ms chromatic click scan flagged no isolated edges in
19 other VocalSet recordings. On six steady harmonic tones at 0 ms,
the worst partial level error was 0.093 dB for PitchPlease, 0.035 dB
for Classic and 6.394 dB for Modern Live. This test measures changes
in partial levels and cannot establish a preference for vocal colour.

## Build and reproduction

The [verification guide](README.md) lists the commands, inputs and
assumptions. All 66 MUD checks passed. The stock and optimized kernels
gave bit-identical audio and taps over 3,828,236 frames. Both the VST3
and AU passed validation on arm64 and on x86_64 through Rosetta.
The VST3, AU and standalone app passed strict local signature checks.
This universal macOS archive retains version 0.1.2. It is ad hoc signed,
unnotarized and local. Identify it by SHA-256
`bdb9f74c46495f2241797cf8b7fb975e50ce1d773f88060365d88683e0a81476`.
