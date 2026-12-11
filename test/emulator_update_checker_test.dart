import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:skyengine/services/app_store_api.dart';
import 'package:skyengine/services/emulator_update_checker.dart';
import 'package:skyengine/services/github_app_update.dart';

void main() {
  test('returns unsupported without invoking platform providers', () async {
    var versionRead = false;
    final checker = EmulatorUpdateChecker(
      platformSupported: () => false,
      versionCodeProvider: () async {
        versionRead = true;
        return 1;
      },
      architectureProvider: () => kEmulatorArchitectureArm64,
      updateProvider:
          ({
            required installedVersionCode,
            required architecture,
            required channel,
          }) async {
            return null;
          },
      cleanup: ({
        required destinationDir,
        required installedVersionCode,
      }) async {},
    );

    final result = await checker.check(channel: AppUpdateChannel.stable);

    expect(result.status, EmulatorUpdateCheckStatus.unsupported);
    expect(versionRead, isFalse);
  });

  test('checks the current version and architecture', () async {
    final workDir = Directory('work');
    Directory? cleanedDirectory;
    int? cleanedVersionCode;
    int? requestedVersionCode;
    String? requestedArchitecture;
    const latest = GitHubAppUpdate(
      versionCode: 42,
      version: '1.2.3',
      changelog: '',
      urls: [],
      size: 1,
      sha256: '',
    );
    final checker = EmulatorUpdateChecker(
      platformSupported: () => true,
      versionCodeProvider: () async => 41,
      architectureProvider: () => kEmulatorArchitectureArm64,
      updateProvider:
          ({
            required installedVersionCode,
            required architecture,
            required channel,
          }) async {
            requestedVersionCode = installedVersionCode;
            requestedArchitecture = architecture;
            return latest;
          },
      cleanup:
          ({required destinationDir, required installedVersionCode}) async {
            cleanedDirectory = destinationDir;
            cleanedVersionCode = installedVersionCode;
          },
    );

    final result = await checker.check(
      channel: AppUpdateChannel.preview,
      workingDirectory: workDir,
    );

    expect(result.status, EmulatorUpdateCheckStatus.updateAvailable);
    expect(result.latest, same(latest));
    expect(requestedVersionCode, 41);
    expect(requestedArchitecture, kEmulatorArchitectureArm64);
    expect(cleanedVersionCode, 41);
    expect(cleanedDirectory!.path, 'work${Platform.pathSeparator}updates');
  });

  test('cleanup failure does not prevent an update check', () async {
    Object? cleanupError;
    var updateChecked = false;
    final checker = EmulatorUpdateChecker(
      platformSupported: () => true,
      versionCodeProvider: () async => 41,
      architectureProvider: () => kEmulatorArchitectureArm,
      updateProvider:
          ({
            required installedVersionCode,
            required architecture,
            required channel,
          }) async {
            updateChecked = true;
            return null;
          },
      cleanup: ({required destinationDir, required installedVersionCode}) {
        throw StateError('cleanup failed');
      },
      onCleanupError: (error, stackTrace) => cleanupError = error,
    );

    final result = await checker.check(
      channel: AppUpdateChannel.preview,
      workingDirectory: Directory('work'),
    );

    expect(result.status, EmulatorUpdateCheckStatus.upToDate);
    expect(updateChecked, isTrue);
    expect(cleanupError, isA<StateError>());
  });
}
