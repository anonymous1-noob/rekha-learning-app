#!/usr/bin/env python3
"""Generate the two number content packs for Rekha.

There are only ten glyphs. "Numbers 1-100" is not 100 letterforms, it is
learning to form 0-9 and then to write them in pairs, which is why this emits
two chapters: the digits, then every number from 10 to 100 written out decade
by decade the way a maths copybook does it.

As with the alphabet, stroke order and direction are the content: the engine
scores both, so a "4" whose stem is drawn upward scores badly on purpose.
Only absolute M / L / C are emitted, matching the app's path parser.
"""
import json
import sys

M, L, C = "M", "L", "C"

# digit -> (width/height ratio, strokes, motion prompt)
DIGITS = {
    "0": (0.66, [
        [(M, .50, .02), (C, .18, .02, .06, .24, .06, .50),
         (C, .06, .78, .18, .99, .50, .99), (C, .82, .99, .94, .78, .94, .50),
         (C, .94, .24, .82, .02, .50, .02)],
    ], "One big oval, all the way round."),
    "1": (0.42, [
        [(M, .22, .22), (L, .58, .02), (L, .58, 1)],
    ], "A little flag, then straight down."),
    "2": (0.66, [
        [(M, .12, .24), (C, .18, -.02, .88, -.04, .88, .28),
         (C, .88, .54, .30, .72, .10, 1), (L, .92, 1)],
    ], "Curve over the top, slide down, then across."),
    "3": (0.64, [
        [(M, .12, .20), (C, .20, -.03, .88, -.05, .88, .26),
         (C, .88, .44, .64, .50, .44, .50),
         (C, .68, .50, .94, .56, .94, .76),
         (C, .94, 1.05, .24, 1.07, .10, .84)],
    ], "One bump, then another bump under it."),
    "4": (0.72, [
        [(M, .72, .02), (L, .08, .70), (L, .94, .70)],
        [(M, .72, .02), (L, .72, 1)],
    ], "Slant down and across, then straight down."),
    "5": (0.64, [
        [(M, .20, .04), (L, .16, .44),
         (C, .42, .30, .92, .40, .92, .70),
         (C, .92, 1.04, .34, 1.09, .14, .86)],
        [(M, .20, .04), (L, .86, .04)],
    ], "Down, round the belly, then a hat on top."),
    "6": (0.64, [
        [(M, .82, .08), (C, .46, -.05, .10, .24, .10, .62),
         (C, .10, .96, .42, 1.07, .60, 1.02),
         (C, .84, .96, .92, .76, .82, .62),
         (C, .70, .45, .32, .44, .12, .64)],
    ], "Curve all the way down, then loop around."),
    "7": (0.64, [
        [(M, .08, .04), (L, .90, .04), (L, .34, 1)],
    ], "Straight across the top, then slant down."),
    "8": (0.64, [
        [(M, .52, .02), (C, .22, .02, .18, .24, .34, .38),
         (C, .50, .50, .88, .58, .88, .76),
         (C, .88, 1.03, .14, 1.03, .14, .76),
         (C, .14, .58, .52, .50, .68, .38),
         (C, .84, .24, .80, .02, .52, .02)],
    ], "Round and round, like a figure eight."),
    "9": (0.64, [
        [(M, .88, .32), (C, .88, .07, .60, -.03, .42, .04),
         (C, .20, .12, .12, .28, .18, .45),
         (C, .27, .63, .62, .67, .80, .52),
         (C, .86, .46, .88, .38, .88, .32),
         # Straight down, not curled: a hooked tail reads as a "g".
         (L, .84, 1)],
    ], "A circle on top, then a line straight down."),
}

ONES = ['zero', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight',
        'nine', 'ten', 'eleven', 'twelve', 'thirteen', 'fourteen', 'fifteen',
        'sixteen', 'seventeen', 'eighteen', 'nineteen']
