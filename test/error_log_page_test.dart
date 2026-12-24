import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skyengine/l10n/app_localizations.dart';
import 'package:skyengine/pages/error_log_page.dart';
import 'package:skyengine/services/error_log.dart';
import 'package:skyengine/services/error_log_share.dart';

class _MemoryErrorLog extends ErrorLog {
  List<ErrorLogEntry> logs = [
    ErrorLogEntry(
      file: File('1-engine.log'),
      time: DateTime(2026, 12, 24, 10, 30, 5),
      kind: ErrorLogKind.engine,
      content: 'mrp: Game\n\nARM fault',
    ),
  ];

  @override
  Future<List<ErrorLogEntry>> entries() async => logs;

  @override
  Future<void> clear() async => logs = [];
}

void main() {
  Widget app(Widget home) => MaterialApp(
    locale: const Locale('zh'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: home,
  );

  testWidgets('shows, copies and clears error logs', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    await tester.pumpWidget(app(ErrorLogPage(errorLog: _MemoryErrorLog())));
    await tester.pumpAndSettle();
    expect(find.text('2026-12-24 10:30:05'), findsOneWidget);

    await tester.tap(find.text('Game - 运行出错'));
    await tester.pumpAndSettle();
    expect(find.textContaining('ARM fault'), findsOneWidget);
    await tester.tap(find.byTooltip('复制日志'));
    await tester.pumpAndSettle();
    expect(copied, 'mrp: Game\n\nARM fault');

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('清空日志'));
    await tester.pumpAndSettle();
    expect(find.text('没有错误日志'), findsOneWidget);
  });

  testWidgets('shares a log from the list', (tester) async {
    final shared = <ErrorLogPackage>[];
    await tester.pumpWidget(
      app(
        ErrorLogPage(
          errorLog: _MemoryErrorLog(),
          sharer: (package) async => shared.add(package),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.byIcon(Icons.share));
      while (shared.isEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
    });
    expect(shared.single.name, 'skyengine-engine-20261224-103005.zip');
  });

  testWidgets('the notice outlives the page and then disappears', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => Scaffold(
                    body: Builder(
                      builder: (context) => TextButton(
                        onPressed: () {
                          showErrorLogSaved(context, 'saved');
                          Navigator.of(context).pop();
                        },
                        child: const Text('crash'),
                      ),
                    ),
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('crash'));
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
    expect(find.text('saved'), findsOneWidget);
    expect(find.text('查看'), findsOneWidget);

    await tester.pump(const Duration(seconds: 9));
    await tester.pumpAndSettle();
    expect(find.text('saved'), findsNothing);
  });
}
