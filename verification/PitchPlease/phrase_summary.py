"""Summarize the paired per-note results saved by phrases.py --out."""
import argparse
from pathlib import Path

import numpy as np

from phrases import SONGS, report


def summarize(folder, songs, major):
    results = {}
    for product in ("PitchPlease", "Previous", "Classic", "Modern"):
        clips = {}
        for song in songs:
            mode = SONGS[song][0] + "major" if major else "chromatic"
            with np.load(folder / f"{song}-{mode}-{product}.npz") as data:
                clips.update({name: data[name] for name in data.files})
        names = sorted(clips)
        owners = np.concatenate([np.repeat(name.split("_")[0], len(clips[name])) for name in names])
        rows = np.vstack([clips[name] for name in names])
        if results:
            assert names == expected and np.array_equal(owners, singers)
            assert np.array_equal(rows[:, 4], results["PitchPlease"][:, 4])
            assert np.array_equal(np.isnan(rows[:, 1]), np.isnan(results["PitchPlease"][:, 1]))
        else:
            expected, singers = names, owners
            print(songs, "major" if major else "chromatic", len(names), "takes", len(set(owners)), "singers")
        results[product] = rows
        report(product, rows)
    for name, rows in list(results.items())[1:]:
        for column, limit in ((0, 15), (1, 40)):
            valid = ~np.isnan(rows[:, column])
            a = results["PitchPlease"][:, column]
            b = rows[:, column]
            hit = np.less if column == 0 else np.less_equal
            diff = 100 * (hit(a, limit).astype(float) - hit(b, limit))
            paired = [diff[(singers == s) & valid].mean() for s in np.unique(singers[valid])]
            bootstrap = np.random.default_rng(715).choice(paired, (10000, len(paired))).mean(axis=1)
            lo, hi = np.percentile(bootstrap, [2.5, 97.5])
            metric = "centre" if column == 0 else "arrival by 40 ms"
            print(f"{metric} vs {name}, equal singer mean {np.mean(paired):+.2f} pp "
                  f"95% paired bootstrap [{lo:+.2f}, {hi:+.2f}]")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("folder", type=Path)
    parser.add_argument("--songs", choices=SONGS, nargs="+", default=list(SONGS))
    args = parser.parse_args()
    for scale in (True, False):
        summarize(args.folder, args.songs, scale)
