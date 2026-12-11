import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;

import 'app_store_api.dart' show kEmulatorArchitectureUniversal;

enum AppUpdateChannel { stable, preview }

const _releaseUrl =
    'https://github.com/open-skyengine/skyengine-flutter/releases';
const _defaultMirrors = ['https://ghfast.top', 'https://gh-proxy.com'];

class GitHubAppUpdate {
  final int versionCode;
  final String version;
  final String changelog;
  final List<Uri> urls;
  final int size;
  final String sha256;

  const GitHubAppUpdate({
    required this.versionCode,
    required this.version,
    required this.changelog,
    required this.urls,
    required this.size,
    required this.sha256,
  });

  File targetIn(Directory directory) => File(
    '${directory.path}${Platform.pathSeparator}skyengine-v$versionCode-id0.apk',
  );

  Future<bool> isCached(File file) async {
    return await file.exists() &&
        await file.length() == size &&
        (await crypto.sha256.bind(file.openRead()).first).toString() == sha256;
  }
}

class GitHubAppUpdateClient {
  final String releaseUrl;
  final List<String> mirrors;

  const GitHubAppUpdateClient({
    this.releaseUrl = _releaseUrl,
    this.mirrors = _defaultMirrors,
  });

  Future<GitHubAppUpdate?> check({
    required AppUpdateChannel channel,
    required int installedVersionCode,
    required String architecture,
  }) async {
    final path = channel == AppUpdateChannel.preview
        ? 'download/continuous/update.json'
        : 'latest/download/update.json';
    Object? failure;
    for (final uri in _sources(Uri.parse('$releaseUrl/$path'))) {
      try {
        final update = _parse(await _readManifest(uri), channel, architecture);
        return update.versionCode > installedVersionCode ? update : null;
      } catch (error) {
        failure = error;
      }
    }
    throw StateError('Could not read the GitHub update manifest: $failure');
  }

  List<Uri> _sources(Uri uri) => [
    uri,
    for (final mirror in mirrors) Uri.parse('$mirror/$uri'),
  ];

  Future<Object?> _readManifest(Uri uri) async {
    const timeout = Duration(seconds: 8);
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final request = await client.getUrl(uri).timeout(timeout);
      request.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
      final response = await request.close().timeout(timeout);
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException('HTTP ${response.statusCode}', uri: uri);
      }
      final bytes = <int>[];
      await for (final chunk in response.timeout(timeout)) {
        if (bytes.length + chunk.length > 64 * 1024) {
          throw const FormatException('Update manifest is too large');
        }
        bytes.addAll(chunk);
      }
      return jsonDecode(utf8.decode(bytes));
    } finally {
      client.close(force: true);
    }
  }

  GitHubAppUpdate _parse(
    Object? data,
    AppUpdateChannel channel,
    String architecture,
  ) {
    if (data is! Map<String, dynamic>) {
      throw const FormatException('Invalid update manifest');
    }
    final tag = data['tag'];
    final version = data['version'];
    final versionCode = data['versionCode'];
    final assets = data['assets'];
    final validTag = channel == AppUpdateChannel.preview
        ? tag == 'continuous'
        : tag is String && RegExp(r'^v[0-9]+(?:\.[0-9]+)+$').hasMatch(tag);
    if (!validTag ||
        version is! String ||
        version.isEmpty ||
        versionCode is! int ||
        versionCode <= 0 ||
        assets is! Map<String, dynamic>) {
      throw const FormatException('Invalid update release');
    }
    final selectedArchitecture = assets.containsKey(architecture)
        ? architecture
        : kEmulatorArchitectureUniversal;
    final asset = assets[selectedArchitecture];
    if (asset is! Map<String, dynamic>) {
      throw const FormatException('Missing update APK');
    }
    final size = asset['size'];
    final digest = asset['sha256'];
    if (size is! int ||
        size <= 0 ||
        digest is! String ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(digest)) {
      throw const FormatException('Invalid update APK metadata');
    }
    final suffix = selectedArchitecture == kEmulatorArchitectureUniversal
        ? ''
        : '-$selectedArchitecture';
    final uri = Uri.parse('$releaseUrl/download/$tag/skyengine-$tag$suffix.apk')
        .replace(queryParameters: {'build': '$versionCode'});
    return GitHubAppUpdate(
      versionCode: versionCode,
      version: version,
      changelog: data['changelog'] is String ? data['changelog'] as String : '',
      urls: _sources(uri),
      size: size,
      sha256: digest,
    );
  }
}
