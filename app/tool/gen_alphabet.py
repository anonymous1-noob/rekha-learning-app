#!/usr/bin/env python3
"""Generate the uppercase alphabet content pack for Rekha.

Letterforms are authored once in a normalised box -- x in [0,1] left to right,
y in [0,1] from the cap line down to the baseline -- and then emitted at three
sizes. Stroke order and direction are the real content here: the tracing engine
scores sequence and direction, so "A" drawn bottom-up scores badly on purpose.
Order follows standard handwriting instruction (top-down, left-right).

Only absolute M / L / C are emitted, because that is what the app's path
parser accepts.
"""
import json

M, L, C = "M", "L", "C"

# name, width/height ratio, strokes, word, emoji, motion prompt
LETTERS = [
    ("A", 0.78, [
        [(M, .50, 0), (L, .06, 1)],
        [(M, .50, 0), (L, .94, 1)],
        [(M, .19, .70), (L, .81, .70)],
    ], "Apple", "🍎", "Slant down, slant down, then across."),
    ("B", 0.72, [
        [(M, .12, 0), (L, .12, 1)],
        [(M, .12, 0), (C, .78, 0, .78, .50, .12, .50)],
        [(M, .12, .50), (C, .86, .50, .86, 1, .12, 1)],
    ], "Ball", "⚽", "Straight down, then two big bumps."),
    ("C", 0.78, [
        [(M, .88, .20), (C, .68, -.05, .10, .02, .10, .50),
         (C, .10, .98, .68, 1.05, .88, .80)],
    ], "Cat", "🐱", "Start at the top and curve all the way round."),
    ("D", 0.78, [
        [(M, .12, 0), (L, .12, 1)],
        [(M, .12, 0), (C, .92, .04, .92, .96, .12, 1)],
    ], "Drum", "🥁", "Straight down, then one big belly."),
    ("E", 0.68, [
        [(M, .14, 0), (L, .14, 1)],
        [(M, .14, 0), (L, .84, 0)],
        [(M, .14, .50), (L, .72, .50)],
        [(M, .14, 1), (L, .84, 1)],
    ], "Elephant", "🐘", "Down, then three lines across."),
    ("F", 0.68, [
        [(M, .14, 0), (L, .14, 1)],
        [(M, .14, 0), (L, .84, 0)],
        [(M, .14, .50), (L, .72, .50)],
    ], "Fish", "🐟", "Down, then a hat and a belt."),
    ("G", 0.80, [
        [(M, .88, .20), (C, .68, -.05, .10, .02, .10, .50),
         (C, .10, .98, .72, 1.06, .90, .76), (L, .90, .56), (L, .60, .56)],
    ], "Goat", "🐐", "Curve round like C, then tuck in a little shelf."),
    ("H", 0.76, [
        [(M, .13, 0), (L, .13, 1)],
        [(M, .87, 0), (L, .87, 1)],
        [(M, .13, .50), (L, .87, .50)],
    ], "House", "🏠", "Down, down, and a bridge in the middle."),
    ("I", 0.46, [
        [(M, .50, 0), (L, .50, 1)],
        [(M, .18, 0), (L, .82, 0)],
        [(M, .18, 1), (L, .82, 1)],
    ], "Ice cream", "🍦", "Straight down, then a hat and shoes."),
    ("J", 0.52, [
        [(M, .66, 0), (L, .66, .70), (C, .66, 1.02, .16, 1.06, .10, .72)],
    ], "Jeep", "🚙", "Down, then hook to the left."),
    ("K", 0.74, [
        [(M, .14, 0), (L, .14, 1)],
        [(M, .86, 0), (L, .16, .54)],
        [(M, .16, .54), (L, .88, 1)],
    ], "Kite", "🪁", "Down, then slant in and slant out."),
    ("L", 0.66, [
        [(M, .16, 0), (L, .16, 1), (L, .86, 1)],
    ], "Lion", "🦁", "All the way down, then walk across."),
    ("M", 0.92, [
        [(M, .10, 0), (L, .10, 1)],
        [(M, .10, 0), (L, .50, .62), (L, .90, 0)],
        [(M, .90, 0), (L, .90, 1)],
    ], "Mango", "🥭", "Down, a valley in the middle, then down."),
    ("N", 0.78, [
        [(M, .13, 0), (L, .13, 1)],
        [(M, .13, 0), (L, .87, 1)],
        [(M, .87, 0), (L, .87, 1)],
    ], "Nose", "👃", "Down, slide to the bottom, then down again."),
    ("O", 0.82, [
        [(M, .50, 0), (C, .16, 0, .04, .22, .04, .50),
         (C, .04, .78, .16, 1, .50, 1), (C, .84, 1, .96, .78, .96, .50),
         (C, .96, .22, .84, 0, .50, 0)],
    ], "Orange", "🍊", "One big circle, all the way round."),
    ("P", 0.72, [
        [(M, .12, 0), (L, .12, 1)],
        [(M, .12, 0), (C, .88, 0, .88, .56, .12, .56)],
    ], "Parrot", "🦜", "Down, then one bump at the top."),
    ("Q", 0.82, [
        [(M, .50, 0), (C, .16, 0, .04, .22, .04, .50),
         (C, .04, .78, .16, 1, .50, 1), (C, .84, 1, .96, .78, .96, .50),
         (C, .96, .22, .84, 0, .50, 0)],
        [(M, .62, .70), (L, 1.00, 1.08)],
    ], "Queen", "👑", "A big circle, then a little tail."),
    ("R", 0.76, [
        [(M, .12, 0), (L, .12, 1)],
        [(M, .12, 0), (C, .86, 0, .86, .54, .12, .54)],
        [(M, .36, .54), (L, .90, 1)],
    ], "Rainbow", "🌈", "Down, a bump, then a kicking leg."),
    ("S", 0.72, [
        [(M, .86, .16), (C, .70, -.05, .12, -.04, .12, .28),
         (C, .12, .56, .88, .46, .88, .72), (C, .88, 1.05, .28, 1.05, .12, .84)],
    ], "Sun", "☀️", "Curve one way, then curve back the other."),
    ("T", 0.76, [
        [(M, .08, 0), (L, .92, 0)],
        [(M, .50, 0), (L, .50, 1)],
    ], "Tree", "🌳", "Across the top, then straight down."),
    ("U", 0.78, [
        [(M, .10, 0), (L, .10, .62), (C, .10, 1.04, .90, 1.04, .90, .62),
         (L, .90, 0)],
    ], "Umbrella", "☂️", "Down, scoop along the bottom, and up."),
    ("V", 0.80, [
        [(M, .06, 0), (L, .50, 1), (L, .94, 0)],
    ], "Van", "🚐", "Down to the point, then back up."),
    ("W", 1.02, [
        [(M, .04, 0), (L, .27, 1), (L, .50, .26), (L, .73, 1), (L, .96, 0)],
    ], "Watch", "⌚", "Down, up, down, up."),
    ("X", 0.76, [
        [(M, .10, 0), (L, .90, 1)],
        [(M, .90, 0), (L, .10, 1)],
    ], "Xylophone", "🎶", "One slant, then a slant to cross it."),
    ("Y", 0.76, [
        [(M, .10, 0), (L, .50, .52), (L, .50, 1)],
        [(M, .90, 0), (L, .50, .52)],
    ], "Yo-yo", "🪀", "Slant in to the middle and keep going down."),
    ("Z", 0.76, [
        [(M, .10, 0), (L, .90, 0), (L, .10, 1), (L, .90, 1)],
    ], "Zebra", "🦓", "Across, slant all the way down, then across."),
]

