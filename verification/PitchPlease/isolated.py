"""Measure single legato changes with independent tuning offsets and no preceding turn."""
import argparse
from itertools import product
from pathlib import Path

import numpy as np
import parselmouth

from head_to_head import perform
from vocals import RATE


def passages(validation=False, fresh=False):
    rng = np.random.default_rng(76162 if fresh else 84317 if validation else 3559)
    # Each clip has a fresh attack, one slide, then a release and
    # 300 ms silence to clear the pitch history.
    intervals = [(47, 48), (52, 53), (59, 60), (64, 65), (71, 72),
                 (48, 50), (53, 55), (57, 59), (62, 64), (67, 69)]
    if fresh:
        intervals = [(45, 46), (52, 53), (57, 58), (64, 65), (69, 70),
                     (48, 50), (53, 55), (58, 60), (62, 64), (67, 69)]
    frames = np.arange(round(.9 * RATE)) / RATE
    clips, labels = [], []
    for (lo, hi), down, duration, trial in product(intervals, (False, True), (10, 25, 55), range(4)):
        if fresh:
            duration = rng.uniform(9, 60)
        elif validation:
            lo, hi = lo + 2, hi + 2
            duration = rng.uniform(9, 60)
        first, last = (hi, lo) if down else (lo, hi)
        onset = rng.uniform(.19, .36) if fresh else rng.uniform(.225, .305)
        a, b = rng.uniform(-.38, .38, 2)
        u = np.clip((frames - onset) * 1000 / duration, 0, 1)
        if validation or fresh:
            # Asymmetric slides have different attack and release rates.
            u = u**rng.uniform(.65, 1.5)
        note = first + a + (last+b-first-a) * (u*u*(3-2*u))
        if trial % 2:
            note += .075 * np.sin(2*np.pi*rng.uniform(4, 7)*frames + rng.uniform(0, 2*np.pi))
        hz = 440 * 2**((note - 69) / 12)
        phase = 2*np.pi*np.cumsum(hz)/RATE + rng.uniform(-np.pi, np.pi)
        f1, f2 = rng.uniform(340, 740), rng.uniform(1250, 2200)
        signal = np.zeros_like(phase)
        for h in range(1, 16):
            weight = 1 + 6*np.exp(-((hz*h-f1)/140)**2) + 3*np.exp(-((hz*h-f2)/250)**2)
            signal += weight/h * np.sin(h*phase+h*h)
        envelope = np.clip(np.minimum(frames, .6-frames)/.018, 0, 1)
        clips.append(signal * envelope * .42 / np.max(abs(signal)))
        labels.append((len(labels)*.9 + onset, first, last, duration))
    return np.concatenate(clips).astype("float32"), np.array(labels)


def measure(name, audio, labels):
    pitch = parselmouth.Sound(audio, RATE).to_pitch(time_step=.005, pitch_floor=65, pitch_ceiling=900)
    freq = pitch.selected_array["frequency"]
    midi = np.where(freq > 0, 69 + 12*np.log2(np.maximum(1, freq)/440), np.nan)
    # Time stamp the measurement at Praat's actual frame centre. Count
    # missing runs as failures. No compensating for estimator delay.
    onset, first, last, duration = labels.T
    index = np.searchsorted(pitch.xs(), onset)[:, None] + np.arange(-20, 42)
    t = (pitch.xs()[index] - onset[:, None])*1000
    notes = midi[index]
    old = abs(notes[:, :20] - first[:, None])
    hit = abs(notes[:, 20:] - last[:, None]) < .15
    runs = np.lib.stride_tricks.sliding_window_view(hit, 7, axis=1).all(axis=2)
    arrival = np.where(runs.any(axis=1), t[np.arange(len(t)), 20 + runs.argmax(axis=1)], np.inf)
    for label, mask in (("all", duration > 0), ("semitone", abs(last-first) == 1),
                        ("whole tone", abs(last-first) == 2)):
        ms = arrival[mask]
        q = np.percentile(ms, [50, 90], method="inverted_cdf")
        print(f"{name} {label}, median/p90 {q[0]:.2f}/{q[1]:.2f} ms, "
              f"by 40 ms {sum(ms <= 40)}/{len(ms)}, missing {sum(~np.isfinite(ms))}, "
              f"prior body within 15 cents {np.mean(old[mask] < .15):.2%}", flush=True)
    return arrival


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("plugin", type=Path)
    parser.add_argument("--baseline", type=Path)
    parser.add_argument("--antares", type=Path)
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--validation", action="store_true", help="D major asymmetric slides used to check calibration")
    group.add_argument("--fresh", action="store_true", help="F major asymmetric slides reserved for final validation")
    parser.add_argument("--out", type=Path, help="Save per-slide times in milliseconds")
    args = parser.parse_args()
    audio, labels = passages(args.validation, args.fresh)
    root = "F" if args.fresh else "D" if args.validation else "C"
    output = {"labels": labels}
    assert all((k - {"C": 0, "D": 2, "F": 5}[root]) % 12 in (0, 2, 4, 5, 7, 9, 11)
               for k in labels[:, 1:3].ravel())
    for major in (False, True):
        for name, path, mode in (("PitchPlease", args.plugin, None), ("Previous", args.baseline, None),
                                 ("Classic", args.antares, "classic-low"), ("Modern", args.antares, "modern-live")):
            if path:
                y = perform(path, audio, 0, bool(mode), mode, major=major, tonic=root)
                key = "major" if major else "chromatic"
                output[f"{name}-{key}"] = measure(name, y, labels)
    if args.out:
        np.savez(args.out, **output)
