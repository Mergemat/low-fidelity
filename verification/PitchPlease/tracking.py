"""Measure the causal detector against vocadito v3's frame-level annotations."""
import argparse
import os
from pathlib import Path
from subprocess import run
from tempfile import TemporaryDirectory

import numpy as np
from scipy.io.wavfile import read

from vocals import ENTRY


def evaluate(root, source):
    detected_notes, truth, ids = [], [], []
    with TemporaryDirectory() as folder:
        tap = Path(folder) / "pitch.wav"
        for i in range(1, 41):
            dry = root / "Audio" / f"vocadito_{i}.wav"
            run([os.environ.get("MUD_CLI", "mud"), "render", source, "--tap", "current",
                 "--input", dry, "--out", tap, "--block", "64", "--quiet"], check=True)
            rate, result = read(tap)
            times, f0 = np.loadtxt(root / "Annotations" / "F0" / f"vocadito_{i}_f0.csv",
                                   delimiter=",", unpack=True)
            samples = np.rint(times * rate).astype(int)
            inside = (samples >= 0) & (samples < len(result))
            detected_notes.extend(result[samples[inside], 0])
            truth.extend(f0[inside])
            ids.extend([i] * inside.sum())

    note = np.array(detected_notes)
    truth = np.array(truth)
    error = 100 * abs(note - 69 - 12 * np.log2(np.maximum(1, truth) / 440))
    for name, mask in [("All", np.ones(len(note), dtype=bool)), ("Take 34", np.array(ids) == 34)]:
        sung = (truth > 0) & mask
        detected = sung & (note > 0)
        false = (note[mask & ~sung] > 0).mean()
        print(f"{name}, {sung.sum()} sung frames, within 50 cents {np.mean(error[sung] < 50):.2%}, "
              f"median detected error {np.median(error[detected]):.2f} cents, false alarms {false:.2%}, "
              f"errors above 800 cents {(error[detected] > 800).sum()}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("root", type=Path)
    parser.add_argument("--entry", type=Path, default=ENTRY)
    args = parser.parse_args()
    evaluate(args.root, args.entry)
