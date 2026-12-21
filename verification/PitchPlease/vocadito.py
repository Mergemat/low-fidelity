"""Independent note-centre check on all 40 vocadito v3 recordings.

The two transcriptions describe the performance. Their nearest common
equal-tempered key is a proxy for a chromatic correction target.
"""
import argparse
import csv
from pathlib import Path

import numpy as np
from scipy.io.wavfile import read
from scipy.signal import resample_poly

from head_to_head import perform, reference_options
from vocals import RATE, estimate_note


def excerpts(root):
    audio, frames, targets, groups = [], [], [], []
    with (root / "vocadito_metadata.csv").open() as f:
        singers = {row["track_id"]: row["singer_id"] for row in csv.DictReader(f)}
    clips, owners = [], []
    offset = 0
    for i in range(1, 41):
        name = f"vocadito_{i}"
        rate, samples = read(root / "Audio" / f"{name}.wav")
        assert samples.ndim == 1 and samples.dtype == np.int16
        voice = resample_poly(samples.astype("float32") / 32768, RATE, rate)
        first_frame = len(frames)
        audio.extend([voice, np.zeros(RATE // 4, dtype="float32")])
        # Match note interiors by time, allowing the two annotators to
        # disagree on boundaries or split a sustained note differently.
        def notes(annotator):
            path = root / "Annotations" / "Notes" / f"{name}_notes{annotator}.csv"
            onset, frequency, duration = np.loadtxt(path, delimiter=",", unpack=True)
            key = np.rint(69 + 12 * np.log2(frequency / 440))
            return np.column_stack([onset, onset + duration, key])

        second = notes("A2")
        for start, end, key in notes("A1"):
            for left, right, other in second:
                if key != other:
                    continue
                first = int(np.ceil(100 * max(start, left))) + 4
                last = int(np.floor(100 * min(end, right))) - 4
                if last - first < 7:
                    continue
                span = np.arange(first, last + 1) * (RATE // 100)
                owners.append(singers[str(i)])
                groups.append(slice(len(frames), len(frames) + len(span)))
                frames.extend(offset + span)
                targets.extend([key] * len(span))
        end = offset + len(voice) + RATE // 4
        clips.append((slice(offset, end), slice(first_frame, len(frames))))
        offset = end

    return np.concatenate(audio), np.array(frames), np.array(targets), groups, clips, np.array(owners)


def compare(args):
    x, frames, targets, groups, clips, owners = excerpts(args.root)

    def measure(audio):
        # Praat's silence threshold depends on the peak of the recording.
        # Keep a loud singer from setting the gate for a quieter one.
        if args.pooled:
            return estimate_note(audio, frames)
        return np.concatenate([
            estimate_note(audio[clip], frames[points] - clip.start) for clip, points in clips
        ])

    tracks = {"Dry": measure(x)}
    products = [("PitchPlease", args.plugin)]
    if args.baseline:
        products.insert(0, ("Baseline", args.baseline))
    if args.antares:
        products.append(("Antares", args.antares))
    for name, path in products:
        for ms in (20, 0):
            y = perform(path, x, ms, name == "Antares", args.reference_mode, args.vocal_range)
            tracks[f"{name} {ms} ms"] = measure(y)

    shared = np.all(np.isfinite(list(tracks.values())), axis=0)
    print("All common measurements")
    report(tracks, shared, groups, owners, targets)
    # Sensitivity check for octave/subharmonic errors in the pitch meter.
    # Use only the dry discrepancy for this exclusion, never the result.
    print("Dry pitch within half an octave of the annotated key")
    report(tracks, shared & (abs(tracks["Dry"] - targets) < 6), groups, owners, targets)


def report(tracks, shared, groups, owners, targets):
    used = np.array([shared[group].sum() >= 8 for group in groups])
    intervals = [group for group, keep in zip(groups, used) if keep]
    owners = owners[used]
    scores = {}
    print(f"40 takes, {len(intervals)}/{len(groups)} consensus intervals, "
          f"{shared.sum()}/{len(shared)} shared frames")
    # Restrict jumps to adjacent 10 ms frames inside one annotated note.
    # Never join across a gap in pitch estimates or across note boundaries.
    adjacent = np.zeros(len(shared) - 1, dtype=bool)
    for g in intervals:
        adjacent[g.start:g.stop - 1] = True
    adjacent &= shared[1:] & shared[:-1]
    for name, track in tracks.items():
        error = 100 * (track - targets)
        centres = np.array([abs(np.median(error[g][shared[g]])) for g in intervals])
        scores[name] = centres
        lost = np.sum(np.isfinite(tracks["Dry"]) & ~np.isfinite(track))
        displaced = np.sum((scores["Dry"] < 50) & (centres > 50))
        jumps = np.sum(abs(np.diff(error)[adjacent]) > 50)
        print(f"{name}, absolute centre error {np.median(centres):.2f} cents, "
              f"p90 {np.percentile(centres, 90):.2f}, within 15 cents {np.mean(centres < 15):.2%}, "
              f"over 50 cents {sum(centres > 50)}, displaced {displaced}, lost frames {lost}, "
              f"jumps over 50 cents {jumps}/{adjacent.sum()}")

    # Each singer contributes one median, irrespective of take length.
    # Resample paired singer differences, never individual 10 ms frames.
    for ms in (20, 0):
        current = scores[f"PitchPlease {ms} ms"]
        for label in ("Baseline", "Antares"):
            reference = scores.get(f"{label} {ms} ms")
            if reference is None:
                continue
            delta = np.array([
                np.median(current[owners == singer]) - np.median(reference[owners == singer])
                for singer in np.unique(owners)
            ])
            rng = np.random.default_rng(178)
            samples = rng.choice(delta, size=(10000, len(delta))).mean(axis=1)
            lo, hi = np.percentile(samples, [2.5, 97.5])
            print(f"{ms} ms vs {label}, lower error for {sum(delta < 0)}/{len(delta)} singers, "
                  f"mean paired difference {delta.mean():.2f} cents, 95% bootstrap [{lo:.2f}, {hi:.2f}]")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    reference_options(parser)
    parser.add_argument("root", type=Path)
    parser.add_argument("plugin", type=Path)
    parser.add_argument("--pooled", action="store_true", help="Use a single Praat track across all clips")
    parser.add_argument("--baseline", type=Path)
    parser.add_argument("--antares", type=Path)
    compare(parser.parse_args())
