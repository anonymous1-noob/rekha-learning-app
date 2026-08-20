import 'dart:convert';

import 'package:flutter/services.dart';

import '../engine/geometry.dart';

/// A content pack is downloaded data, not code (§14). Here it ships as a
/// bundled asset because Phase 0 has no backend, but nothing above this layer
/// knows that — swapping in a signed pack fetched from a CDN touches only
/// [ContentPack.load].
class ContentPack {
  ContentPack({
    required this.id,
    required this.title,
    required this.version,
    required this.locale,
    required this.band,
    required this.lessons,
  });

  final String id;

  /// Shown on the map as a chapter heading (§4).
  final String title;
  final int version;
  final String locale;

  /// Default difficulty band for the pack's lessons; a lesson may override it.
  final String band;
  final List<Lesson> lessons;

  static Future<ContentPack> load(String assetPath) async {
    final raw = await rootBundle.loadString(assetPath);
    final json = jsonDecode(raw) as Map<String, dynamic>;
    final band = json['band'] as String;
    return ContentPack(
      id: json['id'] as String,
      title: json['title'] as String? ?? 'Lessons',
      version: json['version'] as int,
      locale: json['locale'] as String,
      band: band,
      lessons: [
        for (final l in json['lessons'] as List)
          Lesson.fromJson(l as Map<String, dynamic>, band),
      ],
    );
  }
}

/// Several packs read as one continuous journey.
///
/// The child never picks a chapter: finishing the last line-tracing lesson
/// unlocks the first letter, because a menu is a reading task and §2 says the
/// child surface has none. Packs stay separate because they carry different
/// difficulty bands and version independently (§14).
class Curriculum {
  Curriculum(this.packs);

  final List<ContentPack> packs;

  late final List<Lesson> lessons = [
    for (final p in packs) ...p.lessons,
  ];

  late final List<String> ids = [for (final l in lessons) l.id];

  /// Flat lesson index → the pack that starts there. Used to draw the chapter
  /// heading above the first node of each chapter.
  late final Map<int, ContentPack> chapterStarts = () {
    final m = <int, ContentPack>{};
    var i = 0;
    for (final p in packs) {
      if (p.lessons.isNotEmpty) m[i] = p;
      i += p.lessons.length;
    }
    return m;
  }();

  /// Which chapter (pack) a flat lesson index belongs to.
  late final List<int> _chapterOf = () {
    final out = <int>[];
    for (var c = 0; c < packs.length; c++) {
      for (var i = 0; i < packs[c].lessons.length; i++) {
        out.add(c);
      }
    }
    return out;
  }();

  int chapterOf(int lessonIndex) =>
      lessonIndex < 0 || lessonIndex >= _chapterOf.length
          ? 0
          : _chapterOf[lessonIndex];

  /// Where a chapter starts in the flat list, or -1 if there is no such
  /// chapter — which is what the promotion rule sees at the end of the
  /// journey, when there is nothing above to reach for.
  int chapterFirstLessonIndex(int chapter) {
    if (chapter < 0 || chapter >= packs.length) return -1;
    var i = 0;
    for (var c = 0; c < chapter; c++) {
      i += packs[c].lessons.length;
    }
    return i;
  }

  /// Where the "reach one class above" door leads, or -1 if there is none.
  ///
  /// It is the first *teaching* lesson at or above chapter `level + 1`. Two
  /// things make that more than `chapterFirstLessonIndex(level + 1)`: a level
  /// test is a chapter of its own and consists entirely of exams, and an exam
  /// costs stars. A door that opened straight onto a paid test would charge a
  /// child for the privilege of trying content they have not been taught.
  int promotionDoor(int level) {
    for (var c = level + 1; c < packs.length; c++) {
      final start = chapterFirstLessonIndex(c);
      for (var i = 0; i < packs[c].lessons.length; i++) {
        if (!packs[c].lessons[i].isExam) return start + i;
      }
    }
    return -1;
  }

  static Future<Curriculum> load(List<String> assetPaths) async {
    final packs = <ContentPack>[];
    for (final path in assetPaths) {
      packs.add(await ContentPack.load(path));
    }
    return Curriculum(packs);
  }
}

class Lesson {
  Lesson({
    required this.id,
    required this.title,
    required this.skill,
    required this.icon,
    required this.band,
    required this.activities,
    this.isExam = false,
    this.cost = 0,
  });

  final String id;
  final String title;

  /// An end-of-chapter test (§8). Nothing about the engines changes for an
  /// exam — the difference is that it is paid for, that it is not free to
  /// re-enter, and that it ends in a result rather than just stars.
  final bool isExam;

  /// Entry price in stars the child has already earned. Zero for ordinary
  /// lessons, which are always free to repeat.
  final int cost;

  /// Difficulty band id resolved by [TraceBand.byId]. Inherited from the pack
  /// unless the lesson names its own, so one journey can tighten tolerance as
  /// it goes without splitting into another pack.
  final String band;

  /// Skill id from the board-neutral graph (§6). Phase 0 records it against
  /// every attempt so the mastery model has real data the day it lands.
  final String skill;
  final String icon;
  final List<Activity> activities;

