"""Measure known note and contour errors on a detuned, legato vocal line.

Needs NumPy, SciPy and praat-parselmouth. Run from the repository root.
"""
import argparse
from pathlib import Path
from tempfile import TemporaryDirectory

import numpy as np
from check import render
from head_to_head import perform, reference_options
from vocals import RATE, estimate_note


def phrase(base):
    # Four intervals, a repeated key, a half-step and octave changes. No gaps
    # to reset the tracker. Pitch evolves independently of the vowel colour.
    score = base + np.array([0, 2, 4, 5, 4, 0, 7, 7, 12, 0, 5, 2])
    errors = np.array([31, -27, 39, -36, 21, -25, 0, 32, -33, 27, -38, 0])
    length = RATE // 2
    i = np.arange(len(score) * length)
    t = i / RATE
    index = i // length
    age = (i % length) / RATE
    intended = score[index]
    transition = np.clip(age / .045, 0, 1)
    transition = transition**2 * (3 - 2 * transition)
    centres = score + errors / 100
    start = centres[np.maximum(index - 1, 0)]
    centre = start + transition * (centres[index] - start)
    # Irregular shallow vibrato and drift cross chromatic boundaries.
    motion = .17 * np.sin(2 * np.pi * (5.35 * t + .07 * np.cos(7 * t))) + .055 * np.sin(9 * t)
    hz = 440 * 2 ** ((centre + motion - 69) / 12)
    phase = 2 * np.pi * np.cumsum(hz) / RATE
    signal = np.zeros_like(t)
    for h in range(1, 22):
        f = h * hz
        f1 = 540 + 125 * np.cos(5 * t)
        f2 = 1650 + 200 * np.sin(4 * t)
        weight = 1 + 6 * np.exp(-((f - f1) / 130)**2) + 4 * np.exp(-((f - f2) / 200)**2)
        signal += np.sin(h * phase + h * h) * weight / h
    signal *= (.8 + .2 * np.sin(19 * t)) * np.clip(150 * np.minimum(t, len(t) / RATE - t), 0, 1)
    return signal * .45 / np.max(abs(signal)), intended, age


def measure(folder, plugin=None, antares=None, mode="classic-low", vocal_range="Alto/Tenor"):
    mono, intended, age = (np.concatenate(a) for a in zip(*(phrase(k) for k in (45, 57, 64))))
    x = np.column_stack([mono, mono]).astype("float32")
    frames = np.arange(RATE // 40, len(x) - RATE // 40, RATE // 100)
    note = intended[frames]
    dry = estimate_note(x[:, 0], frames)
    body = (age[frames] > .16) & (age[frames] < .46)

    def score(y, label):
        wet = estimate_note(y, frames)
        cents = 100 * (wet - note)
        # Keep lost estimates in the denominator for note accuracy.
        correct = np.mean(abs(cents[body]) < 50)
        med, p90 = np.nanpercentile(abs(cents[body]), [50, 90])
        # Remove each note's centre offset and compare the remaining motion.
        motion = []
        centres = []
        for i in range(len(x) // (RATE // 2)):
            take = body & (frames // (RATE // 2) == i)
            diff = 100 * (wet[take] - dry[take])
            centres.append(abs(np.nanmean(cents[take])))
            motion.extend(abs(diff - np.nanmean(diff)))
        print(f"{label}, within 50 cents {correct:.2%}, |error| median/p90 {med:.2f}/{p90:.2f}, "
              f"centre median {np.median(centres):.2f}, contour change median {np.nanmedian(motion):.2f}, "
              f"lost {np.sum(~np.isfinite(wet[body]))}/{np.sum(body)}")
        return correct, med, p90, centres, motion

    if plugin:
        for ms in (0, 20):
            for name, path in (("PitchPlease", plugin), ("Antares", antares)):
                if path:
                    y = perform(path, x[:, 0], ms, name == "Antares", mode, vocal_range)
                    score(y, f"{name} {ms} ms")
        return

    for ms in (0, 20, 32):
        args = ("--set", f"glide={ms}", "--block", "64")
        y = render(folder, RATE, x, *args)[:, 0]
        correct, med, p90, centres, motion = score(y, f"{ms} ms")
        keys = render(folder, RATE, x, *args, "--tap", "selected")[frames, 0]
        flips = np.sum(body[1:] & body[:-1] & (keys[1:] != keys[:-1]))
        print(f"Target changes within notes {flips}")
        assert correct > .98 and np.isfinite(centres).all()
        if ms == 0:
            # Catch even a very short pull to the old key after a leap.
            bend = render(folder, RATE, x, *args, "--tap", "cents")
            assert np.max(abs(bend)) < 75
            assert med < 1 and p90 < 3 and flips <= 4 and correct > .995
        else:
            assert np.median(centres) < 6 and np.nanmedian(motion) < 6
            assert p90 < 25 and flips == 0
            if ms == 20:
                # A single approach bend must not be treated as a
                # confirmed vibrato with its own, stale centre.
                assert np.median(centres) < 2.5 and p90 < 18


def midi(folder):
    # Compare the waveform at the midpoint and after the ramp has ended.
    t = np.arange(RATE) / RATE
    x = np.column_stack([.3 * np.sin(2 * np.pi * 440 * t)] * 2)
    for ms in (0, 100):
        wet = render(folder, RATE, x, "--set", "glide=0", "--set", "perform=On",
                     "--set", f"transition={ms}", "--at", "0:@note69=100",
                     "--at", "0.5:@note71=100")
        notes = estimate_note(wet[:, 0], np.array([.25, .55, .70]) * RATE)
        np.testing.assert_allclose(notes, [69, 70 if ms else 71, 71], atol=.35)
        print(f"MIDI transition {ms} ms, rendered notes {np.round(notes, 2)}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    reference_options(parser)
    parser.add_argument("--plugin", type=Path, help="Compare packaged VST3s instead of running source checks")
    parser.add_argument("--antares", type=Path)
    args = parser.parse_args()
    if args.antares and not args.plugin:
        parser.error("--antares requires --plugin")
    with TemporaryDirectory() as folder:
        measure(folder, args.plugin, args.antares, args.reference_mode, args.vocal_range)
        if not args.plugin:
            midi(folder)
