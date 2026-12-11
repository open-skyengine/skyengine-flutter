import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'github_app_update.dart';

const kEmulatorMemoryOptionsMb = [1, 2, 4, 6, 8, 16];
const kDefaultEmulatorMemoryMb = 1;

/// 模拟器设置，持久化为应用支持目录下的 JSON 文件。
class EmulatorSettings extends ChangeNotifier {
  EmulatorSettings._();

  static final EmulatorSettings instance = EmulatorSettings._();

  Future<void>? _loading;
  Future<void> _pendingSave = Future.value();
  int _memoryMb = kDefaultEmulatorMemoryMb;
  AppUpdateChannel _updateChannel =
      const String.fromEnvironment('APP_UPDATE_CHANNEL') == 'preview'
      ? AppUpdateChannel.preview
      : AppUpdateChannel.stable;

  int get memoryMb => _memoryMb;
  AppUpdateChannel get updateChannel => _updateChannel;

  Future<void> ensureLoaded() {
    return _loading ??= _load();
  }

  Future<void> _load() async {
    try {
      final file = await _settingsFile();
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
      final channel = data['updateChannel'];
      for (final option in AppUpdateChannel.values) {
        if (channel == option.name) {
          _updateChannel = option;
        }
      }
    } catch (error, stackTrace) {
      debugPrintStack(stackTrace: stackTrace);
      debugPrint('Failed to load emulator settings: $error');
    }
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

  Future<void> _save() {
    final contents = jsonEncode({
      'memoryMb': _memoryMb,
      'updateChannel': _updateChannel.name,
    });
    return _pendingSave = _pendingSave.then((_) => _write(contents));
  }

  Future<void> _write(String contents) async {
    try {
      final file = await _settingsFile();
      await file.writeAsString(contents);
    } catch (error, stackTrace) {
      debugPrintStack(stackTrace: stackTrace);
      debugPrint('Failed to save emulator settings: $error');
    }
  }

  Future<File> _settingsFile() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}${Platform.pathSeparator}emulator_settings.json');
  }
}
