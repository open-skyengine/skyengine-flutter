import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../skyengine/bundled_engine.dart';
import '../skyengine/skyengine_bindings.dart';
import 'engine_update.dart';
import 'github_release.dart';

const _stateFileName = 'current.json';

class InstalledEngine {
  final String path;
  final String version;
  final int versionCode;

  const InstalledEngine({
    required this.path,
    required this.version,
    required this.versionCode,
  });
}

/// 管理下载的内核；没有可用的下载内核时使用随应用打包的内核。
class EngineLibrary extends ChangeNotifier {
  final Future<Directory> Function() _directoryProvider;
  final void Function(String path) _probe;
  final int _bundledVersionCode;

  EngineLibrary({
    this._directoryProvider = _defaultDirectory,
    this._probe = _loadLibrary,
    this._bundledVersionCode = kBundledEngineVersionCode,
  });

  static final EngineLibrary instance = EngineLibrary();

  /// The published engine build for this device, or null when unsupported.
  static final String? platform = enginePlatformForAbi(Abi.current());

  Future<void>? _loading;
  bool _loaded = false;
  InstalledEngine? _installed;

  InstalledEngine? get installed => _installed;
  String get version => _installed?.version ?? kBundledEngineVersion;
  int get versionCode => _installed?.versionCode ?? _bundledVersionCode;

  Future<void> ensureLoaded() {
    if (_loaded) return Future<void>.value();
    return _loading ??= _load();
  }

  Future<void> _load() async {
    try {
      final directory = await _directoryProvider();
      if (!await directory.exists()) return;
      _installed = await _readInstalled(directory);
      await _removeUnusedFiles(directory);
    } catch (error, stackTrace) {
      debugPrintStack(stackTrace: stackTrace);
      debugPrint('Failed to load the downloaded engine: $error');
    } finally {
      _loaded = true;
    }
  }

  Future<InstalledEngine?> _readInstalled(Directory directory) async {
    final state = _fileIn(directory, _stateFileName);
    if (!await state.exists()) return null;
    try {
      if (jsonDecode(await state.readAsString()) case {
        'file': final String name,
        'version': final String version,
        'versionCode': final int versionCode,
        'apiVersion': kEngineApiVersion,
        'size': final int size,
        'sha256': final String sha256,
      } when versionCode > _bundledVersionCode) {
        final file = _fileIn(directory, name);
        if (await fileMatches(file, size, sha256)) {
          return InstalledEngine(
            path: file.path,
            version: version,
            versionCode: versionCode,
          );
        }
      }
    } on FormatException catch (error) {
      debugPrint('Ignoring invalid engine state: $error');
    }
    return null;
  }

  /// Downloads, verifies and activates [update] for the next engine start.
  Future<void> install(
    EngineUpdate update, {
    ValueChanged<double>? onProgress,
  }) async {
    await ensureLoaded();
    final directory = await _directoryProvider();
    await directory.create(recursive: true);
    final extension = Platform.isWindows ? 'dll' : 'so';
    final target = _fileIn(
      directory,
      'skyengine-${update.versionCode}.$extension',
    );
    if (!await fileMatches(target, update.size, update.sha256)) {
      final partial = _fileIn(directory, 'download.part');
      await _download(update, partial, onProgress);
      await partial.rename(target.path);
    }
    _probe(target.path);

    final state = _fileIn(directory, '$_stateFileName.part');
    await state.writeAsString(
      jsonEncode({
        'file': target.uri.pathSegments.last,
        'version': update.version,
        'versionCode': update.versionCode,
        'apiVersion': kEngineApiVersion,
        'size': update.size,
        'sha256': update.sha256,
      }),
      flush: true,
    );
    await state.rename(_fileIn(directory, _stateFileName).path);
    _installed = InstalledEngine(
      path: target.path,
      version: update.version,
      versionCode: update.versionCode,
    );
    notifyListeners();
    await _removeUnusedFiles(directory);
  }

  Future<void> restoreBundled() async {
    await ensureLoaded();
    _installed = null;
    notifyListeners();
    await _removeUnusedFiles(await _directoryProvider());
  }

  Future<void> _download(
    EngineUpdate update,
    File target,
    ValueChanged<double>? onProgress,
  ) async {
    Object? failure;
    for (final url in update.urls) {
      try {
        await _downloadFrom(url, update.size, target, onProgress);
        if (await fileMatches(target, update.size, update.sha256)) return;
        throw const FormatException('Engine digest mismatch');
      } catch (error) {
        debugPrint('Failed to download the engine from $url: $error');
        failure = error;
      }
    }
    throw StateError('Could not download the engine: $failure');
  }

  Future<void> _downloadFrom(
    Uri url,
    int size,
    File target,
    ValueChanged<double>? onProgress,
  ) async {
    const timeout = Duration(seconds: 15);
    final client = HttpClient()..connectionTimeout = timeout;
    final output = await target.open(mode: FileMode.write);
    try {
      final request = await client.getUrl(url).timeout(timeout);
      final response = await request.close().timeout(timeout);
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException('HTTP ${response.statusCode}', uri: url);
      }
      var received = 0;
      await for (final chunk in response.timeout(timeout)) {
        received += chunk.length;
        if (received > size) {
          throw const FormatException('Engine is larger than expected');
        }
        await output.writeFrom(chunk);
        onProgress?.call(received / size);
      }
    } finally {
      await output.close();
      client.close(force: true);
    }
  }

  /// Windows keeps a loaded library locked, so leftovers may survive until the
  /// next launch.
  Future<void> _removeUnusedFiles(Directory directory) async {
    final installed = _installed;
    if (!await directory.exists()) return;
    await for (final entity in directory.list()) {
      final name = entity.uri.pathSegments.last;
      if (entity is! File ||
          installed != null &&
              (name == _stateFileName || entity.path == installed.path)) {
        continue;
      }
      try {
        await entity.delete();
      } on FileSystemException catch (error) {
        debugPrint('Failed to delete ${entity.path}: $error');
      }
    }
  }

  static File _fileIn(Directory directory, String name) =>
      File('${directory.path}${Platform.pathSeparator}$name');

  static Future<Directory> _defaultDirectory() async {
    final support = await getApplicationSupportDirectory();
    return Directory('${support.path}${Platform.pathSeparator}engine');
  }

  static void _loadLibrary(String path) => SkyEngineBindings(libraryPath: path);
}
