import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

import '../platform/android_exit_info.dart';
import 'engine_library.dart';

/// Kept below the 65536 characters that a GitHub issue accepts.
const _maxDetailLength = 32 * 1024;
const _maxRecentLogLength = 16 * 1024;
const _maxRecentLines = 200;
const _maxEntries = 20;
const _maxAppErrorsPerRun = 5;

/// Never part of a file name on Windows and rarely on other systems.
const _relatedSeparator = ' | ';

const _runFileName = 'running.json';
const _lastExitFileName = 'last_exit';

enum ErrorLogKind {
  /// The engine stopped because of an error in the MRP or in the engine.
  engine,

  /// The engine refused to start the MRP.
  start,

  /// The MRP exited right after it was started, without an error.
  earlyExit,

  /// The screen kept showing nothing but a single color.
  blankScreen,

  /// The whole app crashed, stopped responding or was killed.
  process,

  /// An uncaught error in the Flutter code.
  app,
}

class ErrorLogEntry {
  final File file;
  final DateTime time;
  final ErrorLogKind kind;
  final String content;

  const ErrorLogEntry({
    required this.file,
    required this.time,
    required this.kind,
    required this.content,
  });

  /// The MRP that was running, or null when there was none.
  String? get mrp => _field('mrp');

  String? get mrpPath => _field('path');

  /// Other MRPs that the MRP started or read files from.
  List<String> get relatedMrpPaths =>
      _field('related')?.split(_relatedSeparator) ?? const [];

  String? _field(String name) => RegExp(
    '^$name: (.+)\$',
    multiLine: true,
  ).firstMatch(content.split('\n\n').first)?.group(1);
}

/// Keeps error reports on the device. Nothing is uploaded; users copy a report
/// into an issue themselves.
class ErrorLog {
  final Future<Directory> Function() _directoryProvider;
  final Future<AndroidExitInfo?> Function(int after) _exitInfoProvider;
  final Future<Map<String, String>> Function() _environmentProvider;

  ErrorLog({
    this._directoryProvider = _defaultDirectory,
    this._exitInfoProvider = AndroidExitInfo.latest,
    this._environmentProvider = _defaultEnvironment,
  });

  static final ErrorLog instance = ErrorLog();

  final Queue<String> _recentLines = Queue();
  final Set<String> _appErrors = {};
  Future<ErrorLogEntry?>? _recovery;
  Map<String, String>? _run;
  File? _runFile;
  bool _runMarked = false;

  /// Starts collecting uncaught errors and the lines printed by [debugPrint].
  void install() {
    final print = debugPrint;
    debugPrint = (message, {wrapWidth}) {
      if (message != null) _remember(message);
      print(message, wrapWidth: wrapWidth);
    };

    final onFlutterError = FlutterError.onError;
    FlutterError.onError = (details) {
      onFlutterError?.call(details);
      if (!details.silent) {
        _recordAppError(details.exceptionAsString(), details.stack);
      }
    };
    final onPlatformError = PlatformDispatcher.instance.onError;
    PlatformDispatcher.instance.onError = (error, stackTrace) {
      _recordAppError('$error', stackTrace);
      return onPlatformError?.call(error, stackTrace) ?? false;
    };
  }

  void _remember(String message) {
    final time = DateTime.now().toIso8601String().substring(11, 23);
    _recentLines.add('$time $message');
    if (_recentLines.length > _maxRecentLines) _recentLines.removeFirst();
  }

  /// A broken widget fails on every frame, so repeated errors are dropped.
  void _recordAppError(String message, StackTrace? stackTrace) {
    if (_appErrors.length >= _maxAppErrorsPerRun || !_appErrors.add(message)) {
      return;
    }
    unawaited(record(ErrorLogKind.app, message, detail: '${stackTrace ?? ''}'));
  }

  /// Marks an MRP described by [run] as running in the foreground. When the
  /// mark is still there on the next launch, the process died with it.
  Future<void> beginRun(Map<String, String> run) async {
    // The mark of the previous process must be read before it is replaced.
    await recoverPreviousRun();
    _run = run;
    try {
      final directory = await _directoryProvider();
      await directory.create(recursive: true);
      _runFile = _fileIn(directory, _runFileName);
    } catch (error) {
      debugPrint('Failed to prepare the error log directory: $error');
    }
    if (identical(_run, run)) resumeRun();
  }

  /// Written synchronously because the engine may crash right after this call.
  void resumeRun() {
    final run = _run;
    if (run == null) return;
    final file = _runFile;
    if (file == null) return;
    try {
      file.writeAsStringSync(jsonEncode(run), flush: true);
      _runMarked = true;
    } on FileSystemException catch (error) {
      debugPrint('Failed to mark the running MRP: $error');
    }
  }

  /// The system may kill the app in the background at any time, which is not an
  /// error.
  void suspendRun() {
    _runMarked = false;
    try {
      final file = _runFile;
      if (file != null && file.existsSync()) file.deleteSync();
    } on FileSystemException catch (error) {
      debugPrint('Failed to unmark the running MRP: $error');
    }
  }

  void endRun() {
    suspendRun();
    _run = null;
  }

  /// Records the MRPs that the running MRP has run or read, given by
  /// [packages]. They are marked right away, so that a report about a crash
  /// that follows still has them.
  void updateRelatedMrps(List<String> packages) {
    final run = _run;
    if (run == null) return;
    final path = run['path'];
    final seen = {if (path != null) _comparablePath(path)};
    final related = [
      for (final package in packages)
        if (seen.add(_comparablePath(package))) package,
    ].join(_relatedSeparator);
    if (related == (run['related'] ?? '')) return;
    run['related'] = related;
    if (_runMarked) resumeRun();
  }

