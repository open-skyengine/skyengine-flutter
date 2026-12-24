import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../platform/android_file_share.dart';
import 'error_log.dart';

typedef ErrorLogSharer = Future<void> Function(ErrorLogPackage package);

/// A zip with an error log and the MRP that it is about.
class ErrorLogPackage {
  final String name;
  final Uint8List bytes;

  /// False when the MRP has been deleted since, or when none was running.
  final bool includesMrp;

  const ErrorLogPackage({
    required this.name,
    required this.bytes,
    required this.includesMrp,
  });

  static Future<ErrorLogPackage> create(ErrorLogEntry entry) async {
    final archive = Archive()
      ..addFile(ArchiveFile.bytes('error.log', utf8.encode(entry.content)));
    final mrpPath = entry.mrpPath;
    final mrp = mrpPath == null ? null : File(mrpPath);
    final includesMrp = mrp != null && await mrp.exists();
    var name = entry.kind.name;
    if (includesMrp) {
      final fileName = mrp.uri.pathSegments.last;
      name = fileName.replaceFirst(RegExp(r'\.mrp$', caseSensitive: false), '');
      archive.addFile(ArchiveFile.bytes(fileName, await mrp.readAsBytes()));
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
    );
  }

  static Uint8List _encode(Archive archive) => ZipEncoder().encodeBytes(archive);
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
