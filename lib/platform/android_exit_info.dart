import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import '../services/tombstone.dart';

/// How a previous process of this app ended, from `ApplicationExitInfo` on
/// Android 11 and later. Older versions only report uncaught Java exceptions.
class AndroidExitInfo {
  static const MethodChannel _channel = MethodChannel('skyengine/diagnostics');

  static const _crash = 4;
  static const _crashNative = 5;
  static const _anr = 6;

  static const _reasonNames = {
    1: 'EXIT_SELF',
    2: 'SIGNALED',
    3: 'LOW_MEMORY',
    _crash: 'CRASH',
    _crashNative: 'CRASH_NATIVE',
    _anr: 'ANR',
    7: 'INITIALIZATION_FAILURE',
    8: 'PERMISSION_CHANGE',
    9: 'EXCESSIVE_RESOURCE_USAGE',
    10: 'USER_REQUESTED',
    11: 'USER_STOPPED',
    12: 'DEPENDENCY_DIED',
    13: 'OTHER',
    14: 'FREEZER',
    15: 'PACKAGE_STATE_CHANGE',
    16: 'PACKAGE_UPDATED',
  };

  final int reason;
  final int status;
  final int timestamp;
  final String description;
  final Uint8List? trace;

  const AndroidExitInfo({
    required this.reason,
    this.status = 0,
    required this.timestamp,
    this.description = '',
    this.trace,
  });

  String get reasonName => _reasonNames[reason] ?? 'UNKNOWN';

  /// Always an error, no matter what the app was doing.
  bool get isCrash => const {_crash, _crashNative, _anr}.contains(reason);

  /// Caused by the user or by an update.
  bool get isExpected => const {8, 10, 11, 15, 16}.contains(reason);

  String? get readableTrace {
    final trace = this.trace;
    if (trace == null || trace.isEmpty) return null;
    return switch (reason) {
      _crashNative => describeTombstone(trace),
      _anr => summarizeAnrTrace(utf8.decode(trace, allowMalformed: true)),
      _ => utf8.decode(trace, allowMalformed: true),
    };
  }

  /// Returns the last exit that happened later than [after], in milliseconds
  /// since the epoch.
  static Future<AndroidExitInfo?> latest(int after) async {
    if (!Platform.isAndroid) return null;
    final info = await _channel.invokeMapMethod<String, Object?>(
      'getLastExit',
      after,
    );
    if (info == null) return null;
    return AndroidExitInfo(
      reason: info['reason'] as int,
      status: info['status'] as int,
      timestamp: info['timestamp'] as int,
      description: info['description'] as String? ?? '',
      trace: info['trace'] as Uint8List?,
    );
  }

  static Future<String?> deviceInfo() async {
    if (!Platform.isAndroid) return null;
    return _channel.invokeMethod<String>('getDeviceInfo');
  }
}

/// An ANR trace lists every thread of the process. Only the main thread and the
/// engine threads tell why the app stopped responding.
String summarizeAnrTrace(String trace) {
  final threads = trace
      .split('\n\n')
      .where(
        (block) => RegExp(
          r'^"(main|1\.ui|skyengine)',
          multiLine: true,
        ).hasMatch(block),
      );
  return threads.isEmpty ? trace : threads.join('\n\n');
}
