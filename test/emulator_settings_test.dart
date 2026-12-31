import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:skyengine/services/emulator_settings.dart';
import 'package:skyengine/services/github_app_update.dart';

void main() {
  late Directory tempDir;
  late File settingsFile;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('emulator_settings_test_');
    settingsFile = File(
      '${tempDir.path}${Platform.pathSeparator}emulator_settings.json',
    );
  });

  tearDown(() async {
    await tempDir.delete(recursive: true);
  });

  EmulatorSettings createSettings({
    AppUpdateChannel defaultUpdateChannel = AppUpdateChannel.stable,
    AppUpdateChannel defaultEngineUpdateChannel = AppUpdateChannel.stable,
  }) {
    return EmulatorSettings(
      settingsFileProvider: () async => settingsFile,
      defaultUpdateChannel: defaultUpdateChannel,
      defaultEngineUpdateChannel: defaultEngineUpdateChannel,
    );
  }

  test('app and engine update channels are persisted independently', () async {
    final settings = createSettings();
    await settings.ensureLoaded();

    expect(settings.updateChannel, AppUpdateChannel.stable);
    expect(settings.engineUpdateChannel, AppUpdateChannel.stable);

    await settings.setUpdateChannel(AppUpdateChannel.preview);
    expect(settings.updateChannel, AppUpdateChannel.preview);
    expect(settings.engineUpdateChannel, AppUpdateChannel.stable);

    final afterAppChange = createSettings();
    await afterAppChange.ensureLoaded();
    expect(afterAppChange.updateChannel, AppUpdateChannel.preview);
    expect(afterAppChange.engineUpdateChannel, AppUpdateChannel.stable);

    await afterAppChange.setUpdateChannel(AppUpdateChannel.stable);
    await afterAppChange.setEngineUpdateChannel(AppUpdateChannel.preview);

    final afterEngineChange = createSettings();
    await afterEngineChange.ensureLoaded();
    expect(afterEngineChange.updateChannel, AppUpdateChannel.stable);
    expect(afterEngineChange.engineUpdateChannel, AppUpdateChannel.preview);
  });

  test('legacy settings without engineUpdateChannel keep its default', () async {
    await settingsFile.writeAsString(
      jsonEncode({'memoryMb': 4, 'updateChannel': 'preview'}),
    );

    final settings = createSettings();
    await settings.ensureLoaded();

    expect(settings.memoryMb, 4);
    expect(settings.updateChannel, AppUpdateChannel.preview);
    expect(settings.engineUpdateChannel, AppUpdateChannel.stable);
  });
}
