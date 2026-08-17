import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rekha/models/content.dart';
import 'package:rekha/models/progress.dart';
import 'package:rekha/widgets/numeric_entry_view.dart';
import 'package:rekha/widgets/tap_select_view.dart';

/// The two engines Phase 1 adds beyond tracing (§7).
///
/// The thing worth protecting here is not that they compute the right answer —
/// it is that they keep the tracing engine's promise: **no failure state**. A
/// wrong tap must never end the activity, score a zero, or show an X, because
/// the whole product rests on a three-year-old never being told they failed.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(rootBundle.clear);

  Future<ActivityOutcome? Function()> mountTap(
    WidgetTester tester,
    TapSelectBody body, {
    VoidCallback? onWrong,
  }) async {
    ActivityOutcome? outcome;
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: TapSelectView(
          body: body,
          onFinished: (o) => outcome = o,
          onWrong: onWrong,
        ),
      ),
    ));
    return () => outcome;
  }

  group('tap-select', () {
    testWidgets('a right answer first time is worth three stars',
        (tester) async {
      final read = await mountTap(
        tester,
        const TapSelectBody(choices: ['3', '4', '5'], answer: 1, stem: '🍎🍎🍎🍎'),
      );
      await tester.pump();

      expect(find.text('🍎🍎🍎🍎'), findsOneWidget, reason: 'nothing to count');

      await tester.tap(find.text('4'));
      await tester.pump();

      final o = read();
      expect(o, isNotNull);
      expect(o!.correct, isTrue);
      expect(o.stars, 3);
      expect(o.trace, isNull, reason: 'a tap has no geometry');
    });

    testWidgets('a wrong tap narrows the field instead of failing the child',
        (tester) async {
      var reprompts = 0;
      final read = await mountTap(
        tester,
        const TapSelectBody(choices: ['3', '4', '5'], answer: 1),
        onWrong: () => reprompts++,
      );
      await tester.pump();

      await tester.tap(find.text('5'));
      await tester.pump(const Duration(milliseconds: 300));

      // Nothing has ended, nothing is marked wrong, and the question was
      // said again rather than the child being told off.
      expect(read(), isNull, reason: 'a wrong tap ended the activity');
      expect(reprompts, 1);
      expect(find.text('4'), findsOneWidget);

      final state =
          tester.state<TapSelectViewState>(find.byType(TapSelectView));
      expect(state.wrongTaps, 1);

      // The ruled-out choice no longer responds, so the child cannot keep
      // hammering a dead option.
      await tester.tap(find.text('5'));
      await tester.pump();
      expect(state.wrongTaps, 1);

      await tester.tap(find.text('4'));
      await tester.pump();

      final o = read();
      expect(o!.stars, 2, reason: 'finishing after a nudge still earns');
      expect(o.correct, isFalse, reason: 'but it was not unaided');
      expect(o.stars, greaterThan(0), reason: '§10 — finishing always earns');
    });

    testWidgets('every wrong answer still leaves a star', (tester) async {
      final read = await mountTap(
        tester,
        const TapSelectBody(choices: ['1', '2', '3'], answer: 2),
      );
      await tester.pump();

      await tester.tap(find.text('1'));
      await tester.pump();
      await tester.tap(find.text('2'));
      await tester.pump();
      await tester.tap(find.text('3'));
      await tester.pump();

      final o = read();
      expect(o!.stars, 1);
      expect(o.correct, isFalse);
    });
  });

  group('numeric entry', () {
    Future<ActivityOutcome? Function()> mountNum(
      WidgetTester tester,
      NumericEntryBody body, {
      VoidCallback? onWrong,
    }) async {
      ActivityOutcome? outcome;
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: NumericEntryView(
            body: body,
            onFinished: (o) => outcome = o,
            onWrong: onWrong,
          ),
        ),
      ));
      return () => outcome;
    }

    testWidgets('a keypad, never a keyboard', (tester) async {
      await mountNum(tester, const NumericEntryBody(question: '3 + 2', answer: 5));
      await tester.pump();

      // §13: there is no text field anywhere in the child surface.
      expect(find.byType(TextField), findsNothing);
      expect(find.byType(EditableText), findsNothing);
      for (var d = 0; d <= 9; d++) {
        expect(find.text('$d'), findsWidgets, reason: 'no key for $d');
      }
      expect(find.textContaining('3 + 2'), findsOneWidget);
    });

    testWidgets('the sum completes as soon as enough digits are entered',
        (tester) async {
      final read =
          await mountNum(tester, const NumericEntryBody(question: '3 + 2', answer: 5));
      await tester.pump();

      await tester.tap(find.widgetWithText(GestureDetector, '5').last);
      await tester.pump();

      final o = read();
      expect(o, isNotNull, reason: 'a single-digit answer never completed');
      expect(o!.stars, 3);
      expect(o.correct, isTrue);
    });

    testWidgets('a wrong sum clears itself and costs a star, not the activity',
        (tester) async {
      var reprompts = 0;
      final read = await mountNum(
        tester,
        const NumericEntryBody(question: '3 + 2', answer: 5),
        onWrong: () => reprompts++,
      );
      await tester.pump();

      await tester.tap(find.widgetWithText(GestureDetector, '9').last);
      await tester.pump();
      expect(read(), isNull, reason: 'a wrong sum ended the activity');
      expect(reprompts, 1);

      // The wrong number is held briefly so the child sees what they built,
      // then cleared. Nothing is marked wrong.
      await tester.pump(const Duration(milliseconds: 700));

      await tester.tap(find.widgetWithText(GestureDetector, '5').last);
      await tester.pump();

      final o = read();
      expect(o!.stars, 2);
      expect(o.correct, isFalse);
    });

    testWidgets('two-digit answers wait for both digits', (tester) async {
      final read = await mountNum(
          tester, const NumericEntryBody(question: '8 + 5', answer: 13));
      await tester.pump();

      await tester.tap(find.widgetWithText(GestureDetector, '1').last);
      await tester.pump();
      expect(read(), isNull, reason: 'completed on the first digit');

      await tester.tap(find.widgetWithText(GestureDetector, '3').last);
      await tester.pump();

      final o = read();
      expect(o!.correct, isTrue);
      expect(o.stars, 3);
    });
  });
}
