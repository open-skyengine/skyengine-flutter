import 'dart:io';
import 'dart:typed_data';

import 'package:charset/charset.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skyengine/l10n/app_localizations.dart';
import 'package:skyengine/pages/local_folder_browser_page.dart';
import 'package:skyengine/services/local_folder_browser.dart';
import 'package:skyengine/services/local_mrp_files.dart';

Uint8List _buildMrpBytes({
  required String name,
  required String vendor,
  required int version,
  int appId = 10086,
  int width = 240,
  int height = 320,
  String description = '测试简介',
  String headerName = 'demo.mrp',
}) {
  final bytes = Uint8List(256);
  // Magic: MRPG
  bytes[0] = 0x4d;
  bytes[1] = 0x52;
  bytes[2] = 0x50;
  bytes[3] = 0x47;

  void writeGbk(int offset, int maxLength, String value) {
    final encoded = gbk.encode(value);
    final count = encoded.length < maxLength ? encoded.length : maxLength - 1;
    bytes.setRange(offset, offset + count, encoded);
  }

  writeGbk(16, 12, headerName);
  writeGbk(28, 24, name);
  final data = ByteData.sublistView(bytes);
  data.setInt32(68, appId, Endian.little);
  data.setInt32(72, version, Endian.little);
  writeGbk(88, 40, vendor);
  writeGbk(128, 64, description);
  data.setUint16(204, width, Endian.little);
  data.setUint16(206, height, Endian.little);
  return bytes;
}

