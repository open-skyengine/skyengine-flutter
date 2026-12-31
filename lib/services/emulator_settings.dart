import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'github_app_update.dart';

const kEmulatorMemoryOptionsMb = [1, 2, 4, 6, 8, 16];
const kDefaultEmulatorMemoryMb = 1;

typedef EmulatorSettingsFileProvider = Future<File> Function();

const _defaultAppUpdateChannel =
    String.fromEnvironment('APP_UPDATE_CHANNEL') == 'preview'
    ? AppUpdateChannel.preview
    : AppUpdateChannel.stable;

const _defaultEngineUpdateChannel =
    String.fromEnvironment('ENGINE_UPDATE_CHANNEL') == 'preview'
    ? AppUpdateChannel.preview
    : AppUpdateChannel.stable;

/// 模拟器设置，持久化为应用支持目录下的 JSON 文件。
class EmulatorSettings extends ChangeNotifier {
  EmulatorSettings({
    EmulatorSettingsFileProvider? settingsFileProvider,
    AppUpdateChannel defaultUpdateChannel = _defaultAppUpdateChannel,
    AppUpdateChannel defaultEngineUpdateChannel = _defaultEngineUpdateChannel,
  }) : _settingsFileProvider = settingsFileProvider ?? _defaultSettingsFile,
       _updateChannel = defaultUpdateChannel,
       _engineUpdateChannel = defaultEngineUpdateChannel;

  @visibleForTesting
  EmulatorSettings.inMemory({
    int memoryMb = kDefaultEmulatorMemoryMb,
    AppUpdateChannel updateChannel = AppUpdateChannel.stable,
    AppUpdateChannel engineUpdateChannel = AppUpdateChannel.stable,
  }) : _settingsFileProvider = null,
       _loaded = true {
    _memoryMb = memoryMb;
    _updateChannel = updateChannel;
    _engineUpdateChannel = engineUpdateChannel;
  }

  static final EmulatorSettings instance = EmulatorSettings();

  final EmulatorSettingsFileProvider? _settingsFileProvider;
  Future<void>? _loading;
  Future<void> _pendingSave = Future.value();
  bool _loaded = false;
  int _memoryMb = kDefaultEmulatorMemoryMb;
  AppUpdateChannel _updateChannel = _defaultAppUpdateChannel;
  AppUpdateChannel _engineUpdateChannel = _defaultEngineUpdateChannel;

  int get memoryMb => _memoryMb;
  AppUpdateChannel get updateChannel => _updateChannel;
  AppUpdateChannel get engineUpdateChannel => _engineUpdateChannel;

  Future<void> ensureLoaded() {
    if (_loaded) {
      return Future<void>.value();
    }
    return _loading ??= _load();
  }

  Future<void> _load() async {
    try {
      final file = await _settingsFileProvider!();
      if (!await file.exists()) {
        return;
      }
      final data = jsonDecode(await file.readAsString());
      if (data is! Map<String, dynamic>) {
        return;
      }
      final memory = data['memoryMb'];
      if (memory is int && kEmulatorMemoryOptionsMb.contains(memory)) {
        _memoryMb = memory;
      }
      _updateChannel =
          _parseChannel(data['updateChannel']) ?? _updateChannel;
      _engineUpdateChannel =
          _parseChannel(data['engineUpdateChannel']) ?? _engineUpdateChannel;
    } catch (error, stackTrace) {
      debugPrintStack(stackTrace: stackTrace);
      debugPrint('Failed to load emulator settings: $error');
    } finally {
      _loaded = true;
    }
  }

  static AppUpdateChannel? _parseChannel(Object? value) {
    for (final option in AppUpdateChannel.values) {
      if (value == option.name) {
        return option;
      }
    }
    return null;
  }

  Future<void> setMemoryMb(int value) async {
    await ensureLoaded();
    if (!kEmulatorMemoryOptionsMb.contains(value) || value == _memoryMb) {
      return;
    }
    _memoryMb = value;
    notifyListeners();
    await _save();
  }

  Future<void> setUpdateChannel(AppUpdateChannel channel) async {
    await ensureLoaded();
    if (channel == _updateChannel) return;
    _updateChannel = channel;
    notifyListeners();
    await _save();
  }

  Future<void> setEngineUpdateChannel(AppUpdateChannel channel) async {
    await ensureLoaded();
    if (channel == _engineUpdateChannel) return;
    _engineUpdateChannel = channel;
    notifyListeners();
    await _save();
  }

  Future<void> _save() {
    final contents = jsonEncode({
      'memoryMb': _memoryMb,
      'updateChannel': _updateChannel.name,
      'engineUpdateChannel': _engineUpdateChannel.name,
    });
    return _pendingSave = _pendingSave.then((_) => _write(contents));
  }

  Future<void> _write(String contents) async {
    final settingsFileProvider = _settingsFileProvider;
    if (settingsFileProvider == null) {
      return;
    }
    try {
      final file = await settingsFileProvider();
      await file.writeAsString(contents);
    } catch (error, stackTrace) {
      debugPrintStack(stackTrace: stackTrace);
      debugPrint('Failed to save emulator settings: $error');
    }
  }

  static Future<File> _defaultSettingsFile() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}${Platform.pathSeparator}emulator_settings.json');
  }
}