  factory Lesson.fromJson(Map<String, dynamic> j, String packBand) => Lesson(
        id: j['id'] as String,
        title: j['title'] as String,
        skill: j['skill'] as String,
        icon: j['icon'] as String? ?? '✏️',
        band: j['band'] as String? ?? packBand,
        isExam: j['exam'] as bool? ?? false,
        cost: j['cost'] as int? ?? 0,
        activities: [
          for (final a in j['activities'] as List)
            Activity.fromJson(a as Map<String, dynamic>),
        ],
      );
}

/// What the child actually *does* in an activity (§7).
///
/// Tracing is one engine of ten. Phase 1 needs more than one before "English
/// and Maths" means anything: you cannot teach addition by tracing it. The set
/// is deliberately closed — every engine is a known quantity that content can
/// be authored against, rather than each lesson inventing its own interaction.
sealed class ActivityBody {
  const ActivityBody();

  /// Older packs have no `type` and are all tracing, so the default keeps
  /// them loading unchanged. Content is versioned data; it must not need
  /// rewriting every time the app learns a new trick.
  static ActivityBody fromJson(Map<String, dynamic> j) =>
      switch (j['type'] as String? ?? 'trace') {
        'tapSelect' => TapSelectBody.fromJson(j),
        'numericEntry' => NumericEntryBody.fromJson(j),
        'colour' => ColourBody.fromJson(j),
        _ => TraceBody.fromJson(j),
      };
}

class TraceBody extends ActivityBody {
  const TraceBody(this.strokes);

  final List<Stroke> strokes;

  factory TraceBody.fromJson(Map<String, dynamic> j) => TraceBody([
        for (final d in j['strokes'] as List) Stroke.parse(d as String),
      ]);
}

/// Pick one of a few things. The choices are short — a numeral, a word, a
/// picture — never a sentence, because the child cannot read one.
class TapSelectBody extends ActivityBody {
  const TapSelectBody({required this.choices, required this.answer, this.stem});

  final List<String> choices;
  final int answer;

  /// What the question is *about*, shown above the choices — five apples to
  /// count, a letter to match. Pictures, not prose: the child cannot read a
  /// question, only see one.
  final String? stem;

  factory TapSelectBody.fromJson(Map<String, dynamic> j) => TapSelectBody(
        choices: [for (final c in j['choices'] as List) c as String],
        answer: j['answer'] as int,
        stem: j['stem'] as String?,
      );
}

/// Build a number from digits. Written as a sum the child reads as a picture
/// — "3 + 2" — with the answer entered a digit at a time.
class NumericEntryBody extends ActivityBody {
  const NumericEntryBody({required this.question, required this.answer});

  final String question;
  final int answer;

  factory NumericEntryBody.fromJson(Map<String, dynamic> j) =>
      NumericEntryBody(
        question: j['question'] as String,
        answer: j['answer'] as int,
      );
}

/// Fill in a picture. The one engine with no right answer.
///
/// Every other engine in the app has an opinion about what the child did:
/// the scorer knows an "A" drawn upside down, the quiz knows four is not
/// five. Colouring has none, deliberately. §2 promises no failure state, and
/// a picture where every colour is correct is the clearest expression of that
/// there is — which matters most for the child who has just been corrected
/// three times in a row on stroke direction.
class ColourBody extends ActivityBody {
  const ColourBody({required this.regions, required this.palette});

  /// Closed shapes, authored back to front. The view hit-tests them in
  /// reverse, so a door authored after a wall sits on top of it.
  final List<Stroke> regions;

  /// ARGB, straight from the pack. Content picks the crayons, not the code —
  /// a Diwali picture and a Christmas one want different boxes.
  final List<int> palette;

  factory ColourBody.fromJson(Map<String, dynamic> j) => ColourBody(
        regions: [
          for (final d in j['regions'] as List) Stroke.parse(d as String),
        ],
        palette: [
          for (final c in j['palette'] as List) _argb(c as String),
        ],
      );

  /// "#RRGGBB" → opaque ARGB. Content is hand-authored data, so a malformed
  /// swatch degrades to a visible grey rather than throwing a pack out.
  static int _argb(String hex) {
    final v = int.tryParse(hex.replaceFirst('#', ''), radix: 16);
    return v == null ? 0xFF9E9E9E : 0xFF000000 | v;
  }
}

class Activity {
  Activity({
    required this.id,
    required this.prompt,
    required this.body,
  });

  final String id;

  /// Spoken aloud, never required to be read (§2 — the first sixty seconds
  /// require no reading).
  final String prompt;

  final ActivityBody body;

  /// Convenience for the tracing engine, which is still most of the content.
  List<Stroke> get strokes =>
      body is TraceBody ? (body as TraceBody).strokes : const [];

  factory Activity.fromJson(Map<String, dynamic> j) => Activity(
        id: j['id'] as String,
        prompt: j['prompt'] as String,
        body: ActivityBody.fromJson(j),
      );
}
