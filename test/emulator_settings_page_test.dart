import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skyengine/pages/emulator_settings_page.dart';
import 'package:skyengine/services/emulator_settings.dart';
import 'package:skyengine/services/engine_library.dart';
import 'package:skyengine/services/github_app_update.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp(
      'emulator_settings_page_test_',
    );
  });

  tearDown(() async {
    await tempDir.delete(recursive: true);
  });

  Future<EngineLibrary> createLoadedEngineLibrary(WidgetTester tester) async {
    final library = EngineLibrary(
      directoryProvider: () async =>
          Directory('${tempDir.path}${Platform.pathSeparator}engine'),
      probe: (_) {},
    );
    await tester.runAsync(() => library.ensureLoaded());
    return library;
  }

  testWidgets('emulator settings only changes engine update channel', (
    tester,
  ) async {
    final settings = EmulatorSettings.inMemory();
    final engineLibrary = await createLoadedEngineLibrary(tester);

    await tester.pumpWidget(
      MaterialApp(
        home: EmulatorSettingsPage(
          settings: settings,
          engineLibrary: engineLibrary,
          showEngineOptions: true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('应用更新通道'), findsNothing);
    expect(find.text('内核更新通道'), findsOneWidget);

    final engineChannelDropdown = find.descendant(
      of: find.widgetWithText(ListTile, '内核更新通道'),
      matching: find.byType(DropdownButton<AppUpdateChannel>),
    );
    await tester.tap(engineChannelDropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text('预览版').last);
    await tester.pumpAndSettle();

    expect(settings.updateChannel, AppUpdateChannel.stable);
    expect(settings.engineUpdateChannel, AppUpdateChannel.preview);
  });
}
