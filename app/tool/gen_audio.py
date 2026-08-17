#!/usr/bin/env python3
"""Pre-render every spoken line in Rekha to a bundled audio clip.

Nursery children cannot read, which is the entire premise of §2, so every
prompt has to be spoken. This renders them ahead of time rather than calling a
text-to-speech engine at runtime: the app is offline-first, the voice stays
identical on every device and OS version, and there is no per-launch latency
before a three-year-old hears what to do.

macOS `say` with an Indian English voice is a stand-in for recorded human
voice-over. Swapping in real recordings later means replacing files — nothing
in the app changes, because clips are addressed by content id.
"""
import json
import os
import subprocess
import sys

VOICE = "Rishi"   # en_IN. Aman and Tara are listed but not installed.
RATE = 150        # words per minute; the 175 default rushes a four-year-old.
BITRATE = 32000   # mono AAC — speech, not music.

def packs_in(content_dir):
    """Every pack in the directory, not a hand-kept list.

    A second copy of the pack list is a second thing to forget: adding a
    chapter and silently shipping it unspoken is exactly the failure this
    script exists to prevent.
    """
    return sorted(f for f in os.listdir(content_dir) if f.endswith(".json"))

# Spoken UI, so the child surface never depends on reading.
UI = {
    "pick_friend": "Pick your friend!",
    "you_did_it": "You did it!",
    "back_to_map": "Back to the map.",
    "show_me": "Watch me do it.",
}


def render(text, out_path):
    """say -> AIFF -> mono AAC. Returns True if a clip was written."""
    if os.path.exists(out_path):
        return False
    tmp = out_path + ".aiff"
    subprocess.run(
        ["say", "-v", VOICE, "-r", str(RATE), "-o", tmp, text],
        check=True, capture_output=True,
    )
    subprocess.run(
        ["afconvert", "-f", "m4af", "-d", "aac", "-b", str(BITRATE),
         "-c", "1", tmp, out_path],
        check=True, capture_output=True,
    )
    os.remove(tmp)
    return True


def main():
    content_dir, audio_dir = sys.argv[1], sys.argv[2]
    for sub in ("prompt", "title", "ui"):
        os.makedirs(os.path.join(audio_dir, sub), exist_ok=True)

    jobs = []
    for pack_name in packs_in(content_dir):
        with open(os.path.join(content_dir, pack_name)) as f:
            pack = json.load(f)
        for lesson in pack["lessons"]:
            jobs.append(("title", lesson["id"], lesson["title"]))
            for activity in lesson["activities"]:
                jobs.append(("prompt", activity["id"], activity["prompt"]))
    for key, text in UI.items():
        jobs.append(("ui", key, text))

    made = 0
    for i, (kind, cid, text) in enumerate(jobs, 1):
        out = os.path.join(audio_dir, kind, f"{cid}.m4a")
        if render(text, out):
            made += 1
        if i % 40 == 0:
            print(f"  {i}/{len(jobs)}", flush=True)

    print(f"{len(jobs)} clips ({made} newly rendered)")


if __name__ == "__main__":
    main()
