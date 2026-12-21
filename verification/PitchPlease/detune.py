"""Move stable, in-tune MIR-1K vocals about 30 cents sharp and flat.

Measure recovery against the original key at matched instants in the
performance. Varispeed also changes duration and spectral envelope.
"""
import argparse
from pathlib import Path

import numpy as np
from scipy.signal import resample_poly

from head_to_head import perform, reference_options
from vocals import HERE, RATE, estimate_note, read_clips


PANELS = {"extra": 90, "audit": 76, "recovery": 110, "confirmation": 180}


def clip_names(root, panel):
    original = (HERE / "clips.txt").read_text().splitlines()
    if panel is None:
        return original[19:]
    previous = set(original)
    for name, size in PANELS.items():
        clips = (HERE / f"{name}-clips.txt").read_text().splitlines()
        assert len(clips) == len(set(clips)) == size and previous.isdisjoint(clips)
        if name == "extra":
            songs = {clip.rsplit("_", 1)[0] for clip in original}
            assert all(clip.rsplit("_", 1)[0] not in songs for clip in clips)
        if panel == name:
            return clips
        previous.update(clips)
    if panel != "remaining":
        raise ValueError(f"Unknown panel {panel}")
    available = {p.stem for p in (root / "Wavfile").glob("*.wav")}
    names = sorted(available - previous)
    if len(previous) != 494 or len(names) != 506:
        raise ValueError("Expected the remaining 506 MIR-1K clips after excluding the 494 listed recordings")
    return names


