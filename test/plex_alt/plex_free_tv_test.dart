import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/mixins/refreshable.dart';
import 'package:plezy/screens/livetv/plex_free_tv_screen.dart';
import 'package:plezy/services/plex_free_tv.dart';
import 'package:plezy/theme/mono_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('all public destinations are confined to the Plex free TV guide', () {
    expect(PlexFreeTv.guide.uri.toString(), 'https://watch.plex.tv/live-tv');
    for (final entry in PlexFreeTv.values) {
      final uri = entry.uri;
      expect(uri.origin, 'https://watch.plex.tv');
      expect(uri.userInfo, isEmpty);
      expect(uri.hasQuery || uri.hasFragment, isFalse);
      expect(uri.path, matches(RegExp(r'^/live-tv(/(channel|category)/[a-z0-9-]+)?$')));
    }
  });

  testWidgets('Android hands off only the selected path and falls back to the same URL', (tester) async {
    const channel = MethodChannel('com.novakanator.robhub/live_tv');
    final messenger = tester.binding.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    final web = <Uri>[];
    Future<bool> browser(Uri uri) async {
      web.add(uri);
      return true;
    }
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return calls.length == 1;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    expect(await openPlexFreeTv(PlexFreeTv.nfl, openWeb: browser), isTrue);
    expect(calls.single.method, 'openLink');
    expect(calls.single.arguments, '/live-tv/channel/nfl-channel-3');
    expect(web, isEmpty);
    expect(await openPlexFreeTv(PlexFreeTv.guide, openWeb: browser), isTrue);
    expect(web.single, PlexFreeTv.guide.uri);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('focus and navigation alone never launch Plex, Select launches once', (tester) async {
    final opened = <PlexFreeTv>[];
    final key = GlobalKey();
    await tester.pumpWidget(MaterialApp(
      theme: monoTheme(MonoPalette.dark),
      home: PlexFreeTvScreen(key: key, open: (target) async {
        opened.add(target);
        return true;
      }),
    ));
    (key.currentState! as FocusableTab).focusActiveTabIfReady();
    await tester.pumpAndSettle();
    expect(find.text('Open full guide'), findsOneWidget);
    expect(find.text('Recordings'), findsNothing);
    expect(opened, isEmpty);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(opened, isEmpty);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(opened, [PlexFreeTv.nfl]);
    await tester.tap(find.text('Open full guide'));
    await tester.pumpAndSettle();
    expect(opened, [PlexFreeTv.nfl, PlexFreeTv.guide]);
  });

  testWidgets('small screen with no handler shows help and returns to the guide', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(340, 640);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(MaterialApp(
      theme: monoTheme(MonoPalette.dark),
      home: PlexFreeTvScreen(open: (_) async => false),
    ));
    await tester.tap(find.text('Open full guide'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
