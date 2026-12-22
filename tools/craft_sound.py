"""Makes addon/MarginScanner/Media/Craft.ogg, the craft request sound ("Workbench", Zach's pick, 12/22/2026): two soft
taps, then a bell. Made from plain tones, nothing sampled. Needs numpy and ffmpeg: python3 tools/craft_sound.py <ffmpeg>"""
import subprocess, sys
from pathlib import Path
import numpy as np

R = 44100
OUT = Path(__file__).resolve().parent.parent / "addon" / "MarginScanner" / "Media" / "Craft.ogg"
PEAK = 0.32   # as loud as the game's own notification chimes (an addon's file has no volume of its own)


def note(semitones, start, fade, length, amp, bright):
    f = 440 * 2 ** (semitones / 12)
    t = np.arange(int(R * length)) / R - start
    on, tt = t >= 0, np.where(t >= 0, t, 0)
    y = sum(a * np.sin(2 * np.pi * f * k * tt) * np.exp(-tt / d)
            for k, a, d in ((1, 1, fade), (2, bright, fade * .5), (3.01, bright * .35, fade * .28), (4.2, bright * .2, fade * .15)))
    return amp * y * np.minimum(1, tt / .004) * on


y = note(-7, 0, .045, 1, .8, .6) + note(-7, .11, .045, 1, .8, .6) + note(9, .22, .32, 1, 1, .25)
y *= np.minimum(1, (len(y) - np.arange(len(y))) / (R * .05))
y /= abs(y).max()
d = int(R * .011)
e = np.concatenate([np.zeros(d), y[:-d]]) * .12   # a touch of width
s = np.stack([y + e, y - e], 1)
s = (s / abs(s).max() * PEAK * 32767).astype("<i2")
subprocess.run([sys.argv[1] if len(sys.argv) > 1 else "ffmpeg", "-v", "error", "-y", "-f", "s16le", "-ar", str(R), "-ac", "2", "-i", "-",
                "-map_metadata", "-1", "-c:a", "libvorbis", "-q:a", "5", str(OUT)], input=s.tobytes(), check=True)
print(OUT, OUT.stat().st_size, "bytes")
