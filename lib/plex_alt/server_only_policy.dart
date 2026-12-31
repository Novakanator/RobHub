/// RobHub privacy and personal server content policy.
abstract final class ServerOnlyPolicy {
  static const enabled = bool.fromEnvironment('PLEX_ALT_SERVER_ONLY', defaultValue: true);
  static const appName = enabled ? 'RobHub' : 'Plezy';

  // Only the Live TV tab exposes Plex's free streams. Never treat this as
  // permission for the media client to access the Plex web catalog.
  static bool showLiveTv({required bool hasDvr}) => enabled || hasDvr;

  static bool isLocalHubKey(String key) {
    final uri = Uri.tryParse(key);
    return uri != null && !uri.hasScheme && uri.host.isEmpty &&
        (uri.path.startsWith('/library/') || uri.path.startsWith('/hubs/'));
  }

  static bool isSameOrigin(Uri a, Uri b) =>
      a.scheme == b.scheme && a.host == b.host && a.port == b.port;

  static bool isBlockedService(Uri uri) {
    final host = uri.host.toLowerCase();
    return const [
      'plezy.app', 'openwatch.party', 'trakt.tv', 'simkl.com',
      'myanimelist.net', 'anilist.co', 'mdblist.com',
      'discover.provider.plex.tv', 'watch.plex.tv', 'discord.com',
      'discordapp.com', 'liberapay.com', 'opensubtitles.com', 'opensubtitles.org',
    ].any((domain) => host == domain || host.endsWith('.$domain'));
  }
}
