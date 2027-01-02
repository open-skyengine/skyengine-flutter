import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skyengine/services/engine_library.dart';
import 'package:skyengine/services/engine_update.dart';
import 'package:skyengine/widgets/engine_update_dialog.dart';

void main() {
  const update = EngineUpdate(
    version: 'v0.2.0',
    versionCode: 60,
    urls: [],
    size: 2936013,
    sha256: '',
  );

  Future<Future<bool?>> open(
    WidgetTester tester,
    EngineInstaller install,
  ) async {
    late Future<bool?> result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => result = showDialog<bool>(
              context: context,
              builder: (_) =>
                  EngineUpdateDialog(update: update, install: install),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return result;
  }

  testWidgets('shows progress and closes when the engine is installed', (
    tester,
  ) async {
    final installing = Completer<void>();
    late ValueChanged<double> report;
    final result = await open(tester, (_, {onProgress, cancelToken}) {
      report = onProgress!;
      return installing.future;
    });

    expect(find.text('发现新内核 v0.2.0'), findsOneWidget);
    expect(find.text('是否下载并更新内核？（2.8 MB）'), findsOneWidget);

    await tester.tap(find.text('更新'));
    await tester.pump();
    report(0.42);
    await tester.pump();
    expect(find.text('正在下载 42%'), findsOneWidget);
    expect(find.text('稍后'), findsNothing);
    expect(find.text('取消'), findsOneWidget);

    installing.complete();
    await tester.pumpAndSettle();
    expect(find.byType(EngineUpdateDialog), findsNothing);
    expect(await result, isTrue);
  });

  testWidgets('allows cancelling while downloading', (tester) async {
    final installing = Completer<void>();
    EngineDownloadCancelToken? capturedToken;
    final result = await open(tester, (_, {onProgress, cancelToken}) {
      capturedToken = cancelToken;
      return installing.future;
    });

    await tester.tap(find.text('更新'));
    await tester.pump();
    expect(find.text('取消'), findsOneWidget);

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    expect(capturedToken?.isCancelled, isTrue);
    expect(find.byType(EngineUpdateDialog), findsNothing);
    expect(await result, isFalse);
  });

  testWidgets('offers a retry after a failure', (tester) async {
    var attempts = 0;
    final result = await open(tester, (_, {onProgress, cancelToken}) async {
      attempts += 1;
      if (attempts == 1) throw StateError('offline');
    });

    await tester.tap(find.text('更新'));
    await tester.pumpAndSettle();
    expect(find.text('更新失败'), findsOneWidget);

    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(attempts, 2);
    expect(await result, isTrue);
  });
}
