# PitchPlease pitch recovery

This report covers the build before the [hard tuning update](hard-tuning.md).
The 0 ms results below serve as its baseline.

The revised build recovered **97.28%** of deliberately shifted steady
pitches within 15 cents on 506 previously unused recordings. It passed
the 97% accuracy target and failed the separate requirement for zero
errors above 50 cents and zero missing estimates. Classic Low Latency at 20 ms
did better on those rare failures. At [similar measured response
times](#does-the-choice-of-retune-setting-change-the-result), the
two products were close on recovery.

This is a local macOS candidate. The [previous optimized build](results.md)
already shared the stereo detector. Both packages have version 0.1.2.
The new universal archive has SHA-256
`609621f558ff846289ddcb4790f78440fb07186158ef61625ce85499bae518aa`.
See the [verification guide](README.md) for the compiler patch, tests,
plugin settings and data requirements.

## Where it helps

A slide can end a third of a semitone from a key. Once voicing is
continuous and the instantaneous pitch and 10 ms average agree, the
processor can confirm the new key in 13 ms. It eases off when the
centre of successive vibrato cycles moves or when the first cycle
conflicts with the current pitch near a note boundary. The new behavior
is strongest at 20 ms Retune in automatic chromatic mode. It fades out
by 32 ms, the factory default, and at the hard setting. The change
leaves manual scale edits, MIDI and settings of at least one cent of
Tolerance out of this adjustment.

The 24 synthetic reversals at a note boundary reached and stayed
within 15 cents in 7.38 ms at the median and 15.06 ms in the worst
case, down from 13.58 and 42.56 ms. Sudden stops after vibrato are
harder. In 108 cases, peak error 15 to 100 ms after the stop had a
median of 50.20 cents and reached 81.77 cents. Sustained vibrato at
20 ms retained 93–98% of the original depth without key flips in the
measured windows at 44.1, 48 and 96 kHz. The worst centre error was
3.14 cents. The 36-note melody had zero within-note key changes at
20 ms and a median contour change of 5.80 cents.

## Shifted recordings

The [test](detune.py) selected steady passages from [MIR-1K](https://zenodo.org/records/3532216)
using the original audio and labels. It shifted 5,385 eligible positions
30.11 cents in each direction by changing playback speed. These are
correlated observations. The 506 clips cover 18 singers and 107
singer–song pairs. The clips were excluded from development, although
singers and songs recur. No settings changed after this test.

All products ran chromatic correction at 20 ms Retune and 48 kHz with
64-frame stereo blocks. PitchPlease used Auto range. AutoTune Advanced
1.0.0.725 used Classic, Low Latency, Alto/Tenor. The reference was
checked through its exposed controls. The same knob value gives
different response curves.

| Product | Within 15 cents | Equal weight per singer | Above 50 cents | Missing |
| --- | ---: | ---: | ---: | ---: |
| Revised | 10,477 / 10,770 (97.28%) | 96.69% | 6 | 2 |
| Previous | 10,323 / 10,770 (95.85%) | 95.27% | 8 | 2 |
| Classic Low Latency | 10,063 / 10,770 (93.44%) | 92.98% | 0 | 0 |

With each singer weighted equally, the improvement was 1.42 percentage
points over the previous build (95% paired bootstrap interval +1.05 to
+1.79) and 3.71 over Classic (+2.29 to +5.05). The revised build's
90th percentile error was 4.82 cents flat and 5.21 cents sharp, compared
with 12.36 and 13.45 cents for Classic. Missing estimates count as misses.
The pooled 97% target would fail under equal singer weighting.

Five of the six large errors were on the flat shift. Two adjacent
observations on khair_3_03 at 2.22 and 2.24 s measured 66.5 and 61.0
cents flat. A separate shorter render reproduced the downward pull on
the vowel. The two missing estimates involved abjones_4_05 and leon_9_02.
One returned a pitch in a shorter render. Praat can change its result
with the surrounding audio, and rendering a shorter segment changes the
plugin history too. All original failures are included. Missing pitch
estimates alone do not establish an audio dropout.

### Development history

| Clips | Previous within 15 cents | Revised within 15 cents | Revised above 50 cents |
| --- | ---: | ---: | ---: |
| 19 | 510 / 538 | 523 / 538 (97.21%) | 0 |
| 90 | 1,878 / 1,956 | 1,898 / 1,956 (97.03%) | 0 |
| 76 | 2,027 / 2,094 | 2,053 / 2,094 (98.04%) | 0 |
| 110 | 2,436 / 2,542 | 2,477 / 2,542 (97.44%) | 0 |
| 180 | 3,815 / 3,978 | 3,872 / 3,978 (97.34%) | 4 |

The first revision raised large errors from seven to twelve on the
180 clips. Easing off when the first cycle conflicts with recent pitch
reduced that count to four. It introduced one new miss relative to the
previous build on davidson_5_09 at 4.78 s. The 180 recordings therefore
became development data. No missing estimates occurred on these five sets.

## Real performances and listening

The unshifted [vocadito v3](https://zenodo.org/records/5578807) check
used 1,259 intervals in 40 takes by 29 singers. Both human transcriptions
had to agree on a key, which is a proxy for intent. A displaced note
started within half a semitone of that key and ended farther away after
processing. Missing values here count individual 10 ms frames.

| At 20 ms | Median centre error | p90 | Within 15 cents | Displaced notes | Missing frames |
| --- | ---: | ---: | ---: | ---: | ---: |
| Revised | 4.11 cents | 52.42 | 70.61% | 30 | 26 |
| Previous | 4.49 cents | 51.94 | 68.78% | 28 | 24 |
| Classic Low Latency | 8.52 cents | 51.86 | 63.30% | 28 | 4 |

The revised median improved for 24 of 29 singers versus the previous
build. The p90 and displacement counts worsened. At 0 ms PitchPlease
displaced 46 notes and Classic displaced 17. The two PitchPlease builds
gave identical samples at 0 and 32 ms on three additional excerpt renders.

In randomized, level-matched pairs I heard a similar rise and oscillation
on the long Spanish vowel in both builds. The quiet English phrase had
similar air around the words. I heard a small difference in the repeated
Mandarin syllables against Classic and no clear overall preference.
Those observations come from one informal listen. The local listening
pack compares the previous and revised builds with a dry reference at
−20 LUFS. It includes no commercial plugin renders.

## Response and processing time

The native JUCE host measured the packaged VST3s on an Apple M5 Pro.
An impulse verified the delay reported to the host. Envelope lag includes
that delay. Settling starts at the onset after delay compensation and
requires 30 ms within ten cents. These tests exclude interface I/O.

| Configuration | Fixed samples | Median envelope lag | Median settling, 24 tones | Median settling, 96 tones |
| --- | ---: | ---: | ---: | ---: |
| Revised | 0 | 1.87 ms | 14.40 ms | 18.21 ms |
| Previous | 0 | 1.85 ms | 14.47 ms | 18.21 ms |
| Classic Low Latency | 37 | 3.26 ms | 45.83 ms | 49.01 ms |
| Modern Live | 37 | 2.60 ms | 62.39 ms | 66.17 ms |

Classic settled on 84 of 96 tones with Alto/Tenor. The 12 failures
were at 82.41 Hz and counted as infinite. An [earlier range check](results.md)
recovered all 12 with Baritone/Bass. PitchPlease and Modern Live
settled on every tone. PitchPlease's 90th percentile settling time on
the 96 tones improved from 53.83 to 46.75 ms.

The callback results are medians of six continuous runs, alternating
order, with 30,000 calls per product per run. A 64-frame block at
48 kHz lasts 1,333.33 µs. Wall-clock times include scheduling effects.
The reference plugins had zero misses in the [previous comparison](results.md),
so the misses here cannot establish a persistent difference in reliability.

| Product | Mean | p99 | p99.9 | Share at p99.9 | Missed deadlines |
| --- | ---: | ---: | ---: | ---: | ---: |
| Revised | 16.01 µs | 39.27 µs | 85.77 µs | 6.43% | 0 / 180,000 |
| Previous | 15.59 µs | 36.67 µs | 82.40 µs | 6.18% | 0 / 180,000 |
| Classic Low Latency | 37.36 µs | 156.73 µs | 215.44 µs | 16.16% | 1 / 180,000 |
| Modern Live | 59.72 µs | 186.79 µs | 254.65 µs | 19.10% | 8 / 180,000 |

The revised build used slightly more time than the previous build in
this run. The 5% target for the 99.9th percentile is still open for
continuous rendering. The timing test excludes the editor, audio
interface and other effects.

For simulated monitoring, PitchPlease ran on a macOS real-time thread
with a new block due every 1.33 ms. There were **zero deadline misses
in 90,000 calls**. The three p99.9 values were 62.54, 57.83 and 68.92 µs.
The median was 4.69% of a block, passing the 5% target. The third run
exceeded it. In total 35 calls exceeded 5%. The latest finish, including
wake-up and output copy, came 512 µs after the scheduled start.

## Does the choice of Retune setting change the result?

On the 96 attacks, Classic at 0 ms settled in 17.92 ms at the median,
close to PitchPlease at 20 ms (18.21 ms). On the 24 attacks those times
were 16.14 and 14.40 ms. Classic still missed the same 12 low tones
with Alto/Tenor. Similar medians do not establish equivalent behavior.

Repeating both directions on the same 506 clips gave these results.
The 20 ms PitchPlease run reproduced the original counts.

| Configuration | Within 15 cents | Equal weight per singer | Median error | Above 50 cents | Missing |
| --- | ---: | ---: | ---: | ---: | ---: |
| PitchPlease 20 ms | 97.28% | 96.69% | 1.34 cents | 6 | 2 |
| Classic Low Latency 0 ms | 96.99% | 96.82% | 0.35 cents | 8 | 0 |
| PitchPlease 0 ms | 98.80% | 98.79% | 0.51 cents | 39 | 2 |

The 20 ms PitchPlease advantage over Classic at 20 ms did not carry
over to this speed comparison. The equal-singer difference was −0.12
percentage points (95% paired bootstrap −1.59 to +1.18) against Classic
at 0 ms. With both at 0 ms, PitchPlease led by 1.97 points (+0.76 to
+3.24) but had 31 more errors above 50 cents. The response comparison
was exploratory and used the same recordings, with no new tuning.

On the [36-note melody](melody.py), each VST3 got the same warm-up
before the sung line. The source regression test above starts cold.
The table scores the central 300 ms of each note. Centre error uses
the absolute mean error of each note. Contour change measures the
difference from the input after removing the average correction
within each note. Both columns report medians.

| Product | Retune | Within 50 cents | Centre error | Contour change |
| --- | ---: | ---: | ---: | ---: |
| PitchPlease | 20 ms | 99.72% | 0.97 cents | 6.10 cents |
| Classic Low Latency | 20 ms | 93.06% | 2.61 cents | 8.00 cents |
| Modern Live | 20 ms | 93.06% | 2.59 cents | 7.98 cents |
| PitchPlease | 0 ms | 99.26% | 0.10 cents | 10.60 cents |
| Classic Low Latency | 0 ms | 91.67% | 0.34 cents | 12.59 cents |
| Modern Live | 0 ms | 91.85% | 0.43 cents | 12.42 cents |

Changing Classic from Alto/Tenor to Baritone/Bass or Soprano left
its 0 ms score at 91.67%. Classic at 0 ms held the centres closer
than PitchPlease at 20 ms and changed about twice as much of the
within-note movement. Flattening that movement may be the desired
effect for hard tuning. This melody informed development and covers
one synthetic voice model.

## Build checks

All 66 MUD tests passed. The optimized and stock kernels matched
bit for bit over 3,828,236 frames of audio and signal taps, with matching
meters. The universal VST3 and Audio Unit passed native validation on
arm64 and under Rosetta on x86_64. The app and both plugins passed
local signature verification. The compiler patch applies to an isolated
copy of MUD 0.3.5. The package is ad hoc signed and has no notarization.
