import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter_test/flutter_test.dart';
import 'package:skyengine/services/engine_library.dart';
import 'package:skyengine/services/engine_update.dart';

void main() {
  late Directory root;
  late Directory directory;
  late HttpServer server;
  late List<String> requests;
  late List<String> probed;
  late Map<String, List<int>> responses;
  final engine = List.generate(5000, (index) => index % 251);

  setUp(() async {
    root = await Directory.systemTemp.createTemp('skyengine_engine_test_');
    directory = Directory('${root.path}${Platform.pathSeparator}engine');
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    requests = [];
    probed = [];
    responses = {'/engine': engine};
    server.listen((request) async {
      requests.add(request.uri.path);
      final body = responses[request.uri.path];
      if (body == null) {
        request.response.statusCode = HttpStatus.notFound;
      } else {
        request.response.add(body);
      }
      await request.response.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
    await root.delete(recursive: true);
  });

  EngineLibrary library({int bundled = 50, void Function(String)? probe}) =>
      EngineLibrary(
        directoryProvider: () async => directory,
        probe: probe ?? probed.add,
        bundledVersionCode: bundled,
      );

  EngineUpdate update({
    int build = 60,
    List<String> paths = const ['/engine'],
  }) => EngineUpdate(
    version: 'v0.2.0',
    versionCode: build,
    urls: [
      for (final path in paths)
        Uri.parse('http://127.0.0.1:${server.port}$path'),
    ],
    size: engine.length,
    sha256: crypto.sha256.convert(engine).toString(),
  );

  List<String> fileNames() => directory.existsSync()
      ? (directory.listSync().map((e) => e.uri.pathSegments.last).toList()
          ..sort())
      : [];

  test('uses the packaged engine when nothing was downloaded', () async {
    final engines = library();
    await engines.ensureLoaded();

    expect(engines.installed, isNull);
    expect(engines.versionCode, 50);
  });

  test('installs an engine and keeps it after a restart', () async {
    final engines = library();
    var notified = 0;
    engines.addListener(() => notified += 1);
    final progress = <double>[];
    await engines.install(update(), onProgress: progress.add);

    expect(await File(engines.installed!.path).readAsBytes(), engine);
    expect(probed, [engines.installed!.path]);
    expect(progress.last, 1);
    expect(notified, 1);

    final restarted = library();
    await restarted.ensureLoaded();
    expect(restarted.installed!.path, engines.installed!.path);
    expect(restarted.version, 'v0.2.0');
    expect(restarted.versionCode, 60);
  });

  test('a newer engine replaces the previous download', () async {
    final engines = library();
    await engines.install(update());
    await engines.install(update(build: 61));

    expect(engines.versionCode, 61);
    expect(fileNames(), hasLength(2));
  });

  test('tries the next source after an error or a corrupt download', () async {
    responses['/corrupt'] = List.filled(engine.length, 0);
    final engines = library();
    await engines.install(update(paths: ['/missing', '/corrupt', '/engine']));

    expect(requests, ['/missing', '/corrupt', '/engine']);
    expect(engines.versionCode, 60);
  });

  test('keeps the current engine when a download is corrupt', () async {
    responses['/corrupt'] = List.filled(engine.length, 0);
    final engines = library();
    await engines.install(update());
    await expectLater(
      engines.install(update(build: 61, paths: ['/corrupt'])),
      throwsStateError,
    );

    expect(engines.versionCode, 60);
    expect((await library().reload()).versionCode, 60);
  });

  test('does not activate an engine that cannot be loaded', () async {
    final engines = library(
      probe: (_) => throw ArgumentError('missing symbol'),
    );
    await expectLater(engines.install(update()), throwsArgumentError);

    expect(engines.installed, isNull);
    expect((await library().reload()).installed, isNull);
    expect(fileNames(), isEmpty);
  });

  test('drops a download that was modified on disk', () async {
    final engines = library();
    await engines.install(update());
    await File(engines.installed!.path).writeAsBytes([1, 2, 3]);

    expect((await library().reload()).installed, isNull);
    expect(fileNames(), isEmpty);
  });

  test('drops a download once the app packages a newer engine', () async {
    await library().install(update());

    expect((await library(bundled: 60).reload()).installed, isNull);
    expect(fileNames(), isEmpty);
  });

  test('restores the packaged engine', () async {
    final engines = library();
    await engines.install(update());
    await engines.restoreBundled();

    expect(engines.installed, isNull);
    expect((await library().reload()).installed, isNull);
    expect(fileNames(), isEmpty);
  });

  test('cancels an in-flight download without trying fallback mirrors', () async {
    final cancelToken = EngineDownloadCancelToken();
    final slowServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final slowRequests = <String>[];
    slowServer.listen((request) async {
      slowRequests.add(request.uri.path);
      request.response.bufferOutput = false;
      request.response.add(engine.sublist(0, 100));
      await request.response.flush();
      // Keep the response open until cancelled.
      await Future<void>.delayed(const Duration(seconds: 5));
      try {
        await request.response.close();
      } catch (_) {}
    });

    try {
      final engines = library();
      final slowUpdate = EngineUpdate(
        version: 'v0.2.0',
        versionCode: 60,
        urls: [
          Uri.parse('http://127.0.0.1:${slowServer.port}/slow'),
          Uri.parse('http://127.0.0.1:${server.port}/engine'),
        ],
        size: engine.length,
        sha256: crypto.sha256.convert(engine).toString(),
      );

      await expectLater(
        engines.install(
          slowUpdate,
          cancelToken: cancelToken,
          onProgress: (_) => cancelToken.cancel(),
        ),
        throwsA(isA<EngineDownloadCancelledException>()),
      );

      expect(slowRequests, ['/slow']);
      expect(requests, isEmpty);
      expect(engines.installed, isNull);
      expect(fileNames(), isEmpty);
    } finally {
      await slowServer.close(force: true);
    }
  });
}

extension on EngineLibrary {
  Future<EngineLibrary> reload() async {
    await ensureLoaded();
    return this;
  }
}
