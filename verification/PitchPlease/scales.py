"""Compare the centre of each VocalSet scale note to its written score."""
import argparse
import csv
from collections import defaultdict
from pathlib import Path

import numpy as np
import parselmouth
from scipy.signal import resample_poly

from head_to_head import perform
from vocals import RATE, estimate_note


def passages(root, annotations, *, included=None):
    # Extended 1 has repeated headers with whitespace and an empty trailing
    # field. Use the published column names, ignoring the extra field.
    score = defaultdict(list)
    durations = {}
    with annotations.open(newline="") as f:
        rows = csv.reader(f)
        names = [s.strip() for s in next(rows)]
        for row in rows:
            info = dict(zip(names, row))
            name = info["File Name"]
            if info["Type"] == "Sound" and name.endswith(
                ("_scales_belt_a", "_scales_straight_a", "_scales_vibrato_a")
            ):
                durations[name] = float(info["Total Duration"])
                score[name].append((float(info["Start time"]), float(info["End time"]),
                                    int(info["Ground Truth MIDI code"])))
    assert len(score) == 56 and all(len(notes) == 17 for notes in score.values())
    paths = {p.stem: p for p in root.rglob("*.wav") if p.stem in score}
    audio, clips, groups, targets, styles, owners = [], [], [], [], [], []
    offset = 0
    for name, notes in sorted(score.items()):
        sound = parselmouth.Sound(str(paths[name]))
        assert sound.sampling_frequency == 44100 and sound.n_channels == 1
        # The three m9 files have annotations twice the audio duration.
        # Reject mismatched clocks before measuring any pitch.
        if abs(sound.duration - durations[name]) > .05:
            print(f"Skipping {name}, duration {sound.duration:.3f} s vs {durations[name]:.3f} s")
            continue
        if included is not None:
            included.append(name)
        voice = resample_poly(sound.values[0], 160, 147).astype("float32")
        voice = np.pad(voice, (0, RATE // 4))
        audio.append(voice)
        samples = []
        for left, right, target in notes:
            # Use the middle half to keep attacks and releases separate.
            # Require five frame centres, set entirely from the score.
            margin = (right - left) / 4
            first = int(np.ceil(100 * (left + margin)))
            last = int(np.floor(100 * (right - margin)))
            if last - first < 4:
                continue
            span = np.arange(first, last + 1) * (RATE // 100)
            assert span[0] >= 0 and span[-1] < len(voice) - RATE // 4
            samples.extend(span)
            groups.append(slice(len(targets), len(targets) + len(span)))
            targets.extend([target] * len(span))
            styles.append(name.split("_")[2])
            owners.append(name.split("_")[0])
        clips.append((slice(offset, offset + len(voice)), np.array(samples)))
        offset += len(voice)
    return np.concatenate(audio), clips, groups, np.array(targets), np.array(styles), np.array(owners)


def compare(args):
    x, clips, groups, targets, styles, owners = passages(args.root, args.annotations)
    if args.major:
        assert set(targets % 12) <= {0, 2, 4, 5, 7, 9, 11}

    def measure(y):
        return np.concatenate([estimate_note(y[clip], indices) for clip, indices in clips])

    tracks = {"Dry": measure(x)}
    products = [("PitchPlease", args.plugin, None), ("Previous", args.baseline, None),
                ("Classic", args.antares, "classic-low"), ("Modern", args.antares, "modern-live")]
    for name, path, mode in products:
        if path:
            tracks[name] = measure(perform(path, x, args.retune, mode is not None, mode, major=args.major))
    scores = {}
    for name, track in tracks.items():
        errors = 100 * (track - targets)
        # Score the same notes for everyone. Require at least half of
        # their frames to be voiced. Count a lost note as a failed note.
        centres = np.array([abs(np.nanmedian(errors[g])) if
                            np.isfinite(errors[g]).mean() >= .5 else np.inf for g in groups])
        scores[name] = centres
        for style in ["all", "belt", "straight", "vibrato"]:
            idx = np.ones(len(styles), dtype=bool) if style == "all" else styles == style
            e = centres[idx]
            displaced = (scores["Dry"][idx] < 50) & (e > 50)
            print(f"{name} {style}, within 15 cents {sum(e < 15)}/{len(e)} ({np.mean(e < 15):.2%}), "
                  f"median/p90 {np.median(e):.2f}/{np.percentile(e, 90):.2f} cents, "
                  f"over 50 or lost {sum(e > 50)}, displaced or lost {sum(displaced)}, "
                  f"lost {sum(~np.isfinite(e))}")
    singers = np.unique(owners)
    print(f"{len(singers)} singers, {len(clips)}/56 takes, "
          f"{len(groups)}/{17*len(clips)} notes long enough")
    for name, errors in scores.items():
        if name in ("Dry", "PitchPlease"):
            continue
        diff = 100 * ((scores["PitchPlease"] < 15).astype(float) - (errors < 15))
        paired = np.array([diff[owners == singer].mean() for singer in singers])
        means = np.random.default_rng(92).choice(paired, (10000, len(paired))).mean(axis=1)
        low, high = np.percentile(means, [2.5, 97.5])
        print(f"PitchPlease minus {name}, within 15 cents by singer {paired.mean():+.2f} pp, "
              f"95% paired bootstrap [{low:+.2f}, {high:+.2f}]")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("root", type=Path)
    parser.add_argument("annotations", type=Path)
    parser.add_argument("plugin", type=Path)
    parser.add_argument("--baseline", type=Path)
    parser.add_argument("--antares", type=Path)
    parser.add_argument("--retune", type=int, default=0)
    parser.add_argument("--major", action="store_true", help="Supply C major to every tuner")
    compare(parser.parse_args())
