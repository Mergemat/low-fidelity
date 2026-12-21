"""Score sung notes and arrivals on the same lyrics in chromatic and major modes."""
import argparse
import csv
from collections import defaultdict
from dataclasses import dataclass
from pathlib import Path

import numpy as np
import parselmouth
from scipy.signal import resample_poly

from head_to_head import perform
from vocals import RATE, estimate_note

SONGS = {"row": ("C", 0), "dona": ("F", 5), "caro": ("D", 2)}
HOP = RATE // 100


@dataclass
class Take:
    name: str
    audio: np.ndarray
    notes: list


def takes(folder, annotations, song):
    scores = defaultdict(list)
    durations = {}
    with annotations.open(newline="") as f:
        for row in csv.DictReader(f, skipinitialspace=True):
            name = row["File Name"]
            if row["Type"] != "Sound" or not name.endswith((f"_{song}_straight", f"_{song}_vibrato")):
                continue
            durations[name] = float(row["Total Duration"])
            key = int(row["Ground Truth MIDI code"])
            assert (key - SONGS[song][1]) % 12 in (0, 2, 4, 5, 7, 9, 11)
            scores[name].append((float(row["Start time"]), float(row["End time"]), key))
    files = {p.stem: p for p in folder.rglob("*.wav") if p.stem in scores}
    result = []
    for name, path in sorted(files.items()):
        sound = parselmouth.Sound(str(path))
        if abs(sound.duration - durations[name]) > .05:
            print("Clock mismatch, excluding", name)
            continue
        assert sound.n_channels == 1 and sound.sampling_frequency == 44100
        audio = resample_poly(sound.values[0], 160, 147).astype("float32")
        result.append(Take(name, np.pad(audio, (0, RATE // 4)), scores[name]))
    if not result:
        raise ValueError(f"No matching recordings of {song}")
    return result


def pitch(take, signal):
    return estimate_note(signal, np.arange(0, len(take.audio), HOP))


def metrics(take, pitches):
    rows = []
    for i, (left, right, key) in enumerate(take.notes):
        start = int(np.ceil(left * 100))
        end = int(np.floor(right * 100)) + 1
        margin = (right - left) * 25
        a, b = int(np.ceil(left*100 + margin)), int(np.floor(right*100 - margin)) + 1
        if b - a < 5:
            continue
        cents = (pitches - key) * 100
        body = cents[a:b]
        valid = np.isfinite(body)
        error = abs(np.nanmedian(body)) if valid.mean() >= .5 else np.inf
        # Only score genuine changes with at least 150 ms of annotated sound.
        # Start the clock at the new Sound label, after any labelled Transition.
        arrival = np.nan
        if i and take.notes[i-1][2] != key and end-start >= 15:
            window = np.lib.stride_tricks.sliding_window_view(abs(cents[start:end]) < 15, 4)
            hits = np.flatnonzero(window.all(axis=1))
            arrival = hits[0]*10 if len(hits) else np.inf
        jumps = np.sum(abs(np.diff(body)) > 50)
        rows.append((error, arrival, jumps, np.mean(abs(body) < 15), left))
    return np.asarray(rows)


def report(label, rows):
    e, arrival, jumps, body, _ = np.asarray(rows).T
    ms = arrival[~np.isnan(arrival)]
    q = np.percentile(ms, [50, 90], method="inverted_cdf")
    print(f"{label}: centres {sum(e<15)}/{len(e)} ({np.mean(e<15):.2%}), "
          f"over 50 or lost {sum(e>50)}, body {body.mean():.2%}, jumps {sum(jumps):g}, "
          f"arrival median/p90 {q[0]:g}/{q[1]:g} ms, by 40 ms {sum(ms<=40)}/{len(ms)} "
          f"({np.mean(ms<=40):.2%}), never {sum(~np.isfinite(ms))}", flush=True)


def render_batch(batch, path, mode, major, song, ms):
    # Match the vocal range to the score's register before hearing the output.
    register = "Baritone/Bass" if min(k for _, _, k in batch[0].notes) < 55 else "Alto/Tenor"
    wet = perform(path, np.concatenate([t.audio for t in batch]), ms, mode is not None,
                  mode, register, major=major, tonic=SONGS[song][0])
    offset = 0
    for t in batch:
        yield t, wet[offset:offset+len(t.audio)]
        offset += len(t.audio)


def evaluate(args):
    for song in args.songs:
        data = takes(args.root, args.annotations, song)
        print(song, len(data), "takes", len(set(t.name.split("_")[0] for t in data)), "singers")
        products = [("PitchPlease", args.plugin, None), ("Previous", args.baseline, None),
                    ("Classic", args.antares, "classic-low"), ("Modern", args.antares, "modern-live")]
        for major in (False, True):
            for label, path, mode in products:
                if not path:
                    continue
                rows = {}
                for low in [False, True]:
                    batch = [t for t in data if (min(k for _, _, k in t.notes) < 55) == low]
                    if not batch:
                        continue
                    for t, wet in render_batch(batch, path, mode, major, song, args.retune):
                        rows[t.name] = metrics(t, pitch(t, wet))
                key = SONGS[song][0] + "major" if major else "chromatic"
                name = f"{song}-{key}-{label}"
                report(name, np.vstack(list(rows.values())))
                if args.out:
                    args.out.mkdir(exist_ok=True, parents=True)
                    np.savez(args.out / name, **rows)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("root", type=Path)
    parser.add_argument("annotations", type=Path)
    parser.add_argument("plugin", type=Path)
    parser.add_argument("--baseline", type=Path)
    parser.add_argument("--antares", type=Path)
    parser.add_argument("--songs", nargs="+", choices=SONGS, default=list(SONGS))
    parser.add_argument("--out", type=Path)
    parser.add_argument("--retune", type=int, default=0)
    evaluate(parser.parse_args())
