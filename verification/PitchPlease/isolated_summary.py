"""Summarize matched isolated slides without dropping failed arrivals."""
import argparse
from pathlib import Path

import numpy as np


def compare(paths, check):
    panels = []
    for path in paths:
        with np.load(path) as data:
            panel = {name: values for name, values in data.items()}
        assert panel["labels"].shape == (240, 4)
        assert all(set(panel) == set(other) for other in panels)
        if any(np.array_equal(panel["labels"], other["labels"]) for other in panels):
            raise ValueError("Duplicate slide set")
        panels.append(panel)
    for scale in ("major", "chromatic"):
        times = {}
        for label in ("PitchPlease", "Previous", "Classic", "Modern"):
            key = f"{label}-{scale}"
            if key not in panels[0]:
                continue
            ms = np.concatenate([p[key] for p in panels])
            assert ms.shape == (240*len(panels),) and (ms >= 0).all()
            times[label] = ms
            q = np.percentile(ms, [50, 90], method="inverted_cdf")
            print(f"{scale} {label}, {sum(ms <= 40)}/{len(ms)} by 40 ms, "
                  f"median/p90 {q[0]:.2f}/{q[1]:.2f} ms, missing {sum(~np.isfinite(ms))}")
        for label, ms in list(times.items())[1:]:
            # Both directions, all three durations and all four trials
            # for one interval stay together when resampling a panel.
            diff = 100*((times["PitchPlease"] <= 40).astype(float) - (ms <= 40))
            by_pair = diff.reshape(len(panels), 10, 24).mean(axis=2)
            rng = np.random.default_rng(719)
            means = np.mean([rng.choice(row, (10000, 10)).mean(axis=1) for row in by_pair], axis=0)
            lo, hi = np.percentile(means, [2.5, 97.5])
            print(f"  vs {label}, by 40 ms {diff.mean():+.2f} pp, "
                  f"paired 95% interval [{lo:+.2f}, {hi:+.2f}]")
        if check:
            # Require correct sustained arrivals on every clip, including
            # the two near-boundary cases in D major, and protect the tails.
            for panel in panels:
                ms = panel[f"PitchPlease-{scale}"]
                assert np.isfinite(ms).all(), f"Missed {scale} target"
                p90 = np.percentile(ms, 90, method="inverted_cdf")
                assert p90 <= (44 if scale == "major" else 48), f"Slow {scale} slides"


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("panels", type=Path, nargs="+", help="Files written by isolated.py --out")
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    compare(args.panels, args.check)
