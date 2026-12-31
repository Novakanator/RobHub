import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/services/robhub_update_schedule.dart';
import 'package:plezy/services/robhub_updates.dart';
import 'package:plezy/theme/mono_theme.dart';
import 'package:plezy/widgets/robhub_update_dialog.dart';

final _manifest = <String, Object>{
  'schema': 1, 'packageName': 'com.novakanator.robhub', 'versionName': '0.2.1',
  'versionCode': 1000201, 'sha256': 'a' * 64, 'certificateSha256': 'b' * 64, 'size': 1234,
};
final _release = RobHubRelease.parse(jsonEncode(_manifest));
final _app = RobHubInstallation('0.2.0', 1000200, 'b' * 64, Directory('unused'));

class _Fake extends RobHubUpdates {
  int checks = 0;
  int downloads = 0;
  int installs = 0;
  int settings = 0;
  bool permission = false;
  bool cachedApk = false;
  bool fail = false;

  @override
  Future<RobHubInstallation> installed() async => _app;
  @override
  Future<RobHubRelease?> latest() async {
    checks++;
    if (fail) throw const SocketException('offline');
    return _release;
  }
  @override
  Future<RobHubRelease?> cached(RobHubInstallation app) async => cachedApk ? _release : null;
  @override
  Future<void> download(RobHubInstallation app, RobHubRelease release, void Function(double) progress) async {
    downloads++;
    progress(0.5);
    progress(1);
    cachedApk = true;
  }
  @override
  Future<String> install(RobHubInstallation app, RobHubRelease release) async {
    installs++;
    return permission ? 'launched' : 'permission';
  }
  @override
  Future<void> openPermissionSettings() async {
    settings++;
    permission = true;
  }
}

