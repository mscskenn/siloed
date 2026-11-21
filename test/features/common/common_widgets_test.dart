import 'package:dockeeper/features/common/back_button_labeled.dart';
import 'package:dockeeper/features/common/info_box.dart';
import 'package:dockeeper/features/common/labeled_input.dart';
import 'package:dockeeper/features/common/plain_text_button.dart';
import 'package:dockeeper/features/common/primary_button.dart';
import 'package:dockeeper/features/common/secondary_button.dart';
import 'package:dockeeper/features/common/segmented_choice.dart';
import 'package:dockeeper/features/common/warn_box.dart';
import 'package:dockeeper/l10n/app_delegates.dart';
import 'package:dockeeper/l10n/app_localizations.dart';
import 'package:dockeeper/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Pumps [child] in the app theme at [width] dp and [textScale].
Future<void> pumpApp(
  WidgetTester tester,
  Widget child, {
  double width = 360,
  double textScale = 1.0,
  String lang = 'en',
}) async {
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.warmPaper(),
      locale: Locale(lang),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, c) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: c!,
      ),
      home: Scaffold(
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: child,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Widget everything({bool tl = false}) {
  final controller = TextEditingController(text: 'abc');
  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      BackButtonLabeled(onPressed: () {}, label: 'Bumalik · Hakbang 2 sa 2'),
      PrimaryButton(
        label: tl ? 'Magpatuloy sa pag-print' : 'Continue to print',
        icon: Icons.print_rounded,
        onPressed: () {},
      ),
      const PrimaryButton(label: 'Continue', onPressed: null),
      SecondaryButton(
        label: tl ? 'I-print ang key' : 'Print key',
        icon: Icons.print_rounded,
        onPressed: () {},
      ),
      PlainTextButton(
        label: tl
            ? 'Magpadala na lang ng kopya sa computer'
            : 'Send a copy to the computer instead',
        onPressed: () {},
      ),
      LabeledInput(
        label: tl ? 'Pahiwatig sa password' : 'Password hint',
        showOptional: true,
        controller: controller,
        placeholder: tl
            ? 'Isang bagay na ikaw lang ang makakaintindi'
            : 'Something only you would understand',
        helper: tl
            ? 'Makikita ng sinumang may hawak ng telepono ang pahiwatig. '
                  'Huwag isulat dito ang mismong password.'
            : "Anyone holding the phone can see the hint. Don't write the "
                  'password itself.',
      ),
      LabeledInput(
        label: 'Master password',
        controller: controller,
        obscure: true,
        helper: 'Both match',
        helperStyle: InputHelperStyle.ok,
        showCheck: true,
      ),
      LabeledInput(
        label: 'Type it again',
        controller: controller,
        obscure: true,
        helper: "They don't match yet",
        helperStyle: InputHelperStyle.warn,
      ),
      SegmentedChoice<String>(
        options: const {'en': 'English', 'tl': 'Tagalog'},
        selected: 'en',
        onChanged: (_) {},
      ),
      SegmentedChoice<int>(
        options: {1: tl ? 'Pareho' : 'Both', 2: 'Page 1', 3: 'Page 2'},
        selected: 1,
        onChanged: (_) {},
        height: 50,
      ),
      const InfoBox(child: Text('Reading documents… (3 left)')),
      const WarnBox(
        showIcon: true,
        child: Text(
          'Without the password or this key, nobody can open the documents '
          "— not even you. Don't take a photo of it with this phone.",
        ),
      ),
    ],
  );
}

