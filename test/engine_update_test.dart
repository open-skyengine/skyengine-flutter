import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter_test/flutter_test.dart';
import 'package:skyengine/services/engine_update.dart';
import 'package:skyengine/services/github_app_update.dart';
import 'package:skyengine/skyengine/bundled_engine.dart';

void main() {
  late HttpServer server;
  late String origin;
  late EngineUpdateClient client;
  late List<String> requests;
  late Map<String, Object> responses;
  final digest = List.filled(64, 'a').join();

  String manifest({
    String tag = 'v0.2.0',
    int build = 60,
    int apiVersion = kEngineApiVersion,
  }) => jsonEncode({
    'tag': tag,
    'version': tag,
    'versionCode': build,
    'apiVersion': apiVersion,
    'assets': {
      'android-arm64-v8a': {
        'name': 'libskyengine-android-arm64-v8a.so',
        'size': 100,
        'sha256': digest,
      },
    },
  });

  String release(String manifest) => jsonEncode({
    'assets': [
      {'name': 'LICENSE', 'digest': 'sha256:$digest'},
      {
        'name': 'engine.json',
        'digest': 'sha256:${crypto.sha256.convert(utf8.encode(manifest))}',
      },
    ],
  });

  setUp(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    origin = 'http://127.0.0.1:${server.port}';
    client = EngineUpdateClient(
      releaseUrl: '$origin/releases',
      apiUrl: '$origin/api',
      mirrors: ['$origin/first', '$origin/second'],
    );
    requests = [];
    responses = {};
    server.listen((request) async {
      requests.add(request.uri.path);
      final body = responses[request.uri.path];
      if (body == null) {
        request.response.statusCode = HttpStatus.notFound;
      } else {
        request.response.write(body);
      }
      await request.response.close();
    });
  });

  tearDown(() async => server.close(force: true));

  Future<EngineUpdate?> check({
    AppUpdateChannel channel = AppUpdateChannel.stable,
    int installed = 50,
  }) => client.check(
    channel: channel,
    installedVersionCode: installed,
    platform: 'android-arm64-v8a',
  );

  test('stable reads the manifest from the latest release', () async {
    responses['/releases/latest/download/engine.json'] = manifest();

    final update = await check();

    expect(requests, ['/releases/latest/download/engine.json']);
    expect(update!.version, 'v0.2.0');
    expect(update.versionCode, 60);
    expect(update.size, 100);
    expect(update.sha256, digest);
    const asset =
        'releases/download/v0.2.0/libskyengine-android-arm64-v8a.so?build=60';
    expect(update.urls.map((url) => url.toString()), [
      '$origin/$asset',
      '$origin/first/$origin/$asset',
      '$origin/second/$origin/$asset',
    ]);
  });

  test('preview reads the manifest from the continuous release', () async {
    responses['/releases/download/continuous/engine.json'] = manifest(
      tag: 'continuous',
    );

    final update = await check(channel: AppUpdateChannel.preview);

    expect(update!.urls.first.path, contains('/download/continuous/'));
  });

  test('does not offer the installed or an older engine', () async {
    responses['/releases/latest/download/engine.json'] = manifest();

    expect(await check(installed: 60), isNull);
    expect(await check(installed: 61), isNull);
  });

  test('does not offer an engine with another API version', () async {
    responses['/releases/latest/download/engine.json'] = manifest(
      apiVersion: kEngineApiVersion + 1,
    );

    expect(await check(), isNull);
  });

  test('uses a mirror only when GitHub vouches for its manifest', () async {
    const path = '/releases/latest/download/engine.json';
    responses['/api/latest'] = release(manifest());
    responses['/first/$origin$path'] = manifest(build: 999);
    responses['/second/$origin$path'] = manifest();

    final update = await check();

    expect(update!.versionCode, 60);
    expect(requests, [
      path,
      '/api/latest',
      '/first/$origin$path',
      '/second/$origin$path',
    ]);
  });

  test('ignores mirrors when GitHub is unreachable', () async {
    const path = '/releases/latest/download/engine.json';
    responses['/first/$origin$path'] = manifest();

    await expectLater(check(), throwsA(anything));
    expect(requests, [path, '/api/latest']);
  });

  test('the packaged engine version matches the submodule', () {
    final result = Process.runSync('git', ['rev-parse', 'HEAD'],
        workingDirectory: 'skyengine');

    expect((result.stdout as String).trim(), kBundledEngineCommit);
  });
}
