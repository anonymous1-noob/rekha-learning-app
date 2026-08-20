#!/usr/bin/env python3
"""Generate Rekha's music: a background loop and a completion jingle.

Synthesised rather than sourced, for the same reasons the voice is
pre-rendered (see gen_audio.py): the app is offline-first, the sound must be
identical on every device, and nothing may depend on a licence we cannot
ship. Pure standard library -- no numpy -- because the whole point of a
generator committed to the repo is that it still runs in five years.

The voice is a music box: a sine plus a couple of quiet harmonics under a
fast attack and a long exponential decay. It reads as "sweet" to a small
child without the sawtooth edge that makes cheap game music tiring by the
third lesson.

Seamless looping is the fiddly part. Two rules make it work:

  * note tails wrap around the end of the buffer into its start, so the decay
    of the last note is already sounding when the loop restarts;
  * the sustained pad's frequencies are quantised to whole cycles per loop,
    so the waveform meets itself exactly at the seam.

Break either and you get a click every thirty seconds, which is precisely the
kind of thing nobody notices in a ten-second test and everybody notices in a
twenty-minute sitting.
"""
import math
import os
import struct
import subprocess
import sys
import wave

SR = 44100

# C major pentatonic. No semitone clashes, so any two notes sound fine
# together -- which is what lets the arpeggio wander without supervision.
C4, D4, E4, G4, A4 = 261.63, 293.66, 329.63, 392.00, 440.00
C5, D5, E5, G5, A5 = 523.25, 587.33, 659.25, 783.99, 880.00
C3, E3, G3 = 130.81, 164.81, 196.00


def music_box(buf, freq, start, dur, amp, decay=3.2):
    """Add one plucked note, wrapping its tail around the buffer's end."""
    n = len(buf)
    i0 = int(start * SR)
    count = int(dur * SR)
    # 6 ms attack: enough to kill the click, short enough to still read as a
    # pluck rather than a swell.
    attack = int(0.006 * SR)
    for i in range(count):
        t = i / SR
        env = math.exp(-decay * t)
        if i < attack:
            env *= i / attack
        if env < 1e-4:
            break
        w = (
            math.sin(2 * math.pi * freq * t)
            + 0.34 * math.sin(2 * math.pi * freq * 2 * t)
            + 0.11 * math.sin(2 * math.pi * freq * 3.01 * t)
        )
        buf[(i0 + i) % n] += amp * env * w


def pad(buf, freq, amp, loop_dur):
    """Add a sustained tone, quantised so it closes exactly at the seam."""
    n = len(buf)
    cycles = max(1, round(freq * loop_dur))
    f = cycles / loop_dur
    for i in range(n):
        t = i / SR
        # Whole-cycle tremolo, so the breathing also meets itself at the seam.
        trem = 0.86 + 0.14 * math.sin(2 * math.pi * (2 / loop_dur) * t)
        buf[i] += amp * trem * math.sin(2 * math.pi * f * t)


def write_wav(buf, path):
    peak = max(1e-9, max(abs(v) for v in buf))
    # Normalise to -3 dBFS. AAC needs the headroom; clipping a loop is
    # audible on every repeat.
    gain = 0.707 / peak
    frames = b"".join(
        struct.pack("<h", int(max(-1.0, min(1.0, v * gain)) * 32767)) for v in buf
    )
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(frames)


def build_theme(loop_dur=32.0):
    """The background loop: a slow music-box waltz over a soft pad."""
    buf = [0.0] * int(loop_dur * SR)

    pad(buf, C3, 0.052, loop_dur)
    pad(buf, G3, 0.036, loop_dur)
    pad(buf, E3, 0.026, loop_dur)

    # Sixteen bars of 3/4 at ~90bpm. The pattern walks up and down the
    # pentatonic rather than repeating a two-bar hook, because a hook the
    # child can predict becomes a hook the child stops hearing.
    beat = 0.667
    bar = beat * 3
    figures = [
        [C4, E4, G4], [D4, G4, A4], [E4, G4, C5], [G4, A4, G4],
        [A4, C5, E5], [G4, E4, D4], [E4, D4, C4], [D4, E4, G4],
        [C5, G4, E4], [A4, E4, C4], [G4, C5, D5], [E5, D5, C5],
        [G4, A4, C5], [E4, G4, A4], [D4, E4, G4], [C4, D4, E4],
    ]
    for b, fig in enumerate(figures):
        t0 = b * bar
        for k, f in enumerate(fig):
            music_box(buf, f, t0 + k * beat, 2.6, 0.30 if k == 0 else 0.21)
        # A high sparkle every fourth bar, off the beat.
        if b % 4 == 2:
            music_box(buf, C5 * 2, t0 + beat * 1.5, 1.6, 0.10, decay=5.0)
    return buf


def build_fanfare():
    """The completion jingle: up the major triad, land on the octave."""
    dur = 2.6
    buf = [0.0] * int(dur * SR)
    for k, f in enumerate([C5, E5, G5]):
        music_box(buf, f, 0.10 * k, 2.0, 0.34, decay=2.6)
    music_box(buf, C5 * 2, 0.34, 2.2, 0.42, decay=2.0)
    # Two sparkles over the top, so it glitters instead of just resolving.
    music_box(buf, E5 * 2, 0.50, 1.4, 0.16, decay=4.4)
    music_box(buf, G5 * 2, 0.62, 1.3, 0.12, decay=4.8)
    # A low root underneath gives it weight; without it the jingle sounds thin
    # through an iPad speaker, which is the only speaker that matters here.
    music_box(buf, C3, 0.02, 2.4, 0.30, decay=1.8)
    return buf


def encode(buf, out_path, bitrate):
    tmp = out_path + ".wav"
    write_wav(buf, tmp)
    subprocess.run(
        ["afconvert", "-f", "m4af", "-d", "aac", "-b", str(bitrate),
         "-c", "1", tmp, out_path],
        check=True, capture_output=True,
    )
    os.remove(tmp)
    return os.path.getsize(out_path)


def main():
    out_dir = sys.argv[1]
    os.makedirs(out_dir, exist_ok=True)

    theme = os.path.join(out_dir, "theme.m4a")
    size = encode(build_theme(), theme, 64000)
    print(f"theme.m4a    {size / 1024:6.1f} KB  (32s seamless loop)")

    fanfare = os.path.join(out_dir, "well_done.m4a")
    size = encode(build_fanfare(), fanfare, 64000)
    print(f"well_done.m4a{size / 1024:6.1f} KB  (2.6s)")


if __name__ == "__main__":
    main()
