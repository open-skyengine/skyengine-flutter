import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:ffi';

import 'package:crypto/crypto.dart' as crypto;

import '../skyengine/bundled_engine.dart';
import 'github_app_update.dart' show AppUpdateChannel;
import 'github_release.dart';

const _releaseUrl = 'https://github.com/open-skyengine/skyengine-v2/releases';
const _apiUrl =
    'https://api.github.com/repos/open-skyengine/skyengine-v2/releases';

/// The `engine.json` asset key for [abi], or null when no engine is published.
String? enginePlatformForAbi(Abi abi) {
  return switch (abi) {
    Abi.androidArm64 => 'android-arm64-v8a',
    Abi.androidArm => 'android-armeabi-v7a',
    Abi.androidX64 => 'android-x86_64',
    Abi.linuxX64 => 'linux-x86_64',
    Abi.windowsX64 => 'windows-x86_64',
    _ => null,
  };
}

class EngineUpdate {
  final String version;
  final int versionCode;
  final List<Uri> urls;
  final int size;
  final String sha256;

  const EngineUpdate({
    required this.version,
    required this.versionCode,
    required this.urls,
    required this.size,
    required this.sha256,
  });
}

class EngineUpdateClient {
  final String releaseUrl;
  final String apiUrl;
  final List<String> mirrors;

  const EngineUpdateClient({
    this.releaseUrl = _releaseUrl,
    this.apiUrl = _apiUrl,
    this.mirrors = kGitHubMirrors,
  });

  /// Returns the newest engine for [platform], or null when there is nothing
  /// newer that this app can load.
  Future<EngineUpdate?> check({
    required AppUpdateChannel channel,
    required int installedVersionCode,
    required String platform,
  }) async {
    final preview = channel == AppUpdateChannel.preview;
    final manifest = await _readManifest(
      Uri.parse(
        preview
            ? '$releaseUrl/download/continuous/engine.json'
            : '$releaseUrl/latest/download/engine.json',
      ),
      Uri.parse(preview ? '$apiUrl/tags/continuous' : '$apiUrl/latest'),
    );
    if (manifest['apiVersion'] != kEngineApiVersion) {
      developer.log(
        'Ignoring engine with API version ${manifest['apiVersion']}',
        name: 'skyengine.update',
      );
      return null;
    }
    final update = _parse(manifest, platform);
    return update.versionCode > installedVersionCode ? update : null;
  }

  /// Unlike an APK, an engine library carries no signature, so its digest must
  /// come from GitHub itself. Mirrors only relay bytes that GitHub vouches for.
  Future<Map<String, dynamic>> _readManifest(Uri uri, Uri releaseApi) async {
    try {
      return _decode(await fetchGitHubFile(uri));
    } catch (error) {
      developer.log(
        'Could not read the engine manifest from GitHub, trying mirrors',
        name: 'skyengine.update',
        error: error,
      );
    }

    final release = _decode(
      await fetchGitHubFile(releaseApi, maxBytes: 512 * 1024),
    );
    final digest = [
      for (final asset in release['assets'] as List)
        if (asset['name'] == 'engine.json') asset['digest'],
    ].single;
    Object? failure;
    for (final mirror in mirrors) {
      try {
        final bytes = await fetchGitHubFile(Uri.parse('$mirror/$uri'));
        if ('sha256:${crypto.sha256.convert(bytes)}' != digest) {
          throw const FormatException('Engine manifest digest mismatch');
        }
        return _decode(bytes);
      } catch (error) {
        failure = error;
      }
    }
    throw StateError('Could not read the engine manifest: $failure');
  }

  Map<String, dynamic> _decode(List<int> bytes) =>
      jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;

  EngineUpdate _parse(Map<String, dynamic> manifest, String platform) {
    final assets = manifest['assets'];
    final asset = assets is Map<String, dynamic> ? assets[platform] : null;
    if (manifest case {
      'tag': final String tag,
      'version': final String version,
      'versionCode': final int versionCode,
    }) {
      if (asset case {
        'name': final String name,
        'size': final int size,
        'sha256': final String sha256,
      } when size > 0) {
        final uri = Uri.parse(
          '$releaseUrl/download/$tag/$name',
        ).replace(queryParameters: {'build': '$versionCode'});
        return EngineUpdate(
          version: version,
          versionCode: versionCode,
          urls: [uri, for (final mirror in mirrors) Uri.parse('$mirror/$uri')],
          size: size,
          sha256: sha256,
        );
      }
    }
    throw const FormatException('Invalid engine manifest');
  }
}
