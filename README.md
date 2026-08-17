# Rekha

An educational tracing game for children, from the first straight line a
three-year-old draws through to writing numbers to a hundred.

Two things live here:

- **`rekha.html`** — the design document. Seventeen sections covering the
  curriculum, the tracing engine, the adaptive model, exams, leaderboards,
  the parent dashboard, compliance and the roadmap. Open it in a browser; the
  hero has a live tracing demo whose readout is the real scoring model.
- **`app/`** — a working Flutter app implementing Phase 0 of that document.
  See [`app/README.md`](app/README.md) for how to run it and what is and
  isn't built.

## What Phase 0 is

The tracing engine and the first four chapters of Band A — 66 lessons, all of
it offline, ad-free, and with no account of any kind.

```
Lines and Shapes   20 lessons   straight lines, curves, zig-zags, shapes
Big Letters A–Z    26 lessons   capital letters, taught stroke by stroke
Numbers 0–9        10 lessons   the ten digits
Counting to 100    10 lessons   two-digit numbers, decade by decade
```

The gate this build exists to test, quoting the doc:

> Ten children aged 3–5 complete a lesson unassisted, on a real device,
> watched.

## The interesting part

Tracing is scored, not hit-tested. Five independent terms — coverage, mean and
maximum perpendicular deviation, direction regressions, stroke sequence, and
pen lifts — over a monotonic arc-length cursor, which is what makes a letter
drawn backwards detectable at all. Tolerance is expressed in millimetres, so
8 mm of slack is 8 mm on a phone and on a 13-inch tablet.

There is no failure state anywhere in the child-facing app. Drifting outside
tolerance never fails an attempt; the guide pulses and the demonstration
replays from where the child is.

Adaptive difficulty is Bayesian Knowledge Tracing running on-device in
microseconds — deliberately not an LLM, so it works with the radio off and a
parent asking why their child was moved down gets an auditable answer.

Lessons are data, not code. Every chapter is a versioned JSON content pack
loaded at runtime.

## Status

Phase 0, pre-release. Exams, leaderboards, the backend, the real parent
dashboard and Bands B–D are later phases and are not implemented.
