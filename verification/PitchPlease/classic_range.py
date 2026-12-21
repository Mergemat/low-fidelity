"""Repeat the attack panel with two Classic register settings and no warm-up."""
import argparse
from pathlib import Path

import numpy as np
from pedalboard import load_plugin

from check import settling_times
from host_bench import extra_attacks
from vocals import RATE


def main(path):
    x, cases = extra_attacks()
    data = np.stack([x, x]).astype("float32")
    lowest = np.array([hz == cases[0][0] for hz, _, _ in cases])
    for vocal_range in ("Alto/Tenor", "Baritone/Bass"):
        plugin = load_plugin(str(path.resolve()))
        plugin.algorithm = "Classic"
        plugin.latency_mode = "Low Latency"
        plugin.vocal_range = vocal_range
        plugin.scale = "Chromatic"
        plugin.retune_speed_ms = 20
        assert plugin.algorithm == "Classic" and plugin.latency_mode == "Low Latency"
        assert plugin.vocal_range == vocal_range and plugin.retune_speed_ms == 20
        y = plugin(data.copy(), RATE, buffer_size=64)
        assert np.isfinite(y).all()
        times = settling_times(y[0], RATE, cases)
        print(f"{vocal_range}, {np.isfinite(times).sum()}/{len(times)} settled, "
              f"median {np.median(times):.2f} ms, E2 {np.isfinite(times[lowest]).sum()}/{lowest.sum()}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("antares", type=Path)
    main(parser.parse_args().antares)
