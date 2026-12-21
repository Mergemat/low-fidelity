"""Local, optional comparison with a user-installed AutoTune Advanced VST3.

Run each product at matched displayed retune settings. Pedalboard may compensate
plugin latency, so these rendered waveforms do not establish host latency.
"""

import argparse
from pathlib import Path

import numpy as np
from scipy.io.wavfile import read, write
from vocals import RATE, compare_colour, dataset, envelope, estimate_note


MODES = {
    "modern-live": ("Modern", "Live"),
    "modern-low": ("Modern", "Low Latency"),
    "classic-low": ("Classic", "Low Latency"),
}


def reference_options(parser):
    parser.add_argument("--reference-mode", choices=MODES, default="modern-live")
    parser.add_argument("--vocal-range", choices=["Alto/Tenor", "Baritone/Bass", "Soprano"],
                        default="Alto/Tenor")


def perform(path, x, ms, antares, mode="modern-live", vocal_range="Alto/Tenor", *, major=False, tonic="C"):
    from pedalboard import load_plugin

    plugin = load_plugin(str(path.resolve()))
    if antares:
        algorithm, latency = MODES[mode]
        plugin.algorithm = algorithm
        plugin.latency_mode = latency
        plugin.vocal_range = vocal_range
        plugin.retune_speed_ms = ms
        assert plugin.latency_mode == latency and plugin.algorithm == algorithm
        assert plugin.retune_speed_ms == ms and plugin.vocal_range == vocal_range
        print(algorithm, latency, vocal_range, end=" ")
    else:
        plugin.parameters["glide_ms"].raw_value = ms / 180
        assert abs(plugin.glide_ms - ms) < 0.001
    if major:
        root = "key" if antares else "root"
        setattr(plugin, root, tonic)
        assert getattr(plugin, root) == tonic
    scale = "Major" if major else "Chromatic"
    plugin.scale = scale
    assert plugin.scale == scale
    print(plugin.name, ms, "ms", f"{tonic} major" if major else "chromatic", flush=True)
    # Put the impulse and test tone inside the same render as the vocals.
    # This catches silence, a dry pass-through and uncompensated timing errors.
    pre = np.zeros(2 * RATE, dtype="float32")
    pre[4096] = 0.4
    pre[RATE // 2 : 3 * RATE // 2] = 0.23 * np.sin(2 * np.pi * 432 * np.arange(RATE) / RATE)
    data = np.stack([np.concatenate([pre, x])] * 2)
    out = plugin(data, RATE, buffer_size=64)
    assert out.shape == data.shape and np.isfinite(out).all()
    peak = np.argmax(np.abs(out[0, : RATE // 4])) - 4096
    hz = np.argmax(abs(np.fft.rfft(out[0, RATE : 3 * RATE // 2], RATE)))
    print(f"  Returned impulse offset {peak} samples, 432 Hz -> {hz} Hz")
    assert abs(peak) <= 1 and abs(hz - 440) <= 1
    return out[0, len(pre) :].copy()


def compare(args):
    x, frames, labels = dataset(args.mir1k, held_out=True)
    sung = labels > 0
    # Keep user-supplied listening material separate from the scored frames.
    if args.listen:
        rate, sample = read(args.listen)
        assert rate == RATE and sample.ndim == 1 and sample.dtype == np.float32
        args.out.mkdir(exist_ok=True, parents=True)
        x = np.concatenate([x, np.zeros(RATE, "float32"), sample])
    source = envelope(x, frames)
    dry = estimate_note(x, frames)
    valid = sung & np.isfinite(dry)
    shared = valid.copy()
    results = {}
    products = [("PitchPlease", args.chirp), ("Antares", args.antares)]
    if args.baseline:
        products.insert(0, ("Baseline", args.baseline))
    for ms in (20, 0):
        for name, path in products:
            y = perform(path, x, ms, name == "Antares", args.reference_mode, args.vocal_range)
            if args.listen:
                write(args.out / f"{name}-{ms}.wav", RATE, y[-len(sample) :])
            notes = estimate_note(y, frames)
            shared &= np.isfinite(notes)
            results[name, ms] = (notes, compare_colour(source, envelope(y, frames), sung))
    # Define stable regions using the input only. No rolling across clips.
    windows = np.lib.stride_tricks.sliding_window_view(dry, 5)
    stable = np.zeros_like(valid)
    stable[2:-2] = (
        (frames[4:] - frames[:-4] == 4 * 960)
        & np.lib.stride_tricks.sliding_window_view(valid, 5).all(axis=1)
        & (np.ptp(windows, axis=1) < .25)
        & (np.ptp(np.round(windows), axis=1) == 0)
    )
    stable &= shared
    print(f"{shared.sum()} shared voiced frames, {stable.sum()} steady, {valid.sum()} in dry recording")
    for (name, ms), (notes, colour) in results.items():
        delta = (notes[shared] - dry[shared]) * 100
        error = abs(notes[shared] - np.round(notes[shared])) * 100
        held = abs(notes[stable] - np.round(dry[stable])) * 100
        print(
            f"{name} {ms} ms, semitone distance median {np.median(error):.2f} cents, "
            f"p90 {np.percentile(error, 90):.2f}, moves >100 cents {sum(abs(delta) > 100)}, "
            f"lost {sum(valid & ~np.isfinite(notes))}"
        )
        print(f"  Steady input key error median {np.median(held):.2f} cents, "
              f"p90 {np.percentile(held, 90):.2f}, wrong key {sum(held > 50)}")
        print(" ", colour)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    reference_options(parser)
    parser.add_argument("mir1k", type=Path)
    parser.add_argument("chirp", type=Path)
    parser.add_argument("--baseline", type=Path, help="Earlier PitchPlease VST3 for paired scoring")
    parser.add_argument(
        "--antares", type=Path, default=Path("/Library/Audio/Plug-Ins/VST3/AutoTune Advanced.vst3")
    )
    parser.add_argument("--listen", type=Path, help="Additional mono 48 kHz float32 WAV")
    parser.add_argument("--out", type=Path)
    args = parser.parse_args()
    if bool(args.listen) != bool(args.out):
        parser.error("Supply --listen and --out together")
    compare(args)