# (height, top edge, x centres). The letter shrinks toward writing size across
# the three activities while the tolerance band stays fixed, so each step is
# genuinely harder than the last.
SIZES = [
    (440, 80, [500]),
    (340, 130, [300, 700]),
    (260, 170, [220, 500, 780]),
]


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


def build():
    lessons = []
    for i, (ch, wf, strokes, word, emoji, motion) in enumerate(LETTERS):
        lid = f"a{i + 1:02d}"
        acts = []
        for k, (h, top, centres) in enumerate(SIZES):
            w = wf * h
            paths = []
            for cx in centres:
                for s in strokes:
                    paths.append(emit(s, cx, top, h, w))
            if k == 0:
                prompt = f"This is {ch}. {motion}"
            elif k == 1:
                prompt = f"Two more {ch}'s. Same way every time."
            else:
                prompt = f"Three little {ch}'s. {ch} for {word}!"
            acts.append({"id": f"{lid}{'abc'[k]}", "prompt": prompt,
                         "strokes": paths})
        lessons.append({
            "id": lid,
            "title": f"{ch} for {word}",
            "skill": f"letter.upper.{ch.lower()}",
            "icon": emoji,
            "activities": acts,
        })
    return {
        "id": "alphabet.upper.en-IN",
        "title": "Big Letters A–Z",
        "version": 1,
        "locale": "en-IN",
        "band": "lkg",
        "lessons": lessons,
    }


def contact_sheet(pack, activity_index, path, start=0, count=15, cols=3):
    """Render one activity of a slice of letters to an SVG for eyeballing.

    Kept square (3 x 1000 wide by 5 x 600 tall) because qlmanage crops
    non-square thumbnails instead of fitting them.
    """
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
        for d in lesson["activities"][activity_index]["strokes"]:
            parts.append(f'<path d="{d}" fill="none" stroke="#E8582B" '
                         'stroke-width="26" stroke-linecap="round" '
                         'stroke-linejoin="round"/>')
        parts.append(f'<text x="24" y="70" font-size="60" fill="#8A8070">'
                     f'{lesson["title"][0]}</text>')
        parts.append("</g>")
    parts.append("</svg>")
    open(path, "w").write("\n".join(parts))


if __name__ == "__main__":
    import sys
    pack = build()
    out = sys.argv[1]
    with open(out, "w") as f:
        json.dump(pack, f, ensure_ascii=False, indent=1)
        f.write("\n")
    sheet_dir = sys.argv[2]
    contact_sheet(pack, 0, f"{sheet_dir}/sheet_a1.svg", 0, 15)
    contact_sheet(pack, 0, f"{sheet_dir}/sheet_a2.svg", 11, 15)
    contact_sheet(pack, 2, f"{sheet_dir}/sheet_c1.svg", 0, 15)
    print(f"{len(pack['lessons'])} lessons, "
          f"{sum(len(l['activities']) for l in pack['lessons'])} activities, "
          f"{sum(len(a['strokes']) for l in pack['lessons'] for a in l['activities'])} strokes")
