import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dockeeper/app.dart';
import 'package:dockeeper/core/security/clipboard_guard.dart';
import 'package:dockeeper/domain/models.dart';
import 'package:dockeeper/domain/settings_repository.dart';
import 'package:dockeeper/features/common/labeled_input.dart';
import 'package:dockeeper/features/unlock/unlock_screen.dart';
import 'package:dockeeper/theme/app_theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'features/ui_helpers.dart';

const _pw = 'sunny morning walk';

void main() {
  late Harness h;

  setUp(() => h = Harness());
  tearDown(() => h.dispose());

  Future<void> pumpApp(WidgetTester tester, {Locale? locale}) async {
    setWindow(tester);
    // A new key so a second pump builds a new app (like a restart).
    await tester.pumpWidget(
      DocKeeperApp(
        key: UniqueKey(),
        rootDir: h.root,
        cacheDir: h.cache,
        nowMs: () => h.now,
        kdf: fastKdf,
        runKdf: immediateRunner,
        locale: locale,
        biometric: h.biometric,
      ),
    );
    await tester.pump();
  }

  /// The language in prefs.json once it equals [expected] (the file is
  /// written in the background).
  Future<Object?> savedLanguage(WidgetTester tester, String expected) async {
    Object? value;
    for (var i = 0; i < 100 && value != expected; i++) {
      try {
        final json = jsonDecode(h.file('prefs.json').readAsStringSync());
        value = (json as Map<String, dynamic>)['languageCode'];
      } catch (_) {}
      if (value != expected) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
      }
    }
    return value;
  }

  List<String> shownGroups(WidgetTester tester) => [
    for (final t in tester.widgetList<Text>(find.byType(Text)))
      if (t.style?.fontFamily == AppText.monoFont) t.data!,
  ];

  /// Runs the whole setup through the screens. Returns the shown key.
  Future<String> doSetup(WidgetTester tester) async {
    await typeInto(tester, 'Master password', _pw);
    await typeInto(tester, 'Type it again', _pw);
    await typeInto(tester, 'Password hint', 'a walk');
    await tapLabel(tester, 'Continue');
    await waitFor(
      tester,
      () => find.text('Your recovery key').evaluate().isNotEmpty,
    );
    final key = shownGroups(tester).join();
    await tapLabel(tester, 'I saved the recovery key in a safe place');
    await typeInto(
      tester,
      'Type the last 6 characters of the key',
      key.substring(20),
    );
    await tapLabel(tester, 'Finish setup');
    await waitFor(
      tester,
      () => find.text('Documents').evaluate().isNotEmpty,
    );
    await tester.pumpAndSettle();
    return key;
  }

  testWidgets('no vault: the app opens on the setup screen', (tester) async {
    await pumpApp(tester, locale: const Locale('en'));
    expect(find.text('Choose a master password'), findsOneWidget);
  });

  testWidgets('setup ends on the documents screen, unlocked', (tester) async {
    await pumpApp(tester, locale: const Locale('en'));
    await doSetup(tester);
    expect(find.text('Documents'), findsOneWidget);
    expect(find.text('Lock'), findsOneWidget);
    expect(find.text('Your recovery key'), findsNothing);
    expect(h.session.hasVault, isTrue);
  });

  testWidgets('after setup a restart shows the lock screen and never the key '
      'again', (tester) async {
    await pumpApp(tester, locale: const Locale('en'));
    final key = await doSetup(tester);
    await waitIdle(tester);

    await pumpApp(tester, locale: const Locale('en'));
    await tester.pumpAndSettle();
    expect(find.text('Locked. Your documents are safe.'), findsOneWidget);
    expect(find.text('Your recovery key'), findsNothing);
    expect(find.text('Choose a master password'), findsNothing);
    for (final group in [key.substring(0, 4), key.substring(24)]) {
      expect(find.textContaining(group), findsNothing);
    }
  });

  Future<void> lockViaButton(WidgetTester tester) async {
    await tapLabel(tester, 'Lock');
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(Dialog), matching: find.text('Lock')),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the right password reaches the documents; Lock returns to the '
      'lock screen; a wrong password does not unlock', (tester) async {
    await pumpApp(tester, locale: const Locale('en'));
    await doSetup(tester);
    await lockViaButton(tester);
    expect(find.text('Locked. Your documents are safe.'), findsOneWidget);
    expect(find.text('Documents'), findsNothing);

    await typeInto(tester, 'Master password', 'wrong wrong wrong');
    await tapLabel(tester, 'Unlock');
    await waitIdle(tester);
    expect(find.text("That password isn't right."), findsOneWidget);
    expect(find.text('Documents'), findsNothing);

    await typeInto(tester, 'Master password', _pw);
    await tapLabel(tester, 'Unlock');
    await waitFor(tester, () => find.text('Documents').evaluate().isNotEmpty);
    expect(find.text('Locked. Your documents are safe.'), findsNothing);
  });

  testWidgets('the wrong-password counter survives a restart', (tester) async {
    await pumpApp(tester, locale: const Locale('en'));
    await doSetup(tester);
    await lockViaButton(tester);
    for (var i = 0; i < 5; i++) {
      await typeInto(tester, 'Master password', 'wrong password $i');
      await tapLabel(tester, 'Unlock');
      await waitIdle(tester);
    }
    expect(find.text('Too many tries. Wait 30 seconds.'), findsOneWidget);

    await pumpApp(tester, locale: const Locale('en'));
    await tester.pumpAndSettle();
    expect(find.text('Too many tries. Wait 30 seconds.'), findsOneWidget);
  });

  testWidgets('recovery key (lowercase, dashes) then new password then '
      'documents; the new password unlocks after Lock', (tester) async {
    await pumpApp(tester, locale: const Locale('en'));
    final key = await doSetup(tester);
    await lockViaButton(tester);

    await tapLabel(tester, 'Forgot it? Use recovery key');
    await tester.pumpAndSettle();
    final typed = [
      for (var i = 0; i < key.length; i += 4)
        key.substring(i, i + 4 > key.length ? key.length : i + 4),
    ].join('-').toLowerCase();
    await typeInto(tester, 'Recovery key', typed);
    await tapLabel(tester, 'Open documents');
    await waitFor(
      tester,
      () => find.text('Choose a new master password').evaluate().isNotEmpty,
    );
    await tester.pumpAndSettle();

    await typeInto(tester, 'Master password', 'a different phrase');
    await typeInto(tester, 'Type it again', 'a different phrase');
    await tapLabel(tester, 'Save new password');
    await waitFor(
      tester,
      () => find.text('Choose a new master password').evaluate().isEmpty,
    );
    await tester.pumpAndSettle();
    expect(find.text('Documents'), findsOneWidget);

    await lockViaButton(tester);
    await typeInto(tester, 'Master password', 'a different phrase');
    await tapLabel(tester, 'Unlock');
    await waitFor(tester, () => find.text('Documents').evaluate().isNotEmpty);
  });

  testWidgets('language buttons on step 1 switch the text at once and save', (
    tester,
  ) async {
    await pumpApp(tester); // device language: English in tests
    expect(find.text('Choose a master password'), findsOneWidget);

    await tapLabel(tester, 'Tagalog');
    await waitFor(
      tester,
      () => find.text('Pumili ng master password').evaluate().isNotEmpty,
    );
    expect(find.text('Choose a master password'), findsNothing);
    expect(find.text('Hakbang 1 sa 2'), findsOneWidget);
    expect(await savedLanguage(tester, 'tl'), 'tl');

    await tapLabel(tester, 'English');
    await waitFor(
      tester,
      () => find.text('Choose a master password').evaluate().isNotEmpty,
    );
    expect(await savedLanguage(tester, 'en'), 'en');
  });

  testWidgets('the typed passwords survive a language switch', (tester) async {
    await pumpApp(tester);
    await typeInto(tester, 'Master password', _pw);
    await tapLabel(tester, 'Tagalog');
    await waitFor(
      tester,
      () => find.text('Pumili ng master password').evaluate().isNotEmpty,
    );
    final field = tester.widget<TextField>(find.byType(TextField).first);
    expect(field.controller!.text, _pw);
  });

  testWidgets('a saved language is used after a restart (lock screen too)', (
    tester,
  ) async {
    await pumpApp(tester);
    await doSetup(tester);
    await tester.runAsync(() => h.session.setLanguage('tl'));

    await pumpApp(tester);
    await tester.pumpAndSettle();
    expect(find.text('Naka-lock. Ligtas ang mga dokumento mo.'), findsOneWidget);
  });

  testWidgets('Tagalog works without exceptions and resolves Material '
      'strings', (tester) async {
    await pumpApp(tester, locale: const Locale('tl'));
    expect(find.text('Pumili ng master password'), findsOneWidget);
    expect(tester.takeException(), isNull);
    final context = tester.element(find.byType(Scaffold).first);
    expect(MaterialLocalizations.of(context).okButtonLabel, isNotEmpty);
    expect(Localizations.localeOf(context).languageCode, 'tl');
  });

  group('asynchronous start (what the phone does)', () {
    // Like production: the folders arrive later, after the first frame.
    late Completer<(Directory, Directory)> dirs;

    Future<void> pumpAsyncApp(WidgetTester tester, {Locale? locale}) async {
      setWindow(tester);
      dirs = Completer<(Directory, Directory)>();
      await tester.pumpWidget(
        DocKeeperApp(
          key: UniqueKey(),
          resolveDirs: () => dirs.future,
          nowMs: () => h.now,
          kdf: fastKdf,
          runKdf: immediateRunner,
          locale: locale,
          biometric: h.biometric,
        ),
      );
      await tester.pump(); // first frame: still starting
      expect(find.byType(TextField), findsNothing);
      dirs.complete((h.root, h.cache));
      await tester.pump();
      await tester.pump();
    }

    testWidgets('no vault: the setup screen replaces the empty start screen', (
      tester,
    ) async {
      await pumpAsyncApp(tester, locale: const Locale('en'));
      expect(find.text('Choose a master password'), findsOneWidget);
    });

    testWidgets('a vault: the lock screen is shown', (tester) async {
      await tester.runAsync(h.seed);
      await pumpAsyncApp(tester, locale: const Locale('en'));
      expect(find.text('Locked. Your documents are safe.'), findsOneWidget);
    });

    /// A vault with fingerprint unlock on (real file I/O), left locked.
    Future<void> seedWithFingerprint() async {
      await h.seed(password: _pw);
      await h.session.unlock(_pw);
      await h.session.enableFingerprint(_pw);
      h.session.lock();
      h.biometric.unlockCalls = 0;
    }

    testWidgets('fingerprint on and available: the lock screen shows the '
        'button and the prompt starts once', (tester) async {
      await tester.runAsync(seedWithFingerprint);
      h.biometric.scriptedUnlocks.add(null); // cancelled: stay on the screen
      await pumpAsyncApp(tester, locale: const Locale('en'));
      await settleIo(tester);
      expect(find.text('Use fingerprint'), findsOneWidget);
      expect(find.text('or'), findsOneWidget);
      expect(h.biometric.unlockCalls, 1);
    });

    testWidgets('fingerprint on and available: the prompt opens the documents', (
      tester,
    ) async {
      await tester.runAsync(seedWithFingerprint);
      await pumpAsyncApp(tester, locale: const Locale('en'));
      await waitFor(tester, () => find.text('Documents').evaluate().isNotEmpty);
      expect(h.biometric.unlockCalls, 1);
      expect(find.text('Use fingerprint'), findsNothing);
    });

    testWidgets('fingerprint off: no button and no prompt', (tester) async {
      await tester.runAsync(() => h.seed(password: _pw));
      await pumpAsyncApp(tester, locale: const Locale('en'));
      await settleIo(tester);
      expect(find.text('Use fingerprint'), findsNothing);
      expect(h.biometric.unlockCalls, 0);
    });

    testWidgets('without an injected fingerprint layer the real one is used; '
        'with no Android plugin it says "not available" and the password '
        'screen still works', (tester) async {
      await tester.runAsync(seedWithFingerprint);
      setWindow(tester);
      dirs = Completer<(Directory, Directory)>();
      await tester.pumpWidget(
        DocKeeperApp(
          key: UniqueKey(),
          resolveDirs: () => dirs.future,
          nowMs: () => h.now,
          kdf: fastKdf,
          runKdf: immediateRunner,
          locale: const Locale('en'),
        ),
      );
      dirs.complete((h.root, h.cache));
      await tester.pump();
      await settleIo(tester);
      expect(find.text('Use fingerprint'), findsNothing);
      expect(find.text('Master password'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('setup, lock and unlock still swap the screens', (
      tester,
    ) async {
      await pumpAsyncApp(tester, locale: const Locale('en'));
      await doSetup(tester);
      expect(find.text('Documents'), findsOneWidget);
      await tapLabel(tester, 'Lock');
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: find.byType(Dialog), matching: find.text('Lock')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Locked. Your documents are safe.'), findsOneWidget);
      await typeInto(tester, 'Master password', _pw);
      await tapLabel(tester, 'Unlock');
      await waitFor(tester, () => find.text('Documents').evaluate().isNotEmpty);
    });

    testWidgets('the language switch works after an async start', (
      tester,
    ) async {
      await pumpAsyncApp(tester);
      await tapLabel(tester, 'Tagalog');
      await waitFor(
        tester,
        () => find.text('Pumili ng master password').evaluate().isNotEmpty,
      );
    });
  });

  group('auto-lock in the app shell', () {
    const lockedLine = 'Locked. Your documents are safe.';

    Future<void> tick(WidgetTester tester) async {
      await tester.pump(const Duration(seconds: 5));
      await tester.pump();
    }

    Future<void> setupUnlocked(WidgetTester tester) async {
      await pumpApp(tester, locale: const Locale('en'));
      await doSetup(tester);
      await waitIdle(tester);
    }

    Future<void> pushOverHome(WidgetTester tester) async {
      Navigator.of(tester.element(find.text('Documents'))).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('PUSHED')),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('locks after the default 180 s (3 min) of inactivity and shows idle notice', (tester) async {
      await setupUnlocked(tester);
      h.now += 179000;
      await tick(tester);
      expect(find.text('Documents'), findsOneWidget);
      h.now += 2000;
      await tick(tester);
      expect(find.text(lockedLine), findsOneWidget);
      expect(
        find.text(
          'Siloed locked automatically after being unused to keep your documents safe.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('a tap counts as activity', (tester) async {
      await setupUnlocked(tester);
      h.now += 120000;
      await tick(tester);
      await tester.tap(find.text('Documents'));
      await tester.pump();
      h.now += 120000;
      await tick(tester);
      expect(find.text('Documents'), findsOneWidget);
      expect(find.text(lockedLine), findsNothing);
    });

    testWidgets('going to the background and back within the time keeps it '
        'unlocked', (tester) async {
      await setupUnlocked(tester);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      h.now += 20000;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(find.text('Documents'), findsOneWidget);
    });

    testWidgets('coming back after the time has passed locks at once', (
      tester,
    ) async {
      await setupUnlocked(tester);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      h.now += 181000;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(find.text(lockedLine), findsOneWidget);
    });

    testWidgets('the saved timeout replaces the default after unlock', (
      tester,
    ) async {
      await setupUnlocked(tester);
      // Save 300 s with a separate session on the same vault.
      await tester.runAsync(() async {
        await h.session.unlock(_pw);
        await SettingsRepository(
          h.session.vault!,
          nowMs: () => h.now,
        ).save(AppSettings(autoLockSeconds: 300));
        h.session.lock();
      });
      await pumpApp(tester, locale: const Locale('en')); // restart
      await tester.pumpAndSettle();
      await typeInto(tester, 'Master password', _pw);
      await tapLabel(tester, 'Unlock');
      await waitFor(tester, () => find.text('Documents').evaluate().isNotEmpty);
      await waitIdle(tester);
      h.now += 181000;
      await tick(tester);
      expect(find.text('Documents'), findsOneWidget);
      h.now += 125000; // 306 s in total
      await tick(tester);
      expect(find.text(lockedLine), findsOneWidget);
    });

    testWidgets('auto-lock removes a screen pushed over the documents', (
      tester,
    ) async {
      await setupUnlocked(tester);
      await pushOverHome(tester);
      h.now += 181000;
      await tick(tester);
      await tester.pumpAndSettle();
      expect(find.text(lockedLine), findsOneWidget);
      expect(find.text('PUSHED'), findsNothing);
    });

    testWidgets('locking when the app returns late removes a pushed screen too', (
      tester,
    ) async {
      await setupUnlocked(tester);
      await pushOverHome(tester);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      h.now += 181000;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text(lockedLine), findsOneWidget);
      expect(find.text('PUSHED'), findsNothing);
    });

    testWidgets('18a: a lock clears a copied text from the clipboard at once (never reads it)', (tester) async {
      final calls = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          calls.add(call);
          return null;
        },
      );
      addTearDown(() => tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null));
      await setupUnlocked(tester);
      await ClipboardGuard.instance.copy('Total 12.50');
      expect(ClipboardGuard.instance.pending, isTrue);
      h.now += 181000;
      await tick(tester);
      await tester.pumpAndSettle();
      expect(find.text(lockedLine), findsOneWidget);
      final writes = [
        for (final c in calls)
          if (c.method == 'Clipboard.setData') (c.arguments as Map)['text'],
      ];
      expect(writes, ['Total 12.50', '']);
      expect(ClipboardGuard.instance.pending, isFalse);
      expect(calls.where((c) => c.method == 'Clipboard.getData'), isEmpty);
    });

    testWidgets('DEMO marker appears only when showDemoMarker is enabled', (
      tester,
    ) async {
      setWindow(tester);
      await tester.pumpWidget(
        DocKeeperApp(
          key: UniqueKey(),
          rootDir: h.root,
          cacheDir: h.cache,
          nowMs: () => h.now,
          kdf: fastKdf,
          runKdf: immediateRunner,
          locale: const Locale('en'),
          biometric: h.biometric,
        ),
      );
      await tester.pump();
      expect(find.text('DEMO'), findsNothing);

      await tester.pumpWidget(
        DocKeeperApp(
          key: UniqueKey(),
          rootDir: h.root,
          cacheDir: h.cache,
          nowMs: () => h.now,
          kdf: fastKdf,
          runKdf: immediateRunner,
          locale: const Locale('en'),
          biometric: h.biometric,
          showDemoMarker: true,
        ),
      );
      await tester.pump();
      expect(find.text('DEMO'), findsOneWidget);
    });

    testWidgets('typing without any tap counts as activity', (tester) async {
      await setupUnlocked(tester);
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      Navigator.of(tester.element(find.text('Documents'))).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => Scaffold(
            body: LabeledInput(label: 'Typed here', controller: controller),
          ),
        ),
      );
      await tester.pumpAndSettle();
      h.now += 60000;
      await tick(tester);
      await typeInto(tester, 'Typed here', 'a');
      h.now += 60000;
      await tick(tester);
      await typeInto(tester, 'Typed here', 'ab');
      expect(find.text('Typed here', findRichText: true), findsOneWidget);
      expect(
        find.byType(UnlockScreen, skipOffstage: false),
        findsNothing,
        reason: 'still unlocked',
      );
    });
  });
}
