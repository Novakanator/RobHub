import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/navigation/navigation_tabs.dart';
import 'package:plezy/plex_alt/server_only_policy.dart';
import 'package:plezy/services/update_service.dart';

void main() {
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
