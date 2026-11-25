import 'dart:async';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:material_ui/material_ui.dart';

import 'core/crypto/kdf.dart';
import 'core/security/app_lock_controller.dart';
import 'core/security/biometric_unlock.dart';
import 'core/security/clipboard_guard.dart';
import 'core/security/pre_unlock_prefs.dart';
import 'core/security/screen_guard.dart';
import 'domain/models.dart';
import 'domain/settings_repository.dart';
import 'features/backup/backup_ports.dart';
import 'features/capture/camera_port.dart';
import 'features/common/activity_scope.dart';
import 'features/library/library_screen.dart';
import 'features/import/file_picker_port.dart';
import 'features/onboarding/setup_flow.dart';
import 'features/unlock/session_controller.dart';
import 'features/unlock/unlocked_services.dart';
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
    this.resolveDirs,
    this.biometric,
    this.filePicker,
    this.queueFactory,
    this.edgeDetectorFactory,
    this.cameraFactory,
    this.backupPort,
    @visibleForTesting this.showDemoMarker,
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

  /// Finds the vault and cache folders when [rootDir] and [cacheDir] are not
  /// both given. Default: path_provider. Tests pass a delayed future to
  /// exercise the asynchronous start the phone uses.
  final Future<(Directory root, Directory cache)> Function()? resolveDirs;

  /// The fingerprint layer. Default (production): the Android Keystore.
  /// Tests pass a [FakeBiometricUnlock].
  final BiometricUnlock? biometric;

  /// The system file picker. Default (production): the Android document
  /// picker. Tests pass a fake.
  final FilePickerPort? filePicker;

  /// Makes the processing queue after each unlock. Default (production): the
  /// real detector, cleanup and text reading. Tests pass fakes.
  final QueueFactory? queueFactory;

  /// Makes the edge detector of a capture flow. Default (production): the
  /// DocAligner model. Tests pass a fake.
  final EdgeDetectorFactory? edgeDetectorFactory;

  /// Makes the camera of a capture flow. Default (production): the `camera`
  /// plugin. Tests pass a fake.
  final CameraPortFactory? cameraFactory;

  /// Platform port for saving, sharing, and picking `.siloed` backup files.
  /// Default (production): native streaming save + share_plus + file_picker.
  final BackupFilePort? backupPort;

  /// Overrides [ScreenGuard.allowScreenshots] for tests of the DEMO marker.
  @visibleForTesting
  final bool? showDemoMarker;

  @override
  State<DocKeeperApp> createState() => _DocKeeperAppState();
}