TENS = ['', '', 'twenty', 'thirty', 'forty', 'fifty', 'sixty', 'seventy',
        'eighty', 'ninety']
KEYCAPS = ['0️⃣', '1️⃣', '2️⃣', '3️⃣', '4️⃣', '5️⃣', '6️⃣', '7️⃣', '8️⃣', '9️⃣']


def word(n):
    if n == 100:
        return 'one hundred'
    if n < 20:
        return ONES[n]
    return TENS[n // 10] + ('-' + ONES[n % 10] if n % 10 else '')


def cap(s):
    return s[0].upper() + s[1:]


DIGIT_GAP = 0.14   # between digits of one number, as a fraction of height
NUMBER_GAP = 0.55  # between numbers in a row


def emit(stroke, cx, top, h, w):
    def X(u):
        return round(cx + (u - 0.5) * w, 1)

    def Y(v):
        return round(top + v * h, 1)

    out = []
    for seg in stroke:
        op = seg[0]
        if op == C:
            x1, y1, x2, y2, x, y = seg[1:]
            out.append(f"C{X(x1)} {Y(y1)} {X(x2)} {Y(y2)} {X(x)} {Y(y)}")
        else:
            x, y = seg[1:]
            out.append(f"{op}{X(x)} {Y(y)}")
    return " ".join(out)


def number_units(text):
    """Width of one number in units of glyph height."""
    return (sum(DIGITS[d][0] for d in text)
            + DIGIT_GAP * (len(text) - 1))


def row(numbers, height_pref, max_width=820.0, canvas=(1000.0, 600.0)):
    """Lay a row of numbers across the canvas, shrinking to fit.

    Returns the SVG path strings in stroke order: every stroke of the first
    number, then the second, so the child writes left to right.
    """
    units = (sum(number_units(n) for n in numbers)
             + NUMBER_GAP * (len(numbers) - 1))
    h = min(height_pref, max_width / units)
    total = units * h
    # 9 descends a little below the baseline and 0/3/8 overshoot it, so centre
    # on the glyph box rather than on the canvas and keep the slack.
    top = (canvas[1] - h) / 2
    x = (canvas[0] - total) / 2

    paths = []
    for n in numbers:
        for d in n:
            wf, strokes, _ = DIGITS[d]
            w = wf * h
            for s in strokes:
                paths.append(emit(s, x + w / 2, top, h, w))
            x += w + DIGIT_GAP * h
        x += NUMBER_GAP * h - DIGIT_GAP * h
    return paths


def digits_pack():
    lessons = []
    for i in range(10):
        d = str(i)
        _, _, motion = DIGITS[d]
        acts = []
        for k, (count, hpref) in enumerate([(1, 440), (2, 340), (3, 260)]):
            paths = row([d] * count, hpref)
            if k == 0:
                prompt = f"This is {word(i)}. {motion}"
            elif k == 1:
                prompt = f"Two more {d}'s. Same way every time."
            else:
                prompt = f"Three little {d}'s. Count them: one, two, three!"
            acts.append({"id": f"d{i:02d}{'abc'[k]}", "prompt": prompt,
                         "strokes": paths})
        lessons.append({
            "id": f"d{i:02d}",
            "title": cap(word(i)),
            "skill": f"number.digit.{i}",
            "icon": KEYCAPS[i],
            "activities": acts,
        })
    return {
        "id": "numbers.digits.en-IN",
        "title": "Numbers 0–9",
        "version": 1,
        "locale": "en-IN",
        "band": "lkg",
        "lessons": lessons,
    }


def counting_pack():
    """Every number from 10 to 100, written out two at a time."""
    lessons = []
    for tens in range(1, 10):
        acts = []
        for k in range(5):
            pair = [str(tens * 10 + k * 2), str(tens * 10 + k * 2 + 1)]
            acts.append({
                "id": f"c{tens}{'abcde'[k]}",
                "prompt": f"{cap(word(int(pair[0])))}, then {word(int(pair[1]))}.",
                "strokes": row(pair, 300),
            })
        first, last = tens * 10, tens * 10 + 9
        lessons.append({
            "id": f"c{tens:02d}",
            "title": f"{cap(word(first))} to {word(last)}",
            "skill": f"number.tens.{first}",
            "icon": '🔟' if tens == 1 else KEYCAPS[tens],
            "activities": acts,
        })

    lessons.append({
        "id": "c10",
        "title": "One Hundred",
        "skill": "number.tens.100",
        "icon": "💯",
        "activities": [
            {"id": "c10a",
             "prompt": "One hundred! Three digits: one, zero, zero.",
             "strokes": row(["100"], 420)},
            {"id": "c10b",
             "prompt": "One hundred, and one hundred again.",
             "strokes": row(["100", "100"], 300)},
            {"id": "c10c",
             "prompt": "Ninety-eight, ninety-nine, one hundred. You counted "
                       "to a hundred!",
             "strokes": row(["98", "99", "100"], 240)},
        ],
    })

    return {
        "id": "numbers.counting.en-IN",
        "title": "Counting to 100",
        "version": 1,
        "locale": "en-IN",
        # Two digits side by side at size is a real step up from one glyph.
        "band": "ukg",
        "lessons": lessons,
    }


def contact_sheet(pack, activity_index, path, start=0, count=15, cols=3):
    cw, chh = 1000, 600
    lessons = pack["lessons"][start:start + count]
    # qlmanage crops non-square thumbnails rather than fitting them, so keep
    # the grid at 3 x 5 cells (3000 x 3000) even when it is not full.
    rows = (count + cols - 1) // cols
    parts = [
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{cols * cw}" '
        f'height="{rows * chh}" viewBox="0 0 {cols * cw} {rows * chh}">',
        f'<rect width="{cols * cw}" height="{rows * chh}" fill="#FDF6E9"/>',
    ]
    for n, lesson in enumerate(lessons):
        ox, oy = (n % cols) * cw, (n // cols) * chh
        parts.append(f'<g transform="translate({ox},{oy})">')
        parts.append(f'<rect width="{cw}" height="{chh}" fill="none" '
                     'stroke="#D8CDBA" stroke-width="3"/>')
        idx = min(activity_index, len(lesson["activities"]) - 1)
        for d in lesson["activities"][idx]["strokes"]:
            parts.append(f'<path d="{d}" fill="none" stroke="#E8582B" '
                         'stroke-width="24" stroke-linecap="round" '
                         'stroke-linejoin="round"/>')
        parts.append(f'<text x="24" y="70" font-size="52" fill="#8A8070">'
                     f'{lesson["title"]}</text>')
        parts.append("</g>")
    parts.append("</svg>")
    open(path, "w").write("\n".join(parts))


if __name__ == "__main__":
    digits_out, counting_out, sheet_dir = sys.argv[1], sys.argv[2], sys.argv[3]
    dp, cp = digits_pack(), counting_pack()
    for pack, out in ((dp, digits_out), (cp, counting_out)):
        with open(out, "w") as f:
            json.dump(pack, f, ensure_ascii=False, indent=1)
            f.write("\n")
        print(f"{pack['title']}: {len(pack['lessons'])} lessons, "
              f"{sum(len(l['activities']) for l in pack['lessons'])} activities, "
              f"{sum(len(a['strokes']) for l in pack['lessons'] for a in l['activities'])} strokes")

    contact_sheet(dp, 0, f"{sheet_dir}/num_a.svg", 0, 15)
    contact_sheet(dp, 2, f"{sheet_dir}/num_c.svg", 0, 15)
    contact_sheet(cp, 0, f"{sheet_dir}/cnt_a.svg", 0, 15)
    contact_sheet(cp, 4, f"{sheet_dir}/cnt_e.svg", 0, 15)
