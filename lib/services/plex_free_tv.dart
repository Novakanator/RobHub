import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../utils/external_url.dart';

/// Fixed destinations only. These public pages are never requested by the
/// server HTTP client and receive no RobHub account data or identifying headers.
enum PlexFreeTv {
  guide('Open full guide', ''),
  nfl('NFL Channel', '/channel/nfl-channel-3'),
  nbc('NBC News NOW', '/channel/nbc-news-now'),
  moviesphere('MOVIESPHERE', '/channel/moviesphere-4'),
  deal('Deal or No Deal', '/channel/deal-or-no-deal-6'),
  sports('Sports', '/category/sports'),
  news('News', '/category/news'),
  movies('Movies', '/category/movies'),
  family('Kids & Family', '/category/kids-family');

  const PlexFreeTv(this.label, this._suffix);
  final String label;
  final String _suffix;

  Uri get uri => Uri.https('watch.plex.tv', '/live-tv$_suffix');
}

const _channel = MethodChannel('com.novakanator.robhub/live_tv');

Future<bool> _invokePlex(String method, [String? path]) async {
  if (defaultTargetPlatform != TargetPlatform.android) return false;
  try {
    return await _channel.invokeMethod<bool>(method, path) ?? false;
  } on PlatformException {
    return false;
  } on MissingPluginException {
    return false;
  }
}

/// Try the official Android app first. If this version doesn't claim the
/// guide link, let the OS open that exact link in a browser instead.
Future<bool> openPlexFreeTv(PlexFreeTv target, {Future<bool> Function(Uri) openWeb = openExternalUrl}) async {
  final uri = target.uri;
  if (await _invokePlex('openLink', uri.path)) return true;
  return openWeb(uri);
}

/// Explicit fallback for TVs that lack both a URL handler and Plex app links.
Future<bool> openPlexApp() => _invokePlex('openApp');
