"""Writes Old Brain Fix's shipped sounds (#102, obf-1256).

Six sounds, gentle to urgent, each named by what a Routine's Ring stores:

- chime: the app's own alarm sound, a two-note chime, E5 then C6, each a
  sine with a quiet octave overtone, a short attack and an exponential
  decay (obf_alarm.wav).
- bell: one struck bell, A5 with the inharmonic partials of a bell, each
  dying away at its own pace (ring_bell.wav).
- marimba: C5, E5, G5 and C6 struck one after the other, each with the
  marimba's overtone two octaves up, dying away fast (ring_marimba.wav).
- pulse: four even beeps at A5 (ring_pulse.wav).
- rising: six beeps climbing from E5 to E6 (ring_rising.wav).
- urgent: fast beeps alternating between two high tones, with the odd
  overtones of a square wave (ring_urgent.wav).

Mono 16-bit PCM at 44100 Hz, peaking at -3 dBFS, the last 50 ms fading to
silence. Standard library only and deterministic, so the committed files
are what this script writes:

    python3 tool/alarm_sound.py android/app/src/main/res/raw
"""

import math
import pathlib
import struct
import sys
import wave

RATE = 44100
LENGTH = 1.2
ATTACK = 0.010
DECAY = 0.22
OVERTONE = 0.25
PEAK_DBFS = -3.0
FADE = 0.05

# (frequency in Hz, start in seconds)
NOTES = [(659.25, 0.0), (1046.5, 0.35)]


def samples():
    """The chime as 16-bit integers."""
    count = int(RATE * LENGTH)
    raw = []
    for i in range(count):
        t = i / RATE
        value = 0.0
        for frequency, start in NOTES:
            s = t - start
            if s < 0:
                continue
            envelope = min(1.0, s / ATTACK) * math.exp(-s / DECAY)
            phase = 2 * math.pi * frequency * s
            value += envelope * (math.sin(phase) + OVERTONE * math.sin(2 * phase))
        raw.append(value)
    return _scaled(raw)


def _scaled(raw):
    """`raw` faded out at its end and scaled to the peak, as integers."""
    count = len(raw)
    # The last milliseconds fade to silence, so the end does not click.
    fade = int(RATE * FADE)
    for i in range(fade):
        raw[count - 1 - i] *= i / fade
    peak = max(abs(v) for v in raw)
    scale = 32767 * 10 ** (PEAK_DBFS / 20) / peak
    return [int(round(v * scale)) for v in raw]


def _struck(length, strikes):
    """Struck notes: `strikes` holds (start in seconds, frequency in Hz,
    partials), each partial (ratio to the frequency, amplitude, decay in
    seconds), dying away exponentially after a short attack."""
    count = int(RATE * length)
    raw = []
    for i in range(count):
        t = i / RATE
        value = 0.0
        for start, frequency, partials in strikes:
            s = t - start
            if s < 0:
                continue
            attack = min(1.0, s / ATTACK)
            for ratio, amplitude, decay in partials:
                phase = 2 * math.pi * frequency * ratio * s
                value += attack * amplitude * math.exp(-s / decay) * math.sin(phase)
        raw.append(value)
    return _scaled(raw)


# Bell partials: the hum, the fundamental, the minor third, the fifth and
# the nominal octave of a church bell, scaled to the struck note.
BELL = [
    (0.5, 0.35, 1.2),
    (1.0, 1.0, 0.9),
    (1.2, 0.45, 0.6),
    (1.5, 0.3, 0.5),
    (2.0, 0.5, 0.4),
    (2.74, 0.2, 0.25),
]

# Marimba partials: the fundamental and the tuned overtone four times as
# high, which dies away much faster.
MARIMBA = [(1.0, 1.0, 0.25), (4.0, 0.3, 0.05)]


def bell():
    """One struck bell at A5."""
    return _struck(2.4, [(0.0, 880.0, BELL)])


def marimba():
    """C5, E5, G5 and C6, one after the other."""
    notes = [523.25, 659.25, 783.99, 1046.5]
    return _struck(1.4, [(0.15 * n, f, MARIMBA) for n, f in enumerate(notes)])


def _beeps(length, beeps, odd):
    """Beeps with soft edges: `beeps` holds (start in seconds, length in
    seconds, frequency in Hz); `odd` adds the odd overtones of a square
    wave up to that many."""
    edge = 0.008
    count = int(RATE * length)
    raw = []
    for i in range(count):
        t = i / RATE
        value = 0.0
        for start, duration, frequency in beeps:
            s = t - start
            if s < 0 or s >= duration:
                continue
            envelope = min(1.0, s / edge, (duration - s) / edge)
            phase = 2 * math.pi * frequency * s
            tone = math.sin(phase)
            for k in range(3, odd + 1, 2):
                tone += math.sin(k * phase) / k
            value += envelope * tone
        raw.append(value)
    return _scaled(raw)


def pulse():
    """Four even beeps at A5."""
    return _beeps(1.6, [(0.35 * n, 0.18, 880.0) for n in range(4)], 1)


def rising():
    """Six beeps climbing from E5 to E6, a whole tone apart."""
    beeps = [(0.22 * n, 0.14, 659.25 * 2 ** (2 * n / 12)) for n in range(6)]
    return _beeps(1.6, beeps, 1)


def urgent():
    """Fast beeps alternating between two high tones."""
    tones = [988.0, 1318.5]
    beeps = [(0.12 * n, 0.08, tones[n % 2]) for n in range(14)]
    return _beeps(1.8, beeps, 5)


# Each shipped sound by its name, with the file it is written to, gentle
# to urgent.
SOUNDS = {
    "chime": ("obf_alarm.wav", samples),
    "bell": ("ring_bell.wav", bell),
    "marimba": ("ring_marimba.wav", marimba),
    "pulse": ("ring_pulse.wav", pulse),
    "rising": ("ring_rising.wav", rising),
    "urgent": ("ring_urgent.wav", urgent),
}


def write(path, sound=samples):
    """Writes the samples `sound` makes as a WAV file to `path`; the chime
    unless told otherwise."""
    with wave.open(str(path), "wb") as out:
        out.setnchannels(1)
        out.setsampwidth(2)
        out.setframerate(RATE)
        out.writeframes(b"".join(struct.pack("<h", s) for s in sound()))


def write_all(folder):
    """Writes every shipped sound into `folder` under its file name."""
    folder = pathlib.Path(folder)
    for file, sound in SOUNDS.values():
        write(folder / file, sound)


if __name__ == "__main__":
    write_all(sys.argv[1] if len(sys.argv) > 1 else ".")
