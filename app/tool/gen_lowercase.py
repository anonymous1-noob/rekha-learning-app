#!/usr/bin/env python3
"""Generate the lowercase alphabet content pack for Rekha.

The uppercase generator authors every letter between a cap line and a
baseline, which is all an uppercase letter needs. Lowercase does not fit in
that box: half the alphabet climbs above the x-height and six letters hang
below the baseline, and a "g" whose tail is clipped to the baseline is not a
"g". So the normalised box here is the whole em, with four lines in it:

    v = 0.00   ascender line   (b d f h k l, and the dots of i j)
    v = 0.30   x-height        (the top of a c e m n o r s u v w x z)
    v = 0.75   baseline
    v = 1.00   descender line  (g j p q y)

Every letter is authored once against those lines and emitted at three sizes,
exactly as the uppercase pack is, so "the same letter, smaller" stays a
parameter rather than a copy-paste.

Stroke order and direction are the content -- the engine scores both. Order
follows the same handwriting instruction the uppercase pack does: stem before
bowl, top-down, left-right. An "a" whose bowl is drawn clockwise scores badly
on purpose, because that is the habit you do not want a five-year-old to form.

The dots on i and j are short strokes, not tiny circles. A circle small enough
to be a dot is small enough that the scorer's look-behind window wraps most of
the way round it, and every point near the end reads as a direction reversal.
A short tick has no such problem, and under a round cap at stroke width it
draws as a dot anyway.
"""
import json

M, L, C = "M", "L", "C"

# A dot on an i or a j, authored as a centre point rather than a pair of
# coordinates. The engine has to be able to traverse every stroke, so a dot
# is really a very short tick -- and its length is absolute rather than a
# fraction of the em, so that it stays traceable at the smallest size
# without becoming a dash at the largest.
DOT = "DOT"
DOT_HALF = 22.0  # design-space pixels either side of centre