Future<void> _open(WidgetTester tester, _Fake service, {bool automatic = false}) async {
  // A test binding has no Android activity to send the foreground event.
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await tester.pumpWidget(MaterialApp(
    theme: monoTheme(MonoPalette.dark),
    home: Builder(builder: (context) => Scaffold(body: TextButton(
      onPressed: () => showDialog<void>(
        context: context,
        builder: (_) => RobHubUpdateDialog(
          service: service, app: automatic ? _app : null, offer: automatic ? _release : null,
        ),
      ),
      child: const Text('Update'),
    ))),
  ));
  await tester.tap(find.text('Update'));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String label) async {
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

void main() {
  test('the release path is derived from the version, never supplied by a feed', () {
    final parsed = RobHubRelease.parse(jsonEncode({..._manifest, 'url': 'https://example.org/download.apk'}));
    expect(parsed.apk.toString(), 'https://github.com/Novakanator/RobHub/releases/download/robhub-v0.2.1/RobHub.apk');
    expect(RobHubUpdates.allowed(parsed.apk), isTrue);
    expect(RobHubUpdates.allowed(RobHubUpdates.feed), isTrue);
    for (final url in [
      'http://github.com/Novakanator/RobHub/releases/latest',
      'https://github.com/edde746/plezy/releases/latest',
      'https://github.com.evil.example/releases/', 'https://localhost/test',
      'https://token@github.com/Novakanator/RobHub/releases/latest',
    ]) {
      expect(RobHubUpdates.allowed(Uri.parse(url)), isFalse);
    }
  });

  test('bad identifiers, paths, lengths, hashes and inconsistent codes fail closed', () {
    for (final change in <Map<String, Object>>[
      {'schema': 2}, {'versionName': '../other'}, {'versionName': '0.02.1'},
      {'versionCode': 1000202}, {'versionCode': '1000201'}, {'size': 0},
      {'size': 536870913}, {'sha256': 'not-a-hash'}, {'certificateSha256': 'g' * 64},
      {'packageName': 'org.example.other'},
    ]) {
      expect(() => RobHubRelease.parse(jsonEncode({..._manifest, ...change})), throwsFormatException);
    }
  });

  test('require an increasing Android version and the installed signer', () {
    expect(_app.accepts(_release), isTrue);
    for (final code in [1000201, 1000202]) {
      expect(RobHubInstallation('current', code, _app.signer, _app.directory).accepts(_release), isFalse);
    }
    expect(RobHubInstallation('preview', 5, 'c' * 64, _app.directory).accepts(_release), isFalse);
  });

  test('stale cached APK metadata is removed', () async {
    final dir = await Directory.systemTemp.createTemp('robhub');
    addTearDown(() => dir.delete(recursive: true));
    final app = RobHubInstallation('0.2.0', _app.code, _app.signer, dir);
    await app.manifest.writeAsString(jsonEncode(_manifest));
    await app.apk.writeAsString('short');
    expect(await RobHubUpdates().cached(app), isNull);
    expect(await app.apk.exists(), isFalse);
  });

  testWidgets('12 seconds of idle Home, not playback, and only once per launch', (tester) async {
    var eligible = true;
    var checks = 0;
    final gate = RobHubUpdateSchedule(
      eligible: () => eligible, pending: () => checks == 0,
      check: (ready) async { if (ready()) checks++; },
    )..start();
    addTearDown(gate.dispose);
    await tester.pump(const Duration(seconds: 11));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump(const Duration(seconds: 2));
    expect(checks, 0);
    eligible = false;
    await tester.pump(const Duration(seconds: 20));
    expect(checks, 0);
    eligible = true;
    gate.restart();
    await tester.pump(const Duration(seconds: 12));
    expect(checks, 1);
    gate.restart();
    await tester.pump(const Duration(minutes: 1));
    expect(checks, 1);
  });

  testWidgets('a delayed response cannot interrupt playback', (tester) async {
    final response = Completer<void>();
    var shown = false;
    final gate = RobHubUpdateSchedule(
      eligible: () => true, pending: () => true,
      check: (ready) async { await response.future; shown = ready(); },
    )..start();
    await tester.pump(const Duration(seconds: 12));
    gate.pause();
    response.complete();
    await tester.pump();
    gate.dispose();
    expect(shown, isFalse);
  });

  testWidgets('Later dismisses an update without downloading anything', (tester) async {
    final service = _Fake();
    await _open(tester, service, automatic: true);
    expect(find.text('Update available'), findsOneWidget);
    expect(find.text('Download & Install'), findsOneWidget);
    await _tap(tester, 'Later');
    expect(find.byType(AlertDialog), findsNothing);
    expect(service.downloads, 0);
    expect(service.installs, 0);
  });

  testWidgets('manual check asks before download and retries permission without another download', (tester) async {
    final service = _Fake();
    await _open(tester, service);
    await _tap(tester, 'Check for Update');
    expect(service.checks, 1);
    expect(service.downloads, 0);
    await _tap(tester, 'Download & Install');
    expect(service.downloads, 1);
    await _tap(tester, 'Open settings');
    expect(service.settings, 1);
    await _tap(tester, 'Install');
    expect(service.installs, 2);
    expect(service.downloads, 1);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('a backgrounded app saves the update until the user retries in the foreground', (tester) async {
    final service = _Fake()..permission = true;
    await _open(tester, service, automatic: true);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await _tap(tester, 'Download & Install');
    expect(service.installs, 0);
    expect(find.text('Update downloaded'), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(service.installs, 0);
    await _tap(tester, 'Install');
    expect(service.installs, 1);
    expect(service.downloads, 1);
  });

  testWidgets('a previously downloaded APK can be installed offline', (tester) async {
    final service = _Fake()..cachedApk = true..permission = true;
    await _open(tester, service);
    await _tap(tester, 'Install downloaded update');
    expect(service.installs, 1);
    expect(service.downloads, 0);
    expect(service.checks, 0);
  });

  testWidgets('a manual failure is never reported as up to date', (tester) async {
    final service = _Fake()..fail = true;
    await _open(tester, service);
    await _tap(tester, 'Check for Update');
    expect(find.textContaining('Could not check'), findsOneWidget);
    expect(service.downloads, 0);
  });
}
