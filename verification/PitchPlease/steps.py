"""Compare a brief overshoot and a real semitone change on the same vowel."""
import argparse
from itertools import product
from pathlib import Path

import numpy as np

from head_to_head import perform, reference_options
from vocals import RATE, estimate_note


def probes():
    # Fix the intended score before generating audio. In the first gesture
    # the singer returns to the original pitch. In the second they stay.
    t = np.arange(RATE) / RATE
    rng = np.random.default_rng(307)
    cases = list(product((48, 55, 62, 69), (-1, 1), (25, 35, 42), (5, 15, 30)))
    audio, first, second = [], [], []
    for key, direction, offset, length in cases:
        times = [0, .25, .265, .265 + length / 1000, .28 + length / 1000, .55, .565, 1]
        pitch = np.interp(t, times, [offset, offset, 63, 63, offset, offset, 100-offset, 100-offset])
        hz = 440 * 2**((key + direction * pitch / 100 - 69) / 12)
        phase = rng.uniform(0, 2*np.pi) + 2*np.pi*np.cumsum(hz) / RATE
        vowel = sum(np.sin(h*phase + h*h) / h for h in range(1, 13))
        voice = .2 * vowel * np.clip(np.minimum(t, .9 - t) / .01, 0, 1)
        audio.append(voice.astype('float32'))
        first.append(key)
        second.append(key + direction)
    starts = np.arange(len(audio))[:, None] * RATE
    frames = (starts + np.arange(16)*int(.01*RATE)).ravel()
    return np.concatenate(audio), [
        ("Return", frames + round(.25*RATE), np.repeat(first, 16)),
        ("Step", frames + round(.65*RATE), np.repeat(second, 16)),
    ]


def report(name, signal, windows, check=False):
    for gesture, frames, keys in windows:
        error = 100 * abs(estimate_note(signal, frames) - keys)
        misses = (error >= 50) | ~np.isfinite(error)
        affected = misses.reshape(-1, 16).any(axis=1)
        accurate = np.mean(error < 15)
        print(f"{name} {gesture}, median/p90 {np.nanmedian(error):.2f}/"
              f"{np.nanpercentile(error, 90):.2f} cents, within 15 cents {accurate:.2%}, "
              f"outside 50 cents or missing {misses.sum()}/{len(error)} across "
              f"{affected.sum()}/{len(affected)} gestures, lost {sum(~np.isfinite(error))}")
        if check and not np.isfinite(error).all():
            raise SystemExit(f"{gesture} lost a pitch estimate")
        if gesture == "Return" and check and (accurate < .80 or misses.mean() > .125):
            raise SystemExit("Brief turns failed the accuracy or large-error check")
        if gesture == "Step":
            # The scoring window starts 100 ms into the step. Also measure
            # the arrival itself, starting at the beginning of the 15 ms
            # input slide. Four consecutive centres span 30 ms at this hop.
            starts = frames[::16] - RATE // 10
            times = np.arange(0, 171, 10)
            at = starts[:, None] + times * (RATE // 1000)
            pitches = estimate_note(signal, at.ravel()).reshape(at.shape)
            near = abs(pitches - keys[::16, None]) < .15
            steady = np.lib.stride_tricks.sliding_window_view(near, 4, axis=1).all(axis=2)
            ms = np.where(steady.any(axis=1), times[steady.argmax(axis=1)], np.inf)
            # Order statistics avoid interpolating between infinities.
            p50, p90 = np.percentile(ms, [50, 90], method="inverted_cdf")
            print(f"{name} step arrival p50/p90/max {p50:g}/{p90:g}/{ms.max():g} ms, "
                  f"missed {sum(~np.isfinite(ms))}/{len(ms)}")
            if check and (accurate < 1 or p50 > 30 or p90 > 30 or not np.isfinite(ms).all()):
                raise SystemExit("Sustained changes arrived late or missed the intended note")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    reference_options(parser)
    parser.add_argument("plugin", type=Path)
    parser.add_argument("--baseline", type=Path)
    parser.add_argument("--antares", type=Path)
    parser.add_argument("--check", action="store_true", help="Enforce PitchPlease regression limits")
    args = parser.parse_args()
    x, windows = probes()
    report("Dry", x, windows)
    for name, path in (("Previous", args.baseline), ("PitchPlease", args.plugin), ("Antares", args.antares)):
        if path:
            y = perform(path, x, 0, name == "Antares", args.reference_mode, args.vocal_range)
            report(name, y, windows, check=args.check and name == "PitchPlease")
