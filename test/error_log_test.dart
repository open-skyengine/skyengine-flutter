import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skyengine/platform/android_exit_info.dart';
import 'package:skyengine/services/error_log.dart';

void main() {
  late Directory root;
  late Directory directory;
  AndroidExitInfo? exitInfo;
  late List<int> queriedAfter;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('skyengine_error_log_test_');
    directory = Directory('${root.path}${Platform.pathSeparator}error_logs');
    exitInfo = null;
    queriedAfter = [];
  });

  tearDown(() => root.delete(recursive: true));

  /// Every instance stands for one launch of the app.
  ErrorLog launch() => ErrorLog(
    directoryProvider: () async => directory,
    exitInfoProvider: (after) async {
      queriedAfter.add(after);
      final info = exitInfo;
      return info != null && info.timestamp > after ? info : null;
    },
    environmentProvider: () async => {'app': '1.0.0 (1)'},
  );

  const run = {'mrp': '测试应用', 'resolution': '240x320'};

  test('records an error together with the running MRP', () async {
    final log = launch();
    await log.beginRun(run);
    final saving = log.record(
      ErrorLogKind.engine,
      'ARM fault: bad address',
      detail: 'registers',
    );
    // The page ends the run without waiting for the log.
    log.endRun();
    await saving;

    final entry = (await launch().entries()).single;
    expect(entry.kind, ErrorLogKind.engine);
    expect(entry.mrp, '测试应用');
    expect(entry.content, contains('app: 1.0.0 (1)'));
    expect(entry.content, contains('resolution: 240x320'));
    expect(entry.content, contains('ARM fault: bad address'));
    expect(entry.content, contains('registers'));
  });

  test('includes recent debug output and uncaught errors', () async {
    final print = debugPrint;
    final onFlutterError = FlutterError.onError;
    final onPlatformError = PlatformDispatcher.instance.onError;
    debugPrint = (_, {wrapWidth}) {};
    FlutterError.onError = (_) {};
    try {
      final log = launch()..install();
      debugPrint('loading game');
      for (var i = 0; i < 3; i++) {
        FlutterError.onError!(FlutterErrorDetails(exception: 'broken widget'));
      }
      await log.record(ErrorLogKind.start, 'init failed');

      // Uncaught errors are saved in the background.
      var entries = await log.entries();
      while (entries.length < 2) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
        entries = await log.entries();
      }
      expect(entries, hasLength(2));
      expect(
        entries.singleWhere((it) => it.kind == ErrorLogKind.app).content,
        contains('broken widget'),
      );
      expect(
        entries.singleWhere((it) => it.kind == ErrorLogKind.start).content,
        contains('loading game'),
      );
    } finally {
      debugPrint = print;
      FlutterError.onError = onFlutterError;
      PlatformDispatcher.instance.onError = onPlatformError;
    }
  });

  test('reports a process that died while an MRP was running', () async {
    await launch().beginRun(run);

    final entry = await launch().recoverPreviousRun();
    expect(entry?.kind, ErrorLogKind.process);
    expect(entry?.mrp, '测试应用');
    expect(await launch().recoverPreviousRun(), isNull);
  });

  test('ignores a process that ended normally or in the background', () async {
    final ended = launch();
    await ended.beginRun(run);
    ended.endRun();
    expect(await launch().recoverPreviousRun(), isNull);

    final background = launch();
    await background.beginRun(run);
    background.suspendRun();
    expect(await launch().recoverPreviousRun(), isNull);

    final resumed = launch();
    await resumed.beginRun(run);
    resumed
      ..suspendRun()
      ..resumeRun();
    expect(await launch().recoverPreviousRun(), isNotNull);
  });

  test('starting an MRP does not hide the previous crash', () async {
    await launch().beginRun(run);

    final next = launch();
    await next.beginRun({'mrp': 'other'});
    expect((await next.recoverPreviousRun())?.mrp, '测试应用');
  });

  test('reports each crash known to Android once', () async {
    exitInfo = AndroidExitInfo(
      reason: 4,
      timestamp: 1700000000000,
      description: 'crash',
      trace: utf8.encode('java.lang.IllegalStateException'),
    );
    final entry = await launch().recoverPreviousRun();
    expect(entry?.time, DateTime.fromMillisecondsSinceEpoch(1700000000000));
    expect(entry?.content, contains('CRASH (status 0): crash'));
    expect(entry?.content, contains('IllegalStateException'));

    expect(await launch().recoverPreviousRun(), isNull);
    expect(queriedAfter, [0, 1700000000000]);
  });

  test('reports a killed process only when an MRP was running', () async {
    exitInfo = const AndroidExitInfo(reason: 3, timestamp: 1);
    expect(await launch().recoverPreviousRun(), isNull);

    await launch().beginRun(run);
    exitInfo = const AndroidExitInfo(reason: 3, timestamp: 2);
    final entry = await launch().recoverPreviousRun();
    expect(entry?.content, contains('LOW_MEMORY'));

    await launch().beginRun(run);
    exitInfo = const AndroidExitInfo(reason: 10, timestamp: 3);
    expect(await launch().recoverPreviousRun(), isNull);
  });

  test('keeps the MRPs that the running MRP started or read', () async {
    final log = launch();
    await log.beginRun({...run, 'path': '/games/main.mrp'});
    log.updateRelatedMrps([
      '/games/main.mrp',
      '/games/sub/child.mrp',
      '/games/data.mrp',
      '/games/sub/child.mrp',
    ]);
    final saving = log.record(ErrorLogKind.engine, 'ARM fault');
    log.endRun();
    await saving;

    final entry = (await launch().entries()).single;
    expect(entry.mrpPath, '/games/main.mrp');
    expect(entry.relatedMrpPaths, ['/games/sub/child.mrp', '/games/data.mrp']);
  });

  test('a crash report has the MRPs of the crashed run', () async {
    final log = launch();
    await log.beginRun({...run, 'path': '/games/main.mrp'});
    log
      ..updateRelatedMrps(['/games/main.mrp', '/games/sub/child.mrp'])
      ..suspendRun()
      ..resumeRun();

    final entry = await launch().recoverPreviousRun();
    expect(entry?.kind, ErrorLogKind.process);
    expect(entry?.relatedMrpPaths, ['/games/sub/child.mrp']);
  });

  test(
    'MRPs opened while the app is in the background are not marked',
    () async {
      final log = launch();
      await log.beginRun({...run, 'path': '/games/main.mrp'});
      log
        ..suspendRun()
        ..updateRelatedMrps(['/games/sub/child.mrp']);
      expect(await launch().recoverPreviousRun(), isNull);

      log.resumeRun();
      expect((await launch().recoverPreviousRun())?.relatedMrpPaths, [
        '/games/sub/child.mrp',
      ]);
    },
  );

  test('keeps the newest logs within the size of an issue', () async {
    await directory.create();
    for (var i = 1; i <= 25; i++) {
      await File('${directory.path}${Platform.pathSeparator}$i-engine.log')
          .writeAsString('old $i');
    }
    final log = launch();
    await log.record(ErrorLogKind.engine, 'new', detail: 'x' * 200000);

    final entries = await log.entries();
    expect(entries, hasLength(20));
    expect(entries.first.content, contains('new'));
    expect(entries.first.content.length, lessThan(65536));
    expect(entries.last.content, 'old 7');

    await log.clear();
    expect(await log.entries(), isEmpty);
  });

  test('an unusable directory does not break the app', () async {
    await File(directory.path).writeAsString('');
    final log = launch();
    await log.beginRun(run);
    expect(await log.record(ErrorLogKind.engine, 'error'), isNull);
    log.endRun();
  });

  test('an ANR trace is reduced to the relevant threads', () {
    expect(
      summarizeAnrTrace(
        '----- pid 1 at now -----\nCmd line: app\n\n'
        '"main" prio=5\n  at a\n\n"Binder:1" prio=5\n  at b\n\n'
        '"skyengine-runti" prio=5\n  at c\n',
      ),
      '"main" prio=5\n  at a\n\n"skyengine-runti" prio=5\n  at c\n',
    );
    expect(summarizeAnrTrace('no threads'), 'no threads');
  });
}
