import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:skyengine/services/github_app_update.dart';

void main() {
  late HttpServer server;
  late GitHubAppUpdateClient client;
  late String origin;
  late List<String> requests;
  final digest = List.filled(64, 'a').join();

  Map<String, Object> manifest(String tag, int build) => {
    'tag': tag,
    'version': '1.2.3',
    'versionCode': build,
    'assets': {
      'universal': {'size': 100, 'sha256': digest},
      'arm64-v8a': {'size': 60, 'sha256': digest},
    },
  };

  setUp(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    origin = 'http://127.0.0.1:${server.port}';
    client = GitHubAppUpdateClient(
      releaseUrl: '$origin/releases',
      mirrors: ['$origin/first', '$origin/second'],
    );
    requests = [];
  });

  tearDown(() async => server.close(force: true));

  test('stable reads the release asset and uses the APK for the device ABI', () async {
    server.listen((request) async {
      requests.add(request.uri.path);
      request.response.write(jsonEncode(manifest('v1.2.3', 10)));
      await request.response.close();
    });

    final update = await client.check(
      channel: AppUpdateChannel.stable,
      installedVersionCode: 9,
      architecture: 'arm64-v8a',
    );

    expect(requests, ['/releases/latest/download/update.json']);
    expect(update!.versionCode, 10);
    expect(update.size, 60);
    expect(update.sha256, digest);
    expect(update.urls.map((url) => url.toString()), [
      '$origin/releases/download/v1.2.3/skyengine-v1.2.3-arm64-v8a.apk?build=10',
      '$origin/first/$origin/releases/download/v1.2.3/skyengine-v1.2.3-arm64-v8a.apk?build=10',
      '$origin/second/$origin/releases/download/v1.2.3/skyengine-v1.2.3-arm64-v8a.apk?build=10',
    ]);
  });

  test('preview falls back after an HTTP error and an invalid mirror response', () async {
    server.listen((request) async {
      final path = request.uri.path;
      requests.add(path);
      if (path.startsWith('/first/')) {
        request.response.write(jsonEncode(manifest('v1.2.3', 500)));
      } else if (path.startsWith('/second/')) {
        request.response.write(jsonEncode(manifest('continuous', 15)));
      } else {
        request.response.statusCode = HttpStatus.tooManyRequests;
      }
      await request.response.close();
    });

    final update = await client.check(
      channel: AppUpdateChannel.preview,
      installedVersionCode: 14,
      architecture: 'armeabi-v7a',
    );

    const manifestPath = '/releases/download/continuous/update.json';
    expect(requests, [
      manifestPath,
      '/first/$origin$manifestPath',
      '/second/$origin$manifestPath',
    ]);
    expect(update!.size, 100);
    expect(
      update.urls.first.toString(),
      '$origin/releases/download/continuous/skyengine-continuous.apk?build=15',
    );
  });

  test(
    'an older stable release never offers a downgrade from preview',
    () async {
      server.listen((request) async {
        request.response.write(jsonEncode(manifest('v1.2.3', 10)));
        await request.response.close();
      });

      expect(
        await client.check(
          channel: AppUpdateChannel.stable,
          installedVersionCode: 11,
          architecture: 'arm64-v8a',
        ),
        isNull,
      );
    },
  );
}
