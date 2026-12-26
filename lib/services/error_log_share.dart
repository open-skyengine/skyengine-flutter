import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../platform/android_file_share.dart';
import 'error_log.dart';

typedef ErrorLogSharer = Future<void> Function(ErrorLogPackage package);

/// A zip with an error log and the MRPs that it is about.
class ErrorLogPackage {
  final String name;
  final Uint8List bytes;

  /// False when the MRP has been deleted since, or when none was running.
  final bool includesMrp;

  /// MRPs from the log that have been deleted since.
  final List<String> missingMrps;

  const ErrorLogPackage({
    required this.name,
    required this.bytes,
    required this.includesMrp,
    this.missingMrps = const [],
  });

  static Future<ErrorLogPackage> create(ErrorLogEntry entry) async {
    final archive = Archive()
      ..addFile(ArchiveFile.bytes('error.log', utf8.encode(entry.content)));
    final mrpPath = entry.mrpPath;
    final missingMrps = <String>[];
    var includesMrp = false;
    var name = entry.kind.name;
    // MRPs start each other and read each other's files, so the one that
    // failed is often not the one that the user started.
    for (final path in [?mrpPath, ...entry.relatedMrpPaths]) {
      final mrp = File(path);
      if (!await mrp.exists()) {
        missingMrps.add(path);
        continue;
      }
      final fileName = _uniqueName(archive, mrp.uri.pathSegments.last);
      archive.addFile(ArchiveFile.bytes(fileName, await mrp.readAsBytes()));
      if (path == mrpPath) {
        includesMrp = true;
        name = fileName.replaceFirst(
          RegExp(r'\.mrp$', caseSensitive: false),
          '',
        );
      }
    }
    final time = '${entry.time}'
        .split('.')
        .first
        .replaceAll(RegExp('[-:]'), '')
        .replaceAll(' ', '-');
    return ErrorLogPackage(
      name: 'skyengine-$name-$time.zip',
      bytes: await compute(_encode, archive),
      includesMrp: includesMrp,
      missingMrps: missingMrps,
    );
  }

  /// MRPs from different directories may have the same name.
  static String _uniqueName(Archive archive, String fileName) {
    final dot = fileName.lastIndexOf('.');
    final stem = dot > 0 ? fileName.substring(0, dot) : fileName;
    final extension = dot > 0 ? fileName.substring(dot) : '';
    var name = fileName;
    for (var i = 2; archive.findFile(name) != null; i++) {
      name = '$stem ($i)$extension';
    }
    return name;
  }

  static Uint8List _encode(Archive archive) =>
      ZipEncoder().encodeBytes(archive);
}

/// Opens the share sheet on Android. Desktop systems have none that can be
/// relied on, so the user chooses where to save the file.
Future<void> shareErrorLogPackage(ErrorLogPackage package) async {
  if (!Platform.isAndroid) {
    await FilePicker.saveFile(
      fileName: package.name,
      bytes: package.bytes,
      mimeType: 'application/zip',
    );
    return;
  }
  final cache = await getTemporaryDirectory();
  final directory = Directory('${cache.path}/shared_logs');
  // The receiving app may still be reading a file after the share sheet is
  // closed, so old files are only removed by the next share.
  if (await directory.exists()) await directory.delete(recursive: true);
  await directory.create(recursive: true);
  final file = File('${directory.path}/${package.name}');
  await file.writeAsBytes(package.bytes, flush: true);
  await AndroidFileShare.share(file.path, 'application/zip');
}