# name, width/height ratio, strokes, word, emoji, motion prompt
LETTERS = [
    ("a", 0.60, [
        [(M, .70, .40), (C, .52, .26, .22, .32, .22, .53),
         (C, .22, .75, .52, .80, .70, .66)],
        [(M, .70, .30), (L, .70, .75)],
    ], "ant", "🐜", "Round like a ball, then straight down."),
    ("b", 0.62, [
        [(M, .20, 0), (L, .20, .75)],
        [(M, .20, .45), (C, .42, .30, .76, .36, .76, .55),
         (C, .76, .75, .42, .82, .20, .70)],
    ], "bat", "🦇", "Tall stick down, then a tummy."),
    ("c", 0.58, [
        [(M, .74, .40), (C, .58, .27, .22, .29, .22, .53),
         (C, .22, .77, .58, .79, .74, .66)],
    ], "cup", "🥤", "Curve round, like a little C."),
    ("d", 0.62, [
        [(M, .74, .40), (C, .58, .27, .22, .29, .22, .53),
         (C, .22, .77, .58, .79, .74, .66)],
        [(M, .74, 0), (L, .74, .75)],
    ], "dog", "🐶", "A tummy first, then a tall stick down."),
    ("e", 0.58, [
        [(M, .22, .56), (L, .76, .56),
         (C, .76, .34, .40, .25, .26, .40),
         (C, .15, .53, .23, .77, .46, .78),
         (C, .60, .78, .70, .72, .76, .63)],
    ], "egg", "🥚", "Across, then round and round."),
    ("f", 0.50, [
        [(M, .74, .10), (C, .62, -.03, .36, .00, .36, .20), (L, .36, .75)],
        [(M, .14, .34), (L, .64, .34)],
    ], "fan", "🪭", "Hook over the top and down, then a belt."),
    ("g", 0.62, [
        [(M, .72, .40), (C, .56, .27, .22, .30, .22, .52),
         (C, .22, .75, .56, .80, .72, .66)],
        [(M, .72, .30), (L, .72, .86), (C, .72, 1.03, .38, 1.04, .26, .93)],
    ], "goat", "🐐", "A tummy, then down with a tail underneath."),
    ("h", 0.62, [
        [(M, .20, 0), (L, .20, .75)],
        [(M, .20, .46), (C, .36, .30, .76, .32, .76, .53), (L, .76, .75)],
    ], "hat", "🎩", "Tall stick down, then a hump."),
    ("i", 0.32, [
        [(M, .50, .30), (L, .50, .75)],
        [(DOT, .50, .145)],
    ], "ink", "🖋️", "A little stick, then a dot on top."),
    ("j", 0.36, [
        [(M, .54, .30), (L, .54, .86), (C, .54, 1.03, .26, 1.04, .16, .93)],
        [(DOT, .54, .145)],
    ], "jug", "🫗", "Down and hook, then a dot on top."),
    ("k", 0.60, [
        [(M, .20, 0), (L, .20, .75)],
        [(M, .74, .32), (L, .24, .56)],
        [(M, .34, .49), (L, .76, .75)],
    ], "kite", "🪁", "Tall stick, then in and out."),
    ("l", 0.30, [
        [(M, .50, 0), (L, .50, .75)],
    ], "leaf", "🍃", "One tall stick, all the way down."),
    ("m", 0.86, [
        [(M, .14, .32), (L, .14, .75)],
        [(M, .14, .45), (C, .25, .30, .49, .32, .49, .52), (L, .49, .75)],
        [(M, .49, .45), (C, .60, .30, .86, .32, .86, .52), (L, .86, .75)],
    ], "moon", "🌙", "Down, then two humps."),
    ("n", 0.62, [
        [(M, .20, .32), (L, .20, .75)],
        [(M, .20, .45), (C, .34, .30, .76, .32, .76, .53), (L, .76, .75)],
    ], "nest", "🪹", "Down, then one hump."),
    ("o", 0.62, [
        [(M, .48, .29), (C, .26, .29, .17, .40, .17, .53),
         (C, .17, .68, .26, .79, .48, .79),
         (C, .70, .79, .79, .68, .79, .53),
         (C, .79, .40, .70, .29, .48, .29)],
    ], "owl", "🦉", "One little circle, all the way round."),
    ("p", 0.62, [
        [(M, .20, .32), (L, .20, 1.0)],
        [(M, .20, .45), (C, .40, .30, .78, .34, .78, .54),
         (C, .78, .75, .40, .81, .20, .68)],
    ], "pot", "🍲", "Down below the line, then a tummy."),
    ("q", 0.62, [
        [(M, .74, .40), (C, .58, .27, .22, .30, .22, .53),
         (C, .22, .76, .58, .80, .74, .66)],
        [(M, .74, .30), (L, .74, 1.0)],
    ], "queen", "👑", "A tummy, then down below the line."),
    ("r", 0.48, [
        [(M, .24, .32), (L, .24, .75)],
        [(M, .24, .47), (C, .36, .32, .58, .28, .76, .33)],
    ], "rat", "🐀", "Down, then a little shoulder."),
    ("s", 0.52, [
        [(M, .74, .38), (C, .60, .26, .26, .25, .25, .40),
         (C, .24, .52, .48, .55, .62, .59),
         (C, .78, .63, .77, .77, .58, .79),
         (C, .42, .80, .30, .74, .23, .65)],
    ], "sun", "☀️", "A little snake, in and out."),
    ("t", 0.44, [
        [(M, .46, .06), (L, .46, .66), (C, .46, .79, .64, .81, .76, .73)],
        [(M, .16, .32), (L, .72, .32)],
    ], "tap", "🚰", "Down with a curl, then a belt."),
    ("u", 0.62, [
        [(M, .20, .32), (L, .20, .58), (C, .20, .77, .58, .81, .76, .64)],
        [(M, .76, .32), (L, .76, .75)],
    ], "umbrella", "☂️", "Down, scoop up, then straight down."),
    ("v", 0.58, [
        [(M, .16, .32), (L, .48, .75), (L, .80, .32)],
    ], "van", "🚐", "Down to a point, then up."),
    ("w", 0.84, [
        [(M, .10, .32), (L, .29, .75), (L, .48, .44), (L, .67, .75),
         (L, .86, .32)],
    ], "web", "🕸️", "Down, up, down, up."),
    ("x", 0.56, [
        [(M, .18, .32), (L, .78, .75)],
        [(M, .78, .32), (L, .18, .75)],
    ], "box", "📦", "One slant, then a slant to cross it."),
    ("y", 0.58, [
        [(M, .16, .32), (L, .47, .74)],
        [(M, .80, .32), (L, .38, 1.0)],
    ], "yak", "🐃", "A short slant, then a long one down below."),
    ("z", 0.56, [
        [(M, .18, .32), (L, .78, .32), (L, .18, .75), (L, .78, .75)],
    ], "zip", "🤐", "Across, slant down, then across."),
]

