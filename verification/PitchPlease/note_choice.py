"""Check bounded key selection on deliberately sharp and flat singers."""
from tempfile import TemporaryDirectory

import numpy as np

from check import render
from vocals import RATE


def sequence(root, minor, sign):
    # Approach a semitone pair from whole-step territory. At 59 cents
    # across the boundary, the sustained intonation history should count.
    # Then sing the neighbour accurately in spite of that history.
    base = 60 + root
    first = base + (2 if minor else 4) + int(sign < 0)
    other = first + sign
    start = base + (5 if minor else 2)
    # Major degree II and minor degree IV both have a whole step on each side.
    # First test a new phrase where two adjacent notes lean toward each
    # other. The initial short note alone must not establish a tuning bias.
    sections = [(first + sign*.38, .30), (other - sign*.38, .32), (None, .55),
                (start + sign*.42, 1.4), (first + sign*.59, .32),
                (other - sign*.10, .32), (None, .55), (first + sign*.59, .4)]
    phase = 0
    clips, probes = [], []
    pos = 0
    for pitch, duration in sections:
        length = round(duration * RATE)
        if pitch is None:
            clips.append(np.zeros(length))
        else:
            angle = phase + np.arange(1, length+1)*2*np.pi*440*2**((pitch-69)/12)/RATE
            phase = angle[-1]
            clips.append(sum(.2*np.sin(h*angle+h*h)/h for h in range(1, 11)))
            probes.append(slice(pos + round(.135*RATE), pos + length - round(.03*RATE)))
        pos += length
    expected = [first, other, start, first, other, other]
    return np.repeat(np.concatenate(clips)[:, None], 2, axis=1), probes, expected


def check():
    with TemporaryDirectory() as tmp:
        for root, label in ((0, "C"), (2, "D"), (5, "F")):
            for scale in ("Major", "Minor"):
                for sign in (-1, 1):
                    audio, probes, expected = sequence(root, scale == "Minor", sign)
                    keys = render(tmp, RATE, audio, "--set", "glide=0", "--set", f"root={label}",
                                  "--set", f"scale={scale}", "--block", "64", "--tap", "selected")
                    hits = [np.mean(keys[p, 0] == k) for p, k in zip(probes, expected)]
                    print(label, scale, sign, expected, np.round(hits, 3))
                    assert min(hits) > .99


if __name__ == "__main__":
    check()
