#!/usr/bin/env python3
"""Append an end-of-chapter exam to every content pack (§8).

An exam is an ordinary lesson with two extra fields -- `exam: true` and a
`cost` in stars -- so every engine, the scorer, the mastery model and the
parent dashboard handle it without knowing it is an exam. The only things that
treat it specially are the map, which draws it as a medal, and the lesson
runner, which charges for it and shows a result at the end.

Stars are the price. A child pays out of what they have earned, which is what
makes an exam a decision rather than another node to walk past -- and it costs
nothing real, so there is no purchase, no account, and nothing for App Store
review to object to in a Kids Category app.

The questions are drawn from the chapter itself rather than newly authored:
the exam should ask what the chapter taught, and content that has already been
through `content_test.dart` is content already known to be traceable.

Run this LAST in the pipeline -- after the generator that writes each pack,
because it edits packs in place. Re-running is safe; it replaces the exam it
wrote last time rather than appending a second one.
"""
import json
import os
import sys

# Chapters short enough that a child could not afford a dear exam get a
# cheaper one. Nobody should be locked out of the test by arithmetic.
def cost_for(n_lessons):
    return max(4, min(12, n_lessons))


# Colouring has no right answer, so it cannot mark anything: every picture is
# worth full marks by design (see ColourBody). Putting one in an exam does not
# ask the child a question, it hands them three stars -- and half a paper of
# free marks is not a paper. So the colouring chapter has no test at all, which
# is the honest outcome rather than a gap.
UNSCOREABLE = {"colour"}


def scoreable(lesson):
    return lesson["activities"][-1].get("type", "trace") not in UNSCOREABLE


def pick(lessons, want):
    """Evenly spread question sources across the chapter.

    The *last* activity of each chosen lesson, because activities within a
    lesson get harder -- the last one is the smallest glyphs, the trickiest
    sum. An exam made of first activities would test nothing the chapter did
    not already give away.
    """
    real = [l for l in lessons if not l.get("exam") and scoreable(l)]
    if not real:
        return []
    want = min(want, len(real))
    idx = [round(i * (len(real) - 1) / max(1, want - 1)) for i in range(want)]
    seen, out = set(), []
    for i in idx:
        if i in seen:
            continue
        seen.add(i)
        out.append(real[i])
    return out


def build_exam(pack, slug):
    lessons = [l for l in pack["lessons"] if not l.get("exam")]
    sources = pick(lessons, 5)
    activities = []
    for n, lesson in enumerate(sources, 1):
        src = dict(lesson["activities"][-1])
        # New id, because ids are globally unique and key both progress and
        # the spoken clip. The prompt is reworded to sound like a question
        # being asked rather than a lesson being taught.
        src["id"] = f"x{slug}{n:02d}"
        src["prompt"] = exam_prompt(src, lesson)
        activities.append(src)
    return {
        "id": f"x{slug}",
        "title": f"{pack['title']} Test",
        "skill": f"exam.{slug}",
        "icon": "🏅",
        "exam": True,
        "cost": cost_for(len(lessons)),
        "activities": activities,
    }


def exam_prompt(activity, lesson):
    """Say what to do, without saying it is a test.

    A four-year-old told they are being examined performs worse, and §2 has no
    failure state to fall back on. It is "show me", not "prove it".
    """
    kind = activity.get("type", "trace")
    subject = lesson["title"]
    if kind == "colour":
        return f"Show me your best colouring. {subject}!"
    if kind == "numericEntry":
        return f"Show me this one. {activity.get('question', '')}"
    if kind == "tapSelect":
        return f"Show me the right one. {subject}."
    return f"Show me {subject}. All by yourself!"


def main():
    content_dir = sys.argv[1]
    files = sorted(f for f in os.listdir(content_dir) if f.endswith(".json"))
    for name in files:
        path = os.path.join(content_dir, name)
        with open(path) as f:
            pack = json.load(f)

        # A level pack is nothing but its own test (see gen_level_exams.py).
        # Without this guard the exam filter below sees a pack with no
        # teaching lessons, decides there is nothing to test, and strips the
        # level test out — so running the pipeline in the wrong order would
        # silently delete four exams.
        if pack["id"].startswith("level."):
            print(f"  {name}: level test, left alone")
            continue

        slug = name.replace("_en_in.json", "").replace("_", "")
        exam = build_exam(pack, slug)
        if not exam["activities"]:
            # Either an empty pack or one there is no honest way to mark.
            pack["lessons"] = [l for l in pack["lessons"] if not l.get("exam")]
            with open(path, "w") as f:
                json.dump(pack, f, ensure_ascii=False, indent=1)
                f.write("\n")
            print(f"  {name}: nothing markable, no test")
            continue

        # Idempotent: replace our own previous exam rather than stacking.
        pack["lessons"] = [l for l in pack["lessons"] if not l.get("exam")]
        pack["lessons"].append(exam)

        with open(path, "w") as f:
            json.dump(pack, f, ensure_ascii=False, indent=1)
            f.write("\n")
        print(f"  {name}: exam {exam['id']} — "
              f"{len(exam['activities'])} questions, {exam['cost']} stars")


if __name__ == "__main__":
    main()