# (em height, top edge, x centres). Shorter than the uppercase sizes because
# this box spans ascender to descender, not cap line to baseline -- the
# x-height a child actually writes at ends up comparable.
SIZES = [
    (430, 85, [500]),
    (330, 135, [300, 700]),
    (250, 175, [220, 500, 780]),
]


def emit(stroke, cx, top, h, w):
    def X(u):
        return round(cx + (u - 0.5) * w, 1)

    def Y(v):
        return round(top + v * h, 1)

    out = []
    for seg in stroke:
        op = seg[0]
        if op == DOT:
            x, y = seg[1:]
            out.append(f"M{X(x)} {round(Y(y) - DOT_HALF, 1)} "
                       f"L{X(x)} {round(Y(y) + DOT_HALF, 1)}")
        elif op == C:
            x1, y1, x2, y2, x, y = seg[1:]
            out.append(f"C{X(x1)} {Y(y1)} {X(x2)} {Y(y2)} {X(x)} {Y(y)}")
        else:
            x, y = seg[1:]
            out.append(f"{op}{X(x)} {Y(y)}")
    return " ".join(out)


def build():
    lessons = []
    for i, (ch, wf, strokes, word, emoji, motion) in enumerate(LETTERS):
        lid = f"s{i + 1:02d}"
        acts = []
        for k, (h, top, centres) in enumerate(SIZES):
            w = wf * h
            paths = []
            for cx in centres:
                for s in strokes:
                    paths.append(emit(s, cx, top, h, w))
            if k == 0:
                prompt = f"This is little {ch}. {motion}"
            elif k == 1:
                prompt = f"Two little {ch}'s. Same way every time."
            else:
                prompt = f"Three little {ch}'s. {ch} for {word}!"
            acts.append({"id": f"{lid}{'abc'[k]}", "prompt": prompt,
                         "strokes": paths})
        lessons.append({
            "id": lid,
            "title": f"little {ch} for {word}",
            "skill": f"letter.lower.{ch}",
            "icon": emoji,
            "activities": acts,
        })
    return {
        "id": "alphabet.lower.en-IN",
        "title": "Little Letters a–z",
        "version": 1,
        "locale": "en-IN",
        "band": "ukg",
        "lessons": lessons,
    }


def contact_sheet(pack, activity_index, path, start=0, count=15, cols=3):
    cw, chh = 1000, 600
    lessons = pack["lessons"][start:start + count]
    rows = (len(lessons) + cols - 1) // cols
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
        # The four writing lines, so a wrong ascender or descender is obvious.
        for v, colour in ((85, "#C9BCA6"), (85 + 430 * .30, "#E0D6C4"),
                          (85 + 430 * .75, "#C9BCA6"), (85 + 430.0, "#E0D6C4")):
            parts.append(f'<line x1="0" y1="{v}" x2="{cw}" y2="{v}" '
                         f'stroke="{colour}" stroke-width="2"/>')
        for d in lesson["activities"][activity_index]["strokes"]:
            parts.append(f'<path d="{d}" fill="none" stroke="#E8582B" '
                         'stroke-width="26" stroke-linecap="round" '
                         'stroke-linejoin="round"/>')
        parts.append("</g>")
    parts.append("</svg>")
    open(path, "w").write("\n".join(parts))


if __name__ == "__main__":
    import sys
    pack = build()
    with open(sys.argv[1], "w") as f:
        json.dump(pack, f, ensure_ascii=False, indent=1)
        f.write("\n")
    if len(sys.argv) > 2:
        contact_sheet(pack, 0, f"{sys.argv[2]}/lower_1.svg", 0, 15)
        contact_sheet(pack, 0, f"{sys.argv[2]}/lower_2.svg", 11, 15)
    print(f"{len(pack['lessons'])} lessons, "
          f"{sum(len(l['activities']) for l in pack['lessons'])} activities, "
          f"{sum(len(a['strokes']) for l in pack['lessons'] for a in l['activities'])} strokes")
