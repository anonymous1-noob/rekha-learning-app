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

# Lowercase: 26 lessons, 78 activities, plus contact sheets with the four
# writing lines drawn on, so a wrong ascender or descender is obvious
python3 tool/gen_lowercase.py assets/content/lowercase_en_in.json /tmp

# Colouring: 6 lessons, 12 pictures, authored as closed regions
python3 tool/gen_colouring.py assets/content/colouring_en_in.json

# End-of-chapter exams. MUST RUN AFTER every pack generator above, because it
# edits packs in place; re-running replaces its own exam rather than stacking
python3 tool/gen_exams.py assets/content

# One level test per band, drawn from both chapters of that band. Runs after
# gen_exams.py, which leaves its output alone
python3 tool/gen_level_exams.py assets/content

# Every spoken line, from whatever the packs currently say (macOS only)
python3 tool/gen_audio.py assets/content assets/audio/en-IN

# The theme loop and the completion jingle (macOS only — uses afconvert)
python3 tool/gen_music.py assets/audio/music
```

## Order matters

`gen_exams.py` reads each pack and appends an exam built from that pack's own
activities, so it has to run after the generator that writes the pack and
before `gen_audio.py`, which is what gives the exam's prompts their clips. Run
it out of order and the symptom is a silent exam, caught by
`content_test.dart` rather than by a child.

`gen_level_exams.py` writes each level test as its own single-lesson pack, so
it appears on the map as a milestone rather than as one more node inside a
chapter. `gen_exams.py` skips those packs by id — without that guard it sees a
pack with no teaching lessons, concludes there is nothing to test, and strips
the level test out, which is how running the pipeline twice in the wrong order
would silently delete four exams.

Both generators refuse to put a colouring activity on a paper. Colouring is
worth full marks by design, so it cannot mark anything: a chapter with nothing
else in it gets no test at all, and a band whose other chapter is markable
supplies the whole paper on its own.

## Why the music is generated too

Same argument as the voice: offline-first, identical on every device, and
nothing whose licence we would have to ship. `gen_music.py` synthesises a
music-box voice from sines in the standard library — no numpy — and the two
tricky parts are both about the loop being seamless. Note tails wrap around
the end of the buffer into its start, and the sustained pad's frequencies are
quantised to whole cycles per loop so the waveform meets itself at the seam.
Break either and there is a click every thirty seconds: inaudible in a
ten-second check, obvious in a twenty-minute sitting.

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
