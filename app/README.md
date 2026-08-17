# Rekha — Phase 0

The tracing engine and the first four chapters of Band A, built against the
design doc (`../rekha.html`). Section references in the code point back to it.

**Scope is deliberately Phase 0 from the roadmap (§16):** tracing engine,
66 lessons across four chapters, star rewards, no backend. Exams, leaderboards,
the real parent dashboard, and Bands B–D are later phases and are *not* here.

```
Lines and Shapes   20 lessons   nursery   nursery_en_in.json
Big Letters A–Z    26 lessons   lkg       alphabet_en_in.json
Numbers 0–9        10 lessons   lkg       numbers_digits_en_in.json
Counting to 100    10 lessons   ukg       numbers_counting_en_in.json
```

The gate this build exists to test, quoting the doc:

> Ten children aged 3–5 complete a lesson unassisted, on a real device, watched.

## Run

```sh
flutter pub get
flutter test          # 29 unit + widget tests
flutter run           # iOS or Android; landscape, tablet preferred

# The same journey, on a real device or simulator:
flutter test integration_test/app_test.dart -d <device-id>
```

On macOS, CocoaPods refuses to run as root. If you are in a root shell,
`export COCOAPODS_ALLOW_ROOT=1` before `flutter run`, or run as a normal user.

## Tests

`test/widget_test.dart` — 11 unit tests over the parts worth being sure about:
path parsing and even arc-length resampling, the coverage gate, backwards-trace
detection, the monotonic cursor, lift counting, band ordering, and BKT
convergence in both directions.

`test/content_test.dart` — 9 tests over the content packs, run against the same
`kContentPacks` list `main` ships, so a chapter cannot be added without being
covered. Content is data, so the compiler does not check it; three dozen
hand-authored glyphs are exactly the kind of thing that breaks quietly, where
one mistyped control point makes a single letter impossible to trace and nobody
finds out until a five-year-old is stuck on it.

The load-bearing test drives the real scorer along each stroke's own centreline
— the best trace physically possible — for all 216 activities and asserts every
one earns three stars. Anything less means the shape is unwinnable rather than
the child sloppy.

The rest check lesson and activity ids are unique across packs (progress is
keyed by id, so a collision would make two lessons share stars), that every
point lands inside the design space, that A–Z and 0–9 are in order at the right
bands, that glyphs shrink and multiply across the activities, that glyphs in a
row never overlap, and that a backwards "L" is still caught as reversed.

One test proves the headline claim about numbers directly: it reads the prompts
and asserts every number from 10 to 100 is named. A generator that silently
skipped 47 would still emit plausible-looking strokes — it could not emit the
word.

`test/palm_test.dart` — 3 tests with two real contacts on the glass, in the
order a small hand actually makes them. The tracing surface used to feed every
pointer into the same stroke, which produced two defects that nothing else
caught: lifting a resting palm counted as lifting the pencil and ended the
stroke, and a second contact landing ahead on the guide skipped the child
forward through the letter (13% → 37% of the way in, measured). One contact
draws now; a palm that lands *first* still hands over, because a contact that
never engages the guide is not the one doing the drawing.

`test/flow_test.dart` — 3 tests driving the real widget tree end to end. The
first picks an avatar, opens lesson one, physically drags along every stroke of
all three activities, and asserts stars were awarded, three attempts were logged
against the right skill, mastery moved off its prior, and lesson two unlocked.
The second stands the child at the chapter boundary and asserts both chapters
are named on the one path and that the map has scrolled itself to the letters —
66 nodes is far too long to hand a child at lesson 21 and expect them to find
it. The third abandons a trace a third of the way through and asserts nothing is
scored, nothing is logged, and no failure state appears.

Those flow tests earned their keep — they caught three real defects that the
unit tests and a manual simulator run both missed:

1. **`setState` during build.** `_rescale` ran inside `LayoutBuilder`'s build
   and started the demo animation, which notified listeners mid-build. The
   demo now starts in a post-frame callback.
2. **A 47px `RenderFlex` overflow** in the reward sheet's button. `BigButton`
   now wraps its label in `Flexible` — which also matters for localisation,
   since Hindi and Tamil labels run longer than English.
3. **Two uncancellable timer leaks.** `_finish` and the star cascade used
   `Future.delayed`; backing out of a lesson mid-completion left callbacks
   pending on a dead tree. Both are cancellable `Timer`s cancelled in
   `dispose` now.

A separate performance fix came out of the same work: the painter was rebuilding
every `Path` from scratch on each frame, including dash extraction via
`computeMetrics`, and re-projecting every raw input point in `assistedInk` — all
driven by an always-on pulse animation. Paths are now cached on the immutable
`Stroke`, and the assisted ink is accumulated incrementally as the child draws.
That matters directly for the low-end Android risk in §17.

