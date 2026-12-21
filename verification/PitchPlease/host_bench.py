"""Compare VST3 response and callback cost in one local JUCE host."""
import argparse
from pathlib import Path
import re
from subprocess import run
from tempfile import TemporaryDirectory

import numpy as np
from scipy.signal import correlate, hilbert

from check import attack_probes, estimate, settling_times
from head_to_head import MODES
from quality import harmonic_errors, harmonic_probes
from vocals import RATE, dataset


BLOCK = 64
WARMUP = 2400 * BLOCK


def measure(exe, plugin, ms, folder, audio, trace=None, paced=False, mode=None):
    source, output = folder / "input.f32", folder / "output.f32"
    warm = np.zeros(WARMUP, dtype="float32")
    warm[4096] = .4
    warm[RATE:2*RATE] = .25 * np.sin(2*np.pi*432*np.arange(RATE)/RATE)
    # Leave room to trim the host-reported delay in the final block.
    signal = np.concatenate([warm, audio, np.zeros((-len(audio)) % BLOCK + 4096)])
    signal.astype("float32").tofile(source)
    command = [exe.resolve(), plugin.resolve(), str(ms), source, output]
    if trace is not None:
        command.append(trace)
    if mode:
        command.append(f"--mode={mode}")
    if paced:
        command.append("--paced")
    proc = run(command, capture_output=True, text=True)
    if proc.returncode:
        raise RuntimeError(proc.stderr[-500:] or proc.stdout[-500:])
    row = next(line for line in proc.stdout.splitlines() if line.startswith("BENCH "))
    latency = int(re.search(r"latency (\d+) samples", row)[1])
    y = np.fromfile(output, dtype="float32")
    assert len(y) == len(signal) and np.isfinite(y).all()
    delay = np.argmax(abs(y[:RATE//2])) - 4096
    tone = y[72000:90000]
    hz = np.argmax(abs(np.fft.rfft(tone * np.hanning(len(tone)), RATE)))
    assert delay == latency and latency <= 4096, (delay, latency)
    assert abs(hz - 440) <= 1 and np.std(tone) > .05, hz
    return y[WARMUP+latency:WARMUP+latency+len(audio)], latency, row


def envelope_delay(host, path, folder, mode, ms):
    # A click can go straight through on the unvoiced path. Also check
    # changes in loudness while the shifted, pitched voice is active.
    t = np.arange(3 * RATE) / RATE
    phase = np.array([.1, .9, 2.1, 2.7])
    depth = np.array([.035, .04, .025, .024])
    modulation = 2*np.pi*np.outer([3, 7, 13, 19], t) + phase[:, None]
    amplitude = .24 + np.sum(depth[:, None] * np.sin(modulation), axis=0)
    keys = np.array([45, 52, 57, 64, 69, 76])
    targets = np.repeat(440 * 2**((keys - 69) / 12), 2)
    frequencies = targets * 2**(np.tile([-.3, .3], len(keys)) / 12)
    tones = amplitude * np.sin(2*np.pi*frequencies[:, None]*t)
    wet, delay, _ = measure(host, path, ms, folder, tones.ravel(), mode=mode)
    trim, span = RATE // 2, RATE // 50
    # Every candidate window covers two complete seconds. The integer
    # modulation frequencies give them identical energy and mean.
    dry = amplitude[trim-span:-trim+span] - .24
    norm = np.linalg.norm(dry[span:-span])
    lags, correlations = [], []
    for target, row in zip(targets, wet.reshape(tones.shape)):
        actual = estimate(row[trim:-trim], RATE, target)
        assert abs(1200 * np.log2(actual / target)) < 10, (target, actual)
        envelope = abs(hilbert(row))[trim:-trim]
        envelope -= envelope.mean()
        match = correlate(dry, envelope, mode="valid") / (norm * np.linalg.norm(envelope))
        peak = np.argmax(match)
        assert 0 < peak < len(match) - 1 and match[peak] > .9
        lags.append(span - peak + delay)
        correlations.append(match[peak])
    lag_ms = np.array(lags) * 1000 / RATE
    print(f"{ms} ms, {delay} samples fixed delay, 12 tones, envelope lag including fixed plugin delay, "
          f"min/median/max {min(lag_ms):.3f}/{np.median(lag_ms):.3f}/{max(lag_ms):.3f} ms, "
          f"minimum correlation {min(correlations):.4f}")


def summarize(name, rows):
    def median(field):
        return np.median([float(re.search(rf" {re.escape(field)} ([\d.]+)", row)[1])
                          for row in rows])

    calls = sum(int(re.search(r"(\d+) callbacks", row)[1]) for row in rows)
    misses = sum(int(re.search(r"misses (\d+)", row)[1]) for row in rows)
    tail = median("p99.9")
    budget = 1e6 * BLOCK / RATE
    label = f"medians of {len(rows)} runs" if len(rows) > 1 else "one run"
    print(f"{name}, {label}, mean {median('mean'):.2f} µs, "
          f"p99 {median('p99'):.2f} µs, p99.9 {tail:.2f} µs ({tail/budget:.2%}), "
          f"misses {misses}/{calls}")
    return misses, tail / budget


def profile_times(name, traces):
    # Stack identical passages by callback index. The median at each
    # position highlights repeatable spikes without changing the deadline.
    wall, cpu = np.stack(traces, axis=1)
    threshold = .05 * 1e6 * BLOCK / RATE
    over = wall > threshold
    repeat = over.sum(axis=0)
    wall_tail, cpu_tail = [np.percentile(values, 99.9, method="inverted_cdf")
                           for values in (wall, cpu)]
    slowest = np.unravel_index(wall.argmax(), wall.shape)
    print(f"{name}, diagnostic pooled p99.9 wall {wall_tail:.2f} µs, thread CPU "
          f"{cpu_tail:.2f} µs, {over.sum()}/{wall.size} above 5% wall budget, "
          f"{np.sum(repeat > len(traces)/2)} positions over in a majority of runs, "
          f"slowest callback {wall[slowest]:.2f} µs wall / {cpu[slowest]:.2f} µs CPU")


def extra_attacks():
    # A separate panel of off-A notes, detunings and starting phases.
    rng = np.random.default_rng(7321)
    return attack_probes(RATE, [
        (440 * 2**((key - 69) / 12), cents, rng.uniform(0, 2*np.pi))
        for key in (40, 47, 52, 55, 60, 65, 71, 79)
        for cents in (-39, -21, 21, 39) for _ in range(3)
    ])


def main(args, folder):
    products = [("Current", args.plugin, None)]
    if args.baseline:
        products.insert(0, ("Previous", args.baseline, None))
    if args.antares:
        for mode in args.modes:
            products.append((mode, args.antares, mode))

    tones, cases = attack_probes(RATE)
    harmonics, targets, levels = harmonic_probes(RATE)
    extra, panel = extra_attacks()
    for name, path, mode in products:
        for ms in (0, 20):
            y, latency, _ = measure(args.host, path, ms, folder, np.r_[tones, harmonics, extra], mode=mode)
            times = settling_times(y[:len(tones)], RATE, cases)
            primary_median = np.median(times)
            primary_settled = np.isfinite(times).all()
            print(f"{name} {ms} ms, delay compensated, median {np.median(times):.2f} ms, "
                  f"worst {max(times):.2f} ms, settled {np.isfinite(times).sum()}/{len(times)}")
            # Project at the measured fundamental so a small tuning offset
            # does not masquerade as attenuation of the upper harmonics.
            wet = y[len(tones):-len(extra)].reshape(len(targets), RATE)
            measured = np.array([estimate(row[RATE//2:], RATE, target)
                                 for row, target in zip(wet, targets)])
            error = abs(1200 * np.log2(measured / targets))
            colour = harmonic_errors(wet, RATE, measured, levels)
            print(f"{name} {ms} ms, steady error median/max {np.median(error):.3f}/"
                  f"{max(error):.3f} cents, partial level error median/max "
                  f"{np.median(colour):.3f}/{max(colour):.3f} dB")
            times = settling_times(y[-len(extra):], RATE, panel)
            print(f"{name} {ms} ms, extra panel, median {np.median(times):.2f} ms, "
                  f"p90 {np.sort(times)[int(np.ceil(.9*len(times)))-1]:.2f} ms, "
                  f"settled {np.isfinite(times).sum()}/{len(times)}", flush=True)
            if not np.isfinite(times).all():
                missed = [round(hz, 2) for (hz, _, _), time in zip(panel, times)
                          if not np.isfinite(time)]
                print(f"{name} {ms} ms, unsettled by target frequency (Hz): "
                      f"{ {hz: missed.count(hz) for hz in sorted(set(missed))} }")
            if args.check and name == "Current":
                if latency != 0 or not primary_settled or not np.isfinite(times).all():
                    raise SystemExit("Nonzero fixed delay or unsettled attack")
                if ms == 20 and max(primary_median, np.median(times)) >= 25:
                    raise SystemExit("Median settling time reached 25 ms on an attack panel")

    for name, path, mode in products:
        print(name, end=" ", flush=True)
        envelope_delay(args.host, path, folder, mode, args.timing_retune)

    if not args.repeats:
        return
    voice, _, _ = dataset(args.mir1k, held_out=True)
    runs = {name: [] for name, _, _ in products}
    traces = {name: [] for name, _, _ in products}
    trace = folder / "timing.f64" if args.profile else None
    # Keep warmup, probe tones, file I/O and pitch scoring out of the timing.
    for i in range(args.repeats):
        for name, path, mode in (products if i % 2 == 0 else reversed(products)):
            y, _, row = measure(args.host, path, args.timing_retune, folder,
                                voice[:BLOCK*30000], trace, args.paced, mode)
            assert np.std(y) > .01 and np.std(y-voice[:len(y)]) > .001
            if trace is not None:
                traces[name].append(np.fromfile(trace, dtype="float64").reshape(2, 30000))
                trace.unlink()
            runs[name].append(row)
            print(name, row, flush=True)
    summaries = {name: summarize(name, rows) for name, rows in runs.items()}
    if args.profile:
        for name, passes in traces.items():
            profile_times(name, passes)
    misses, tail_share = summaries["Current"]
    if args.check and misses:
        raise SystemExit("Processing exceeded the callback budget")
    if args.targets and tail_share > .05:
        raise SystemExit(f"Median run p99.9 used {tail_share:.2%} of the budget, target ≤5%")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("host", type=Path)
    parser.add_argument("mir1k", type=Path)
    parser.add_argument("plugin", type=Path)
    parser.add_argument("--baseline", type=Path)
    parser.add_argument("--antares", type=Path)
    parser.add_argument("--modes", nargs="+", choices=MODES)
    parser.add_argument("--timing-retune", type=int, choices=(0, 20), default=20,
                        help="Retune setting for the envelope and callback measurements")
    parser.add_argument("--repeats", type=int, default=6)
    parser.add_argument("--check", action="store_true", help="Require zero delay and misses, and sub-25 ms medians")
    parser.add_argument("--targets", action="store_true", help="Also enforce 5%% p99.9 budget use, implies --check")
    parser.add_argument("--profile", action="store_true", help="Also time CPU use on the processing thread")
    parser.add_argument("--paced", action="store_true", help="Schedule each voice block at its real-time deadline on macOS")
    args = parser.parse_args()
    if args.modes and (not args.antares or len(set(args.modes)) != len(args.modes)):
        parser.error("Use --modes with --antares and list each mode only once")
    args.modes = args.modes or ["modern-live"]
    if args.targets:
        args.check = True
    if args.repeats < 0 or ((args.profile or args.paced or args.targets) and args.repeats < 1):
        parser.error("Use a nonnegative repeat count, or at least one run with --profile, --paced or --targets")
    with TemporaryDirectory() as work:
        main(args, Path(work))
