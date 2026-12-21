"""Separate target choice from pitch correction with a known-score MIDI control."""
import argparse
import ctypes as ct
import csv
import os
from pathlib import Path
from subprocess import run
from tempfile import TemporaryDirectory

import numpy as np

from calibrate import settings
from scales import passages
from vocals import RATE, ENTRY, estimate_note

HERE = Path(__file__).resolve().parent


def evaluate(args):
    x, clips, groups, targets, _, owners = passages(args.root, args.annotations, included=args.names)
    frames = np.concatenate([c.start + points for c, points in clips])
    pre = np.zeros(2 * RATE, "f")
    pre[4096] = .4
    pre[RATE//2:3*RATE//2] = .23 * np.sin(2*np.pi*432*np.arange(RATE)/RATE)
    audio = np.concatenate([pre, x])

    def centres(track):
        return np.array([np.nanmedian(track[g]) if np.isfinite(track[g]).mean() >= .5
                         else np.nan for g in groups])

    def measure(signal):
        return centres(np.concatenate([estimate_note(signal[c], p) for c, p in clips]))

    dry = measure(x)
    score = centres(targets)
    if args.plugin:
        from pedalboard import load_plugin
        # Select three qualifying notes per take before scoring the rest.
        selected = np.zeros(len(groups), bool)
        offsets = []
        for clip, _ in clips:
            ids = [i for i, g in enumerate(groups) if clip.start <= frames[g.start] < clip.stop]
            selected[ids[3:]] = True
            offsets.append(settings((dry - score)[ids[:3]]))
        for scale in ("Chromatic", "Major"):
            hits = []
            for calibrated in (False, True):
                plugin = load_plugin(str(args.plugin.resolve()))
                plugin.scale = scale
                plugin.parameters["glide_ms"].raw_value = 0
                values = []
                for (clip, points), config in zip(clips, offsets):
                    ref, shift = config if calibrated else (440, 0)
                    plugin.parameters["reference_hz"].raw_value = (ref - 415) / 51
                    plugin.parameters["transpose"].raw_value = (shift + 12) / 24
                    assert abs(plugin.reference_hz - ref) < .01 and abs(plugin.transpose - shift) < .001
                    data = np.concatenate([pre, x[clip]])
                    wet = plugin(np.stack([data, data]), RATE, buffer_size=64, reset=True)
                    values.append(estimate_note(wet[0, len(pre):], points))
                error = abs(centres(np.concatenate(values)) - score) * 100
                hits.append(error < 15)
                e = error[selected]
                print(scale, "calibrated" if calibrated else "baseline",
                      f"{sum(e < 15)}/{len(e)} within 15 cents, {sum(e > 50)} over 50, "
                      f"{sum(~np.isfinite(e))} lost, p90 {np.nanpercentile(e, 90):.2f}")
            before, after = hits
            print("Recovered", sum(selected & ~before & after), "regressed", sum(selected & before & ~after))
            delta = after.astype(int) - before.astype(int)
            by_singer = [delta[selected & (owners == s)].mean() for s in np.unique(owners)]
            print("Singer mean change in percentage points", round(100 * np.mean(by_singer), 2))
        return

    events = {}
    with args.annotations.open(newline="") as f:
        for row in csv.reader(f):
            if row[0].endswith(("_scales_belt_a", "_scales_straight_a", "_scales_vibrato_a")) and row[12] == "Sound":
                events.setdefault(row[0], []).append((float(row[9]), float(row[10]), int(row[22])))
    midi = np.zeros((len(audio)+63)//64, "i")
    # Use exactly the names retained by passages after checking recording clocks.
    for name, (clip, _) in zip(args.names, clips, strict=True):
        for start, end, key in events[name]:
            first, last = np.rint((np.array([start, end])*RATE + clip.start + len(pre))/64).astype(int)
            midi[first:last] = key
    blocks = (frames + len(pre)) // 64
    assert np.array_equal(midi[blocks], targets)
    with TemporaryDirectory() as folder:
        dst = Path(folder)
        run([os.environ.get("MUD_CLI", "mud"), "portable", ENTRY, "--out", dst/"export", "--quiet"], check=True)
        run(["clang++", "-O3", "-ffp-contract=on", "-fno-math-errno", "-fno-trapping-math", "-std=c++17",
             "-I", dst/"export/generated", HERE/"guide.cpp", "-dynamiclib", "-o", dst/"guide.dylib"], check=True)
        lib = ct.CDLL(str(dst/"guide.dylib"))
        lib.render.argtypes = [ct.c_void_p]*4 + [ct.c_int]*2
        for mode, name in enumerate(("Chromatic", "C major", "Written MIDI")):
            wet = np.empty_like(audio)
            taps = np.empty((len(midi), 3), "f")
            if lib.render(audio.ctypes.data, wet.ctypes.data, midi.ctypes.data, taps.ctypes.data, len(audio), mode):
                raise RuntimeError("DSP fault")
            key = taps[blocks, 1]
            majority = np.array([np.mean(key[g] == targets[g]) > .5 for g in groups])
            error = abs(measure(wet[len(pre):]) - score) * 100
            hit = error < 15
            print(name, f"{sum(hit)}/{len(hit)} within 15 cents, {sum(error > 50)} over 50, "
                  f"{sum(~np.isfinite(error))} lost, p90 {np.nanpercentile(error, 90):.2f}, "
                  f"{sum(~hit & ~majority)} misses without majority target")
            if mode == 2:
                assert majority.all()
                for label, ok in previous:
                    print(label, "misses recovered by MIDI", sum(~ok & hit))
            else:
                allowed = np.arange(24, 96)
                if mode == 1:
                    allowed = allowed[np.isin(allowed % 12, [0, 2, 4, 5, 7, 9, 11])]
                nearest = allowed[np.argmin(abs(dry[:, None] - allowed), axis=1)]
                print("Misses closer to another allowed note in dry audio", sum(~hit & (nearest != score)))
                if mode == 0:
                    previous = []
                previous.append((name, hit))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("root", type=Path)
    parser.add_argument("annotations", type=Path)
    parser.add_argument("--plugin", type=Path, help="Run the three-note calibration test on this VST3 instead")
    args = parser.parse_args()
    args.names = []
    evaluate(args)
