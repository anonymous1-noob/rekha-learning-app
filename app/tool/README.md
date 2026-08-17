# Content pipeline

The lesson packs and the audio are *generated*, not hand-maintained. These are
the scripts that produce everything under `assets/`. Run them from `app/`.

```sh
# Letterforms: 26 lessons, 78 activities, plus SVG contact sheets to eyeball
python3 tool/gen_alphabet.py assets/content/alphabet_en_in.json /tmp

# Digits and counting: 20 lessons, 78 activities, plus contact sheets
python3 tool/gen_numbers.py \
    assets/content/numbers_digits_en_in.json \
    assets/content/numbers_counting_en_in.json /tmp

# Every spoken line, from whatever the packs currently say (macOS only)
python3 tool/gen_audio.py assets/content assets/audio/en-IN
```

`gen_audio.py` skips clips that already exist, so re-running it after editing
one prompt only re-renders what changed. Delete a clip to force it.

The contact sheets matter. Three dozen glyphs is too many to get right by
reading coordinates, and rendering them caught two real defects before either
reached the app — a "9" whose descender curled left enough to read as a "g",
and letter rows sitting flush against the canvas edge. `qlmanage -t -s 1900 -o
. sheet.svg` turns one into a PNG.

## Why generated

Stroke *order and direction are the content*: the engine scores both, so "A" is
three strokes in the order a teacher teaches them, and an "A" drawn bottom-up
scores badly on purpose. Authoring each glyph once in a normalised box and
emitting it at every size keeps that consistent, and makes "the same letter,
smaller" a parameter rather than a copy-paste.

`test/content_test.dart` is what holds the output honest — every activity must
be traceable to full marks along its own centreline, and every spoken line must
have a clip that ships.

## The voice

`gen_audio.py` uses macOS `say` with **Rishi** (en-IN). This is a stand-in for
recorded human voice-over, not the finished article — but it is pre-rendered
rather than synthesised at runtime, so the app still works offline, sounds the
same on every device, and never makes a child wait to be told what to do.

Clips are addressed by content id, so replacing them with real recordings means
replacing files. No code changes.

Two of the three listed en-IN voices, Aman and Tara, are not installed by
default and render silent 5 ms files. That is exactly why the content test
asserts a minimum byte length rather than mere existence.
