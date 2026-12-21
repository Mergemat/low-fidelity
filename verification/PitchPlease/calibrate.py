"""Estimate input tuning from three or more dry, held notes with known MIDI numbers."""
import argparse
from pathlib import Path

import numpy as np
import parselmouth


def settings(errors):
    """Offsets are measured minus intended pitch, in semitones at A440."""
    if len(errors) < 3 or not np.isfinite(errors).all():
        raise ValueError("Need at least three measurable notes")
    offset = np.clip(np.median(errors), -1, 1)
    reference = np.clip(440 * 2 ** (offset / 12), 415, 466)
    return float(reference), float(-12 * np.log2(reference / 440))


def measure(path, key):
    voice = parselmouth.Sound(str(path))
    if voice.n_channels != 1 or not 0 <= key <= 127:
        raise ValueError("Use mono recordings and MIDI numbers from 0 through 127")
    pitch = voice.to_pitch(time_step=.01, pitch_floor=65, pitch_ceiling=900)
    hz = pitch.selected_array["frequency"]
    hz = hz[hz > 0]
    if len(hz) < 20:
        raise ValueError(f"Need at least 200 ms of voiced sound in {path}")
    notes = 69 + 12 * np.log2(hz / 440)
    centre = np.median(notes)
    if abs(centre - key) > 2:
        raise ValueError(f"Check the supplied note and octave for {path}")
    return centre - key


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--note", nargs=2, action="append", metavar=("MIDI", "WAV"), required=True)
    args = parser.parse_args()
    try:
        errors = [measure(Path(file), int(key)) for key, file in args.note]
        ref, shift = settings(errors)
    except (ValueError, parselmouth.PraatError) as exc:
        parser.error(str(exc))
    print("Offsets in cents", np.round(np.array(errors) * 100, 1))
    if np.ptp(errors) > .5:
        print("The takes differ by over 50 cents. Check the notes before applying a global offset.")
    if abs(np.median(errors)) > .99:
        print("Near or beyond the adjustment range. Check the key and recording speed.")
    print(f"At A440, full correction and no existing transposition, try Reference {ref:.2f} Hz "
          f"and Shift {shift:+.3f} st. Compare against 440 Hz and 0 st.")