`integration_test/app_test.dart` — 5 tests running the same journeys on the
device, including a letter lesson and a five-activity counting lesson at their
own bands, and one that plays a real bundled clip through the real player. The
journey tests run silent so they stay deterministic, which means none of them
would notice if no sound ever came out — hence the separate one that checks a
prompt decodes to a spoken sentence, and that a missing clip fails quietly. The widget tests run in a fake-async zone at a synthetic screen
size; this layer runs against real `SharedPreferences` on real disk, the real
asset bundle, the device's true size and pixel ratio, real frame timings and a
real rasteriser. That is where the remaining class of bugs lives: layout
overflow at the device's actual aspect ratio, millimetre tolerance against its
actual DPI, and animations that only misbehave when frames take real time. It
also asserts the landscape lock actually took effect, which is a property no
widget test can see.

It caught one thing immediately: device storage persists between tests and
between runs, so the avatar chosen in the first test was still there for the
second, which then opened on the map instead of the avatar screen. Both tests
now cope with either starting state — a device test that only passes on a fresh
install is not much of a device test.

Note for anyone extending the flow tests: `pumpAndSettle` will hang, because the
guide pulse and map node pulse are deliberately infinite animations. Use
explicit `pump(duration)`. `SharedPreferences` and `rootBundle` also memoise
their Futures statically, and a Future created in one test's fake-async zone
never completes in another's — hence the `resetStatic()` / `clear()` in `setUp`.

## Layout

```
lib/
  engine/
    geometry.dart      Path parsing (M/L/C/Q/Z) → arc-length resampling
    trace_scorer.dart  The five scoring terms, tolerance bands, assisted ink
  models/
    content.dart       Content pack → Lesson → Activity → Stroke
    progress.dart      Append-only attempt log, BKT mastery, persistence
  widgets/
    trace_canvas.dart  The tracing surface: guide, ghost, ink, haptics
    reward_sheet.dart  Stars
  screens/
    avatar_screen.dart Identity: one tap, no typing
    map_screen.dart    The winding lesson path
    lesson_screen.dart Activity runner
    parent_gate.dart   Arithmetic gate → grown-up screen
lib/audio/
  voice.dart           Spoken prompts: clips addressed by content id
integration_test/
  app_test.dart        The same journeys, executed on a real device
tool/
  gen_alphabet.py      Letterforms → content pack (see tool/README.md)
  gen_numbers.py       Digits and counting → content packs
  gen_audio.py         Every spoken line → bundled clips
assets/content/
  nursery_en_in.json   20 lessons, 60 activities — data, not code
  alphabet_en_in.json  26 lessons, 78 activities — uppercase A–Z
  numbers_digits_en_in.json    10 lessons, 30 activities — the digits 0–9
  numbers_counting_en_in.json  10 lessons, 48 activities — every number 10–100
assets/audio/en-IN/    286 clips — every prompt, title and UI line, spoken
```

## The alphabet chapter

26 lessons, one per capital letter, at the LKG band (6 mm tolerance, assist
0.80) rather than Nursery's 8 mm — a letter is a tighter target than a slide.

**Stroke order and direction are the content.** The engine scores sequence and
direction, so "A" is three strokes in the order a teacher would teach them —
slant down, slant down, then across — and an "A" drawn bottom-up scores badly
on purpose. Every letterform follows standard handwriting instruction:
top-down, left-right, stem before bowl.

Each lesson is the same letter three times over, shrinking toward writing size
while the tolerance band stays fixed, so every step is genuinely harder than
the last:

```
one letter    cap height 440   centred
two letters   cap height 340   side by side
three letters cap height 260   a row, at close to writing size
```

The letterforms were authored once in a normalised box and emitted at all three
sizes, then rendered to a contact sheet and checked by eye before anything was
wired up — 26 hand-authored glyphs is too many to get right by reading
coordinates. `test/content_test.dart` then holds them: a perfect trace of all
138 activities must earn three stars.

## The number chapters

"Numbers 1–100" is not 100 letterforms. There are ten glyphs; everything above
nine is those glyphs written in pairs. So it is two chapters:

**Numbers 0–9** — 10 lessons at the LKG band, same shape as the letters: one
big glyph, then two, then three. Stroke order again follows instruction — "4"
is the diagonal-and-across first, then the stem downward, and 4 and 5 are the
only two-stroke digits.

**Counting to 100** — 10 lessons at the **UKG** band (4.5 mm, assist 0.50).
Two digits side by side at size is a real step up from one glyph, and UKG is
the first band where mean deviation is an actual gate rather than uncapped.
Nine decade lessons of five activities, each activity a pair of numbers the
way a maths copybook sets them out, then a final "One Hundred" lesson that
ends on `98 99 100`. Every number from 10 to 100 is written at least once.

Rows are laid out by fitting: the generator computes the row's width in units
of glyph height and shrinks the glyphs until it fits the design space, so
`98 99 100` sizes itself down without anyone hand-tuning it.

Lowercase a–z is the obvious next pack; it drops in as another JSON file plus
one line in `main.dart`.

## Audio

