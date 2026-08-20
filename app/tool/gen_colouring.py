#!/usr/bin/env python3
"""Generate the colouring content pack for Rekha.

Colouring is the one activity in the app with no right answer, which is the
whole reason it earns its place: §2 promises no failure state, and a picture
where any colour is correct is the purest form of that promise. A child who
has just been told three times that "A" goes top-down gets somewhere the
machine has no opinion.

Pictures are authored as lists of closed regions in the same 1000x600 design
space as everything else, largest first: the app hit-tests regions back to
front, so a door authored after a wall sits on top of it and can be coloured
separately. Every region is closed with Z, because the app fills the polygon
the path parser produces and an unclosed path fills as a wedge.
"""
import json

K = 0.5523  # circle-to-cubic magic constant


def ellipse(cx, cy, rx, ry):
    x, y = round(cx, 1), round(cy, 1)
    ax, ay = round(rx * K, 1), round(ry * K, 1)
    rx, ry = round(rx, 1), round(ry, 1)
    return (
        f"M{x} {y - ry} "
        f"C{x + ax} {y - ry} {x + rx} {y - ay} {x + rx} {y} "
        f"C{x + rx} {y + ay} {x + ax} {y + ry} {x} {y + ry} "
        f"C{x - ax} {y + ry} {x - rx} {y + ay} {x - rx} {y} "
        f"C{x - rx} {y - ay} {x - ax} {y - ry} {x} {y - ry} Z"
    )


def circle(cx, cy, r):
    return ellipse(cx, cy, r, r)


def poly(points):
    head = f"M{round(points[0][0], 1)} {round(points[0][1], 1)}"
    rest = " ".join(f"L{round(x, 1)} {round(y, 1)}" for x, y in points[1:])
    return f"{head} {rest} Z"


def rect(x, y, w, h):
    return poly([(x, y), (x + w, y), (x + w, y + h), (x, y + h)])


def star(cx, cy, outer, inner, points=5):
    import math
    pts = []
    for i in range(points * 2):
        r = outer if i % 2 == 0 else inner
        a = -math.pi / 2 + i * math.pi / points
        pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return poly(pts)


def sun():
    import math
    regions = [circle(500, 300, 130)]
    for i in range(8):
        a = i * math.pi / 4
        base = 132
        tip = 235
        spread = 0.19
        regions.append(poly([
            (500 + base * math.cos(a - spread), 300 + base * math.sin(a - spread)),
            (500 + tip * math.cos(a), 300 + tip * math.sin(a)),
            (500 + base * math.cos(a + spread), 300 + base * math.sin(a + spread)),
        ]))
    return regions


def flower():
    import math
    regions = []
    for i in range(6):
        a = -math.pi / 2 + i * math.pi / 3
        regions.append(ellipse(500 + 118 * math.cos(a), 250 + 118 * math.sin(a), 66, 66))
    regions.append(rect(482, 300, 36, 250))          # stem
    regions.append(ellipse(420, 430, 68, 34))        # leaf left
    regions.append(ellipse(580, 470, 68, 34))        # leaf right
    regions.append(circle(500, 250, 62))             # centre, drawn last = on top
    return regions


