# Choosing notes and reaching them on sung phrases

**At 0 ms, supplying the written key gave the best results.** PitchPlease
put 2,596 of 3,024 note centres within 15 cents of the score, 160 more
than the [previous build](turns.md). It also reached 65 more note changes
by 40 ms. Both AutoTune Advanced modes still reached small, isolated
legato steps faster. These results apply to this panel and setting.

## What to try

Select the song's root and Major, use 0 ms Glide, and keep note
tolerance, note transition and vibrato preservation at zero. The default
32 ms setting is unchanged. These tests concern hard correction.

* On a held vowel, the selector tracks the centre of a confirmed vibrato
  until the incoming pitch leaves the measured swing. The actual correction
  still follows instantaneous pitch.
* With an unedited major or natural minor scale, it averages reliable
  pitch deviations over a 650 ms time constant. That shifts the decision
  boundary by at most 30 cents. Targets stay at the selected reference.
  The history clears when the key changes or voicing stays inactive for
  200 ms. It can still choose incorrectly after a singer reverses a tuning
  tendency, or when a singer has been closer to the wrong note for a while.
* Chromatic mode has no scale calibration. A settled small step can skip
  the remaining confirmation wait when the current and averaged pitches
  agree. This costs some protection against a brief turn.
* These changes operate below 5 ms Glide in the automatic unedited modes,
  with tolerance and vibrato controls below 1. Explicit MIDI, custom
  masks, pentatonic mode and slower settings keep their previous behaviour.

## Sung phrases

The reference was the locally installed AutoTune Advanced VST3 1.0.0.725.
Classic used Low Latency and Modern used Live. Each plugin processed
the same unshifted mono take doubled to stereo, at 48 kHz, 64 frames and
0 ms displayed retune. The reference range was Alto/Tenor for upper
scores and Baritone/Bass when the score went below MIDI 55. PitchPlease
used Auto. The harness reads back the settings and checks that a 432 Hz
tone goes to 440 Hz and that the returned impulse is aligned. All three
keys contain A. The host can compensate fixed delay in these renders.

| Mode and product | Centre within 15 cents | Over 50 cents or lost | By 40 ms | Median / p90 arrival | Never arrived | Jumps inside notes |
|---|---:|---:|---:|---:|---:|---:|
| Major · PitchPlease | **85.85%** | 374 | **68.76%** | 10 / 190 ms | 137 | 4,968 |
| Major · Previous | 80.56% | 480 | 66.02% | 10 / 240 ms | 156 | 7,070 |
| Major · Classic | 80.52% | 475 | 64.76% | 10 / 250 ms | 163 | 6,853 |
| Major · Modern | 80.42% | 477 | 65.52% | 10 / 220 ms | 157 | 6,846 |
| Chromatic · PitchPlease | **66.14%** | 876 | 48.19% | 50 / ∞ ms | 282 | 5,697 |
| Chromatic · Previous | 63.16% | 886 | 48.28% | 50 / ∞ ms | 320 | 8,694 |
| Chromatic · Classic | 63.00% | 899 | 47.22% | 50 / ∞ ms | 328 | 9,710 |
| Chromatic · Modern | 63.19% | 900 | 47.65% | 50 / ∞ ms | 333 | 9,661 |

With equal weight per singer, the major-mode centre advantage over
Classic was 5.47 percentage points (95% paired bootstrap +3.56 to +7.43).
The arrival advantage was 4.06 points (+2.21 to +5.98). In chromatic
mode these differences were 2.93 (+1.05 to +4.97) and 1.08 (−0.11 to
+2.41) points. Chromatic speed remains inconclusive against both modes.
The bootstrap resamples 19 singers 10,000 times. It cannot account for
choosing the algorithm or the repertoire.

### Voice and score selection

The straight and vibrato recordings of singer f1 singing *Row, Row,
Row Your Boat* were chosen before comparing outputs. The melody has
repeated attacks, a leap into “merrily” and long vowels. I used this song
for development. The remaining two songs were reserved until the changes
were fixed. The same singers recur across songs.

| Song | Key | Takes | Eligible centres | PitchPlease major | PitchPlease chromatic |
|---|---|---:|---:|---:|---:|
| Row, Row, Row Your Boat | C | 34 | 901 | 787 | 600 |
| Dona Nobis Pacem | F | 35 | 840 | 735 | 601 |
| Caro Mio Ben | D | 35 | 1,283 | 1,074 | 799 |

On the two reserved songs, major-mode accuracy was **85.21%** versus
79.51% previous, 79.70% Classic and 79.56% Modern. The share arriving
by 40 ms was **70.01%** versus 67.36%, 65.96% and 66.74%.
Chromatic accuracy was **65.94%** versus 62.41%, 62.18% and 62.55%.

