import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../common/plain_text_button.dart';
import '../common/primary_button.dart';
import '../common/secondary_button.dart';
import '../common/warn_box.dart';
import '../unlock/session_controller.dart';
import 'camera_port.dart';
import 'open_settings.dart';

enum _State { opening, ready, shooting, denied, failed }

/// The camera viewfinder: Cancel, the page number, the live picture and one
/// big labelled shutter button. Not in the handoff; built from its patterns
/// (dark camera colours, 58 dp green button).
///
/// While it is open the auto-lock does not count the time (John, 2026-11-23):
/// the screen holds [SessionController.duringExternalActivity] from opening
/// until a photo was taken or the screen was left.
class CaptureScreen extends StatefulWidget {
  const CaptureScreen({
    super.key,
    required this.session,
    required this.cameraFactory,
    required this.pageNumber,
    required this.onPhoto,
    required this.onCancel,
    this.notice,
    this.openSettings,
  });

  final SessionController session;
  final CameraPortFactory cameraFactory;

  /// 1-based number of the page being taken.
  final int pageNumber;

  /// Called once with the JPEG exactly as the camera made it.
  final ValueChanged<Uint8List> onPhoto;
  final VoidCallback onCancel;

  /// A message from the step before (a photo that could not be read).
  final String? notice;

  /// Replaces the native "open settings" call (tests).
  final Future<void> Function()? openSettings;

  @override
  State<CaptureScreen> createState() => _CaptureScreenState();
}

class _CaptureScreenState extends State<CaptureScreen>
    with WidgetsBindingObserver {
  late final CameraPort _camera;
  final Completer<void> _viewfinderOpen = Completer<void>();
  _State _state = _State.opening;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _camera = widget.cameraFactory(widget.session.cacheDir);
    // The lock does not count this time as idle (see the class comment).
    unawaited(
      widget.session.duringExternalActivity(() => _viewfinderOpen.future),
    );
    unawaited(_open());
  }

  void _endExternalActivity() {
    if (!_viewfinderOpen.isCompleted) _viewfinderOpen.complete();
  }

  Future<void> _open() async {
    if (mounted) setState(() => _state = _State.opening);
    try {
      await _camera.open();
      if (mounted) setState(() => _state = _State.ready);
    } on CameraProblem catch (e) {
      debugPrint('The camera did not open (${e.kind.name}, ${e.detail})');
      if (!mounted) return;
      setState(
        () => _state = e.kind == CameraProblemKind.permissionDenied
            ? _State.denied
            : _State.failed,
      );
    } catch (e) {
      debugPrint('The camera did not open (${e.runtimeType})');
      if (mounted) setState(() => _state = _State.failed);
    }
  }

  /// Back from the settings page: try again if the camera was refused.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _state == _State.denied) {
      unawaited(_open());
    }
  }

  Future<void> _shoot() async {
    if (_state != _State.ready) return;
    setState(() => _state = _State.shooting);
    try {
      final bytes = await _camera.takePicture();
      _endExternalActivity();
      if (!mounted) return;
      widget.onPhoto(bytes);
    } catch (e) {
      debugPrint('Taking the photo failed (${e.runtimeType})');
      if (mounted) setState(() => _state = _State.failed);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _endExternalActivity();
    unawaited(_camera.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _state != _State.shooting) widget.onCancel();
      },
      child: Scaffold(
        backgroundColor: AppColors.cameraBg,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: PlainTextButton(
                        label: l10n.cancel,
                        onPressed: _state == _State.shooting
                            ? null
                            : widget.onCancel,
                        color: AppColors.cameraLink,
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Spacer(),
                    Flexible(
                      child: Text(
                        l10n.pageN(widget.pageNumber),
                        textAlign: TextAlign.end,
                        style: AppText.body.copyWith(
                          fontSize: 16,
                          color: AppColors.cameraInkMuted,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Expanded(child: _middle(l10n)),
                if (widget.notice != null && _state == _State.ready) ...[
                  const SizedBox(height: 12),
                  Semantics(
                    liveRegion: true,
                    child: WarnBox(showIcon: true, child: Text(widget.notice!)),
                  ),
                ],
                const SizedBox(height: 12),
                if (_state == _State.ready ||
                    _state == _State.shooting ||
                    _state == _State.opening)
                  PrimaryButton(
                    label: l10n.takePhoto,
                    icon: Icons.photo_camera_outlined,
                    onPressed: _state == _State.ready ? _shoot : null,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _middle(AppLocalizations l10n) {
    switch (_state) {
      case _State.opening:
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(color: AppColors.cameraAccent),
              const SizedBox(height: 16),
              Text(
                l10n.pleaseWait,
                style: AppText.body.copyWith(color: AppColors.cameraInkMuted),
              ),
            ],
          ),
        );
      case _State.ready:
      case _State.shooting:
        return Center(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: _camera.buildPreview(context),
          ),
        );
      case _State.denied:
        return SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.cameraNotAllowedTitle,
                style: AppText.pageTitle.copyWith(
                  fontSize: 26,
                  color: AppColors.cameraInk,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                l10n.cameraNotAllowedBody,
                style: AppText.body.copyWith(color: AppColors.cameraInkMuted),
              ),
              const SizedBox(height: 20),
              SecondaryButton(
                label: l10n.openSettings,
                icon: Icons.settings_outlined,
                onPressed: () => unawaited(
                  (widget.openSettings ?? openAppSettings)(),
                ),
              ),
            ],
          ),
        );
      case _State.failed:
        return SingleChildScrollView(
          child: Semantics(
            liveRegion: true,
            child: WarnBox(showIcon: true, child: Text(l10n.cameraError)),
          ),
        );
    }
  }
}
