# PitchPlease at 0 ms Retune

This is the baseline for the [moving and held note comparison](turns.md).

On 506 MIR-1K clips, the revised hard tuning cut errors above half a
semitone from **39 to 15**. It also made fewer large mistakes on
unshifted performances. Classic Low Latency still displaced fewer notes
and held their centres more tightly on the latter test.

The change affects automatic chromatic correction below 5 ms Retune
with Tolerance below one cent and Vibrato below 1%. It retains the
instantaneous estimate through the attack. When the voice is established
and the current pitch agrees with its 10 ms average within a quarter of
a semitone, the average selects the key. The instantaneous estimate
still controls the bend. Near a midpoint, correction toward the previous
key weakens while the voice is moving. Confirmed vibrato, explicit
MIDI targets and edited scales keep their previous behavior.

The [previous candidate](recovery.md) added faster recovery near 20 ms.
That setting gave identical pitch estimates before and after this change
on all 10,770 shifted observations, including matching missing values.
The default remains 32 ms. See the [research and listening guide](results.md)
and [reproduction commands](README.md).

The local universal archive uses the [optimized MUD 0.3.5 build](README.md#optimized-stereo-build).
The patch applies in a separate checkout. The installed compiler is
unchanged. Both plugin formats and the standalone app retain version
0.1.2 and use ad hoc signatures without notarization. Identify this
archive by its SHA-256 digest
`4a3688e9389fc5824bf3373078e3ebeacdf72e0361dadbf3dfe70d8106218e5a`.

## Shifted steady passages

The [test](detune.py) moved short, stable [vocal passages](https://zenodo.org/records/3532216) 30.11 cents
in both directions. It measured the return to the original key on the
same frames across products. The clips had been used to diagnose the
0 ms problem, so these are repeat measurements. The 506 files contain
18 singers. Nearby frames overlap. Missing estimates count against
accuracy. Percentiles use finite estimates. A large error is above
50 cents. Several errors can belong to the same syllable.

| At 0 ms | Within 15 cents | Median error | p90 | p99 | Large errors | Missing |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Revised | 10,703 / 10,770 (99.38%) | 0.50 | 2.27 | 9.89 | 15 | 2 |
| Previous | 10,641 / 10,770 (98.80%) | 0.51 | 2.35 | 17.89 | 39 | 2 |
| Classic Low Latency | 10,446 / 10,770 (96.99%) | 0.35 | 2.82 | 29.05 | 8 | 0 |

All errors are in cents. With equal singer weights, revised accuracy
was 99.31%. Its paired advantage was 0.52 percentage points over the
previous build (95% bootstrap +0.09 to +1.00) and 2.49 over Classic
(+1.26 to +3.78). These intervals describe this set and exclude
uncertainty from tuning the algorithm. Several large errors remain
near a full semitone. The pitch meter reported missing estimates on
abjones_4_05 and leon_9_02 in both builds.

On the other five development sets combined, the native kernel went
from 43 large errors to 24 in 11,108 measurements. The percentage within
15 cents rose from 98.79% to 99.32%. The two rates describe frame-level
pitch recovery. They cannot establish listening preference.

## Notes on unshifted performances

The [vocadito test](vocadito.py) used 1,259 intervals with two agreeing
transcriptions from 40 takes by 29 singers. A displacement means a dry
note centre within half a semitone of the annotated target moved outside
that range. The transcriptions approximate the singer's intention.

| At 0 ms | Median centre error | p90 | Within 15 cents | Displaced notes | Missing frames |
| --- | ---: | ---: | ---: | ---: | ---: |
| Revised | 1.41 cents | 51.92 | 81.33% | 40 | 29 |
| Previous | 1.11 cents | 57.56 | 82.45% | 46 | 29 |
| Classic Low Latency | 0.95 cents | 51.41 | 80.38% | 17 | 9 |

The median worsened by 0.30 cents while the p90 improved by 5.64
cents. Only five of 29 singers had lower median centre error than
before. Excluding frames with dry pitch six or more semitones from
the annotated key gave 41, 46 and 17 displaced notes respectively.

On the 36-note synthetic melody the packaged plugin placed 99.72%
of note-interior frames within half a semitone, up from 99.26%.
The source check found two within-note key changes, down from four.
The hard effect deliberately flattens vibrato. Use the 20 or 32 ms
setting to retain more of that movement.

### Listening sample

The local offline A/B test uses three six-second vocadito excerpts at
−20 LUFS. It randomizes previous and revised renders separately per
voice, with the dry reference available throughout. It includes a
measured improvement in take 29 near 11.96 s and a regression in take
20 near 4.94 s. Both are about three seconds into their excerpts.
Take 35 repeats a phrase from the 20 ms listening test. The pitch steps
on the French and English excerpts were audible in both builds and
I heard little difference on the repeated Mandarin syllables. I had
no consistent preference in the three pairs. A separate scan of
19 VocalSet performances flagged no new isolated clicks in either
0 ms render. Neither check is a formal listener study.

## Monitoring and processing

These measurements use the VST3 in a JUCE host on an Apple M5 Pro,
stereo 48 kHz, 64 frames, Chromatic, Auto range for PitchPlease and
Alto/Tenor for AutoTune Advanced 1.0.0.725. The [Antares FAQ](https://help.antarestech.com/hc/en-us/articles/53453475818004-AutoTune-Advanced-FAQ)
distinguishes the Classic algorithm, restricted to Low Latency, from
the Modern algorithm, which also supports Live and High Quality. Fixed plugin delay was
verified by impulse. Envelope lag includes it. Pitch settling excludes
it and requires 30 ms within ten cents. Hardware round-trip delay was
not measured.

| At 0 ms | Delay | Median envelope lag | Settling, 24 attacks | Settling, 96 attacks |
| --- | ---: | ---: | ---: | ---: |
| Revised and previous | 0 samples | 1.81 ms | 9.68 ms | 12.54 ms |
| Classic Low Latency | 37 samples | 3.37 ms | 16.14 ms | 17.92 ms |
| Modern Live | 37 samples | 2.80 ms | 11.53 ms | 16.30 ms |

Classic missed 12 low notes on the second panel with Alto/Tenor.
Misses count as infinite settling time. An [earlier check](results.md)
at 20 ms recovered those pitches with Baritone/Bass. All PitchPlease
and Modern Live attacks settled.

### Continuous rendering

Each value is the median statistic across six runs, alternating
product order. Each run measured 30,000 calls on singing. All products
met every deadline in these runs. The wall clock includes scheduling
effects. Classic had the shortest typical callback. PitchPlease had
the lowest mean and 99.9th percentile. Both PitchPlease settings
exceeded the target of 5% of the block at the 99.9th percentile.

| Product | Retune | Mean | p99 | p99.9 | Share of block at p99.9 |
| --- | ---: | ---: | ---: | ---: | ---: |
| Revised | 0 ms | 15.87 µs | 36.83 µs | 88.21 µs | 6.62% |
| Previous | 0 ms | 15.94 µs | 39.04 µs | 87.92 µs | 6.59% |
| Classic Low Latency | 0 ms | 34.30 µs | 141.29 µs | 196.27 µs | 14.72% |
| Modern Live | 0 ms | 53.58 µs | 161.85 µs | 218.79 µs | 16.41% |
| Revised | 20 ms | 16.09 µs | 38.85 µs | 90.48 µs | 6.79% |
| Previous | 20 ms | 15.78 µs | 34.40 µs | 88.21 µs | 6.62% |
| Classic Low Latency | 20 ms | 33.60 µs | 138.81 µs | 193.52 µs | 14.51% |
| Modern Live | 20 ms | 52.37 µs | 156.75 µs | 212.46 µs | 15.93% |

### Paced monitoring

On a real-time macOS thread, the revised build met all 180,000
deadlines. There were three 30,000-call runs at each setting. Each
run's p99.9 fell below 5% of the 1.33 ms block period.

| Retune | Mean | p99.9 | Share | Calls over 5% | Latest finish |
| --- | ---: | ---: | ---: | ---: | ---: |
| 0 ms | 40.57 µs | 63.04 µs | 4.73% | 22 | 107.38 µs |
| 20 ms | 44.74 µs | 63.67 µs | 4.78% | 16 | 134.38 µs |

Mean and p99.9 are medians across runs. The latest finish includes
wake-up and output copy. Only PitchPlease ran in this paced test.
No audio interface, DAW or competing effects were connected.

## Short turns and genuine steps

After fixing the candidate, I added [72 new synthetic pairs](steps.py).
A brief pitch excursion is scored against the original key. A later
sustained change is scored against the next key. This is a test of
one intended phrasing. An ornament could legitimately be a new note.

| 0 ms Retune | Within 15 cents during brief turn | At least 50 cents away | p90 error | Within 15 cents after step |
| --- | ---: | ---: | ---: | ---: |
| Revised | 71.96% | 201 / 1,152 | 76.29 cents | 100% |
| Previous | 77.17% | 208 / 1,152 | 92.68 cents | 100% |
| Classic Low Latency | 74.65% | 241 / 1,152 | 89.19 cents | 100% |

The revised controller reduced the size of the worst pulls while
sacrificing close correction during the turn. In 64 of 72 turns
at least one frame strayed by half a semitone or more. Genuine steps
settled in all cases in the window beginning 100 ms after step onset.

## Validation

All 66 MUD tests passed. Stock and optimized kernels matched over
3,828,236 frames, including mono, stereo, MIDI, resets and automation.
VST3 and AU validation passed on arm64 and under Rosetta on x86_64.
The universal app and both plugins passed strict local signature
verification. The package was built locally without installation or
publication. The remaining weak points are short ambiguous turns,
displaced notes on real vocals and continuous-render p99.9.