class _DocKeeperAppState extends State<DocKeeperApp>
    with WidgetsBindingObserver {
  AppLockController? _lock;
  SessionController? _session;
  Timer? _idleTimer;
  bool _wasUnlocked = false;
  bool _startFailed = false;
  UnlockedServices? _lastServices;
  final _navigatorKey = GlobalKey<NavigatorState>();
  final _changes = _Changes();

  int _now() => widget.nowMs != null
      ? widget.nowMs!()
      : DateTime.now().millisecondsSinceEpoch;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(ScreenGuard.apply());
    final root = widget.rootDir;
    final cache = widget.cacheDir;
    if (root != null && cache != null) {
      _start(root, cache);
    } else {
      unawaited(_startWithRealPaths(root, cache));
    }
  }

  Future<(Directory, Directory)> _realPaths() async {
    final root = Directory(
      '${(await getApplicationSupportDirectory()).path}'
      '${Platform.pathSeparator}vault',
    );
    return (root, await getTemporaryDirectory());
  }

  Future<void> _startWithRealPaths(Directory? root, Directory? cache) async {
    try {
      final (r, c) = root != null && cache != null
          ? (root, cache)
          : await (widget.resolveDirs ?? _realPaths)();
      if (!mounted) return;
      setState(() => _start(r, c));
    } catch (e) {
      debugPrint('Could not start app storage (${e.runtimeType})');
      if (!mounted) return;
      setState(() => _startFailed = true);
    }
  }

  void _start(Directory root, Directory cache) {
    if (!root.existsSync()) root.createSync(recursive: true);
    final prefs = PreUnlockPrefs.load(root);
    final lock = SessionController.restoreLockController(
      prefs,
      nowMs: _now,
      autoLockSeconds: () =>
          _session?.autoLockSeconds ?? AppSettings.defaultAutoLockSeconds,
    );
    final session = SessionController(
      root: root,
      cacheDir: cache,
      lock: lock,
      nowMs: _now,
      kdf: widget.kdf ?? KdfParams.standard,
      runKdf: widget.runKdf,
      queueFactory: widget.queueFactory,
      edgeDetectorFactory: widget.edgeDetectorFactory,
      biometric:
          widget.biometric ?? KeystoreBiometricUnlock(promptTexts: _promptTexts),
    );
    session.addListener(_onSession);
    _lock = lock;
    _session = session;
    _idleTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      lock.checkIdle();
    });
  }

  /// The system fingerprint prompt's texts, in the language the app shows now.
  BiometricPromptTexts _promptTexts() {
    final locale =
        widget.locale ?? Locale(_session?.prefs.languageCode ?? 'en');
    final l10n = lookupAppLocalizations(locale);
    return (
      title: l10n.fingerprintPromptTitle,
      cancelButton: l10n.fingerprintPromptCancel,
    );
  }

  void _onSession() {
    final session = _session!;
    final services = session.services;
    final switchedVault =
        session.isUnlocked &&
        _wasUnlocked &&
        !identical(services, _lastServices);
    if ((session.isUnlocked && !_wasUnlocked) || switchedVault) {
      unawaited(_loadAutoLock(session));
    }
    if ((!session.isUnlocked && _wasUnlocked) || switchedVault) {
      // Locked or replaced by a restored vault: pop every route over home and
      // drop decoded pictures and clipboard contents from the old session.
      _navigatorKey.currentState?.popUntil((r) => r.isFirst);
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
      unawaited(ClipboardGuard.instance.clearNow());
    }
    _wasUnlocked = session.isUnlocked;
    _lastServices = services;
    _changes.ping();
  }

  /// Until the settings are read, the 3-minute default applies.
  Future<void> _loadAutoLock(SessionController session) async {
    final vault = session.vault;
    if (vault == null) return;
    try {
      final s = await SettingsRepository(vault, nowMs: _now).load();
      session.setAutoLockSeconds(s.autoLockSeconds);
    } catch (e) {
      debugPrint('Could not read the auto-lock setting (${e.runtimeType})');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _lock?.onLifecycle(state);
    if (state == AppLifecycleState.resumed) unawaited(ScreenGuard.apply());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _idleTimer?.cancel();
    _session?.removeListener(_onSession);
    _session?.dispose();
    _lock?.dispose();
    _changes.dispose();
    super.dispose();
  }

  Widget _home(SessionController session, AppLockController lock) {
    final backupPort = widget.backupPort ?? const PluginBackupFilePort();
    if (!session.hasVault) {
      return SetupFlow(
        session: session,
        backupPort: backupPort,
        onFinished: () => setState(() {}),
      );
    }
    if (session.isUnlocked) {
      return LibraryScreen(
        // A new library for every unlocked session: nothing decrypted carries
        // over a lock.
        key: ObjectKey(session.services),
        session: session,
        picker: widget.filePicker ?? const SystemFilePicker(),
        cameraFactory: widget.cameraFactory ?? SystemCameraPort.new,
        backupPort: backupPort,
      );
    }
    return UnlockScreen(session: session, lock: lock);
  }

  @override
  Widget build(BuildContext context) {
    // One fixed structure: the same MaterialApp from the first frame on, so
    // the Navigator is never replaced. Only the `home` widget changes, and it
    // is rebuilt whenever the session changes (or the start finishes).
    return ListenableBuilder(
      listenable: _changes,
      builder: (context, _) {
        final session = _session;
        final lock = _lock;
        if (_startFailed) {
          return _shell(
            locale: widget.locale ?? const Locale('en'),
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      AppLocalizations.of(context).somethingWrong,
                      style: AppText.body,
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
            ),
          );
        }
        if (session == null || lock == null) {
          // Still starting: the cream background.
          return _shell(
            locale: widget.locale ?? const Locale('en'),
            home: const Scaffold(),
          );
        }
        final saved = session.prefs.languageCode;
        return _shell(
          locale: widget.locale ?? Locale(saved ?? 'en'),
          largeText: session.largeText,
          home: _home(session, lock),
          onTouch: lock.touch,
        );
      },
    );
  }

  Widget _shell({
    required Locale? locale,
    required Widget home,
    bool largeText = false,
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
      builder: (context, child) {
        final demo = widget.showDemoMarker ?? ScreenGuard.allowScreenshots;
        final media = MediaQuery.of(context);
        final scaledMedia = media.copyWith(
          textScaler: TextScaler.linear(largeText ? 1.3 : 1.0),
        );
        Widget body = MediaQuery(
          data: scaledMedia,
          child: ActivityScope(
            onActivity: () => onTouch?.call(),
            child: Listener(
              behavior: HitTestBehavior.translucent,
              onPointerDown: (_) => onTouch?.call(),
              child: child,
            ),
          ),
        );
        if (demo) {
          body = Stack(
            children: [
              body,
              const Positioned(
                top: 0,
                right: 0,
                child: SafeArea(
                  child: IgnorePointer(
                    child: Padding(
                      padding: EdgeInsets.all(6),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: AppColors.warnBg,
                          borderRadius: BorderRadius.all(Radius.circular(6)),
                        ),
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          child: Text(
                            'DEMO',
                            style: TextStyle(
                              fontFamily: 'AtkinsonHyperlegible',
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.warnInk,
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        }
        return body;
      },
      home: home,
    );
  }
}

/// Tells the app's build that the session changed or the start finished.
class _Changes extends ChangeNotifier {
  void ping() => notifyListeners();
}
