#!/usr/bin/env python3
"""Generate the Class 1 Maths and English packs (Phase 1).

These are the first packs that are not tracing. Counting and sums use the
tap-select and numeric-entry engines (§7), because you cannot teach addition by
tracing it.

Everything the child is asked is spoken, so every prompt here is written to be
*heard*, not read: "Three plus two. What is the answer?" rather than "3 + 2 =".
The numerals still appear on screen — seeing the sum while hearing it is the
point — but the words carry the instruction.
"""
import json
import sys

ONES = ['zero', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight',
        'nine', 'ten', 'eleven', 'twelve', 'thirteen', 'fourteen', 'fifteen',
        'sixteen', 'seventeen', 'eighteen', 'nineteen', 'twenty']

# Countable, visually distinct, and safe on every emoji font we care about.
THINGS = [
    ("apple", "🍎"), ("ball", "⚽"), ("star", "⭐"), ("fish", "🐟"),
    ("flower", "🌼"), ("leaf", "🍃"), ("balloon", "🎈"), ("bird", "🐦"),
    ("cat", "🐱"), ("bus", "🚌"),
]


def plural(word, n):
    return word if n == 1 else word + "s"


def tap(aid, prompt, stem, choices, answer):
    return {"id": aid, "type": "tapSelect", "prompt": prompt,
            "stem": stem, "choices": choices, "answer": answer}


def num(aid, prompt, question, answer):
    return {"id": aid, "type": "numericEntry", "prompt": prompt,
            "question": question, "answer": answer}


def distractors(n, lo, hi, count=2):
    """Near misses, because 'is it 4 or 5' is the actual skill."""
    out = []
    for d in (1, -1, 2, -2, 3):
        for cand in (n + d,):
            if lo <= cand <= hi and cand != n and cand not in out:
                out.append(cand)
        if len(out) == count:
            break
    return out[:count]


def counting_lesson(lid, title, icon, skill, numbers, thing_i):
    word, emoji = THINGS[thing_i % len(THINGS)]
    acts = []
    for k, n in enumerate(numbers):
        opts = sorted([n] + distractors(n, 1, 20))
        acts.append(tap(
            f"{lid}{'abcde'[k]}",
            f"How many {plural(word, n)}? Tap the number.",
            emoji * n,
            [str(o) for o in opts],
            opts.index(n),
        ))
    return {"id": lid, "title": title, "skill": skill, "icon": emoji,
            "activities": acts}


def sums_lesson(lid, title, icon, skill, pairs, op):
    acts = []
    for k, (a, b) in enumerate(pairs):
        if op == "+":
            answer = a + b
            spoken = f"{ONES[a]} plus {ONES[b]}"
        else:
            answer = a - b
            spoken = f"{ONES[a]} take away {ONES[b]}"
        acts.append(num(
            f"{lid}{'abcde'[k]}",
            f"{spoken.capitalize()}. What is the answer?",
            f"{a} {op} {b}",
            answer,
        ))
    return {"id": lid, "title": title, "skill": skill, "icon": icon,
            "activities": acts}


def maths_pack():
    lessons = [
        counting_lesson("m01", "Count to Five", "🍎", "maths.count.to5",
                        [2, 3, 4, 5, 3], 0),
        counting_lesson("m02", "Count to Ten", "⚽", "maths.count.to10",
                        [6, 7, 8, 9, 10], 1),
        counting_lesson("m03", "Count to Twenty", "⭐", "maths.count.to20",
                        [12, 14, 16, 18, 20], 2),
        sums_lesson("m04", "Adding One", "➕", "maths.add.plus1",
                    [(1, 1), (3, 1), (5, 1), (7, 1), (9, 1)], "+"),
        sums_lesson("m05", "Adding to Five", "➕", "maths.add.to5",
                    [(1, 2), (2, 2), (2, 3), (3, 2), (4, 1)], "+"),
        sums_lesson("m06", "Adding to Ten", "➕", "maths.add.to10",
                    [(3, 4), (5, 3), (4, 6), (7, 2), (5, 5)], "+"),
        sums_lesson("m07", "Taking Away One", "➖", "maths.sub.minus1",
                    [(3, 1), (5, 1), (7, 1), (9, 1), (10, 1)], "-"),
        sums_lesson("m08", "Taking Away", "➖", "maths.sub.to10",
                    [(5, 2), (7, 3), (8, 4), (9, 5), (10, 6)], "-"),
        sums_lesson("m09", "Bigger Sums", "➕", "maths.add.to20",
                    [(8, 5), (9, 7), (6, 8), (10, 9), (7, 7)], "+"),
        sums_lesson("m10", "Bigger Take Aways", "➖", "maths.sub.to20",
                    [(12, 4), (15, 6), (18, 9), (20, 7), (14, 8)], "-"),
    ]
    return {
        "id": "maths.class1.en-IN",
        "title": "First Sums",
        "version": 1,
        "locale": "en-IN",
        # Bands are a tracing property; quizzes ignore tolerance entirely.
        "band": "class1",
        "lessons": lessons,
    }


# (word, emoji, initial letter). Chosen so the initial sound is unambiguous.
WORDS = [
    ("apple", "🍎", "A"), ("ball", "⚽", "B"), ("cat", "🐱", "C"),
    ("drum", "🥁", "D"), ("egg", "🥚", "E"), ("fish", "🐟", "F"),
    ("goat", "🐐", "G"), ("hat", "👒", "H"), ("kite", "🪁", "K"),
    ("lion", "🦁", "L"), ("moon", "🌙", "M"), ("nose", "👃", "N"),
    ("orange", "🍊", "O"), ("pen", "🖊️", "P"), ("ring", "💍", "R"),
    ("sun", "☀️", "S"), ("tree", "🌳", "T"), ("umbrella", "☂️", "U"),
    ("van", "🚐", "V"), ("zebra", "🦓", "Z"),
]


def words_pack():
    lessons = []
    for i in range(0, 20, 4):
        group = WORDS[i:i + 4]
        lid = f"w{i // 4 + 1:02d}"
        acts = []
        for k, (word, emoji, letter) in enumerate(group):
            others = [g[2] for g in WORDS if g[2] != letter][:2]
            opts = sorted([letter] + others)
            acts.append(tap(
                f"{lid}{'abcde'[k]}",
                f"{word.capitalize()}. Which letter does {word} start with?",
                emoji,
                opts,
                opts.index(letter),
            ))
        first, last = group[0][2], group[-1][2]
        lessons.append({
            "id": lid,
            "title": f"Starts With {first} to {last}",
            "skill": f"english.phonics.initial.{first.lower()}",
            "icon": group[0][1],
            "activities": acts,
        })
    return {
        "id": "words.class1.en-IN",
        "title": "First Words",
        "version": 1,
        "locale": "en-IN",
        "band": "class1",
        "lessons": lessons,
    }


if __name__ == "__main__":
    for pack, out in ((maths_pack(), sys.argv[1]), (words_pack(), sys.argv[2])):
        with open(out, "w") as f:
            json.dump(pack, f, ensure_ascii=False, indent=1)
            f.write("\n")
        print(f"{pack['title']}: {len(pack['lessons'])} lessons, "
              f"{sum(len(l['activities']) for l in pack['lessons'])} activities")
