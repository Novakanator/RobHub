/// Development flavor. Enable explicitly with --dart-define=PLEX_ALT_SERVER_ONLY=true.
/// This is an initial backend/navigation boundary, not a complete privacy audit.
abstract final class ServerOnlyPolicy {
  static const enabled = bool.fromEnvironment('PLEX_ALT_SERVER_ONLY', defaultValue: false);
}
