import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import '../plex_alt/server_only_policy.dart';

const _base = 'https://github.com/Novakanator/RobHub/releases';
const _maxApk = 512 * 1024 * 1024;

class RobHubRelease {
  final String version;
  final int code;
  final int size;
  final String sha256;
  final String signer;

  const RobHubRelease._(this.version, this.code, this.size, this.sha256, this.signer);

  // Never execute a URL from a manifest. The version pins the asset even if
  // another release becomes "latest" between the prompt and the download.
  Uri get apk => Uri.parse('$_base/download/robhub-v$version/RobHub.apk');

  factory RobHubRelease.parse(String text) {
    final data = jsonDecode(text);
    if (data is! Map || data['schema'] != 1 || data['packageName'] != 'com.novakanator.robhub') {
      throw const FormatException('Unrecognized update');
    }
    final version = data['versionName'];
    final code = data['versionCode'];
    final size = data['size'];
    final hash = data['sha256'];
    final signer = data['certificateSha256'];
    final digest = RegExp(r'^[0-9a-f]{64}$');
    if (version is! String || !RegExp(r'^(0|[1-9][0-9]?)\.(0|[1-9][0-9]?)\.(0|[1-9][0-9]?)$').hasMatch(version) ||
        code is! int || size is! int || size <= 0 || size > _maxApk ||
        hash is! String || !digest.hasMatch(hash) || signer is! String || !digest.hasMatch(signer)) {
      throw const FormatException('Invalid update metadata');
    }
    final parts = version.split('.').map(int.parse).toList();
    if (code != 1000000 + parts[0] * 10000 + parts[1] * 100 + parts[2]) {
      throw const FormatException('Version mismatch');
    }
    return RobHubRelease._(version, code, size, hash, signer);
  }

  Map<String, Object> get metadata => {
    'schema': 1,
    'packageName': 'com.novakanator.robhub',
    'versionName': version,
    'versionCode': code,
    'size': size,
    'sha256': sha256,
    'certificateSha256': signer,
  };
}

class RobHubInstallation {
  const RobHubInstallation(this.version, this.code, this.signer, this.directory);
  final String version;
  final int code;
  final String signer;
  final Directory directory;

  File get apk => File('${directory.path}/RobHub.apk');
  File get manifest => File('${directory.path}/update.json');
  bool accepts(RobHubRelease release) => release.code > code && release.signer == signer;
}

/// Dedicated HTTPS transport, independent of Plex clients, cookies and tokens.
class RobHubUpdates {
  static const _platform = MethodChannel('com.novakanator.robhub/updates');
  static bool get available => ServerOnlyPolicy.enabled && Platform.isAndroid;
  static const production = bool.fromEnvironment('ROBHUB_UPDATES');
  static final feed = Uri.parse('$_base/latest/download/update.json');
  HttpClient? _client;

  Future<RobHubInstallation> installed() async {
    final info = (await _platform.invokeMapMethod<String, dynamic>('installed'))!;
    return RobHubInstallation(
      info['versionName'] as String, info['versionCode'] as int,
      info['certificateSha256'] as String, Directory(info['directory'] as String),
    );
  }

  static bool allowed(Uri uri) {
    if (uri.scheme != 'https' || uri.port != 443 || uri.userInfo.isNotEmpty || uri.hasFragment) return false;
    if (uri.host == 'github.com') {
      return uri.path.startsWith('/Novakanator/RobHub/releases/') && !uri.hasQuery;
    }
    return uri.host == 'release-assets.githubusercontent.com' || uri.host == 'objects.githubusercontent.com';
  }

  void close() {
    _client?.close(force: true);
    _client = null;
  }

  Future<HttpClientResponse> _get(Uri url) async {
    final client = _client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    client.userAgent = 'RobHub-Updater';
    for (var i = 0; i < 5; i++) {
      if (!allowed(url)) throw const FormatException('Invalid release host');
      final request = await client.getUrl(url).timeout(const Duration(seconds: 12));
      request.followRedirects = false;
      final response = await request.close().timeout(const Duration(seconds: 15));
      if (!response.isRedirect) return response;
      final location = response.headers.value(HttpHeaders.locationHeader);
      if (location == null) throw const FormatException('Missing release location');
      url = url.resolve(location);
      await response.drain<void>().timeout(const Duration(seconds: 8));
    }
    throw const FormatException('Too many redirects');
  }

  Future<RobHubRelease?> latest() async {
    try {
      final response = await _get(feed);
      if (response.statusCode == 404) return null;
      if (response.statusCode != 200) throw const HttpException('Update service unavailable');
      final bytes = <int>[];
      await for (final chunk in response.timeout(const Duration(seconds: 10))) {
        if (bytes.length + chunk.length > 16384) throw const FormatException('Oversized manifest');
        bytes.addAll(chunk);
      }
      return RobHubRelease.parse(utf8.decode(bytes));
    } finally {
      close();
    }
  }

  Future<RobHubRelease?> cached(RobHubInstallation app) async {
    if (!await app.manifest.exists()) return null;
    try {
      if (await app.manifest.length() > 16384) throw const FormatException();
      final release = RobHubRelease.parse(await app.manifest.readAsString());
      if (app.accepts(release) && await app.apk.length() == release.size) return release;
    } on FormatException {
      // An interrupted write cannot be used for installation.
    } on FileSystemException {
      // Android may evict the APK independently.
    }
    if (await app.manifest.exists()) await app.manifest.delete();
    if (await app.apk.exists()) await app.apk.delete();
    return null;
  }

  Future<void> download(RobHubInstallation app, RobHubRelease release, void Function(double) progress) async {
    if (!app.accepts(release)) throw StateError('Incompatible update');
    await app.directory.create(recursive: true);
    final partial = File('${app.apk.path}.part');
    try {
      final response = await _get(release.apk);
      if (response.statusCode != 200 || (response.contentLength >= 0 && response.contentLength != release.size)) {
        throw const HttpException('Invalid APK response');
      }
      var count = 0;
      var percent = -1;
      final output = await partial.open(mode: FileMode.write);
      try {
        await for (final chunk in response.timeout(const Duration(seconds: 30))) {
          count += chunk.length;
          if (count > release.size) throw const FormatException('Oversized APK');
          await output.writeFrom(chunk);
          final next = count * 100 ~/ release.size;
          if (next != percent) progress(next / 100);
          percent = next;
        }
        if (count != release.size) throw const FormatException('Incomplete APK');
        await output.flush();
      } finally {
        await output.close();
      }
      if (await app.manifest.exists()) await app.manifest.delete();
      await partial.rename(app.apk.path);
      await app.manifest.writeAsString(jsonEncode(release.metadata), flush: true);
    } finally {
      close();
      if (await partial.exists()) await partial.delete();
    }
  }

  // Android independently checks the file's hash, package, version and actual
  // signing certificate on every attempt, including when resuming from cache.
  Future<String> install(RobHubInstallation app, RobHubRelease release) async {
    if (!app.accepts(release)) throw StateError('Incompatible update');
    return (await _platform.invokeMethod<String>('install', release.metadata))!;
  }

  Future<void> openPermissionSettings() => _platform.invokeMethod<void>('settings');
}
