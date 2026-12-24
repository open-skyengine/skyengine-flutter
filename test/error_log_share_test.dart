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