void main() {
  test('IoLocalFolderBrowser lists only subfolders and mrp files with metadata', () async {
    final tempDir = await Directory.systemTemp.createTemp(
      'skyengine_folder_browser_test_',
    );
    final destDir = await Directory.systemTemp.createTemp(
      'skyengine_folder_browser_dest_',
    );
    try {
      final subDir = await Directory(
        '${tempDir.path}${Platform.pathSeparator}RPG',
      ).create();
      await File(
        '${tempDir.path}${Platform.pathSeparator}notes.txt',
      ).writeAsString('ignore me');
      await File(
        '${tempDir.path}${Platform.pathSeparator}.hidden.mrp',
      ).writeAsBytes(_buildMrpBytes(name: '隐藏', vendor: 'Test', version: 1));
      await File(
        '${tempDir.path}${Platform.pathSeparator}game.mrp',
      ).writeAsBytes(
        _buildMrpBytes(
          name: '幻世录',
          vendor: '斯凯',
          version: 102,
          width: 240,
          height: 320,
          description: '经典角色扮演游戏',
        ),
      );
      await File(
        '${subDir.path}${Platform.pathSeparator}nested.MRP',
      ).writeAsBytes(
        _buildMrpBytes(name: '雷电战机', vendor: '冒泡', version: 205),
      );

      final browser = IoLocalFolderBrowser(
        directoryPathPicker: () async => tempDir.path,
      );
      final root = await browser.pickRootFolder();
      expect(root, isNotNull);

      final rootEntries = await browser.listEntries(root!);
      expect(rootEntries.length, 2);
      expect(rootEntries[0].isDirectory, isTrue);
      expect(rootEntries[0].name, 'RPG');
      expect(rootEntries[1].isDirectory, isFalse);
      expect(rootEntries[1].name, 'game.mrp');
      expect(rootEntries[1].displayName, '幻世录');
      expect(rootEntries[1].metadata?.vendor, '斯凯');
      expect(rootEntries[1].metadata?.version, 102);
      expect(rootEntries[1].metadata?.screenWidth, 240);
      expect(rootEntries[1].metadata?.screenHeight, 320);
      expect(rootEntries[1].metadata?.description, '经典角色扮演游戏');

      final subEntries = await browser.listEntries(rootEntries[0].toFolder());
      expect(subEntries.length, 1);
      expect(subEntries[0].displayName, '雷电战机');
      expect(subEntries[0].metadata?.version, 205);

      final copiedPath = await browser.copyMrpToDirectory(
        rootEntries[1],
        destDir,
      );
      expect(await File(copiedPath).exists(), isTrue);
      expect(
        parseMrpMetadataBytes(await File(copiedPath).readAsBytes()).name,
        '幻世录',
      );
    } finally {
      await tempDir.delete(recursive: true);
      await destDir.delete(recursive: true);
    }
  });

  testWidgets(
    'LocalFolderBrowserPage navigates folders, previews MRP metadata, and imports',
    (tester) async {
      final rootDir = await tester.runAsync(
        () => Directory.systemTemp.createTemp('skyengine_browser_ui_root_'),
      );
      final destDir = await tester.runAsync(
        () => Directory.systemTemp.createTemp('skyengine_browser_ui_dest_'),
      );
      if (rootDir == null || destDir == null) {
        fail('Failed to create temp directories');
      }

      await tester.runAsync(() async {
        final subDir = await Directory(
          '${rootDir.path}${Platform.pathSeparator}冒险合集',
        ).create();
        await File(
          '${rootDir.path}${Platform.pathSeparator}readme.txt',
        ).writeAsString('should not appear');
        await File(
          '${rootDir.path}${Platform.pathSeparator}hs.mrp',
        ).writeAsBytes(
          _buildMrpBytes(
            name: '幻世录',
            vendor: '斯凯网络',
            version: 108,
            description: '怀旧战棋游戏',
          ),
        );
        await File(
          '${subDir.path}${Platform.pathSeparator}sub.mrp',
        ).writeAsBytes(
          _buildMrpBytes(name: '仙剑奇侠传', vendor: '经典', version: 301),
        );
      });

      final browser = IoLocalFolderBrowser(
        directoryPathPicker: () async => rootDir.path,
      );
      final importedPaths = <String>[];
      String? runPath;
      String? runResolution;

      try {
        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('zh'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: LocalFolderBrowserPage(
              browser: browser,
              mrpDir: destDir.path,
              initialFolder: BrowsableFolder(id: rootDir.path, name: '下载'),
              onImported: (path) async => importedPaths.add(path),
              onRunMrp: (path, {resolution}) {
                runPath = path;
                runResolution = resolution;
              },
            ),
          ),
        );

        for (
          var attempt = 0;
          attempt < 20 && find.text('幻世录').evaluate().isEmpty;
          attempt++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await tester.pump();
        }

        // Only folders and .mrp files are shown.
        expect(find.text('readme.txt'), findsNothing);
        expect(find.text('冒险合集'), findsOneWidget);
        expect(find.text('幻世录'), findsOneWidget);
        expect(find.textContaining('斯凯网络'), findsOneWidget);
        expect(find.textContaining('版本 108'), findsOneWidget);

        // Tapping an MRP opens the metadata preview dialog.
        await tester.tap(find.text('幻世录'));
        await tester.pumpAndSettle();

        expect(find.text('怀旧战棋游戏'), findsOneWidget);
        expect(find.text('108'), findsOneWidget);
        expect(find.text('240x320'), findsOneWidget);

        // Import and run from the preview dialog.
        await tester.tap(find.widgetWithText(FilledButton, '导入并运行'));
        for (
          var attempt = 0;
          attempt < 20 && importedPaths.isEmpty;
          attempt++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await tester.pump();
        }
        await tester.pumpAndSettle();

        expect(importedPaths.length, 1);
        expect(runPath, importedPaths.single);
        expect(runResolution, '240x320');
        expect(find.text('已导入'), findsOneWidget);

        // Navigate into subfolder and verify nested MRP.
        await tester.tap(find.text('冒险合集'));
        for (
          var attempt = 0;
          attempt < 20 && find.text('仙剑奇侠传').evaluate().isEmpty;
          attempt++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await tester.pump();
        }
        expect(find.text('仙剑奇侠传'), findsOneWidget);
        expect(find.textContaining('版本 301'), findsOneWidget);

        // Breadcrumb navigates back to root.
        await tester.tap(find.widgetWithText(TextButton, '下载'));
        for (
          var attempt = 0;
          attempt < 20 && find.text('幻世录').evaluate().isEmpty;
          attempt++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await tester.pump();
        }
        expect(find.text('幻世录'), findsOneWidget);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.runAsync(() async {
          await rootDir.delete(recursive: true);
          await destDir.delete(recursive: true);
        });
      }
    },
  );
}
