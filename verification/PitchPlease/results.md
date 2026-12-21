# PitchPlease performance and listening tests

For the latest build, see [moving and held notes](turns.md).
Earlier reports cover [hard tuning](hard-tuning.md) and
[20 ms recovery](recovery.md).
The comparisons on this page predate the change to how quickly a note
can settle after a slide.

PitchPlease has an [optimized stereo build](README.md#optimized-stereo-build).
It computes the vocal pitch, bend and corrected centre signal once per
frame. Pan and residual ambience remain independent for each channel.
The regular build uses the same tuning settings with stock MUD.

## Optimized stereo and AutoTune Advanced modes

The [Antares FAQ](https://help.antarestech.com/hc/en-us/articles/53453475818004-AutoTune-Advanced-FAQ)
distinguishes the tuning algorithm from the latency setting. Classic
supports Low Latency. Modern supports Live, Low Latency and HQ. I
compared the three monitoring configurations on the installed Advanced
1.0.0.725 VST3. The original comparison below used Modern Live.

All five builds ran chromatic correction at 20 ms Retune in the same
JUCE host at 48 kHz stereo with 64-frame blocks on an Apple M5 Pro.
PitchPlease used Auto range, and AutoTune used Alto/Tenor. Impulse peaks
matched the host-reported delay. Envelope lag measures changes in level
on 12 voiced tones and includes fixed delay. Settling measures when the
pitch stays within ten cents for 30 ms after compensating fixed delay.

| Configuration | Fixed delay | Median envelope lag | Median settling, 24 attacks | Median settling, 96 attacks |
| --- | ---: | ---: | ---: | ---: |
| PitchPlease, optimized | 0 samples | 1.85 ms | 14.47 ms | 18.21 ms |
| PitchPlease, stock | 0 samples | 1.85 ms | 14.47 ms | 18.21 ms |
| Classic Low Latency | 37 samples | 3.26 ms | 45.83 ms | 49.01 ms |
| Modern Live | 37 samples | 2.60 ms | 62.39 ms | 66.17 ms |
| Modern Low Latency | 112 samples | 4.29 ms | 65.47 ms | 65.75 ms |

Classic settled on 84 of 96 attacks with Alto/Tenor. All 12 misses
were E2 (82.41 Hz) and were counted as infinite. In a separate repeat
without warm-up, changing Classic to Baritone/Bass recovered all 12
and gave a 51.99 ms median across all 96. This was range-sensitive.
All other configurations settled on every attack. At 0 ms, the 96-attack
medians were 12.54 ms for PitchPlease, 17.92 ms for Classic, 16.30 ms
for Modern Live and 14.64 ms for Modern Low Latency.

| Configuration | Median callback | Mean callback | p99 | p99.9 | p99.9 share of block |
| --- | ---: | ---: | ---: | ---: | ---: |
| PitchPlease, optimized | 14.77 µs | 15.73 µs | 40.73 µs | 91.62 µs | 6.87% |
| PitchPlease, stock | 32.25 µs | 34.01 µs | 77.62 µs | 128.52 µs | 9.64% |
| Classic Low Latency | 10.98 µs | 36.29 µs | 157.21 µs | 213.54 µs | 16.02% |
| Modern Live | 55.00 µs | 56.58 µs | 183.75 µs | 242.54 µs | 18.19% |
| Modern Low Latency | 56.38 µs | 57.66 µs | 186.19 µs | 244.81 µs | 18.36% |

These are medians of six continuous runs of 30,000 calls per configuration
in alternating order. All five had zero deadline misses in this test.
Classic had the lowest median. PitchPlease had the lowest mean and p99.9.
The optimization cut mean processing time by 54%. The 5% p99.9 target
remains open in continuous rendering.

With callbacks scheduled every 1.33 ms on a macOS real-time thread,
the optimized VST3 passed the 5% target. Median run p99.9 fell from
117.92 µs (8.84%) on the stock build to 55.58 µs (4.17%). All three
optimized runs were below 5%, with p99.9 ranging from 33.63 to 60.71 µs.
Eight individual blocks exceeded 5%, and none of 90,000 missed a deadline.
The latest finish was 98.33 µs after scheduled start. This is a host
simulation without interface I/O or other plugins. The separate MUD
kernel test with automation ran 20,000 continuous callbacks with mean
1.16%, p99.9 6.22% and zero misses.

On the same 76 held-out clips described below, Classic Low Latency
recovered 1,988 of 2,094 shifted observations (94.94%) within 15 cents
at 20 ms, with three over 50 cents. PitchPlease recovered 2,027 (96.80%)
and Modern Live recovered 1,966 (93.89%). Equal weighting by singer gave
PitchPlease a 2.10 percentage point advantage over Classic (95% paired
bootstrap interval +0.05 to +4.51). At 0 ms Classic recovered 97.47%,
with four over 50 cents. No Classic listening preference was measured.

The optimized compiler shares only a symmetric path with independent
channel state after the split. It also stores correlation sums in
separate arrays so the compiler can vectorize adjacent lags. The
equivalence test matched 3,828,236 frames of audio and taps bit for bit,
including asymmetric stereo and parameter automation. The packaged
VST3 also matched the stock build sample for sample on 40 seconds of
vocals at 20 ms. The MUD build checks passed for VST3 and AU on arm64
and x86_64. The maximum deviation from the validation reference was zero
on arm64 and 0.00000761 on x86_64. The optimized measurements apply to
the local package. The blind listening test below compares the tuning
changes on the stock compiler.

## Original comparison with the previous tuning

This earlier comparison used the stock compiler. It tested changes to
the strength and timing of correction near a chromatic boundary. The
detector, target selection, MIDI mapping and pitch shifter were unchanged
from the previous local build. Test commands and data requirements are
in the [verification guide](README.md).

All three plugins used chromatic tuning at 20 ms Retune, stereo 48 kHz and
64 frames per callback. PitchPlease used Auto range. The installed AutoTune
Advanced 1.0.0.725 used Live, Modern and Alto/Tenor. Matching knob values
does not match their response curves. The default PitchPlease preset still
uses 32 ms. “Previous” means the local build immediately before the boundary
change. The benchmark scripts call this build Previous or Baseline.

| Measurement | Previous | PitchPlease | AutoTune Advanced |
| --- | ---: | ---: | ---: |
| Fixed delay, reported and verified by impulse | 0 samples | 0 samples | 37 samples |
| Median loudness envelope lag, including fixed delay | 2.02 ms | 1.85 ms | 2.60 ms |
| Median settling, 24 attacks | 24.36 ms | 14.47 ms | 62.39 ms |
| Median settling, 96 further attacks | 29.26 ms | 18.21 ms | 66.17 ms |
| Recovery within 15 cents, 76 held-out clips | 95.37% | 96.80% | 93.89% |
| Errors over 50 cents, same 2,094 observations | 3 | 0 | 1 |
| Median note-centre error, 40 vocadito takes | 6.57 cents | 4.49 cents | 8.65 cents |
| Displaced notes out of 1,137 previously close notes | 48 | 28 | 29 |
| Mean VST3 processing time | 33.72 µs | 33.93 µs | 53.98 µs |
| Callback budget used at p99.9 | 9.14% | 9.15% | 17.80% |
| Missed deadlines per 180,000 callbacks | 0 | 0 | 0 |

The 25 ms median settling target passed on both attack sets. Recovery fell
five observations short of the 97% target on the held-out clips. The p99.9
processing cost remains above the 5% target. Longer follow-up tests found
occasional deadline misses despite the clean six-run comparison.
These comparisons cover one machine and one commercial reference.
They cannot establish a general listening preference.

## What changed

A pitch crossing can last just a few milliseconds. If a voice moves back
and forth at the midpoint, immediately applying the full bend can pull it
further from the destination. The processor now remembers an unresolved
crossing and reduces the pull near that boundary for about 7 ms, followed
by a 16 ms decay. A singer moving towards the centre regains full strength
earlier. The guard applies to automatic chromatic correction with zero
tolerance and fades out over the first cent of tolerance.

When the pitch steadies, correction starts sooner. When a singer slides,
the preceding bend releases faster. The acceleration recedes over the
first two confirmed half-cycles of vibrato. It is strongest at 20 ms
Retune and falls to zero at 32 ms. The 0 ms effect also retains its prior
response.

## Pitch recovery on recordings

The [MIR-1K recordings](https://zenodo.org/records/3532216) have vocal
pitch labels. The [detuning test](detune.py) selects steady passages using
only the original audio and labels. It plays each clip 30.11 cents flat
and sharp and measures the output against the original key at matching
times. Varispeed also changes duration and timbre. Overlapping measurements
and both shifts of a frame are correlated.

| Clips | Previous within 15 cents | PitchPlease within 15 cents | Previous over 50 cents | PitchPlease over 50 cents |
| --- | ---: | ---: | ---: | ---: |
| 19 development clips | 508 / 538 | 510 / 538 (94.80%) | 5 | 0 |
| 90 additional development clips | 1,848 / 1,956 | 1,878 / 1,956 (96.01%) | 7 | 0 |
| 76 held-out clips | 1,997 / 2,094 | 2,027 / 2,094 (96.80%) | 3 | 0 |

The [held-out list](audit-clips.txt) contains four other clips from each
of the same 19 singers. It includes 45 singer–song pairs. For singers with
unused songs available, the clips came from those songs. The build was
fixed before evaluating this set.

On the held-out set, equal weighting per singer gave 95.08% for PitchPlease,
93.34% for the previous build and 92.00% for AutoTune Advanced. The paired
differences were +1.74 percentage points versus the previous build (95%
bootstrap interval +0.14 to +3.41) and +3.08 versus AutoTune Advanced
(+0.42 to +6.02). Resampling kept each singer's frames together. At 0 ms,
PitchPlease recovered 98.95% but had seven errors over 50 cents. AutoTune
Advanced recovered 97.28% with one such error.

## Expression and note stability

On [vocadito v3](https://doi.org/10.5281/zenodo.5578807), two annotators
had to agree on a note's rounded key. After trimming each end by 40 ms
and requiring eight common measurements, 1,259 intervals remained.
The recordings informed development. These are diagnostic results.

| At 20 ms | Median / p90 absolute error (cents) | Within 15 cents | Over 50 cents | Displaced | Lost pitch frames |
| --- | ---: | ---: | ---: | ---: | ---: |
| Dry | 24.13 / 49.55 | 32.72% | 122 | 0 | 0 |
| Previous | 6.57 / 53.67 | 66.16% | 144 | 48 | 25 |
| PitchPlease | 4.49 / 51.94 | 68.71% | 133 | 28 | 24 |
| AutoTune Advanced | 8.65 / 51.58 | 62.99% | 135 | 29 | 4 |

A displaced note started within 50 cents of the annotation and moved
beyond it. A lost frame means Praat found pitch in the dry voice only.
It need not represent an audible dropout. The reference lost fewer
frames. On the 19 original MIR-1K clips, movements greater than one
semitone increased from 10 to 18 of 5,249 shared frames. The error count
on steady passages therefore needs the broader musical checks.

PitchPlease reduced median note error for 27 of 29 singers versus the
previous build. The mean paired change had a wide 95% bootstrap interval
of −2.87 to +3.91 cents. Low-frequency interference on take 34 can throw
off the pitch meter. Excluding dry estimates six or more semitones from
the annotation left 1,227 intervals and a mean paired change of −2.26
cents (−2.93 to −1.63). The displaced count remained 28.

A new [boundary test](check.py) returns to a note after crossing the
midpoint twice. Across 24 synthetic cases the worst excursion fell from
78.68 to 44.62 cents. The median time after returning to stay within 15
cents rose from 0 to 13.58 ms and the worst time rose from 36.08 to
42.56 ms. This deliberately trades some speed on ambiguous crossings
for a smaller wrong-way pull. On the 96 simple attacks, the 90th
percentile also rose from 51.27 to 53.83 ms.

The 48 kHz scoop test changed the moving pitch by 1.00 cent at p95,
down from 5.00 cents. On a 36-note synthetic melody, 99.72% of frames
were within 50 cents versus 100% previously. There were no changes of
target in the measured note interiors. On 19 [VocalSet](https://zenodo.org/records/1193957)
vibrato openings the default 32 ms preset retained a pitch span ratio of
1.011 and median contour deviation of 6.52 cents. A scan of those full
takes found no candidate isolated clicks at 20 ms in C major.

## Stock build timing and sound quality

The [JUCE host](host_bench.py) measured the unzipped VST3 on an Apple M5
Pro. It ran six 40-second passes per plugin, reversing the order on each
pass. Each timing figure is the median of that statistic across runs.
The mean time per callback changed by only 0.21 µs versus the previous
build. PitchPlease used about 37% less mean processing time than the
commercial reference in this host. The wall times include the VST3
wrapper and exclude I/O, the editor and other plugins. A DAW under load
can behave differently.

Across the comparison and four follow-up continuous rendering tests,
PitchPlease missed seven of 1,380,000 deadlines. These runs used the
same 40-second vocal passage. They included both ordinary timing and
instrumentation, so the combined count is descriptive.

| Continuous rendering test | Misses / callbacks | Median run p99.9 |
| --- | ---: | ---: |
| Main comparison | 0 / 180,000 | 122.06 µs |
| Single repeat | 1 / 30,000 | 120.71 µs |
| Six profiled runs | 0 / 180,000 | 123.40 µs |
| Thirty profiled runs | 5 / 900,000 | 123.69 µs |
| Three runs with strict targets | 1 / 90,000 | 108.33 µs |

Four misses occurred in a single profiled run. Across the 900,000 callbacks,
pooled p99.9 was 130.04 µs elapsed and 70.58 µs of thread CPU time.
The slowest callback took 2,214.04 µs elapsed and 91.08 µs of CPU time.
Most of that interval passed off the processing thread. Scheduling can
affect this result. The timing data do not establish what caused each miss.

With the same voice material paced at 64 frames every 1.33 ms using
macOS real-time scheduling, all 90,000 blocks across three runs finished
on time. The latest finish, including wake-up and output copy, was
446.25 µs from scheduled start. Median run p99.9 processing time was
117.92 µs (8.84%). Pooled thread CPU p99.9 reached 122.42 µs, including
timing overhead. The remaining gap to 5% cannot be attributed solely to
late wake-ups. This host test did not open an audio device.

The 48 kHz budget is 1,333 µs per 64 frames. PitchPlease took 122.06 µs
at p99.9. A separate automated MUD kernel test ran 20,000 callbacks at
each setting. Mean / p99.9 budget use was 2.44% / 8.56% at 48 kHz with
64 frames and 4.43% / 24.53% at 96 kHz with 32 frames. Neither run missed
a deadline. Both architectures of the macOS universal VST3 and Audio Unit
passed state, bypass, editor reopening and host automation checks.

An isolated impulse goes straight through the consonant path. To measure
time during voiced correction, the host also tested 12 tones with varying
loudness at ±30 cents. Their envelopes lagged by 0.79 to 5.06 ms, including
fixed delay. The lowest correlation was 0.987. Interface buffers add more
delay. The host should compensate only the fixed delay.

After compensating for fixed delay, settling time runs from onset to the
start of 30 ms of complete cycles within 10 cents. All 120 attacks settled.
At 0 ms Retune, median times remained 9.68 and 12.54 ms for the two sets.

For six harmonic tones at 20 ms, the worst settled fundamental error was
0.025 cents. The largest change in any of 66 partial levels was 0.093 dB.
Formant processing can deliberately change those levels, so this check
alone cannot establish how natural a voice sounds.

## Listening

I auditioned six six-second excerpts at 20 ms, loudness matched to
−18 LUFS. On vocadito takes 2, 35 and 6 I compared the previous and
revised builds. The sustained vibrato on take 2 remained recognizable.
The new build sounded more stepped on the repeated syllables of take 35.
I also compared takes 4, 10 and 13 with AutoTune Advanced. I heard a
firmer step in the held vowel on take 10 and little difference on take 13.
The order was randomized, but the reference happened to play first in
all three commercial comparisons. The audition used 16 kHz mono copies
and was not a listener panel. I had no consistent preference. The local
listening test contains the two PitchPlease builds and dry vocals at 48 kHz.

## What to try

- **Natural lead.** Start at 32 ms Retune. Use the song's key and scale.
  Raise Humanize if sustained vowels feel too static. Raise Freedom to
  leave more of a bend outside the correction region.
- **Hard lock.** Set Retune, Humanize, Freedom and Vibrato to zero.
  If a note flips at the top of a bend, try 10–20 cents of Tolerance.
  This extends the boundary of the current key while the voice is locked.
  High values can also delay a real semitone change.
- **Soft steps.** This preset uses 5 ms Retune, 14 cents of Tolerance
  and a 55 ms Transition. Transition eases the change from the current
  correction to the new one. Retune continues to control settling within
  the note. At zero Transition the extra ramp disappears.
- **MIDI slides.** Play connected notes into the plugin. A 100 ms ramp
  joins targets while Retune stays at zero. The first note after silence
  acquires normally. MIDI overrides the scale and Tolerance.

## Why these tests matter

| Listening question | Design and evidence |
| --- | --- |
| Does it choose the intended note? | A chromatic tuner has no access to the arrangement. A perfectly tuned wrong note scores zero error against the nearest semitone. Use a known score, an independent transcription, and explicit MIDI targets as separate checks. [Deep Autotuner](https://ieeexplore.ieee.org/abstract/document/9054308) uses accompaniment to supply context that a vocal-only plugin lacks. |
| Does the singer keep their phrasing? | [Sundberg](https://pubmed.ncbi.nlm.nih.gov/8061767/) discusses perceived pitch across a vibrato cycle. [Dynamic Pitch Warping](https://dafx.de/paper-archive/details/sWdlau7ZOhe1JxhbaCEpPg) treats note detection, confirmation and transition separately. Test a scoop, a vibrato and a trill at similar speeds. A slower response alone can miss the note or smear all three. |
| Can the user choose the effect? | [Antares](https://help.antarestech.com/hc/en-us/articles/42858099043092-AutoTune-Best-Practices) distinguishes fast tuning, sustained-note behaviour and expressive movement. [Waves](https://www.waves.com/how-to-correct-vocal-pitch-more-naturally) separates transition and boundary tolerance. This motivated independent controls for crossing a boundary and arriving at the next pitch. |
| Does the vocal still sound like the singer? | [Celemony's sibilant handling](https://helpcenter.celemony.com/M5/pdf/melodyneEditor5/en?env=dawsWithoutAra#page=198) illustrates why breath and fricatives need separate treatment. [Spectral envelope research](https://www.mdpi.com/2076-3417/6/11/368) motivates checking upper partials and vowel colour. A sine-wave frequency test misses both. |
| Is it clean and natural? | [KaraTuner](https://www.isca-archive.org/interspeech_2022/zhuang22b_interspeech.html) and [Diff-Pitcher](https://engineering.jhu.edu/lcap/data/uploads/pdfs/waspaa2023_hai.pdf) separate pitch, timbre and perceptual quality. Listeners can hear a clean but robotic take or a natural performance with noise. Judge these independently. Neither paper establishes the quality of this real-time implementation. |
| Can a singer monitor through it? | Measure audio delay, pitch acquisition and callback time independently. [Pitch-shifter evaluation](https://pubmed.ncbi.nlm.nih.gov/35077652/) also examines consistency across voices and processing conditions. |

## Listening protocol

The [Mistuning Perception Test](https://pmc.ncbi.nlm.nih.gov/articles/PMC6478636/)
uses vocal tuning relative to a backing track. [Research on the vocal
generosity effect](https://peretzlab.ca/wp-content/uploads/2020/12/hutchins_musicperception_2012.pdf)
also shows that timbre affects judgments of intonation. A small change in
cents has no fixed value to a listener.

For a preference test, match loudness, hide product names and randomize
order for each singer. Include dry audio and play each excerpt both solo
and against the arrangement when available. Score note choice, vowel
colour, consonant clarity, unwanted steps and intended expression separately.
Repeat some pairs with the order reversed. Separate the natural and hard
tasks so deliberate steps receive the appropriate score. The present work
includes auditioning and objective checks. It has no blinded listener panel.
