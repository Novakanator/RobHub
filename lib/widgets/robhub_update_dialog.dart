import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/robhub_updates.dart';
import '../utils/dialogs.dart';
import 'dialog_action_button.dart';

enum _Phase { menu, checking, offer, download, verify, permission, saved, message }

class RobHubUpdateDialog extends StatefulWidget {
  const RobHubUpdateDialog({super.key, required this.service, this.app, this.offer});

  final RobHubUpdates service;
  final RobHubInstallation? app;
  final RobHubRelease? offer;

  // An automatic prompt belongs to this app launch, not each profile/session.
  static bool _checked = false;
  static bool _visible = false;
  static bool get pending => !_checked && !_visible;

  static Future<void> manual(BuildContext context) async {
    if (_visible) return;
    _checked = true;
    await _show(context, RobHubUpdateDialog(service: RobHubUpdates()));
  }

  static Future<void> _show(BuildContext context, RobHubUpdateDialog dialog) async {
    _visible = true;
    try {
      await showScopedDialog<void>(context: context, barrierDismissible: false, builder: (_) => dialog);
    } finally {
      _visible = false;
    }
  }

  static Future<void> automatic(BuildContext context, bool Function() eligible) async {
    if (!pending || !eligible()) return;
    final service = RobHubUpdates();
    try {
      final app = await service.installed();
      if (!context.mounted || !pending || !eligible()) return;
      final release = await service.latest();
      if (!context.mounted || !pending || !eligible()) return;
      _checked = true;
      if (release == null || !app.accepts(release)) return;
      await _show(context, RobHubUpdateDialog(service: service, app: app, offer: release));
    } catch (_) {
      // Offline, rate limited, or no published feed. Only manual checks report errors.
      if (context.mounted && eligible()) _checked = true;
    } finally {
      service.close();
    }
  }

  @override
  State<RobHubUpdateDialog> createState() => _RobHubUpdateDialogState();
}

class _RobHubUpdateDialogState extends State<RobHubUpdateDialog> {
  RobHubInstallation? _app;
  RobHubRelease? _offer;
  RobHubRelease? _saved;
  double _progress = 0;
  String _message = '';
  _Phase _phase = _Phase.checking;

  @override
  void initState() {
    super.initState();
    _app = widget.app;
    _offer = widget.offer;
    if (_app != null && _offer != null && _app!.accepts(_offer!)) {
      _phase = _Phase.offer;
    } else {
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    widget.service.close();
    super.dispose();
  }

  void _set(_Phase phase, [String message = '']) {
    if (!mounted) return;
    setState(() {
      _phase = phase;
      _message = message;
    });
  }

  Future<void> _load() async {
    try {
      final app = await widget.service.installed();
      if (!mounted) return;
      _app = app;
      _saved = await widget.service.cached(app);
      _set(_Phase.menu);
    } catch (_) {
      _set(_Phase.message, 'Could not read the installed version.');
    }
  }

  Future<void> _check() async {
    _set(_Phase.checking);
    try {
      final release = await widget.service.latest();
      if (!mounted) return;
      if (release == null) {
        _set(_Phase.message, 'No signed RobHub release is published yet.');
      } else if (release.code <= _app!.code) {
        _set(_Phase.message, 'RobHub is up to date.');
      } else if (!_app!.accepts(release)) {
        _set(_Phase.message, 'This install uses a different signing key. It cannot update in place.');
      } else {
        _offer = release;
        _set(_Phase.offer);
      }
    } catch (_) {
      _set(_Phase.message, 'Could not check for updates. Try again later.');
    }
  }

  Future<void> _install(RobHubRelease release, {bool download = false}) async {
    if (_phase == _Phase.download || _phase == _Phase.verify) return;
    final app = _app!;
    _offer = release;
    try {
      if (download) {
        _set(_Phase.download);
        final previous = await widget.service.cached(app);
        if (!mounted) return;
        if (previous?.sha256 != release.sha256 || previous?.code != release.code) {
          await widget.service.download(app, release, (progress) {
            if (mounted) setState(() => _progress = progress);
          });
        }
      }
      if (!mounted) return;
      if (ModalRoute.of(context)?.isCurrent != true || WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
        _set(_Phase.saved);
        return;
      }
      _set(_Phase.verify);
      final result = await widget.service.install(app, release);
      if (!mounted) return;
      switch (result) {
        case 'launched':
          Navigator.of(context).pop();
        case 'permission':
          _set(_Phase.permission);
        default:
          _set(_Phase.saved);
      }
    } on PlatformException catch (error) {
      _set(_Phase.message, error.code == 'invalid'
          ? 'The download failed verification and was removed. Check for updates again.'
          : 'Android could not open the installer. Retry from Settings → Update.');
    } catch (_) {
      _set(_Phase.message, 'The update failed. Check your connection and available storage, then try again.');
    }
  }

  Future<void> _settings() async {
    _set(_Phase.saved);
    try {
      await widget.service.openPermissionSettings();
    } catch (_) {
      _set(_Phase.message, 'Allow RobHub under Install unknown apps in Android settings, then retry from Settings → Update.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = _phase == _Phase.download || _phase == _Phase.verify;
    final release = _offer;
    final title = switch (_phase) {
      _Phase.offer => 'Update available',
      _Phase.permission => 'Allow RobHub updates',
      _Phase.saved => 'Update downloaded',
      _ => 'RobHub update',
    };
    final body = switch (_phase) {
      _Phase.menu => 'Installed version ${_app!.version} (build ${_app!.code})',
      _Phase.checking => 'Checking for updates…',
      _Phase.offer => 'RobHub ${release!.version} is ready to install.\nCurrent version ${_app!.version}  •  ${(release.size / 1048576).ceil()} MB',
      _Phase.download => 'Downloading update… ${(_progress * 100).round()}%',
      _Phase.verify => 'Verifying the downloaded update…',
      _Phase.permission => 'Allow this app to install updates in Android settings. Return here and select Install.',
      _Phase.saved => 'RobHub ${release!.version} is ready. Android will ask you to confirm installation.',
      _Phase.message => _message,
    };
    return PopScope(
      canPop: !busy,
      child: AlertDialog(
        key: ValueKey(_phase),
        scrollable: true,
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(body),
            if (busy || _phase == _Phase.checking) ...[
              const SizedBox(height: 16),
              LinearProgressIndicator(value: _phase == _Phase.download ? _progress : null),
            ],
          ],
        ),
        actions: [
          if (!busy)
            DialogActionButton(
              label: switch (_phase) {
                _Phase.offer || _Phase.saved || _Phase.permission => 'Later',
                _Phase.checking => 'Cancel',
                _ => 'Close',
              },
              autofocus: _phase != _Phase.menu,
              onPressed: () => Navigator.of(context).pop(),
            ),
          if (_phase == _Phase.menu && _saved != null)
            DialogActionButton(label: 'Install downloaded update', onPressed: () => _install(_saved!)),
          if (_phase == _Phase.menu)
            DialogActionButton(label: 'Check for Update', isPrimary: true, autofocus: true, onPressed: _check),
          if (_phase == _Phase.offer)
            DialogActionButton(
              label: 'Download & Install',
              isPrimary: true,
              onPressed: () => _install(release!, download: true),
            ),
          if (_phase == _Phase.permission)
            DialogActionButton(label: 'Open settings', isPrimary: true, onPressed: _settings),
          if (_phase == _Phase.saved)
            DialogActionButton(label: 'Install', isPrimary: true, onPressed: () => _install(release!)),
        ],
      ),
    );
  }
}
