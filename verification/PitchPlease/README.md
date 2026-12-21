# PitchPlease listening and regression checks

See the [current note selection and transition measurements](arrival.md),
[previous sung-note measurements](songs.md),
[previous turns and steps](turns.md),
[previous hard tuning results](hard-tuning.md),
[20 ms recovery tests](recovery.md) and the
[earlier results, listening guide and research](results.md).

Run from the repo root. The offline checks need Python, NumPy and SciPy.
The melody and recorded singing checks also use praat-parselmouth.

```sh
mud test PitchPlease/Sound.mud
python3 verification/PitchPlease/check.py
python3 verification/PitchPlease/quality.py
python3 verification/PitchPlease/expression.py
python3 verification/PitchPlease/melody.py
python3 verification/PitchPlease/vocals.py "$MIR1K" --held-out
```

`check.py` measures three separate events. The first output sample checks
monitoring delay. The first accurate detector estimate measures acquisition.
The settling test uses positive-going zero crossings on 24 pure tones to
find the first 30 ms of complete cycles within 10 cents of the target.
The reported time starts at the note onset and ends at the start of that
run. The 20 ms setting must settle in under 25 ms at the median and
under 70 ms in the worst case on these test tones.

A separate test crosses a chromatic midpoint, moves back and finally holds
40 cents from the intended key. It covers 110, 220 and 440 Hz, both
directions and four dwell times from 5 to 30 ms. During the first 100 ms
after the return, the rendered pitch must stay within 50 cents and reach
a sustained ±15 cents within 25 ms, with a median below 10 ms.

The vibrato landing test stops an oscillation 30 cents from a key after
three or five half-cycles crossing a midpoint. The 108 cases cover both
directions, three registers, three centre offsets and three modulation
rates. Measure the peak and mean absolute pitch error from 15 to 100 ms
after the oscillation ends. These windows expose lingering correction
toward the old centre. Synthetic sustained vibrato is checked separately
at 20 and 32 ms in `expression.py`.

## Optimized stereo build

On Apple Silicon with Rosetta, install the regular MUD 0.3.5 CLI and
its native build dependencies, Rust and Cargo. Point the first argument
at a Git checkout containing the MUD v0.3.5 commit. Use a new output folder.

```sh
scripts/package-pitch.sh ../mud out/pitch-fast
```

This [script](../../scripts/package-pitch.sh) exports commit
`09c9487eb8db9603f8f83835f1ac4948bfcc24e1` to a temporary directory
and applies the [compiler patch](optimized/mud-0.3.5.patch) there.
It builds a private CLI, checks that sharing is active and compares its
output with the installed CLI. The [equivalence test](optimized/equivalence.cpp)
checks mono and asymmetric stereo, including MIDI, automation, resets,
six signal taps and published meters at eight sample rates. It uses
blocks of 1 to 1,024 frames. Strict floating point must match bit for bit.
The second run uses native optimization and requires identical meter and
tap values and at most one float epsilon of absolute PCM difference.
Then the regular package script tests and
validates both architectures using the private CLI. Neither checkout
nor the installed CLI gets modified. Keep the [MUD license](optimized/MUD-LICENSE)
with the patch. This optimization is local to the opt-in build.
The patch also checks the closest chromatic note first. If the mask
excludes that note, it searches neighbouring octaves. The fractional
pitch estimator reads a contiguous copy of its circular history.

## Callback cost and VST3 response

Measure the automated MUD kernel and the packaged plugin separately.
The optional native test host uses a JUCE checkout with the headless
audio processor module, CMake 3.22 or later and the macOS command line
tools. Point `JUCE_DIR` at the root of that checkout. Run the timing pass
on an otherwise idle machine. Omit either comparison flag to skip that
product. The reference control mapping is for AutoTune Advanced 1.0.0.725.

