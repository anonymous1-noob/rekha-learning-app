#!/usr/bin/env python3
"""Generate one level test per difficulty band (§8).

Rekha already has a test at the end of every chapter. A level test is the
bigger thing that sits at the end of a *band* -- the point where a child stops
being a Nursery child and starts being an LKG one -- and it is the only
assessment in the app that asks about more than one chapter at once.

That distinction is the whole reason it exists. A chapter test asks "can you
write the letters"; the Nursery level test asks "can you write the letters
AND the shapes", days or weeks after the shapes chapter ended. Retention over
that gap is not something a chapter test can see.

Each band has two chapters, so each level test draws half its questions from
each, spread across the chapter rather than clustered at the easy end. It is
priced well above a chapter test because it unlocks a band, and it is emitted
as its own single-lesson pack so it appears on the map as a milestone of its
own rather than as one more node inside a chapter.

Run AFTER gen_exams.py: level tests draw from the teaching lessons only, and
this script needs those packs to already be in their final shape.
"""
import json
import os
import sys

# band id, human name, the two chapters in it, entry cost in stars
LEVELS = [
    ("nursery", "Nursery", "🌱",
     ["nursery_en_in.json", "colouring_en_in.json"], 18),
    ("lkg", "LKG", "🌤️",
     ["alphabet_en_in.json", "numbers_digits_en_in.json"], 22),
    ("ukg", "UKG", "⭐",
     ["lowercase_en_in.json", "numbers_counting_en_in.json"], 24),
    ("class1", "Class 1", "🎓",
     ["words_class1_en_in.json", "maths_class1_en_in.json"], 24),
]

QUESTIONS = 8

# See gen_exams.py: colouring is unmarkable by design, so it cannot supply
# exam questions. A band whose other chapter is markable simply supplies the
# whole paper.
UNSCOREABLE = {"colour"}


def candidates(lessons):
    return [l for l in lessons
            if not l.get("exam")
            and l["activities"][-1].get("type", "trace") not in UNSCOREABLE]


def spread(lessons, want):
    """Take `want` lessons evenly across a chapter, hardest activity of each."""
    real = candidates(lessons)
    if not real or want <= 0:
        return []
    want = min(want, len(real))
    idx = sorted({round(i * (len(real) - 1) / max(1, want - 1))
                  for i in range(want)})
    return [real[i] for i in idx]


def share(pools, total):
    """Split `total` questions across chapters, giving away what one cannot use.

    A band is two chapters and the paper wants half from each, but the
    colouring chapter can supply none. Rather than emit a short paper, the
    other chapter covers the difference.
    """
    counts = [0] * len(pools)
    remaining = total
    while remaining > 0:
        progressed = False
        for i, pool in enumerate(pools):
            if remaining == 0:
                break
            if counts[i] < len(pool):
                counts[i] += 1
                remaining -= 1
                progressed = True
        if not progressed:
            break
    return counts


def prompt_for(activity, lesson):
    kind = activity.get("type", "trace")
    if kind == "colour":
        return f"One more picture. {lesson['title']}!"
    if kind == "numericEntry":
        return f"Try this one. {activity.get('question', '')}"
    if kind == "tapSelect":
        return f"Which one is right? {lesson['title']}."
    return f"Now {lesson['title']}. Show me what you can do."


def build(band, name, icon, chapter_files, cost, content_dir):
    packs = []
    for cf in chapter_files:
        with open(os.path.join(content_dir, cf)) as f:
            packs.append(json.load(f))

    pools = [candidates(p["lessons"]) for p in packs]
    counts = share(pools, QUESTIONS)

    activities = []
    n = 0
    for pack, want in zip(packs, counts):
        for lesson in spread(pack["lessons"], want):
            n += 1
            src = dict(lesson["activities"][-1])
            src["id"] = f"xl{band}{n:02d}"
            src["prompt"] = prompt_for(src, lesson)
            activities.append(src)

    return {
        "id": f"level.{band}.en-IN",
        "title": f"{name} Level Test",
        "version": 1,
        "locale": "en-IN",
        "band": band,
        "lessons": [{
            "id": f"xl{band}",
            "title": f"{name} Level Test",
            "skill": f"level.{band}",
            "icon": icon,
            "exam": True,
            "cost": cost,
            "activities": activities,
        }],
    }


def main():
    content_dir = sys.argv[1]
    for band, name, icon, files, cost in LEVELS:
        pack = build(band, name, icon, files, cost, content_dir)
        out = os.path.join(content_dir, f"level_{band}_en_in.json")
        with open(out, "w") as f:
            json.dump(pack, f, ensure_ascii=False, indent=1)
            f.write("\n")
        acts = len(pack["lessons"][0]["activities"])
        print(f"  {name:<8} level test — {acts} questions, {cost} stars")


if __name__ == "__main__":
    main()
