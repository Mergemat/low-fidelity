# PitchPlease on note changes

These measurements used the pre-release [optimized stereo build](README.md#optimized-stereo-build).
PitchPlease 0.1.3 ships the same DSP source with stock MUD 0.4.1.
The callback timings below apply to the optimized compiler only.
Before tagging, the stock 0.1.3 Mac VST3 reproduced every F-panel
arrival time in both modes and passed the paired-step regression check.

**The biggest gain was faster settling after a held note.** In 720
isolated transitions, supplying the key raised the share on target by
40 ms from 76.25% in the [previous build](songs.md) to 91.25%.
Chromatic rose from 63.61% to 80.56%. On the recorded phrases the change
from the previous build was small, with four more early hits in major and
two more in chromatic out of 2,378 changes.

For this sound choose 0 ms Glide, zero note tolerance, zero transition,
zero vibrato preservation and an unedited scale. Use the written root
and Major for the three songs below. The plugin still opens at 32 ms.
The new behaviour is specific to automatic hard tuning below 5 ms with
tolerance and vibrato controls below 1. It covers chromatic, major and
natural minor. User-edited masks, pentatonic and MIDI keep their existing
paths. The vocal comparison covers major and chromatic only.

## Changes

* After a steady pitch moves decisively, the selector uses a short
  prediction from the fine pitch estimate and its difference from the
  10 ms average. The prediction stays within 30 cents, weakens on rapid
  sweeps and stops leading on a reversal. The release lasts up to 40 ms
  after the last qualifying movement. The output bend uses a separate
  estimate because the synthesis heads still contain older audio.
* The scale-specific adjustment now gains influence over 650 ms of
  voiced input. It still moves boundaries by at most 30 cents and leaves
  output tuning unchanged. The previous build sometimes treated one flat
  attack as evidence for moving an entire scale and missed the following
  sharp note. Both such cases in the D-major test now pass. Chromatic
  tuning has no scale adjustment.

## Sung notes

The comparison used 104 straight and vibrato takes from 19 singers,
3,024 scored notes and 2,378 eligible changes. The matched reference
was AutoTune Advanced 1.0.0.725 in Classic Low Latency and Modern Live.
All renders were 0 ms retune, stereo, 48 kHz and 64 frames. The reference
range was Alto/Tenor or Baritone/Bass as specified in the
[recording protocol](songs.md#sung-phrases). The same reference
measurements were reused with identical input and settings. Each
PitchPlease build was rendered again.

| Scale and product | Centre within 15 cents | Over 50 cents or lost | By 40 ms | Median / p90 | Never arrived |
|---|---:|---:|---:|---:|---:|
| Major · PitchPlease | **86.08%** | 367 | **68.92%** | 10 / 190 ms | 133 |
| Major · Previous | 85.85% | 374 | 68.76% | 10 / 190 ms | 137 |
| Major · Classic | 80.52% | 475 | 64.76% | 10 / 250 ms | 163 |
| Major · Modern | 80.42% | 477 | 65.52% | 10 / 220 ms | 157 |
| Chromatic · PitchPlease | **66.10%** | 877 | **48.28%** | 50 / ∞ ms | 284 |
| Chromatic · Previous | 66.14% | 876 | 48.19% | 50 / ∞ ms | 282 |
| Chromatic · Classic | 63.00% | 899 | 47.22% | 50 / ∞ ms | 328 |
| Chromatic · Modern | 63.19% | 900 | 47.65% | 50 / ∞ ms | 333 |

The score uses median pitch in the middle half of each sound. An
arrival requires four consecutive 10 ms estimates within 15 cents.
The clock starts at the annotated new sound after any labelled transition.
Early arrivals count as zero. Misses remain in the denominator and count
as infinity for percentiles. All chromatic miss rates exceeded 10%.
These scores include the singer's intonation and articulation. The
[measurement limits](songs.md#measurement-limits) detail what they can
show about note choice.

With equal singer weights, the centre advantage over Classic in major
was 5.68 percentage points (95% paired bootstrap +3.75 to +7.64) and the
arrival advantage was 4.21 (+2.36 to +6.11). In chromatic it was 2.90
(+1.02 to +4.96) for centres and 1.15 (−0.05 to +2.48) for arrivals.
The chromatic speed difference is inconclusive against both references.
The previous build had one more correct chromatic centre, two fewer
never-arrived changes and slightly fewer large within-note jumps in
both settings.

| Voice sample | Written scale | Takes | Correct centres in key | Correct chromatic |
|---|---|---:|---:|---:|
| Row, Row, Row Your Boat | C major | 34 | 791 / 901 | 600 / 901 |
| Dona Nobis Pacem | F major | 35 | 737 / 840 | 601 / 840 |
| Caro Mio Ben | D major | 35 | 1,075 / 1,283 | 798 / 1,283 |

I chose the f1 straight and vibrato Row takes before comparing the first
outputs. I used that song for development. The other two songs had been
measured in earlier rounds, with recurring singers. All three are
[VocalSet recordings](https://zenodo.org/records/1193957) with
[Annotated VocalSet labels](https://zenodo.org/records/7061507).
See the [credits and exclusion rules](songs.md#voice-and-score-selection).
The listening player compares this build with the older [turns build](turns.md)
to expose the cumulative change. It contains no commercial plugin renders.
The straight takes sounded close in the shuffled listening check. A
distinct stepped quality remained on the sustained vibrato in “Caro Mio
Ben.” There was no clear overall listening preference.

On the separate 881-note scale exercise, 802 centres were within
15 cents in C major and 618 in chromatic. The preceding build scored
802 and 616. The same reference recordings scored 729 and 568 for Classic
and 732 and 567 for Modern.

## Isolated transitions

Each clip starts with a fresh attack and makes one legato semitone or
whole-tone change. The pitch offsets are drawn independently up to 38
cents either way. Half the clips have shallow vibrato. Each panel includes
ten pitch pairs in both directions, three duration slots and four trials.
The C panel used 10, 25 and 55 ms slides. D and F used asymmetric slides
between 9 and 60 ms. The C panel was used during development and D exposed
the calibration fault. The F panel used new notes, offsets and onset times
after the DSP was fixed.

The clock begins when the input starts moving. Praat measured pitch
every 5 ms. An arrival is the first of seven consecutive estimates within
15 cents, spanning 30 ms. No hit in the allowed window is a miss.
Results are for matched audio renders. They do not measure the DAW's
fixed plugin delay. Sub-millisecond differences between sample medians
are below the pitch sampling interval.

| Mode and product | By 40 ms | Median / p90 arrival | Missed |
|---|---:|---:|---:|
| Major · PitchPlease | **657 / 720** | 24.92 / 39.43 ms | 0 |
| Major · Previous | 549 / 720 | 30.22 / 46.37 ms | 3 |
| Major · Classic | 630 / 720 | 25.70 / 40.99 ms | 0 |
| Major · Modern | 618 / 720 | 25.96 / 42.12 ms | 0 |
| Chromatic · PitchPlease | **580 / 720** | 28.30 / 43.92 ms | 0 |
| Chromatic · Previous | 458 / 720 | 34.43 / 55.00 ms | 0 |
| Chromatic · Classic | 569 / 720 | 28.40 / 46.23 ms | 0 |
| Chromatic · Modern | 564 / 720 | 28.53 / 46.66 ms | 0 |

In the fresh F panel, the by-40-ms counts were 221 in key and 196
chromatic, compared with Classic at 205 and 187, Modern at 202 and 187,
and the previous version at 182 and 148. In D chromatic both reference
modes reached one more early target than PitchPlease. The combined
chromatic advantage over Classic was 1.53 points, with a paired
pitch-pair bootstrap interval of −0.69 to +3.75. The comparisons cannot
establish a universal ranking across tuners or styles.

**Remaining tradeoff.** On the separate 72 paired turns and very small
steps, PitchPlease reached the new note in 30 ms median and 30 ms p90.
The previous build took 30 / 40 ms. Both reference modes took 20 / 30 ms.
PitchPlease retained 85.33% of returning-bend frames within 15 cents,
versus 85.50% previous and 74.65% for both reference modes. There were
116 large errors, versus 136 previous, 241 Classic and 238 Modern.

## Reproduction

Use the [Python dependencies and benchmark host](README.md). Set
CURRENT to the VST3 in this archive, PREVIOUS to the VST3 from the
[songs build](songs.md) and REF to the installed AutoTune Advanced VST3.
SONGS is VocalSet FULL and ANNOTATIONS is the extended 1 CSV. Use separate
directories for each plugin. The following writes measurement files to
a new temporary directory.

```sh
V=verification/PitchPlease
M=$(mktemp -d)
python3 "$V/note_choice.py"
python3 "$V/steps.py" "$CURRENT" --baseline "$PREVIOUS" --check \
  --antares "$REF" --reference-mode classic-low
python3 "$V/isolated.py" "$CURRENT" --baseline "$PREVIOUS" --antares "$REF" --out "$M/C.npz"
python3 "$V/isolated.py" "$CURRENT" --baseline "$PREVIOUS" --antares "$REF" --validation --out "$M/D.npz"
python3 "$V/isolated.py" "$CURRENT" --baseline "$PREVIOUS" --antares "$REF" --fresh --out "$M/F.npz"
python3 "$V/isolated_summary.py" "$M/C.npz" "$M/D.npz" "$M/F.npz" --check
python3 "$V/phrases.py" "$SONGS" "$ANNOTATIONS" "$CURRENT" --baseline "$PREVIOUS" \
  --antares "$REF" --out "$M/results"
python3 "$V/phrase_summary.py" "$M/results"
```

The isolated arrays contain arrival times in milliseconds. Each label
records slide onset in seconds, starting key, destination key and duration
in milliseconds. The 95% intervals resample the ten pitch pairs within
each key 10,000 times, keeping both directions and all trials together.
These descriptive intervals do not account for algorithm selection.

The local macOS universal archive is ad hoc signed, unnotarized and
retains version 0.1.2. Its SHA-256 is
`7aff6546dba22a613cc97fc00c54cf306f862507c867c04b89b6754232dae806`.
The VST3, AU and standalone app passed signature checks. Both plugin
formats passed the package validation on arm64 and x86_64. All 66 MUD
checks passed. Separately, the 12 synthetic key selection cases covered
two adjacent pitches leaning toward each other, sustained pitch bias
and recovery after silence in C, D and F major and natural minor.
Strict floating-point builds matched bit for bit on 3,828,236 frames.
With native optimization, taps and meters matched and peak absolute
audio difference was 1.19 × 10⁻⁷ of full scale.

## Realtime performance

The same JUCE host used 64-frame blocks at 48 kHz. PitchPlease reported
zero samples of fixed delay. Median measured envelope lag was 1.81 ms.
Separate note attacks settled in a median of 9.68 ms on the 24-tone set
and 12.54 ms on the additional 96 tones. All 120 settled. These measures
exclude interface and DAW round-trip delay.

| Continuous, median of six runs | Mean callback | p99.9 | Missed deadlines |
|---|---:|---:|---:|
| PitchPlease | 16.83 µs | 94.15 µs | 0 / 180,000 |
| Previous | 16.32 µs | 95.00 µs | 0 / 180,000 |
| Classic | 36.72 µs | 204.00 µs | 0 / 180,000 |
| Modern | 54.44 µs | 215.88 µs | 1 / 180,000 |

PitchPlease exceeded the continuous p99.9 target of 5% of the block,
using 7.06%. The separate paced test used 2.10% at p99.9 (28.00 µs)
with no misses in 90,000 callbacks. Callback time varies with hardware
and scheduling. A single miss is insufficient to rank reliability.