void main() {
  inputBoxTests();
  for (final lang in ['en', 'tl']) {
    for (final scale in [1.0, 1.3]) {
      testWidgets('all widgets fit at 360 dp, $scale x text, $lang', (
        tester,
      ) async {
        await pumpApp(
          tester,
          everything(tl: lang == 'tl'),
          textScale: scale,
          lang: lang,
        );
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('every tappable widget is at least 48 dp tall', (tester) async {
    await pumpApp(tester, everything());
    for (final type in <Type>[
      BackButtonLabeled,
      PrimaryButton,
      SecondaryButton,
      PlainTextButton,
    ]) {
      final f = find.byType(type);
      expect(f, findsWidgets, reason: '$type');
      for (final e in f.evaluate()) {
        final h = tester.getSize(find.byWidget(e.widget)).height;
        expect(h, greaterThanOrEqualTo(48), reason: '$type');
      }
    }
    for (final f in [
      find.byType(SegmentedChoice<String>),
      find.byType(SegmentedChoice<int>),
    ]) {
      expect(tester.getSize(f).height, greaterThanOrEqualTo(48));
    }
    final toggles = find.widgetWithText(TextButton, 'Show');
    expect(toggles, findsWidgets);
    for (final e in toggles.evaluate()) {
      expect(
        tester.getSize(find.byWidget(e.widget)).height,
        greaterThanOrEqualTo(48),
      );
    }
  });

  testWidgets('PrimaryButton is full width, 58 tall, disabled when null', (
    tester,
  ) async {
    var taps = 0;
    await pumpApp(
      tester,
      Column(
        children: [
          PrimaryButton(label: 'On', onPressed: () => taps++),
          const PrimaryButton(label: 'Off', onPressed: null),
        ],
      ),
    );
    final on = tester.getSize(find.widgetWithText(PrimaryButton, 'On'));
    expect(on.height, 58);
    expect(on.width, 320);
    await tester.tap(find.text('On'));
    expect(taps, 1);
    await tester.tap(find.text('Off'), warnIfMissed: false);
    expect(taps, 1);
    final off = tester.widget<FilledButton>(
      find.descendant(
        of: find.widgetWithText(PrimaryButton, 'Off'),
        matching: find.byType(FilledButton),
      ),
    );
    expect(off.onPressed, isNull);
    final onBtn = tester.widget<FilledButton>(
      find.descendant(
        of: find.widgetWithText(PrimaryButton, 'On'),
        matching: find.byType(FilledButton),
      ),
    );
    expect(onBtn.onPressed, isNotNull);
  });

  testWidgets('LabeledInput password toggle switches obscuring and label', (
    tester,
  ) async {
    final controller = TextEditingController(text: 'secret');
    await pumpApp(
      tester,
      LabeledInput(
        label: 'Master password',
        controller: controller,
        obscure: true,
      ),
    );
    EditableText field() => tester.widget<EditableText>(
      find.descendant(
        of: find.byType(LabeledInput),
        matching: find.byType(EditableText),
      ),
    );
    expect(field().obscureText, isTrue);
    expect(find.text('Show'), findsOneWidget);
    expect(find.text('Hide'), findsNothing);

    await tester.tap(find.text('Show'));
    await tester.pump();
    expect(field().obscureText, isFalse);
    expect(find.text('Hide'), findsOneWidget);
    expect(find.text('Show'), findsNothing);

    await tester.tap(find.text('Hide'));
    await tester.pump();
    expect(field().obscureText, isTrue);
  });

  testWidgets('password field turns off autofill, suggestions and correction', (
    tester,
  ) async {
    await pumpApp(
      tester,
      LabeledInput(
        label: 'Master password',
        controller: TextEditingController(),
        obscure: true,
      ),
    );
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.autofillHints, isNull);
    expect(field.enableSuggestions, isFalse);
    expect(field.autocorrect, isFalse);
  });

  testWidgets('LabeledInput shows label, optional suffix, helper, check', (
    tester,
  ) async {
    await pumpApp(
      tester,
      LabeledInput(
        label: 'Password hint',
        showOptional: true,
        controller: TextEditingController(),
        helper: 'Helper line',
        placeholder: 'Placeholder',
        showCheck: true,
      ),
    );
    expect(find.textContaining('Password hint'), findsOneWidget);
    expect(find.textContaining('(optional)'), findsOneWidget);
    expect(find.text('Helper line'), findsOneWidget);
    expect(find.text('Placeholder'), findsOneWidget);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
  });

  testWidgets('LabeledInput reports changes', (tester) async {
    String? last;
    await pumpApp(
      tester,
      LabeledInput(
        label: 'Name',
        controller: TextEditingController(),
        onChanged: (v) => last = v,
      ),
    );
    await tester.enterText(find.byType(TextField), 'hello');
    expect(last, 'hello');
  });

  testWidgets('helper style variants use the right colours', (tester) async {
    Future<Color?> colorOf(InputHelperStyle s) async {
      await pumpApp(
        tester,
        LabeledInput(
          label: 'x',
          controller: TextEditingController(),
          helper: 'H',
          helperStyle: s,
        ),
      );
      return tester.widget<Text>(find.text('H')).style!.color;
    }

    expect(await colorOf(InputHelperStyle.normal), AppColors.inkMuted);
    expect(await colorOf(InputHelperStyle.ok), AppColors.green);
    expect(await colorOf(InputHelperStyle.warn), AppColors.warnInk);
  });

  testWidgets('SegmentedChoice calls onChanged with the tapped value', (
    tester,
  ) async {
    final calls = <String>[];
    await pumpApp(
      tester,
      SegmentedChoice<String>(
        options: const {'en': 'English', 'tl': 'Tagalog'},
        selected: 'en',
        onChanged: calls.add,
      ),
    );
    await tester.tap(find.text('Tagalog'));
    expect(calls, ['tl']);
    await tester.tap(find.text('English'));
    expect(calls, ['tl', 'en']);
  });

  testWidgets('SegmentedChoice gives equal widths and marks the selection', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpApp(
      tester,
      SegmentedChoice<int>(
        options: const {1: 'One', 2: 'Two', 3: 'Three'},
        selected: 2,
        onChanged: (_) {},
      ),
    );
    final w1 = tester
        .getSize(
          find.ancestor(of: find.text('One'), matching: find.byType(InkWell)),
        )
        .width;
    final w3 = tester
        .getSize(
          find.ancestor(of: find.text('Three'), matching: find.byType(InkWell)),
        )
        .width;
    expect((w1 - w3).abs(), lessThan(0.5));
    expect(
      tester.getSemantics(find.text('Two')),
      isSemantics(label: 'Two', isButton: true, isSelected: true),
    );
    expect(
      tester.getSemantics(find.text('One')),
      isSemantics(label: 'One', isButton: true, isSelected: false),
    );
    handle.dispose();
  });

  testWidgets('semantics: every button exposes its label', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpApp(tester, everything());
    for (final label in [
      'Continue to print',
      'Print key',
      'Send a copy to the computer instead',
      'Bumalik · Hakbang 2 sa 2',
    ]) {
      expect(
        tester.getSemantics(find.text(label).first),
        isSemantics(label: label, isButton: true, hasTapAction: true),
        reason: label,
      );
    }
    expect(
      tester.getSemantics(find.text('Continue').first),
      isSemantics(label: 'Continue', isButton: true, isEnabled: false),
    );
    handle.dispose();
  });

  testWidgets('BackButtonLabeled defaults to the localized Back', (
    tester,
  ) async {
    var taps = 0;
    await pumpApp(tester, BackButtonLabeled(onPressed: () => taps++));
    expect(find.text('Back'), findsOneWidget);
    await tester.tap(find.text('Back'));
    expect(taps, 1);
    await pumpApp(tester, BackButtonLabeled(onPressed: () {}), lang: 'tl');
    expect(find.text('Bumalik'), findsOneWidget);
  });

  testWidgets('Show and Hide are translated', (tester) async {
    await pumpApp(
      tester,
      LabeledInput(
        label: 'x',
        controller: TextEditingController(),
        obscure: true,
      ),
      lang: 'tl',
    );
    expect(find.text('Ipakita'), findsOneWidget);
    await tester.tap(find.text('Ipakita'));
    await tester.pump();
    expect(find.text('Itago'), findsOneWidget);
  });

  testWidgets('InfoBox and WarnBox use their token fills', (tester) async {
    await pumpApp(
      tester,
      const Column(
        children: [
          InfoBox(child: Text('info')),
          WarnBox(showIcon: true, child: Text('warn')),
        ],
      ),
    );
    Color? fillOf(String text) {
      final box = tester.widget<DecoratedBox>(
        find
            .ancestor(of: find.text(text), matching: find.byType(DecoratedBox))
            .first,
      );
      return (box.decoration as BoxDecoration).color;
    }

    expect(fillOf('info'), AppColors.panel);
    expect(fillOf('warn'), AppColors.warnBg);
    expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
    expect(
      tester.renderObject<RenderBox>(find.byType(WarnBox)).size.width,
      320,
    );
  });
}

void inputBoxTests() {
  testWidgets('tapping the edge of the input box focuses the field', (
    tester,
  ) async {
    final node = FocusNode();
    addTearDown(node.dispose);
    await pumpApp(
      tester,
      LabeledInput(
        label: 'Name',
        controller: TextEditingController(),
        focusNode: node,
      ),
    );
    final box = find.byKey(const ValueKey('labeled_input_box'));
    expect(tester.getSize(box).height, greaterThanOrEqualTo(56));
    expect(node.hasFocus, isFalse);
    // Top-left corner area of the box: padding, far from the text line.
    await tester.tapAt(tester.getTopLeft(box) + const Offset(4, 4));
    await tester.pump();
    expect(node.hasFocus, isTrue);
    node.unfocus();
    await tester.pump();
    // Bottom edge.
    await tester.tapAt(tester.getBottomLeft(box) + const Offset(20, -3));
    await tester.pump();
    expect(node.hasFocus, isTrue);
  });

  testWidgets('Show and Hide toggles are at least 48 dp tall', (tester) async {
    await pumpApp(
      tester,
      LabeledInput(
        label: 'x',
        controller: TextEditingController(),
        obscure: true,
      ),
    );
    for (final label in ['Show', 'Hide']) {
      final b = find.widgetWithText(TextButton, label);
      expect(b, findsOneWidget);
      expect(tester.getSize(b).height, greaterThanOrEqualTo(48));
      await tester.tap(b);
      await tester.pump();
    }
  });
}