```sh
mud bench PitchPlease/Sound.mud --automate --rate 48000 --block 64 --iterations 20000
mud bench PitchPlease/Sound.mud --automate --rate 96000 --block 32 --iterations 20000
mud build PitchPlease/Sound.mud --out out/PitchPlease
cmake -S verification/PitchPlease/host -B out/pitch-bench \
  -DJUCE_DIR="$JUCE_DIR" -DCMAKE_BUILD_TYPE=Release
cmake --build out/pitch-bench --config Release
python3 verification/PitchPlease/host_bench.py out/pitch-bench/pitch-bench \
  "$MIR1K" out/PitchPlease/PitchPlease.vst3 --repeats 6 --check \
  --baseline /path/to/earlier/PitchPlease.vst3 \
  --antares "/Library/Audio/Plug-Ins/VST3/AutoTune Advanced.vst3" \
  --modes modern-live classic-low modern-low
```

The envelope and callback measurements default to 20 ms. Pass
`--timing-retune 0` for hard tuning. Both runs test attacks at both
settings. The native host defaults to Modern Live. The three supported combinations
use Alto/Tenor. For a range sensitivity check on Classic, run
`python3 verification/PitchPlease/classic_range.py "/Library/Audio/Plug-Ins/VST3/AutoTune Advanced.vst3"`.
This repeats the second panel with Pedalboard and no warm-up. Use it
to check the impact of range selection. Use the JUCE host for latency.

Each pass opens one VST3 in a fresh process. The first 2,400 stereo
callbacks carry an impulse and a 432 Hz tone. The impulse peak must agree
with reported delay and the tone must return at 440 Hz. The host runs
at 48 kHz in blocks of 64. The timing pass measures only `processBlock`
on 40 seconds of MIR-1K vocals (30,000 callbacks), reversing product
order on alternate runs. Summarize each statistic by its median across
runs. Count every callback over 1,333.33 µs. This measures processing
cost in continuous rendering and excludes the interface, editor, other
plugins and DAW scheduling.

The other pass compensates verified plugin delay and checks both 0 and
20 ms. The 24 attack cases above are followed by six harmonic tones and
96 attacks at eight other pitches with randomized starting phases and
offsets of ±21 and ±39 cents. Failed attacks count as infinite settling
times. A different input prefix can change where the tracker updates
relative to each onset. For the harmonic test, measure the output
fundamental first, then compare 11 partial levels at multiples of that
frequency with the input levels. This separates small pitch errors from
loss of upper harmonics. An intentional change of vowel colour can also
change these levels.

