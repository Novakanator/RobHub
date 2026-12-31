import 'package:flutter_test/flutter_test.dart';
import 'package:plezy/plex_alt/server_only_policy.dart';

void main() {
  test('RobHub defaults to server-only', () {
    expect(ServerOnlyPolicy.enabled, isTrue);
    expect(ServerOnlyPolicy.appName, 'RobHub');
  });
  test('catalog and telemetry origins are denied', () {
    for (final host in [
      'discover.provider.plex.tv', 'bugs.plezy.app', 'ice.plezy.app',
      'api.trakt.tv', 'api.simkl.com', 'graphql.anilist.co', 'discord.com',
      'openwatch.party', 'api.opensubtitles.com',
    ]) {
      expect(ServerOnlyPolicy.isBlockedService(Uri.https(host, '/')), isTrue, reason: host);
    }
    for (final host in ['plex.tv', 'clients.plex.tv', '192.168.1.10', 'myserver.example.net']) {
      expect(ServerOnlyPolicy.isBlockedService(Uri.https(host, '/')), isFalse, reason: host);
    }
  });
  test('hub navigation cannot escape the server', () {
    expect(ServerOnlyPolicy.isLocalHubKey('/library/sections/1/recentlyAdded'), isTrue);
    expect(ServerOnlyPolicy.isLocalHubKey('/hubs/sections/1'), isTrue);
    expect(ServerOnlyPolicy.isLocalHubKey('https://discover.provider.plex.tv/hubs'), isFalse);
    expect(ServerOnlyPolicy.isLocalHubKey('//evil.example/hubs/sections/1'), isFalse);
    expect(ServerOnlyPolicy.isSameOrigin(Uri.parse('https://a.example:32400'), Uri.parse('https://a.example:32400/poster')), isTrue);
    expect(ServerOnlyPolicy.isSameOrigin(Uri.parse('https://a.example:32400'), Uri.parse('https://b.example/poster')), isFalse);
  });
}
