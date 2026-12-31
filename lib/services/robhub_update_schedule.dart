import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';

/// Wait for a quiet Home screen. Navigation and input invalidate an in-flight
/// check, so a slow response cannot raise a dialog during a movie.
class RobHubUpdateSchedule {
  RobHubUpdateSchedule({required this.eligible, required this.check, required this.pending});

  final bool Function() eligible;
  final bool Function() pending;
  final Future<void> Function(bool Function() stillEligible) check;
  Timer? _timer;
  int _generation = 0;
  bool _listening = false;
  bool _checking = false;
  bool _disposed = false;

  void start() {
    if (_listening || _disposed || !pending()) return;
    _listening = true;
    HardwareKeyboard.instance.addHandler(_key);
    GestureBinding.instance.pointerRouter.addGlobalRoute(_pointer);
    restart();
  }

  bool _key(KeyEvent event) {
    if (event is KeyDownEvent || event is KeyRepeatEvent) restart();
    return false;
  }

  void _pointer(PointerEvent event) {
    if (event is PointerDownEvent || event is PointerSignalEvent) restart();
  }

  void pause() {
    _generation++;
    _timer?.cancel();
    _timer = null;
  }

  void restart() {
    if (!_listening || _disposed) return;
    pause();
    if (!pending()) {
      dispose();
    } else if (!_checking) {
      _timer = Timer(const Duration(seconds: 12), () => unawaited(_run()));
    }
  }

  Future<void> _run() async {
    if (!pending() || !eligible() || _disposed) return;
    final generation = _generation;
    _checking = true;
    try {
      await check(() => !_disposed && generation == _generation && eligible());
    } finally {
      _checking = false;
      restart();
    }
  }

  void dispose() {
    pause();
    _disposed = true;
    if (!_listening) return;
    _listening = false;
    HardwareKeyboard.instance.removeHandler(_key);
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_pointer);
  }
}
