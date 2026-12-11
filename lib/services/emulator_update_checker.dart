import 'dart:developer' as developer;
import 'dart:io';

import '../platform/android_app_update.dart';
import 'app_store_api.dart';
import 'github_app_update.dart';

typedef EmulatorVersionCodeProvider = Future<int?> Function();
typedef EmulatorArchitectureProvider = String Function();
typedef EmulatorPlatformSupportProvider = bool Function();
typedef EmulatorUpdateProvider = Future<GitHubAppUpdate?> Function({
  required int installedVersionCode,
  required String architecture,
  required AppUpdateChannel channel,
});
typedef EmulatorUpdateCleanup = Future<void> Function({
  required Directory destinationDir,
  required int installedVersionCode,
});
typedef EmulatorUpdateCleanupErrorHandler = void Function(
  Object error,
  StackTrace stackTrace,
);

enum EmulatorUpdateCheckStatus { unsupported, upToDate, updateAvailable }

class EmulatorUpdateCheckResult {
  final EmulatorUpdateCheckStatus status;
  final GitHubAppUpdate? latest;

  const EmulatorUpdateCheckResult._(this.status, {this.latest});

  const EmulatorUpdateCheckResult.unsupported()
    : this._(EmulatorUpdateCheckStatus.unsupported);

  const EmulatorUpdateCheckResult.upToDate()
    : this._(EmulatorUpdateCheckStatus.upToDate);

  const EmulatorUpdateCheckResult.updateAvailable(GitHubAppUpdate latest)
    : this._(EmulatorUpdateCheckStatus.updateAvailable, latest: latest);
}

class EmulatorUpdateChecker {
  final EmulatorPlatformSupportProvider _platformSupported;
  final EmulatorVersionCodeProvider _versionCodeProvider;
  final EmulatorArchitectureProvider _architectureProvider;
  final EmulatorUpdateProvider _updateProvider;
  final EmulatorUpdateCleanup _cleanup;
  final EmulatorUpdateCleanupErrorHandler? _onCleanupError;

  const EmulatorUpdateChecker({
    required this._platformSupported,
    required this._versionCodeProvider,
    required this._architectureProvider,
    required this._updateProvider,
    required this._cleanup,
    this._onCleanupError,
  });

  factory EmulatorUpdateChecker.android({
    required EmulatorUpdateCleanup cleanup,
    required AndroidAppUpdate androidAppUpdate,
  }) {
    return EmulatorUpdateChecker(
      platformSupported: () => Platform.isAndroid,
      versionCodeProvider: androidAppUpdate.getVersionCode,
      architectureProvider: currentEmulatorArchitecture,
      updateProvider: const GitHubAppUpdateClient().check,
      cleanup: cleanup,
      onCleanupError: (error, stackTrace) {
        developer.log(
          'Failed to clean installed update packages',
          name: 'skyengine.update',
          error: error,
          stackTrace: stackTrace,
        );
      },
    );
  }

  Future<EmulatorUpdateCheckResult> check({
    required AppUpdateChannel channel,
    Directory? workingDirectory,
  }) async {
    if (!_platformSupported()) {
      return const EmulatorUpdateCheckResult.unsupported();
    }

    final versionCode = await _versionCodeProvider();
    if (versionCode == null) {
      throw StateError('Could not read the installed Android version code');
    }
    if (workingDirectory != null) {
      final updatesDir = Directory(
        '${workingDirectory.path}${Platform.pathSeparator}updates',
      );
      try {
        await _cleanup(
          destinationDir: updatesDir,
          installedVersionCode: versionCode,
        );
      } catch (error, stackTrace) {
        _onCleanupError?.call(error, stackTrace);
      }
    }

    final latest = await _updateProvider(
      installedVersionCode: versionCode,
      architecture: _architectureProvider(),
      channel: channel,
    );
    if (latest == null) {
      return const EmulatorUpdateCheckResult.upToDate();
    }
    return EmulatorUpdateCheckResult.updateAvailable(latest);
  }
}
