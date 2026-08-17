import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rekha/audio/voice.dart';
import 'package:rekha/engine/geometry.dart';
import 'package:rekha/engine/trace_scorer.dart';
import 'package:rekha/main.dart' show kContentPacks;
import 'package:rekha/models/content.dart';

/// Content is data, so it is not covered by the compiler and has to be covered
/// by a test instead. Sixty-odd hand-authored letterforms are exactly the kind
/// of thing that goes wrong quietly: a typo in a control point makes one letter
/// impossible to trace, and nobody notices until a five-year-old is stuck on it.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(rootBundle.clear);

  // Test the packs the app actually ships, so adding a chapter to `main`
  // without covering it here is impossible.
  const packs = kContentPacks;
  const alphabet = 1, digits = 2, counting = 3;

  /// English number names, the same ones the prompts speak.
  String word(int n) {
    const ones = [
      'zero', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight',
      'nine', 'ten', 'eleven', 'twelve', 'thirteen', 'fourteen', 'fifteen',
      'sixteen', 'seventeen', 'eighteen', 'nineteen',
    ];
    const tens = [
      '', '', 'twenty', 'thirty', 'forty', 'fifty', 'sixty', 'seventy',
      'eighty', 'ninety',
    ];
    if (n == 100) return 'one hundred';
    if (n < 20) return ones[n];
    return tens[n ~/ 10] + (n % 10 == 0 ? '' : '-${ones[n % 10]}');
  }

  /// Drive the real scorer along a stroke's own centreline. This is the best
  /// trace physically possible, so anything short of a pass means the letter
  /// is unwinnable — not that the child was sloppy.
  TraceScore tracePerfectly(List<Stroke> strokes, TraceBand band) {
    final attempt = ActivityAttempt(strokes, band, kLogicalPxPerMm);
    for (final stroke in strokes) {
      for (final p in stroke.points) {
        attempt.current.addPoint(p);
      }
      attempt.advance();
    }
    return attempt.score();
  }

  test('every pack loads and lesson ids are unique across the curriculum',
      () async {
    final curriculum = await Curriculum.load(packs);

    expect(curriculum.packs.length, 6);
    expect(curriculum.lessons.length, 20 + 26 + 10 + 10 + 5 + 10);
    expect(curriculum.chapterStarts.keys, [0, 20, 46, 56, 66, 71]);
    expect(
      [for (final p in curriculum.packs) p.title],
      ['Lines and Shapes', 'Big Letters A–Z', 'Numbers 0–9',
       'Counting to 100', 'First Words', 'First Sums'],
    );

    // Progress is keyed by lesson id, so a collision across packs would make
    // two different lessons share stars.
    expect(curriculum.ids.toSet().length, curriculum.ids.length);

    final activityIds = [
      for (final l in curriculum.lessons)
        for (final a in l.activities) a.id,
    ];
    expect(activityIds.toSet().length, activityIds.length);
  });

  test('the alphabet pack covers A to Z in order, at the LKG band', () async {
    final pack = await ContentPack.load(packs[alphabet]);

    expect(pack.band, 'lkg');
    expect(pack.lessons.length, 26);

    for (var i = 0; i < 26; i++) {
      final letter = String.fromCharCode('A'.codeUnitAt(0) + i);
      final lesson = pack.lessons[i];
      expect(lesson.title.startsWith('$letter for '), isTrue,
          reason: 'lesson $i should be $letter');
      expect(lesson.skill, 'letter.upper.${letter.toLowerCase()}');
      // Band is inherited from the pack, not repeated per lesson.
      expect(lesson.band, 'lkg');
      expect(lesson.activities.length, 3);
      expect(lesson.icon, isNotEmpty);
    }
  });

  test('every stroke in every pack is drawable and on-screen', () async {
    final curriculum = await Curriculum.load(packs);
    // A little slack: S and G overshoot the cap line, Q's tail drops below the
    // baseline. They must still be comfortably inside the design space.
    const margin = 12.0;

    for (final lesson in curriculum.lessons) {
      for (final activity in lesson.activities) {
        expect(activity.prompt.trim(), isNotEmpty, reason: activity.id);
        if (activity.body is! TraceBody) continue;
        expect(activity.strokes, isNotEmpty, reason: activity.id);

        for (final stroke in activity.strokes) {
          expect(stroke.points.length, greaterThan(8),
              reason: '${activity.id}: stroke too short to trace');
          expect(stroke.length, greaterThan(30),
              reason: '${activity.id}: stroke has almost no length');

          for (final p in stroke.points) {
            expect(p.dx, inInclusiveRange(-margin, kDesignSpace.width + margin),
                reason: '${activity.id}: point off-canvas horizontally');
            expect(p.dy, inInclusiveRange(-margin, kDesignSpace.height + margin),
                reason: '${activity.id}: point off-canvas vertically');
          }
        }
      }
    }
  });

  test('a perfect trace of every activity earns three stars', () async {
    final curriculum = await Curriculum.load(packs);

    for (final lesson in curriculum.lessons) {
      final band = TraceBand.byId(lesson.band);
      for (final activity in lesson.activities) {
        if (activity.body is! TraceBody) continue;
        final score = tracePerfectly(activity.strokes, band);
        expect(score.passes(band), isTrue,
            reason: '${activity.id} (${lesson.title}) is not passable');
        expect(score.stars(band), 3,
            reason: '${activity.id} (${lesson.title}) cannot earn full marks');
        expect(score.reversals, 0, reason: activity.id);
      }
    }
  });

  test('the digit pack covers 0 to 9 in order, at the LKG band', () async {
    final pack = await ContentPack.load(packs[digits]);

    expect(pack.band, 'lkg');
    expect(pack.lessons.length, 10);

    for (var i = 0; i < 10; i++) {
      final lesson = pack.lessons[i];
      expect(lesson.skill, 'number.digit.$i');
      expect(lesson.activities.length, 3);
      // One glyph, then two, then three — the same shape as the letters.
      final per = lesson.activities[0].strokes.length;
      expect(lesson.activities[1].strokes.length, per * 2);
      expect(lesson.activities[2].strokes.length, per * 3);
    }

    // 4 and 5 are the only two-stroke digits; the rest are drawn in one.
    final twoStroke = [
      for (var i = 0; i < 10; i++)
        if (pack.lessons[i].activities.first.strokes.length == 2) i,
    ];
    expect(twoStroke, [4, 5]);
  });

  test('counting teaches every number from 10 to 100', () async {
    final pack = await ContentPack.load(packs[counting]);

    // Two digits side by side is a real step up from a single glyph.
    expect(pack.band, 'ukg');
    expect(pack.lessons.length, 10);

    // The prompt is what names the number, so it is what proves coverage.
    // A generator that skipped 47 would still produce plausible-looking
    // strokes; it could not produce the word.
    final prompts =
        pack.lessons.expand((l) => l.activities).map((a) => a.prompt).join(' ');
    final tokens = prompts
        .toLowerCase()
        .split(RegExp(r'[^a-z-]+'))
        .where((t) => t.isNotEmpty)
        .toSet();

    for (var n = 10; n < 100; n++) {
      expect(tokens, contains(word(n)), reason: '$n is never taught');
    }
    expect(prompts.toLowerCase(), contains('one hundred'));

    // Nine decades of five pairs, then the hundred.
    for (var i = 0; i < 9; i++) {
      expect(pack.lessons[i].activities.length, 5);
      expect(pack.lessons[i].skill, 'number.tens.${(i + 1) * 10}');
    }
    expect(pack.lessons.last.title, 'One Hundred');
    expect(pack.lessons.last.skill, 'number.tens.100');
  });

  test('every spoken line in the curriculum has a clip that ships', () async {
    final curriculum = await Curriculum.load(packs);
    const locale = 'en-IN';

    // A missing clip is silence, and silence is indistinguishable from a
    // broken app to a child who cannot read the prompt. Adding a lesson
    // without recording it has to fail here rather than in a five-year-old's
    // hands.
    final expected = <VoiceClip>[
      for (final lesson in curriculum.lessons) ...[
        VoiceClip.title(lesson.id),
        for (final a in lesson.activities) VoiceClip.prompt(a.id),
      ],
      // Spoken UI, so no screen depends on reading.
      const VoiceClip.ui('pick_friend'),
      const VoiceClip.ui('you_did_it'),
      const VoiceClip.ui('back_to_map'),
      const VoiceClip.ui('show_me'),
    ];

    expect(expected.length, 81 + 286 + 4);

    for (final clip in expected) {
      final key = clip.assetKey(locale);
      final ByteData bytes;
      try {
        bytes = await rootBundle.load(key);
      } catch (_) {
        fail('no audio shipped for $clip ($key)');
      }
      // A clip that exists but is empty is the failure mode of a text-to-
      // speech voice that was listed but not installed — it writes a header
      // and nothing else.
      expect(bytes.lengthInBytes, greaterThan(1200), reason: '$clip is silent');
    }
  });

  test('a letter traced backwards is detected as reversed', () async {
    final pack = await ContentPack.load(packs[alphabet]);
    final band = TraceBand.byId(pack.band);

    // "L" is one stroke: down, then across. Drawn end-to-start it is the same
    // pixels in the wrong order, which a hit-test could not tell apart.
    final l = pack.lessons.firstWhere((x) => x.title.startsWith('L for '));
    final stroke = l.activities.first.strokes.single;

    final attempt = ActivityAttempt([stroke], band, kLogicalPxPerMm);
    for (final p in stroke.points.reversed) {
      attempt.current.addPoint(p);
    }
    final score = attempt.score();

    expect(score.coverage, lessThan(0.5));
    expect(score.passes(band), isFalse);
  });

  test('letters shrink toward writing size across the three activities',
      () async {
    final pack = await ContentPack.load(packs[alphabet]);

    double heightOf(List<Stroke> strokes) {
      var top = double.infinity, bottom = -double.infinity;
      for (final s in strokes) {
        for (final p in s.points) {
          top = p.dy < top ? p.dy : top;
          bottom = p.dy > bottom ? p.dy : bottom;
        }
      }
      return bottom - top;
    }

    for (final lesson in pack.lessons) {
      final a = heightOf(lesson.activities[0].strokes);
      final b = heightOf(lesson.activities[1].strokes);
      final c = heightOf(lesson.activities[2].strokes);
      expect(a, greaterThan(b), reason: lesson.title);
      expect(b, greaterThan(c), reason: lesson.title);
    }

    // And the count goes one, two, three.
    for (final lesson in pack.lessons) {
      final per = lesson.activities[0].strokes.length;
      expect(lesson.activities[1].strokes.length, per * 2, reason: lesson.title);
      expect(lesson.activities[2].strokes.length, per * 3, reason: lesson.title);
    }
  });

  test('letters in a row never overlap', () async {
    final pack = await ContentPack.load(packs[alphabet]);

    for (final lesson in pack.lessons) {
      final per = lesson.activities[0].strokes.length;
      for (final activity in lesson.activities.skip(1)) {
        final copies = activity.strokes.length ~/ per;
        final spans = <(double, double)>[];
        for (var c = 0; c < copies; c++) {
          var left = double.infinity, right = -double.infinity;
          for (var s = 0; s < per; s++) {
            for (final p in activity.strokes[c * per + s].points) {
              left = p.dx < left ? p.dx : left;
              right = p.dx > right ? p.dx : right;
            }
          }
          spans.add((left, right));
        }
        for (var i = 1; i < spans.length; i++) {
          expect(spans[i].$1, greaterThan(spans[i - 1].$2),
              reason: '${activity.id}: letter $i overlaps the one before it');
        }
      }
    }
  });
}
