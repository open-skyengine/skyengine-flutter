import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skyengine/services/error_log.dart';
import 'package:skyengine/services/error_log_share.dart';

void main() {
  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('skyengine_share_test_');
  });

  tearDown(() => root.delete(recursive: true));

  ErrorLogEntry entry(String path) => ErrorLogEntry(
    file: File('1-engine.log'),
    time: DateTime(2026, 12, 24, 9, 8, 7),
    kind: ErrorLogKind.engine,
    content: 'mrp: 测试\npath: $path\n\nMR fault\n\npath: /etc/passwd\n',
  );

  test('packs the log together with the MRP', () async {
    final mrp = File('${root.path}${Platform.pathSeparator}测试.mrp');
    await mrp.writeAsBytes([1, 2, 3]);
    final package = await ErrorLogPackage.create(entry(mrp.path));

    expect(package.includesMrp, isTrue);
    expect(package.name, 'skyengine-测试-20261224-090807.zip');
    final archive = ZipDecoder().decodeBytes(package.bytes);
    expect(archive.map((it) => it.name), ['error.log', '测试.mrp']);
    expect(archive.findFile('测试.mrp')!.content, [1, 2, 3]);
    expect(
      utf8.decode(archive.findFile('error.log')!.content),
      contains('MR fault'),
    );
  });

  test('packs the MRPs that the running MRP started or read', () async {
    final sep = Platform.pathSeparator;
    final main = File('${root.path}${sep}main.mrp');
    final child = File('${root.path}${sep}sub${sep}child.mrp');
    final data = File('${root.path}${sep}data.mrp');
    await child.create(recursive: true);
    await main.writeAsBytes([1]);
    await child.writeAsBytes([2]);
    await data.writeAsBytes([3]);
    final related = [child.path, '${root.path}${sep}gone.mrp', data.path];
    final log = ErrorLogEntry(
      file: File('1-engine.log'),
      time: DateTime(2026, 12, 24, 9, 8, 7),
      kind: ErrorLogKind.engine,
      content:
          'mrp: 测试\npath: ${main.path}\nrelated: ${related.join(' | ')}\n\n',
    );

    final package = await ErrorLogPackage.create(log);

    expect(package.includesMrp, isTrue);
    expect(package.missingMrps, ['${root.path}${sep}gone.mrp']);
    expect(package.name, 'skyengine-main-20261224-090807.zip');
    final archive = ZipDecoder().decodeBytes(package.bytes);
    expect(archive.map((it) => it.name), [
      'error.log',
      'main.mrp',
      'child.mrp',
      'data.mrp',
    ]);
    expect(archive.findFile('child.mrp')!.content, [2]);
  });

  test('gives same-named MRPs different names in the zip', () async {
    final sep = Platform.pathSeparator;
    final a = File('${root.path}${sep}a${sep}game.mrp');
    final b = File('${root.path}${sep}b${sep}game.mrp');
    await a.create(recursive: true);
    await b.create(recursive: true);
    await a.writeAsBytes([1]);
    await b.writeAsBytes([2]);
    final log = ErrorLogEntry(
      file: File('1-engine.log'),
      time: DateTime(2026),
      kind: ErrorLogKind.engine,
      content: 'path: ${a.path}\nrelated: ${b.path}\n\n',
    );

    final package = await ErrorLogPackage.create(log);

    expect(package.name, 'skyengine-game-20260101-000000.zip');
    final archive = ZipDecoder().decodeBytes(package.bytes);
    expect(archive.map((it) => it.name), [
      'error.log',
      'game.mrp',
      'game (2).mrp',
    ]);
    expect(archive.findFile('game (2).mrp')!.content, [2]);
  });

  test('packs only the log when the MRP was deleted', () async {
    final package = await ErrorLogPackage.create(
      entry('${root.path}${Platform.pathSeparator}gone.mrp'),
    );
    expect(package.includesMrp, isFalse);
    expect(ZipDecoder().decodeBytes(package.bytes), hasLength(1));
  });

  test('only reads the MRP path from the header', () {
    const content = 'kind: app\n\nerror\npath: /etc/passwd\n';
    final log = ErrorLogEntry(
      file: File('1-app.log'),
      time: DateTime(2026),
      kind: ErrorLogKind.app,
      content: content,
    );
    expect(log.mrpPath, isNull);
  });
}