Every prompt is spoken. A three-year-old cannot read "Slant down, slant down,
then across", so an unspoken prompt is not an instruction — it is decoration.
This is the difference between the Phase 0 gate being testable and not:

> Ten children aged 3–5 complete a lesson **unassisted**, on a real device.

286 clips ship with the app — 216 activity prompts, 66 lesson titles, 4 UI
lines — at 4.3 MB. Pre-rendered rather than synthesised at runtime, because the
app is offline-first, the voice must not change between devices or OS versions,
and a child should never wait to be told what to do.

Clips are addressed by *content id*, not file path (`VoiceClip.prompt('a01a')`
→ `assets/audio/en-IN/prompt/a01a.m4a`). Swapping the stand-in text-to-speech
for recorded human voice-over means replacing files; nothing above `Voice`
changes. `SilentVoice` records what would have been said, which is how the
widget tests assert the prompt is spoken without playing anything.

A missing clip is caught by `flutter test`, not by a child: the content test
loads every expected clip from the bundle and fails if one is absent or too
small to be a sentence. Silence and a broken app are indistinguishable to a
pre-literate user, so it cannot be allowed to be a silent failure. At runtime,
a clip that will not play is swallowed rather than thrown — a lesson must not
die mid-letter over audio.

## What is actually implemented from the spec

**§5 — the tracing engine.** All five scoring terms are live and independently
reported: coverage, mean/max perpendicular deviation, direction regressions,
stroke sequence, and pen lifts. Tolerance is expressed in millimetres and
converted through `kLogicalPxPerMm`, so 8 mm of slack is 8 mm of slack on a
phone and on a 13" iPad. Assisted ink is implemented as specified — each raw
sample is lerped toward its nearest centreline point by the band's `assist`
factor, so a Nursery scrawl (assist 0.90) renders as a clean shape while a
Class 1 trace (assist 0.20) shows what the child actually drew.

The monotonic arc-length cursor is what makes backwards tracing detectable;
a hit-test alone would score a right-to-left "A" as perfect.

**§5 — feel.** Ghost-hand demonstration on entry and after every lift, replayed
on demand by the "Show me" button. Haptic checkpoints at each ~15% of arc
length, a heavier tick on stroke completion. Start marker with a direction
arrow, because direction is scored and therefore has to be visible.
Left-handed mode shifts the glyph so the child's wrist doesn't cover it.

**§5 / §2 — no failure state.** Drifting outside tolerance never fails an
attempt. There is no red, no X, no retry prompt: the guide pulses and the
demonstration replays from where the child is.

**§9 — adaptive difficulty.** Bayesian Knowledge Tracing per skill, four
parameters, running on-device. It is not an LLM, deliberately: it works with
the radio off and a parent asking why their child was moved down gets an
auditable answer. Every attempt updates `P(mastery)` for the lesson's skill.

**§13 — identity.** A child is a profile, not an account: one tap on an animal,
no email, no password, no keyboard anywhere in the child surface.

**§13 — attempts are immutable events.** The local log is append-only, which is
what will make Phase 1 sync a pure append with no conflicts to merge.

**§13 — parental gate.** Arithmetic challenge, not an "are you a grown-up?" tap
— the latter fails Apple Kids Category review.

**§14 — content is data.** The 46 lessons are two JSON content packs loaded at
runtime. Swapping in a signed pack fetched from a CDN touches exactly one
function, `ContentPack.load`. No lesson change requires a release, and adding a
chapter is a new file plus one line in `main.dart`.

**§4 — chapters, not a menu.** `Curriculum` reads several packs as one
continuous path. The child never picks a chapter: finishing the last line
lesson unlocks the first letter. Each pack carries its own difficulty band, and
a lesson may override it, so tolerance can tighten across the journey without
splitting the content.

## Not implemented (later phases)

Exams and promotion (§8), leaderboards (§11), the real parent dashboard and
teacher mode (§12), backend and sync (§13), the other nine engines (§7),
Bands B–D (§3), lowercase letters and numerals, spoken audio prompts, and
localisation beyond `en-IN`.

The grown-up screen behind the parental gate is a stand-in: it reads the same
on-device mastery estimates the adaptive engine uses, so the two can't drift.

## Known gaps worth knowing about

- The voice is macOS `say` (Rishi, en-IN) standing in for recorded human
  voice-over. Good enough to run the Phase 0 playtest; not good enough to ship.
  Replacing it is a matter of replacing files — see `tool/README.md`.
- Elo item difficulty (§9) is not wired up; there is no item pool large enough
  at Phase 0 for the ratings to converge, and BKT alone covers Band A.
- Palm rejection is by contact *identity*, not contact *area*. One pointer
  draws; the rest are ignored, and a resting palm is recognised by the fact
  that it never engages the guide. That covers the cases a three-to-five-year-
  old actually produces. What it cannot do is reject a large contact that
  happens to land squarely on the path — that needs `radiusMajor`, which is
  zero in the simulator, so the threshold cannot be chosen honestly until the
  §17 device matrix exists.