def probes(root, panel):
    names = clip_names(root, panel)
    voice, frames, labels = read_clips(root, names)
    clip = np.cumsum(np.r_[False, np.diff(frames) > RATE // 50])
    assert clip[-1] + 1 == len(names)
    dry = estimate_note(voice, frames)
    # Use five unshifted observations around the test point, all on one
    # note and close enough that the shift leaves a unique chromatic key.
    windows = np.lib.stride_tricks.sliding_window_view
    key = np.round(dry[2:-2])
    steady = (
        (frames[4:] - frames[:-4] == 4 * (RATE // 50))
        & (abs(windows(dry, 5) - key[:, None]) < .16).all(axis=1)
        & (abs(windows(labels, 5) - key[:, None]) < .20).all(axis=1)
    )
    times = frames[2:-2][steady]
    targets = key[steady]
    selected = clip[2:-2][steady]
    owners = np.array([name.split("_")[0] for name in names])[selected]
    # The first MIR-1K frame is centred 20 ms into each recording.
    origins = frames[np.r_[True, np.diff(frames) > RATE // 50]] - RATE // 50
    locations = [(names[i], (time - origins[i]) / RATE) for i, time in zip(selected, times)]
    assert len(times) > 0
    print(f"{len(times)} steady frames before detuning")
    # 58/57 gives 30.11 cents. Pair the inverse ratios and remap each
    # timestamp, including the silent gaps separating recordings.
    for up, down in [(58, 57), (57, 58)]:
        x = resample_poly(voice, up, down)
        at = np.rint(times * up / down).astype(int)
        print(f"Input change {1200 * np.log2(down / up):+.2f} cents")
        yield x, at, targets, owners, locations


def evaluate(args):
    products = [("PitchPlease", args.plugin)]
    if args.baseline:
        products.insert(0, ("Baseline", args.baseline))
    if args.antares:
        products.append(("Antares", args.antares))

    results = {}
    tests = probes(args.root, args.panel)
    for audio, frames, targets, owners, locations in tests:
        def score(name, y):
            signed = 100 * (estimate_note(y, frames) - targets)
            error = abs(signed)
            results.setdefault(name, []).append(error)
            median, p90 = np.nanpercentile(error, [50, 90])
            print(f"{name}, median/p90 {median:.2f}/{p90:.2f} cents, "
                  f"within 15 cents {np.mean(error < 15):.2%}, "
                  f"over 50 cents {sum(error > 50)}, lost {sum(~np.isfinite(error))}")
            if args.show_misses:
                for index in np.flatnonzero((error > 50) | ~np.isfinite(error)):
                    clip, seconds = locations[index]
                    print(f"  {clip} at {seconds:.2f} s dry, target MIDI {int(targets[index])}, "
                          f"error {signed[index]:+.1f} cents")

        score("Detuned", audio)
        for ms in args.retune:
            for name, path in products:
                y = perform(path, audio, ms, name == "Antares", args.reference_mode, args.vocal_range)
                score(f"{name} {ms} ms", y)

    summarize(results, owners, args.retune, [name for name, _ in products])
    if args.check:
        check_targets(results, args.targets)


def summarize(results, owners, speeds, products):
    # Sharp and flat versions of each observation belong to the same singer.
    # Keep all observations from a singer together for paired resampling.
    by_singer = {}
    for name, runs in results.items():
        errors = np.array(runs)
        hits = errors < 15
        rates = np.array([hits[:, owners == singer].mean() for singer in np.unique(owners)])
        by_singer[name] = rates
        print(f"{name} pooled {hits.sum()}/{hits.size} ({hits.mean():.2%}), "
              f"mean across {len(rates)} singers {rates.mean():.2%}, "
              f"over 50 cents {np.sum(errors > 50)}, lost {np.sum(~np.isfinite(errors))}")

    def paired(ms, other, reference_ms):
        label = f"{other} {reference_ms} ms"
        delta = 100 * (by_singer[f"PitchPlease {ms} ms"] - by_singer[label])
        draws = np.random.default_rng(178).choice(delta, size=(10000, len(delta)))
        lo, hi = np.percentile(draws.mean(axis=1), [2.5, 97.5])
        print(f"{ms} ms vs {label}, mean difference {delta.mean():+.2f} percentage points, "
              f"95% bootstrap [{lo:+.2f}, {hi:+.2f}]")

    for ms in speeds:
        for other in products:
            if other != "PitchPlease":
                paired(ms, other, ms)
    # The 0 ms Classic and 20 ms PitchPlease attack medians were similar.
    # Report this sensitivity check separately from matching knob values.
    if "Antares" in products and 0 in speeds and 20 in speeds:
        paired(20, "Antares", 0)


def check_targets(results, strict):
    errors = np.array(results["PitchPlease 20 ms"])
    if not np.isfinite(errors).all() or np.any(errors > 50):
        raise SystemExit("Lost pitch or exceeded half a semitone at 20 ms")
    required = .97 if strict else .94
    rate = np.mean(errors < 15)
    if rate < required:
        raise SystemExit(f"Recovery {rate:.2%} at 20 ms, required ≥{required:.0%}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    reference_options(parser)
    parser.add_argument("root", type=Path)
    parser.add_argument("plugin", type=Path)
    panel = parser.add_mutually_exclusive_group()
    panel.add_argument("--extra", dest="panel", action="store_const", const="extra",
                       help="Test 90 clips from other songs")
    panel.add_argument("--audit", dest="panel", action="store_const", const="audit",
                       help="Test 76 boundary audit clips")
    panel.add_argument("--recovery", dest="panel", action="store_const", const="recovery",
                       help="Test the 110 recovery development clips")
    panel.add_argument("--confirmation", dest="panel", action="store_const", const="confirmation",
                       help="Test 180 further clips from 18 singers")
    panel.add_argument("--remaining", dest="panel", action="store_const", const="remaining",
                       help="Test all 506 MIR-1K clips outside the five lists")
    parser.add_argument("--retune", type=int, choices=(20, 0), nargs="+", default=[20, 0])
    parser.add_argument("--show-misses", action="store_true", help="Locate large errors in the original recordings")
    parser.add_argument("--check", action="store_true", help="Check the 20 ms build for large errors and lost pitch")
    parser.add_argument("--targets", action="store_true", help="Require 97%% recovery at 20 ms, implies --check")
    parser.add_argument("--baseline", type=Path)
    parser.add_argument("--antares", type=Path)
    args = parser.parse_args()
    if args.targets:
        args.check = True
    if len(set(args.retune)) != len(args.retune) or (args.check and 20 not in args.retune):
        parser.error("List each speed once and include 20 ms when checking the build")
    evaluate(args)
