import 'dart:async';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:material_ui/material_ui.dart';

import 'core/crypto/kdf.dart';
import 'core/security/app_lock_controller.dart';
import 'core/security/pre_unlock_prefs.dart';
import 'domain/settings_repository.dart';
import 'features/common/activity_scope.dart';
import 'features/home/placeholder_home.dart';
import 'features/onboarding/setup_flow.dart';
import 'features/unlock/session_controller.dart';
import 'features/unlock/unlock_screen.dart';
import 'l10n/app_delegates.dart';
import 'l10n/app_localizations.dart';
import 'l10n/locale_resolution.dart';
import 'theme/app_theme.dart';

/// The app: owns the lock controller and the session, and shows the setup,
/// lock or home screen depending on their state.
///
/// Everything with a side effect can be injected, so widget tests run it on
/// temporary folders with small key-derivation settings and a fake clock.
/// Production passes nothing: the vault lives in the app's private storage.
class DocKeeperApp extends StatefulWidget {
  const DocKeeperApp({
    super.key,
    this.rootDir,
    this.cacheDir,
    this.nowMs,
    this.kdf,
    this.runKdf,
    this.locale,
  });

  /// The vault folder. Default: `<app support dir>/vault`.
  final Directory? rootDir;

  /// Where plugins leave short-lived private files. Default: the temporary
  /// directory.
  final Directory? cacheDir;

  /// Clock in milliseconds. Default: the real time.
  final int Function()? nowMs;
  final KdfParams? kdf;
  final KdfRunner? runKdf;

  /// Forces a language (tests). Normally null: the saved choice, else the
  /// phone language.
  final Locale? locale;

  @override
  State<DocKeeperApp> createState() => _DocKeeperAppState();
}

class _DocKeeperAppState extends State<DocKeeperApp>
    with WidgetsBindingObserver {
  static const int _defaultAutoLockSeconds = 90;

  AppLockController? _lock;
  SessionController? _session;
  Timer? _idleTimer;
  int _autoLockSeconds = _defaultAutoLockSeconds;
  bool _wasUnlocked = false;
  final _navigatorKey = GlobalKey<NavigatorState>();

  int _now() => widget.nowMs != null
      ? widget.nowMs!()
      : DateTime.now().millisecondsSinceEpoch;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final root = widget.rootDir;
    final cache = widget.cacheDir;
    if (root != null && cache != null) {
      _start(root, cache);
    } else {
      unawaited(_startWithRealPaths(root, cache));
    }
  }

  Future<void> _startWithRealPaths(Directory? root, Directory? cache) async {
    final r =
        root ??
        Directory(
          '${(await getApplicationSupportDirectory()).path}'
          '${Platform.pathSeparator}vault',
        );
    final c = cache ?? await getTemporaryDirectory();
    if (!mounted) return;
    setState(() => _start(r, c));
  }

  void _start(Directory root, Directory cache) {
    if (!root.existsSync()) root.createSync(recursive: true);
    final prefs = PreUnlockPrefs.load(root);
    final lock = SessionController.restoreLockController(
      prefs,
      nowMs: _now,
      autoLockSeconds: () => _autoLockSeconds,
    );
    final session = SessionController(
      root: root,
      cacheDir: cache,
      lock: lock,
      nowMs: _now,
      kdf: widget.kdf ?? KdfParams.standard,
      runKdf: widget.runKdf,
    );
    session.addListener(_onSession);
    _lock = lock;
    _session = session;
    _idleTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      lock.checkIdle();
    });
  }

  void _onSession() {
    final session = _session!;
    if (session.isUnlocked && !_wasUnlocked) {
      unawaited(_loadAutoLock(session));
    }
    if (!session.isUnlocked && _wasUnlocked) {
      // Locked: nothing but the lock screen may stay on top of the home.
      _navigatorKey.currentState?.popUntil((r) => r.isFirst);
    }
    _wasUnlocked = session.isUnlocked;
  }

  /// Until the settings are read, the 90-second default applies.
  Future<void> _loadAutoLock(SessionController session) async {
    final vault = session.vault;
    if (vault == null) return;
    try {
      final s = await SettingsRepository(vault, nowMs: _now).load();
      _autoLockSeconds = s.autoLockSeconds;
    } catch (e) {
      debugPrint('Could not read the auto-lock setting (${e.runtimeType})');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _lock?.onLifecycle(state);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _idleTimer?.cancel();
    _session?.removeListener(_onSession);
    _session?.dispose();
    _lock?.dispose();
    super.dispose();
  }

  Widget _home(SessionController session, AppLockController lock) {
    if (!session.hasVault) {
      return SetupFlow(session: session, onFinished: () => setState(() {}));
    }
    if (session.isUnlocked) return PlaceholderHome(session: session);
    return UnlockScreen(session: session, lock: lock);
  }

  @override
  Widget build(BuildContext context) {
    final session = _session;
    final lock = _lock;
    if (session == null || lock == null) {
      return _shell(locale: widget.locale, home: const Scaffold());
    }
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final saved = session.prefs.languageCode;
        return _shell(
          locale: widget.locale ?? (saved == null ? null : Locale(saved)),
          home: _home(session, lock),
          onTouch: lock.touch,
        );
      },
    );
  }

  Widget _shell({
    required Locale? locale,
    required Widget home,
    VoidCallback? onTouch,
  }) {
    return MaterialApp(
      navigatorKey: _navigatorKey,
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      theme: AppTheme.warmPaper(),
      locale: locale,
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      localeResolutionCallback: (device, supported) =>
          resolveLocale(device, null),
      builder: (context, child) => ActivityScope(
        onActivity: () => onTouch?.call(),
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (_) => onTouch?.call(),
          child: child,
        ),
      ),
      home: home,
    );
  }
}