[Julia Wilkins, Prem Seetharaman, Alison Wahl and Bryan Pardo's VocalSet](https://zenodo.org/records/1193957)
supplies the recordings. [Behnam Faghih and Joseph Timoney's Annotated VocalSet](https://zenodo.org/records/7061507)
supplies the written notes and boundaries. Both are [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
Use the original FULL files with straight or vibrato suffixes and the
extended 1/all files.csv labels. Six m9 takes differed from their
annotation clocks by more than 50 ms and were excluded before scoring.
No singer or note was rejected for poor intonation.

### Measurement limits

* The centre is the median Praat F0 in semitones in the middle half
  of the labelled sound, relative to the written note. Require at least
  five scheduled 10 ms frames. If fewer than half have pitch, count a
  miss. This measures audible output against the score. A singer can be
  closer to a different allowed note, particularly in chromatic mode.
* For 2,378 changes with at least 15 labelled frames, arrival is the
  first of four consecutive estimates within 15 cents. The clock starts
  at the first scheduled frame of the new sound, after the labelled
  transition. An early arrival scores zero. A miss counts as infinity,
  so no chromatic p90 was finite. This measure combines selection and
  settling and cannot distinguish anticipation from a perfectly timed
  change. Praat uses overlapping windows, with 10 ms reporting resolution.
* A jump means adjacent voiced estimates more than 50 cents apart inside
  the scored body. This can include tracking errors or intended ornament.
  It is a stability indicator, not an audible click count.
* The four level-matched listening examples were auditioned in shuffled
  order. I heard less stepping on “stream” and “pacem” in the new build,
  little difference in the straight opening, and preferred the previous
  build on a sustained vowel in “Caro Mio Ben.” No listener panel has
  assessed preference or naturalness.

## Independent checks on attacks and turns

| 72 paired gestures | Median / p90 genuine step | Brief return frames within 15 cents | At least 50 cents off or lost |
|---|---:|---:|---:|
| PitchPlease | 30 / 40 ms | 85.50% | 136 / 1,152 |
| Previous | 40 / 50 ms | 85.85% | 123 / 1,152 |
| Classic | 20 / 30 ms | 74.65% | 241 / 1,152 |
| Modern | 20 / 30 ms | 74.65% | 238 / 1,152 |

This chromatic test starts the clock at the beginning of a 15 ms input
slide. All four settled on every step. On the separate 881-note C major
scale exercise, PitchPlease reached 802 centres within 15 cents, versus
734 previous, 729 Classic and 732 Modern. Chromatic totals were 616, 574,
568 and 567 respectively. In chromatic mode, PitchPlease also displaced
21 previously close scale notes by over 50 cents or lost them, versus 19
previous, 15 Classic and 11 Modern.

## Reproduce

Run from the repository root with the Python dependencies listed in the
[verification guide](README.md). Use current and previous plugins in
different directories. Point SONGS at VocalSet FULL, ANNOTATIONS at the
annotated CSV, and CLASSIC_AND_MODERN at the AutoTune Advanced VST3.
The render script saves per-note measurements only. Each row is absolute
centre error in cents, arrival in milliseconds (NaN for an ineligible
change), jump count, in-tolerance body fraction and score onset in seconds.

```sh
V=verification/PitchPlease
python3 "$V/note_choice.py"
python3 "$V/steps.py" "$CURRENT" --baseline "$PREVIOUS" --check \
  --antares "$CLASSIC_AND_MODERN" --reference-mode classic-low
python3 "$V/phrases.py" "$SONGS" "$ANNOTATIONS" "$CURRENT" \
  --baseline "$PREVIOUS" --antares "$CLASSIC_AND_MODERN" --out /tmp/sung-notes
python3 "$V/phrase_summary.py" /tmp/sung-notes
python3 "$V/phrase_summary.py" /tmp/sung-notes --songs dona caro
```

The synthetic choice test uses three roots, major and natural minor,
and a steadily sharp or flat input. It checks the ambiguous note, the
following accurately sung neighbour and a fresh choice after silence.
All 12 cases passed. All 66 MUD checks passed. The VST3, AU and standalone
app passed local signature checks on the universal macOS archive. The
two kernels produced identical audio, taps and meters in strict floating
point over 3,828,236 frames. With native optimization the maximum absolute
audio difference was 1.19 × 10⁻⁷ of full scale. All taps and meters matched.

The archive is ad hoc signed and unnotarized. It retains version 0.1.2.
Identify this local build by SHA-256
`ca3410f3af62b4c99ac06904872f17664afc34a274e93c18de1cacc35dcea524`.

## Realtime host

The local JUCE host used 64 samples at 48 kHz. Attack times measure first
settling on separate tones after host delay compensation. These differ
from legato changes and from the reported sample delay.

| Product | Fixed delay | Median envelope lag | Attack median, 24 / 96 tests | Callback mean / p99.9 |
|---|---:|---:|---:|---:|
| PitchPlease | 0 samples | 1.81 ms | 9.68 / 12.54 ms | 16.36 / 93.62 µs |
| Previous | 0 samples | 1.81 ms | 9.68 / 12.54 ms | 16.33 / 95.23 µs |
| Classic | 37 samples | 3.37 ms | 16.14 / 17.92 ms | 36.47 / 211.33 µs |
| Modern | 37 samples | 2.80 ms | 11.53 / 16.30 ms | 54.92 / 229.75 µs |

Each product had zero misses in 180,000 continuous callbacks. Classic
settled on 84 of the 96 additional attacks. The other products reached
all 96. The continuous test uses the median of six runs. PitchPlease
used 7.02% of a block at p99.9, exceeding the 5% target. In the separate
paced test, three runs of 30,000 callbacks each gave a median p99.9 of
29.62 µs (2.22%) with zero misses. Results depend on host and scheduling.
