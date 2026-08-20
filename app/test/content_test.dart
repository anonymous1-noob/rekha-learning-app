import 'dart:math' as math;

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

  /// Find a pack by file name rather than by position.
  ///
  /// These used to be positional constants, which meant inserting a chapter
  /// into `kContentPacks` quietly repointed each test at a different pack —
  /// and a test that checks the wrong pack still passes for a while, which is
  /// the worst way for it to be wrong.
  String packNamed(String file) =>
      packs.firstWhere((p) => p.endsWith('/$file'));

  final alphabet = packNamed('alphabet_en_in.json');
  final lowercase = packNamed('lowercase_en_in.json');
  final digits = packNamed('numbers_digits_en_in.json');
  final counting = packNamed('numbers_counting_en_in.json');

  /// Every pack ends with an exam (§8), which has a different shape from the
  /// lessons around it — five questions drawn from the chapter rather than the
  /// chapter's own one-two-three progression. Tests about that progression
  /// mean the teaching lessons.
  List<Lesson> teaching(ContentPack p) =>
      [for (final l in p.lessons) if (!l.isExam) l];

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

    // Eight teaching chapters, and a level test after each band (§8).
    expect(curriculum.packs.length, 12);
    expect(
      curriculum.lessons.length,
      // teaching lessons ...
      (20 + 6 + 26 + 10 + 26 + 10 + 5 + 10) +
          // ... a chapter test for each chapter that can be marked. Colouring
          // cannot: every picture is worth full marks by design, so a test of
          // it would be a formality rather than an assessment.
          7 +
          // ... and one level test per band.
          4,
    );
    expect(curriculum.chapterStarts.keys,
        [0, 21, 27, 28, 55, 66, 67, 94, 105, 106, 112, 123]);
    expect(
      [for (final p in curriculum.packs) p.title],
      ['Lines and Shapes', 'Colouring', 'Nursery Level Test',
       'Big Letters A–Z', 'Numbers 0–9', 'LKG Level Test',
       'Little Letters a–z', 'Counting to 100', 'UKG Level Test',
       'First Words', 'First Sums', 'Class 1 Level Test'],
    );

    // Chapters are ordered by band, so difficulty climbs monotonically and a
    // level test always lands where a band actually ends.
    const bandOrder = ['nursery', 'lkg', 'ukg', 'class1'];
    var seen = 0;
    for (final pack in curriculum.packs) {
      final rank = bandOrder.indexOf(pack.band);
      expect(rank, greaterThanOrEqualTo(seen),
          reason: '${pack.title} goes backwards in difficulty');
      seen = rank;
    }

    // At most one exam per chapter, and every exam priced.
    for (final pack in curriculum.packs) {
      final exams = pack.lessons.where((l) => l.isExam).toList();
      expect(exams.length, lessThanOrEqualTo(1), reason: pack.title);
      for (final e in exams) {
        expect(e.cost, greaterThan(0), reason: pack.title);
        expect(e.activities, isNotEmpty, reason: pack.title);
      }
    }

    // Colouring is the one chapter with no test, because it is the one
    // chapter with no right answer.
    final colouring =
        curriculum.packs.firstWhere((p) => p.title == 'Colouring');
    expect(colouring.lessons.any((l) => l.isExam), isFalse);

    // And nothing unmarkable ever ends up on a paper: an activity that
    // always scores full marks is not a question.
    for (final lesson in curriculum.lessons.where((l) => l.isExam)) {
      for (final a in lesson.activities) {
        expect(a.body, isNot(isA<ColourBody>()),
            reason: '${lesson.title} asks ${a.id}, which cannot be marked');
      }
    }

    // A level test is one lesson, drawn from both chapters of its band, and
    // dearer than either chapter's own test.
    final levels =
        curriculum.packs.where((p) => p.id.startsWith('level.')).toList();
    expect(levels.length, 4);
    for (final level in levels) {
      expect(level.lessons.length, 1, reason: level.title);
      final exam = level.lessons.single;
      expect(exam.isExam, isTrue);
      expect(exam.activities.length, 8, reason: level.title);
      expect(exam.skill, 'level.${level.band}');

      final chapterTests = curriculum.packs
          .where((p) => p.band == level.band && !p.id.startsWith('level.'))
          .expand((p) => p.lessons)
          .where((l) => l.isExam)
          .map((l) => l.cost);
      expect(exam.cost, greaterThan(chapterTests.reduce(math.max)),
          reason: '${level.title} should cost more than a chapter test');
    }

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
    final pack = await ContentPack.load(alphabet);
    final lessons = teaching(pack);

    expect(pack.band, 'lkg');
    expect(lessons.length, 26);

    for (var i = 0; i < 26; i++) {
      final letter = String.fromCharCode('A'.codeUnitAt(0) + i);
      final lesson = lessons[i];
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
    final pack = await ContentPack.load(digits);
    final lessons = teaching(pack);

    expect(pack.band, 'lkg');
    expect(lessons.length, 10);

    for (var i = 0; i < 10; i++) {
      final lesson = lessons[i];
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
        if (lessons[i].activities.first.strokes.length == 2) i,
    ];
    expect(twoStroke, [4, 5]);
  });

  test('counting teaches every number from 10 to 100', () async {
    final pack = await ContentPack.load(counting);
    final lessons = teaching(pack);

    // Two digits side by side is a real step up from a single glyph.
    expect(pack.band, 'ukg');
    expect(lessons.length, 10);

    // The prompt is what names the number, so it is what proves coverage.
    // A generator that skipped 47 would still produce plausible-looking
    // strokes; it could not produce the word.
    final prompts =
        lessons.expand((l) => l.activities).map((a) => a.prompt).join(' ');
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
      expect(lessons[i].activities.length, 5);
      expect(lessons[i].skill, 'number.tens.${(i + 1) * 10}');
    }
    expect(lessons.last.title, 'One Hundred');
    expect(lessons.last.skill, 'number.tens.100');
  });

  test('the lowercase pack covers a to z, with its ascenders and descenders',
      () async {
    final pack = await ContentPack.load(lowercase);
    final lessons = teaching(pack);

    // Tighter than the capitals: a lowercase letter is a smaller target with
    // more curve in it, so it sits at UKG rather than LKG.
    expect(pack.band, 'ukg');
    expect(lessons.length, 26);

    for (var i = 0; i < 26; i++) {
      final letter = String.fromCharCode('a'.codeUnitAt(0) + i);
      expect(lessons[i].skill, 'letter.lower.$letter');
      expect(lessons[i].activities.length, 3);
    }

    /// Vertical extent of a lesson's first activity, as a fraction of the
    /// em box the generator authored it in.
    (double, double) bandOf(Lesson l) {
      var top = double.infinity, bottom = -double.infinity;
      for (final s in l.activities.first.strokes) {
        for (final p in s.points) {
          top = p.dy < top ? p.dy : top;
          bottom = p.dy > bottom ? p.dy : bottom;
        }
      }
      // The first activity is authored at em height 430 with its top edge at
      // y = 85, per gen_lowercase.py's SIZES.
      return ((top - 85) / 430, (bottom - 85) / 430);
    }

    // The whole reason this pack needs its own box: letters that climb and
    // letters that hang. If the generator ever flattens everything onto the
    // x-height, these are the assertions that notice.
    for (final letter in ['b', 'd', 'f', 'h', 'k', 'l']) {
      final (top, _) = bandOf(
        lessons.firstWhere((l) => l.skill == 'letter.lower.$letter'),
      );
      expect(top, lessThan(0.12),
          reason: '$letter should reach the ascender line');
    }
    for (final letter in ['g', 'j', 'p', 'q', 'y']) {
      final (_, bottom) = bandOf(
        lessons.firstWhere((l) => l.skill == 'letter.lower.$letter'),
      );
      expect(bottom, greaterThan(0.88),
          reason: '$letter should drop below the baseline');
    }
    // And an x-height letter does neither.
    final (oTop, oBottom) =
        bandOf(lessons.firstWhere((l) => l.skill == 'letter.lower.o'));
    expect(oTop, greaterThan(0.20));
    expect(oBottom, lessThan(0.85));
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

    // 124 lesson titles, 443 activity prompts, 4 spoken UI lines.
    expect(expected.length, 124 + 443 + 4);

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
    final pack = await ContentPack.load(alphabet);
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
    final pack = await ContentPack.load(alphabet);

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

    for (final lesson in teaching(pack)) {
      final a = heightOf(lesson.activities[0].strokes);
      final b = heightOf(lesson.activities[1].strokes);
      final c = heightOf(lesson.activities[2].strokes);
      expect(a, greaterThan(b), reason: lesson.title);
      expect(b, greaterThan(c), reason: lesson.title);
    }

    // And the count goes one, two, three.
    for (final lesson in teaching(pack)) {
      final per = lesson.activities[0].strokes.length;
      expect(lesson.activities[1].strokes.length, per * 2, reason: lesson.title);
      expect(lesson.activities[2].strokes.length, per * 3, reason: lesson.title);
    }
  });

  test('letters in a row never overlap', () async {
    final pack = await ContentPack.load(alphabet);

    for (final lesson in teaching(pack)) {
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
