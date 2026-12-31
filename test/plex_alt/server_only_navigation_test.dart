import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/navigation/navigation_tabs.dart';
import 'package:plezy/plex_alt/server_only_policy.dart';
import 'package:plezy/services/update_service.dart';
import 'package:plezy/services/deep_links/deep_link.dart';

void main() {
  test('online free TV works without a tuner, offline stays local and DVR links are rejected', () {
    final available = ServerOnlyPolicy.showLiveTv(hasDvr: false);
    expect(available, isTrue);
    expect(ServerOnlyPolicy.showLiveTv(hasDvr: true), isTrue);
    expect(NavigationTab.resolveDefaultTab(
      isOffline: false, hasLiveTv: available, preferredStartup: NavigationTabId.liveTv,
    ), NavigationTabId.liveTv);
    final offline = NavigationTab.getVisibleTabs(isOffline: true, hasLiveTv: available);
    expect(offline.map((t) => t.id), isNot(contains(NavigationTabId.liveTv)));
    expect(DeepLink.tryParse('robhub://live?channel=4.1'), isNull);
    expect(ServerOnlyPolicy.isBlockedService(Uri.parse('https://watch.plex.tv/live-tv')), isTrue);
  }, skip: !ServerOnlyPolicy.enabled);

  test('server-only flavor never offers Explore even with saved catalog sources', () {
    expect(ServerOnlyPolicy.enabled, isTrue, reason: 'Run with --dart-define=PLEX_ALT_SERVER_ONLY=true');
    final tabs = NavigationTab.getVisibleTabs(isOffline: false, hasExplore: true, hasLiveTv: true);
    expect(tabs.map((tab) => tab.id), isNot(contains(NavigationTabId.explore)));
    expect(startupSectionTabs, isNot(contains(NavigationTabId.explore)));
    expect(NavigationTab.resolveDefaultTab(
      isOffline: false, hasLiveTv: true, hasExplore: true,
      preferredStartup: NavigationTabId.explore,
    ), NavigationTabId.discover);
    expect(UpdateService.isUpdateCheckEnabled, isFalse);
  }, skip: !ServerOnlyPolicy.enabled);
}
