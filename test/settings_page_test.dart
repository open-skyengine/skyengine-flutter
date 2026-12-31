import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skyengine/pages/settings_page.dart';
import 'package:skyengine/services/emulator_settings.dart';
import 'package:skyengine/services/github_app_update.dart';

void main() {
  testWidgets('settings page contains debug and about options', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SettingsPage(versionLoader: () async => '1.0.1 (4)'),
        ),
      ),
    );

    expect(find.text('调试'), findsOneWidget);
    expect(find.text('关于'), findsOneWidget);
    expect(find.text('检查更新'), findsNothing);

    await tester.tap(find.text('调试'));
    await tester.pumpAndSettle();

    expect(find.text('按键测试'), findsOneWidget);
    expect(find.text('错误日志'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.text('关于'));
    await tester.pumpAndSettle();

    expect(find.text('当前版本'), findsOneWidget);
    expect(find.byIcon(Icons.history), findsOneWidget);
    expect(find.text('SkyEngine'), findsNothing);
    expect(find.text('版本 1.0.1 (4)'), findsOneWidget);
    expect(find.text('检查更新'), findsOneWidget);
    expect(find.text('调试'), findsNothing);
    expect(find.text('错误日志'), findsNothing);
    expect(find.text('Github'), findsOneWidget);
    final orderedTitles = ['当前版本', '检查更新', '问题反馈', 'Github'];
    final positions = orderedTitles
        .map((title) => tester.getTopLeft(find.text(title)).dy)
        .toList();
    expect(positions, orderedEquals([...positions]..sort()));
  });

  testWidgets('check update tile starts an immediate update check', (
    tester,
  ) async {
    var checks = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SettingsPage(
            onCheckForUpdate: () async {
              checks += 1;
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('关于'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('检查更新'));
    await tester.pump();

    expect(checks, 1);
  });

  testWidgets('version opens changelog rendered as Markdown', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SettingsPage(
            versionLoader: () async => '1.0.1 (4)',
            changelogLoader: () async => '## v1.0.1\n\n- 修复示例问题',
          ),
        ),
      ),
    );

    await tester.tap(find.text('关于'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('版本 1.0.1 (4)'));
    await tester.pumpAndSettle();

    expect(find.text('更新日志'), findsOneWidget);
    expect(find.byType(Markdown), findsOneWidget);
    expect(find.text('v1.0.1'), findsOneWidget);
    expect(find.text('修复示例问题'), findsOneWidget);
  });

  testWidgets('check update tile is disabled while checking', (tester) async {
    var checks = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SettingsPage(
            checkingForUpdate: true,
            onCheckForUpdate: () async {
              checks += 1;
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('关于'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('正在检查...'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tap(find.text('检查更新'));
    await tester.pump();

    expect(checks, 0);
  });

  testWidgets('GitHub tile opens the project repository', (tester) async {
    Uri? openedUri;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SettingsPage(
            versionLoader: () async => '1.0.1 (4)',
            externalUrlLauncher: (uri) async {
              openedUri = uri;
              return true;
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('关于'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Github'));
    await tester.pump();

    expect(openedUri, Uri.parse('https://github.com/open-skyengine'));
  });

  testWidgets('feedback tile opens the GitHub issues page', (tester) async {
    Uri? openedUri;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SettingsPage(
            versionLoader: () async => '1.0.1 (4)',
            externalUrlLauncher: (uri) async {
              openedUri = uri;
              return true;
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('关于'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('问题反馈'));
    await tester.pump();

    expect(
      openedUri,
      Uri.parse('https://github.com/open-skyengine/skyengine-flutter/issues'),
    );
  });

  testWidgets('about page shows app update channel above check for updates', (
    tester,
  ) async {
    final settings = EmulatorSettings.inMemory();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SettingsPage(
            versionLoader: () async => '1.0.1 (4)',
            emulatorSettings: settings,
            showAppUpdateChannel: true,
          ),
        ),
      ),
    );

    await tester.tap(find.text('关于'));
    await tester.pumpAndSettle();

    final orderedTitles = ['当前版本', '应用更新通道', '检查更新', '问题反馈', 'Github'];
    final positions = orderedTitles
        .map((title) => tester.getTopLeft(find.text(title)).dy)
        .toList();
    expect(positions, orderedEquals([...positions]..sort()));

    final appChannelDropdown = find.descendant(
      of: find.widgetWithText(ListTile, '应用更新通道'),
      matching: find.byType(DropdownButton<AppUpdateChannel>),
    );
    await tester.tap(appChannelDropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text('预览版').last);
    await tester.pumpAndSettle();

    expect(settings.updateChannel, AppUpdateChannel.preview);
    expect(settings.engineUpdateChannel, AppUpdateChannel.stable);
  });

  testWidgets('about page hides app update channel when unsupported', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SettingsPage(
            versionLoader: () async => '1.0.1 (4)',
            emulatorSettings: EmulatorSettings.inMemory(),
            showAppUpdateChannel: false,
          ),
        ),
      ),
    );

    await tester.tap(find.text('关于'));
    await tester.pumpAndSettle();

    expect(find.text('检查更新'), findsOneWidget);
    expect(find.text('应用更新通道'), findsNothing);
  });
}