The envelope test checks loudness timing on 12 amplitude-modulated tones.
It correlates the middle two seconds of each analytic envelope with the
known input envelope over ±20 ms and adds back the verified fixed delay.
Use `--repeats 0` for the deterministic probes without the timing loop.
`--check` requires zero fixed delay and no missed deadlines on the current
build. All attacks must settle, and both 20 ms panels must have median
settling times below 25 ms. Use `--targets` to apply these checks and
also require the median run's p99.9 to use at most 5% of a block period.
See [callback results](arrival.md#realtime-performance) for the measured headroom.

For a longer diagnostic, run the same command with `--profile --repeats 30`.
Omit the comparison plugins to test PitchPlease alone. The macOS host
brackets the ordinary wall timer with two processing-thread CPU clock
reads. It stores samples in preallocated vectors and writes the trace after
processing. The script reports pooled p99.9 values, the CPU time of the
slowest wall-clock callback and how often the same audio positions exceed
5% of the deadline across repeated runs. The two p99.9 values can refer
to different callbacks. The wall clock determines deadline misses in both
modes. Record failures even if a repeat passes.

To test periodic processing, add `--paced --profile --repeats 3` and omit
the comparison plugins for a two-minute run. The host requests the
[macOS time constraint policy](https://developer.apple.com/library/archive/documentation/Darwin/Conceptual/KernelProgramming/scheduler/scheduler.html)
for its timing thread, reserving 20% of each 64-frame period. It aborts if
the request fails. Only the voice passes are paced. The reported processing
percentiles still cover the VST3 call. The deadline check now measures from
the scheduled start through the output copy, including late wake-ups. The
host prints the worst such finish time per run. This test opens no audio
device and does not measure hardware round-trip latency.

## Phrasing and controls

The synthetic melody spans 36 notes in three registers. Its score is fixed
before the voice is generated. Measure pitch every 10 ms from 160 to 460 ms
inside each half-second note. The centre uses the mean signed pitch error
of each note, then the median absolute value across notes. Contour change
removes the mean correction per note. The hard setting should flatten the
modulation and the slower settings should preserve it. A second test measures
an actual MIDI transition in the rendered waveform.

To compare the same melody through packaged plugins, run

```sh
python3 verification/PitchPlease/melody.py --plugin out/PitchPlease/PitchPlease.vst3 \
  --antares "/Library/Audio/Plug-Ins/VST3/AutoTune Advanced.vst3" --reference-mode classic-low
```

This uses the same warm-up as the recorded singing tests and scores
0 and 20 ms separately. Only the source test reads internal note targets
and enforces the MIDI and melody thresholds.

To test a short excursion against a lasting pitch change, run

```sh
python3 verification/PitchPlease/steps.py out/PitchPlease/PitchPlease.vst3 --check \
  --baseline /path/to/earlier/PitchPlease.vst3 \
  --antares "/Library/Audio/Plug-Ins/VST3/AutoTune Advanced.vst3" --reference-mode classic-low
```

At 0 ms, each of 72 synthetic vowels briefly crosses the midpoint for
5, 15 or 30 ms and returns. Then it changes note by one semitone on the
score. There are four registers, both directions and three initial
offsets. The first window measures 16 pitch estimates from the onset
of the excursion against the original note. The second measures 16
estimates starting 100 ms after the onset of the step against the new
note. Arrival measures the first of four adjacent estimates within
15 cents of the new key, timed from the start of the 15 ms slide.
The 10 ms sampling grid and Praat's centred window limit its precision.
A missing arrival counts as infinite. This tests a specified musical interpretation. A deliberate
short ornament would require a different target.

The regression check applies to the current plugin only. Require at
least 80% of turn frames within 15 cents and at most one eighth off by
50 cents or more. All late step frames must land within 15 cents.
Require median and p90 arrival within 30 ms and
no lost measurements. These limits guard against regressions on this
specific synthetic test.

For 720 isolated slides with independent pitch offsets, use the
[three-key procedure](arrival.md#reproduction). The reported timing
starts at the beginning of the input slide. On recorded singing the
new sound label starts after the annotated transition.

After building, test the two sliders and host automation in the native editor.

```sh
mud build PitchPlease/Sound.mud --out out/PitchPlease
mud validate PitchPlease/Sound.mud --out out/PitchPlease --editor
mud rehearse PitchPlease/Sound.mud --out out/PitchPlease --script verification/PitchPlease/boundaries.json --signal sine --hz 215 --at .3 --duration .4 --fps 10 --capture out/boundaries
```

Use the Wavfile and PitchLabel directories of MIR-1K. The two halves of
clips.txt use different recordings by the same 19 singers. Pitch detection
uses annotations at their original timestamps. Praat measures distance to
the closest semitone in rendered audio. It cannot tell which note the
singer intended or how natural a correction sounds.

The spectral check uses eight bands up to 7 kHz, measured every 20 ms
through a 40 ms Hann window. Colour is the Euclidean distance between
unit-length band magnitude vectors. Level dips are measured against the
input at the same frame. Bright frames have over 9% of energy above 4 kHz.
These measurements can flag changes for listening. They include expected
changes from moving a harmonic between bands.

## Vibrato on recorded singing

Point this check at [VocalSet](https://zenodo.org/records/1193957) by
Wilkins, Seetharaman, Wahl and Pardo, or just its 19 row vibrato WAVs.

```sh
python3 verification/PitchPlease/singing.py "$VOCALSET/FULL"
```

On each opening repeated note, count target changes in the 1.12 seconds
starting 240 ms after first voicing. Praat measures changes in the pitch
contour after removing the median offset and compares the 10th to 90th
percentile span. An untouched recording scores perfectly for preservation.
Pair these results with the correction tests in `check.py` and `expression.py`.

## Optional external reference

Use a separate [x42 checkout](https://github.com/x42/fat1.lv2/tree/96b3da42673b8bb270e49acc6727ee7f9d53a20d)
and FFTW 3 single precision. Set X42 to the checkout root. This adapter
runs the upstream mono retuner at 48 kHz in blocks of 64. It runs the
default settings and a fast configuration with fast mode and 20 ms filter.
The script measures and compensates each reference impulse peak, then
scores every render on a shared set of frames and reports missing frames
separately. The reference is built only for local comparison.

```sh
c++ -O3 -std=c++17 -I"$X42/src" verification/PitchPlease/reference.cpp \
  "$X42/src/retuner.cc" "$X42/src/resampler.cc" "$X42/src/resampler-table.cc" \
  -lfftw3f -lpthread -o /tmp/chirp-reference
python3 verification/PitchPlease/vocals.py "$MIR1K" --held-out --reference /tmp/chirp-reference
```

## Matched commercial reference

With Pedalboard 0.9.26 and a licensed AutoTune Advanced VST3 installed locally, run

```sh
python3 verification/PitchPlease/head_to_head.py "$MIR1K" out/PitchPlease/PitchPlease.vst3
```

Both VST3s get identical dual-mono audio at 48 kHz, 64 frames per block,
chromatic, 20 ms and 0 ms. Antares defaults to Modern Live and Alto/Tenor.
The plugin comparisons in this directory
accept `--reference-mode classic-low` or `--reference-mode modern-low`.
Use `--vocal-range Baritone/Bass` to test a lower register. PitchPlease
uses Auto range. A 432 Hz probe must come back at 440 Hz. The host may
compensate delay. Use `mud validate` to check reported plugin latency.
Results measure distance to the nearest semitone, with separate checks for
large shifts, lost voicing and spectral changes. A semitone can be in tune
and still be the wrong note.

Pass `--baseline /path/to/earlier/PitchPlease.vst3` to include an older build
on the same frames. The steady subset requires five consecutive voiced
input measurements spanning less than 25 cents within the same nearest
semitone. Its error is relative to that dry key, including octave mistakes.

## Known pitch shifts on recorded singing

```sh
python3 verification/PitchPlease/detune.py "$MIR1K" out/PitchPlease/PitchPlease.vst3 \
  --baseline /path/to/earlier/PitchPlease.vst3 \
  --antares "/Library/Audio/Plug-Ins/VST3/AutoTune Advanced.vst3" --check --show-misses
```

Both comparison plugins are optional. Select five-frame windows from
the original 19 comparison clips. All five Praat estimates must be within
16 cents of the middle frame's nearest key, with MIR-1K labels within 20
cents of that key. Change playback speed by a factor of 58/57 and its
reciprocal, then measure at the rescaled centre timestamps. This also
changes duration and timbre. The reference is always the original key.
Missing estimates count against the percentage within 15 cents. Quantiles
use finite estimates. Frames from overlapping windows are correlated.

Add `--extra` to the same command for the [90 additional clips](extra-clips.txt).
Each of 18 singers contributes five clips from songs absent from both
halves of [clips.txt](clips.txt). One singer had no other song. In addition
to counting all observations, the script averages recovery rates equally
across singers. It resamples paired singer differences 10,000 times to
estimate a 95% interval, keeping both shifts and all frames together.

Each additional panel uses a separate set of recordings. Singers and
songs may recur. The [76 boundary audit clips](audit-clips.txt),
[110 recovery clips](recovery-clips.txt) and
[180 confirmation clips](confirmation-clips.txt) are now development
material. Select one with `--audit`, `--recovery` or `--confirmation`.
The 38 original recordings and the 90 extra clips are also excluded
from `--remaining`. This option measures all other
506 clips in a complete MIR-1K Wavfile directory in sorted filename order.

```sh
python3 verification/PitchPlease/detune.py "$MIR1K" out/PitchPlease/PitchPlease.vst3 \
  --remaining --retune 20 --targets --show-misses \
  --baseline /path/to/earlier/PitchPlease.vst3 \
  --antares "/Library/Audio/Plug-Ins/VST3/AutoTune Advanced.vst3" --reference-mode classic-low
```

Omit `--retune 20` to run both 20 and 0 ms. With a reference plugin
the report then includes a separate paired comparison of PitchPlease
at 20 ms against the reference at 0 ms. These settings gave similar
median attack times for Classic on one panel. They still differ in
contour preservation.

`--show-misses` prints each error beyond half a semitone or lost pitch,
including the original file and time before resampling. `--check` fails
on either at 20 ms or recovery below 94%. `--targets` raises the recovery
threshold to 97% and keeps both other requirements. The current candidate
fails the strict 20 ms test on the 180 and 506 clip panels. Run without these
flags to report all measurements without enforcing thresholds.

## Scored scales

Use the FULL folder in [VocalSet](https://zenodo.org/records/1193957)
and `extended 1/all files.csv` from
[Annotated VocalSet](https://zenodo.org/records/7061507).

```sh
python3 verification/PitchPlease/scales.py "$FULL" "$ANNOTATIONS" out/PitchPlease/PitchPlease.vst3 \
  --baseline /path/to/earlier/PitchPlease.vst3 \
  --antares "/Library/Audio/Plug-Ins/VST3/AutoTune Advanced.vst3"
```

Use `--major` for a second run with C major supplied to all products.
The script compares 0 ms Retune by default. It selects the annotated
straight, belt and vibrato scales on the vowel A. Exclude timing
mismatches above 50 ms and use the middle half of each Sound interval
with at least five frame centres. Measure absolute median pitch error
against the written MIDI note. Keep unmeasurable notes in the denominator.
The intervals resample singers with replacement. The written score
tests musical accuracy even when a singer was closer to another key.
A chromatic tuner has no access to this score.

## Note centres on real performances

Extract [vocadito v3](https://zenodo.org/records/5578807) and point
`VOCADITO` at the folder containing Audio, Annotations and vocadito_metadata.csv.
This test uses Pedalboard. Both reference plugins are optional.

```sh
python3 verification/PitchPlease/vocadito.py "$VOCADITO" out/PitchPlease/PitchPlease.vst3 \
  --baseline /path/to/earlier/PitchPlease.vst3 \
  --antares "/Library/Audio/Plug-Ins/VST3/AutoTune Advanced.vst3"
python3 verification/PitchPlease/tracking.py "$VOCADITO"
```

Keep time spans where both annotators' note frequencies round to the same
semitone. Trim 40 ms from either end of the intersection. Require at least
eight common measurements at 10 ms spacing. Each interval scores once,
using its median pitch. Also count jumps over 50 cents between adjacent
usable 10 ms frames inside the same interval. This flags abrupt pitch
steps for listening, including intended ornaments and tracker errors.
The default runs Praat separately for each take.
`--pooled` measures sensitivity to a shared silence threshold. The paired
intervals for differences between engines use 10,000 bootstrap draws of
singers, each represented by the median of their absolute note errors.
The first table includes all common estimates. The second excludes frames
where the dry estimate is at least six semitones from the annotated key.
Displaced intervals start within 50 cents of that key and end more than
50 cents away. Lost frames are counted before these exclusions.

`tracking.py` compares the detector trace directly with the F0 labels at
the native rate. It prints overall scores and a separate result for take
34, where strong low-frequency background sound interferes with tracking.
Pass `--entry` to test another copy of the source.

## Click scan

To screen the complete VocalSet row takes for new isolated transients, run
`python3 verification/PitchPlease/clicks.py "$VOCALSET/FULL" out/PitchPlease/PitchPlease.vst3`.
This uses Pedalboard at 48 kHz in C major with 20 ms retune.
Add `--hard` to check chromatic correction at 0 ms. It compares
sharp edges against nearby dry samples. A clean scan still needs a listen.

## Input calibration

For a consistently sharp or flat singer, record at least three separate
mono WAVs of held notes you know. Supply the intended MIDI numbers.
For example, C4, D4 and E4 are 60, 62 and 64.

```sh
python3 verification/PitchPlease/calibrate.py --note 60 C4.wav --note 62 D4.wav --note 64 E4.wav
```

Use the paired Reference and Shift values at 100% Amount, A440 and
zero original transposition. Reference moves the note boundaries.
The opposite Shift puts the output back on concert pitch. Round to the
nearest available control setting. Compare on a different phrase before
keeping the change. Set Reference to 440 and Shift to 0 to undo it.

To reproduce the macOS score-guided diagnostic and the separate VST3
calibration test, use the same files as the scored scales test.

```sh
python3 verification/PitchPlease/foundation.py "$FULL" "$ANNOTATIONS"
python3 verification/PitchPlease/foundation.py "$FULL" "$ANNOTATIONS" --plugin /path/to/PitchPlease.vst3
```

The first command uses MUD and clang++. MIDI events snap to the nearest
64-frame block. The second uses Pedalboard with full precision settings,
resetting the plugin for each recording. It excludes three calibration
notes per take. Neither command changes presets.