  static String _comparablePath(String path) {
    final normalized = path.replaceAll('\\', '/');
    return Platform.isWindows ? normalized.toLowerCase() : normalized;
  }

  /// Reports how the previous process ended, or null when that was normal.
  Future<ErrorLogEntry?> recoverPreviousRun() => _recovery ??= _recover();

  Future<ErrorLogEntry?> _recover() async {
    try {
      final directory = await _directoryProvider();
      final run = await _takeRun(_fileIn(directory, _runFileName));
      final lastExit = _fileIn(directory, _lastExitFileName);
      final after = await lastExit.exists()
          ? int.tryParse(await lastExit.readAsString()) ?? 0
          : 0;
      final exit = await _exitInfoProvider(after);
      if (exit != null) {
        await directory.create(recursive: true);
        await lastExit.writeAsString('${exit.timestamp}');
      }
      if (exit == null
          ? run == null
          : !(exit.isCrash || run != null && !exit.isExpected)) {
        return null;
      }
      return await _write(
        ErrorLogKind.process,
        exit == null
            ? 'The app was terminated while an MRP was running'
            : '${exit.reasonName} (status ${exit.status}): ${exit.description}',
        time: exit == null
            ? DateTime.now()
            : DateTime.fromMillisecondsSinceEpoch(exit.timestamp),
        run: run,
        detail: exit?.readableTrace,
      );
    } catch (error, stackTrace) {
      debugPrintStack(stackTrace: stackTrace);
      debugPrint('Failed to check how the previous run ended: $error');
      return null;
    }
  }

  Future<Map<String, String>?> _takeRun(File file) async {
    if (!await file.exists()) return null;
    var run = <String, String>{};
    try {
      final data = jsonDecode(await file.readAsString()) as Map;
      run = data.cast<String, String>();
    } on FormatException catch (error) {
      debugPrint('Ignoring invalid run information: $error');
    }
    await file.delete();
    return run;
  }

  Future<ErrorLogEntry?> record(
    ErrorLogKind kind,
    String message, {
    String? detail,
  }) async {
    final recentLines = _recentLines.join('\n');
    try {
      return await _write(
        kind,
        message,
        time: DateTime.now(),
        run: _run,
        detail: detail,
        recentLines: recentLines,
      );
    } catch (error) {
      debugPrint('Failed to save the error log: $error');
      return null;
    }
  }

  Future<ErrorLogEntry> _write(
    ErrorLogKind kind,
    String message, {
    required DateTime time,
    Map<String, String>? run,
    String? detail,
    String recentLines = '',
  }) async {
    final directory = await _directoryProvider();
    await directory.create(recursive: true);
    final fields = {
      'time': time.toIso8601String(),
      'kind': kind.name,
      ...await _environmentProvider(),
      ...?run,
    };
    final content = StringBuffer()
      ..writeAll(fields.entries.map((e) => '${e.key}: ${e.value}\n'))
      ..write('\n$message\n');
    if (detail != null && detail.isNotEmpty) {
      content.write('\n${_head(detail.trimRight(), _maxDetailLength)}\n');
    }
    if (recentLines.isNotEmpty) {
      content.write(
        '\n--- log ---\n${_tail(recentLines, _maxRecentLogLength)}\n',
      );
    }
    final file = _fileIn(
      directory,
      '${time.millisecondsSinceEpoch}-${kind.name}.log',
    );
    await file.writeAsString('$content', flush: true);
    for (final entry in (await entries()).skip(_maxEntries)) {
      await entry.file.delete();
    }
    return ErrorLogEntry(
      file: file,
      time: time,
      kind: kind,
      content: '$content',
    );
  }

  /// All reports, newest first.
  Future<List<ErrorLogEntry>> entries() async {
    final directory = await _directoryProvider();
    if (!await directory.exists()) return [];
    final entries = <ErrorLogEntry>[];
    await for (final file in directory.list()) {
      final match = RegExp(r'^(\d+)-(\w+)\.log$')
          .firstMatch(file.uri.pathSegments.last);
      final kind = ErrorLogKind.values.asNameMap()[match?.group(2)];
      if (file is! File || match == null || kind == null) continue;
      entries.add(
        ErrorLogEntry(
          file: file,
          time: DateTime.fromMillisecondsSinceEpoch(int.parse(match.group(1)!)),
          kind: kind,
          content: await file.readAsString(),
        ),
      );
    }
    return entries..sort((a, b) => b.time.compareTo(a.time));
  }

  Future<void> clear() async {
    for (final entry in await entries()) {
      await entry.file.delete();
    }
  }

  static String _head(String text, int length) =>
      text.length <= length ? text : '${text.substring(0, length)}\n...';

  static String _tail(String text, int length) => text.length <= length
      ? text
      : '...\n${text.substring(text.length - length)}';

  static File _fileIn(Directory directory, String name) =>
      File('${directory.path}${Platform.pathSeparator}$name');

  static Future<Directory> _defaultDirectory() async {
    final support = await getApplicationSupportDirectory();
    return Directory('${support.path}${Platform.pathSeparator}error_logs');
  }

  static Future<Map<String, String>> _defaultEnvironment() async {
    final package = await PackageInfo.fromPlatform();
    final engine = EngineLibrary.instance;
    await engine.ensureLoaded();
    return {
      'app': '${package.version} (${package.buildNumber})',
      'engine':
          '${engine.version} (${engine.versionCode}, '
          '${engine.installed == null ? 'bundled' : 'downloaded'})',
      'system':
          await AndroidExitInfo.deviceInfo() ??
          '${Platform.operatingSystem} ${Platform.operatingSystemVersion}',
      'abi': '${Abi.current()}',
    };
  }
}