# name, word, emoji, regions (back to front), spoken prompt
PICTURES = [
    ("apple", "an apple", "🍎", [
        ellipse(500, 330, 175, 185),
        rect(487, 120, 26, 90),
        ellipse(585, 140, 78, 40),
    ], "Colour the apple. Any colour you like!"),

    ("tree", "a tree", "🌳", [
        rect(465, 320, 70, 235),
        circle(500, 240, 145),
        circle(380, 300, 100),
        circle(620, 300, 100),
    ], "Colour the tree. Green leaves, or make it your own!"),

    ("house", "a house", "🏠", [
        rect(320, 290, 360, 265),
        poly([(285, 295), (500, 130), (715, 295)]),
        rect(455, 400, 105, 155),
        rect(360, 335, 85, 80),
        rect(575, 335, 85, 80),
    ], "Colour the house. Pick a colour for the roof!"),

    ("car", "a car", "🚗", [
        poly([(210, 330), (790, 330), (790, 440), (210, 440)]),
        poly([(320, 330), (400, 235), (620, 235), (690, 330)]),
        circle(330, 452, 72),
        circle(670, 452, 72),
    ], "Colour the car. What colour shall the wheels be?"),

    ("fish", "a fish", "🐟", [
        ellipse(470, 300, 210, 128),
        poly([(660, 300), (835, 200), (835, 400)]),
        poly([(430, 175), (530, 175), (470, 100)]),
        circle(370, 262, 26),
    ], "Colour the fish. Give it bright stripes!"),

    ("boat", "a boat", "⛵", [
        rect(90, 470, 820, 90),
        poly([(230, 400), (770, 400), (690, 470), (310, 470)]),
        rect(487, 120, 24, 280),
        poly([(510, 130), (720, 390), (510, 390)]),
        poly([(478, 150), (300, 390), (478, 390)]),
    ], "Colour the boat. Blue water, or purple water!"),

    ("sun", "the sun", "☀️", sun(),
     "Colour the sun. Make it shine!"),

    ("star", "a star", "⭐", [
        star(500, 300, 235, 100),
    ], "Colour the star. All of it, right to the points!"),

    ("flower", "a flower", "🌸", flower(),
     "Colour the flower. Every petal a different colour!"),

    ("butterfly", "a butterfly", "🦋", [
        ellipse(345, 235, 130, 105),
        ellipse(655, 235, 130, 105),
        ellipse(375, 400, 105, 85),
        ellipse(625, 400, 105, 85),
        ellipse(500, 315, 34, 165),
    ], "Colour the butterfly. Both wings the same, or not!"),

    ("balloon", "a balloon", "🎈", [
        ellipse(500, 250, 155, 185),
        poly([(470, 432), (530, 432), (500, 480)]),
        rect(494, 478, 12, 90),
    ], "Colour the balloon. Big and bright!"),

    ("kite", "a kite", "🪁", [
        poly([(500, 80), (720, 300), (500, 300)]),
        poly([(500, 80), (280, 300), (500, 300)]),
        poly([(500, 300), (720, 300), (500, 545)]),
        poly([(500, 300), (280, 300), (500, 545)]),
    ], "Colour the kite. A colour for each corner!"),
]

# Six lessons of two pictures. Deliberately short: colouring is a breather
# between tracing chapters, not a chapter of its own.
# Ids are "cl", not "c": the counting pack already owns c01-c10, and lesson
# ids key the star ledger. Two chapters sharing an id share a child's progress.
LESSONS = [
    ("cl01", "Colour the Garden", "🌳", ["apple", "tree"]),
    ("cl02", "Colour the Street", "🏠", ["house", "car"]),
    ("cl03", "Colour the Water", "⛵", ["fish", "boat"]),
    ("cl04", "Colour the Sky", "☀️", ["sun", "star"]),
    ("cl05", "Colour the Flutterers", "🦋", ["flower", "butterfly"]),
    ("cl06", "Colour the Party", "🎈", ["balloon", "kite"]),
]

# Eight crayons. Enough to choose from, few enough to fit one row of targets a
# four-year-old can actually hit.
PALETTE = [
    "#F2542D", "#FFB627", "#FFE066", "#3DBE8B",
    "#41A7DC", "#8B7BD8", "#F58BB0", "#8A5A32",
]


def build():
    by_name = {p[0]: p for p in PICTURES}
    lessons = []
    for lid, title, icon, names in LESSONS:
        acts = []
        for k, name in enumerate(names):
            _, word, _, regions, prompt = by_name[name]
            acts.append({
                "id": f"{lid}{'abc'[k]}",
                "prompt": prompt,
                "type": "colour",
                "regions": regions,
                "palette": PALETTE,
            })
        lessons.append({
            "id": lid,
            "title": title,
            "skill": f"colour.{lid}",
            "icon": icon,
            "activities": acts,
        })
    return {
        "id": "colouring.en-IN",
        "title": "Colouring",
        "version": 1,
        "locale": "en-IN",
        "band": "nursery",
        "lessons": lessons,
    }


if __name__ == "__main__":
    import sys
    pack = build()
    with open(sys.argv[1], "w") as f:
        json.dump(pack, f, ensure_ascii=False, indent=1)
        f.write("\n")
    print(f"{len(pack['lessons'])} lessons, "
          f"{sum(len(l['activities']) for l in pack['lessons'])} pictures, "
          f"{sum(len(a['regions']) for l in pack['lessons'] for a in l['activities'])} regions")
