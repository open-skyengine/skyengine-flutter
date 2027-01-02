import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';

import 'local_mrp_files.dart';

class BrowsableFolder {
  const BrowsableFolder({
    required this.id,
    required this.name,
    this.treeId,
  });

  /// Filesystem path on desktop, or document ID / URI on Android SAF.
  final String id;

  /// Human-readable folder name.
  final String name;

  /// Android SAF tree URI when browsing inside a granted document tree.
  final String? treeId;
}

class BrowsableEntry {
  const BrowsableEntry({
    required this.id,
    required this.name,
    required this.isDirectory,
    this.treeId,
    this.size,
    this.modifiedAt,
    this.metadata,
  });

  final String id;
  final String name;
  final bool isDirectory;
  final String? treeId;
  final int? size;
  final DateTime? modifiedAt;
  final MrpMetadata? metadata;

  String get displayName {
    final headerName = metadata?.name.trim() ?? '';
    if (headerName.isNotEmpty) {
      return headerName;
    }
    return isDirectory ? name : fileNameWithoutExtension(name);
  }

  BrowsableFolder toFolder() {
    return BrowsableFolder(id: id, name: name, treeId: treeId);
  }
}

abstract class LocalFolderBrowser {
  Future<BrowsableFolder?> pickRootFolder();

  Future<List<BrowsableEntry>> listEntries(BrowsableFolder folder);

  Future<String> copyMrpToDirectory(
    BrowsableEntry entry,
    Directory destinationDir,
  );
}

LocalFolderBrowser createDefaultLocalFolderBrowser() {
  if (Platform.isAndroid) {
    return AndroidSafFolderBrowser();
  }
  return IoLocalFolderBrowser();
}

typedef DirectoryPathPicker = Future<String?> Function();

class IoLocalFolderBrowser implements LocalFolderBrowser {
  IoLocalFolderBrowser({DirectoryPathPicker? directoryPathPicker})
    : _directoryPathPicker = directoryPathPicker ?? _defaultPickDirectoryPath;

  final DirectoryPathPicker _directoryPathPicker;

  static Future<String?> _defaultPickDirectoryPath() async {
    final uri = await FilePicker.pickDirectory(
      windowsOptions: const WindowsOptions(lockParentWindow: true),
    );
    if (uri == null) {
      return null;
    }
    return uri.isScheme('file') ? uri.toFilePath() : uri.path;
  }

  @override
  Future<BrowsableFolder?> pickRootFolder() async {
    final selectedPath = await _directoryPathPicker();
    if (selectedPath == null || selectedPath.trim().isEmpty) {
      return null;
    }
    final normalized = Directory(selectedPath).absolute.path;
    return BrowsableFolder(
      id: normalized,
      name: _folderDisplayName(normalized),
    );
  }

  @override
  Future<List<BrowsableEntry>> listEntries(BrowsableFolder folder) async {
    final dir = Directory(folder.id);
    if (!await dir.exists()) {
      return const [];
    }

    final entries = <BrowsableEntry>[];
    await for (final entity in dir.list(followLinks: false)) {
      final name = _baseName(entity.path);
      if (name.isEmpty || name.startsWith('.')) {
        continue;
      }

      if (entity is Directory) {
        DateTime? modifiedAt;
        try {
          modifiedAt = (await entity.stat()).modified;
        } catch (_) {}
        entries.add(
          BrowsableEntry(
            id: entity.absolute.path,
            name: name,
            isDirectory: true,
            modifiedAt: modifiedAt,
          ),
        );
      } else if (entity is File && name.toLowerCase().endsWith('.mrp')) {
        int? size;
        DateTime? modifiedAt;
        try {
          final stat = await entity.stat();
          size = stat.size;
          modifiedAt = stat.modified;
        } catch (_) {}
        final metadata = await _readMrpMetadataAsync(entity);
        entries.add(
          BrowsableEntry(
            id: entity.absolute.path,
            name: name,
            isDirectory: false,
            size: size,
            modifiedAt: modifiedAt,
            metadata: metadata,
          ),
        );
      }
    }

    entries.sort(_compareBrowsableEntries);
    return entries;
  }

  @override
  Future<String> copyMrpToDirectory(
    BrowsableEntry entry,
    Directory destinationDir,
  ) async {
    if (!await destinationDir.exists()) {
      await destinationDir.create(recursive: true);
    }
    final source = File(entry.id);
    final destPath = _targetCopyPath(destinationDir, entry.name);
    if (source.absolute.path == File(destPath).absolute.path) {
      return File(destPath).absolute.path;
    }
    await source.copy(destPath);
    return File(destPath).absolute.path;
  }

  Future<MrpMetadata> _readMrpMetadataAsync(File file) async {
    RandomAccessFile? raf;
    try {
      raf = await file.open();
      final bytes = await raf.read(208);
      return parseMrpMetadataBytes(bytes);
    } catch (_) {
      return const MrpMetadata();
    } finally {
      await raf?.close();
    }
  }
}

class AndroidSafFolderBrowser implements LocalFolderBrowser {
  AndroidSafFolderBrowser({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(_channelName);

  static const _channelName = 'skyengine/folder_browser';

  final MethodChannel _channel;

  @override
  Future<BrowsableFolder?> pickRootFolder() async {
    final result = await _channel.invokeMapMethod<String, dynamic>(
      'pickFolder',
    );
    if (result == null) {
      return null;
    }
    final id = result['id'] as String?;
    final treeId = result['treeId'] as String?;
    final name = result['name'] as String?;
    if (id == null || id.isEmpty || treeId == null || treeId.isEmpty) {
      return null;
    }
    return BrowsableFolder(
      id: id,
      treeId: treeId,
      name: (name == null || name.trim().isEmpty) ? id : name.trim(),
    );
  }

  @override
  Future<List<BrowsableEntry>> listEntries(BrowsableFolder folder) async {
    final treeId = folder.treeId;
    if (treeId == null || treeId.isEmpty) {
      return const [];
    }
    final rawList = await _channel.invokeListMethod<dynamic>('listEntries', {
      'treeId': treeId,
      'documentId': folder.id,
    });
    if (rawList == null) {
      return const [];
    }

    final entries = <BrowsableEntry>[];
    for (final raw in rawList) {
      if (raw is! Map) {
        continue;
      }
      final id = raw['id'] as String?;
      final name = raw['name'] as String?;
      final isDirectory = raw['isDirectory'] as bool? ?? false;
      if (id == null || id.isEmpty || name == null || name.isEmpty) {
        continue;
      }
      if (!isDirectory && !name.toLowerCase().endsWith('.mrp')) {
        continue;
      }
      final sizeValue = raw['size'];
      final size = sizeValue is num && sizeValue >= 0 ? sizeValue.toInt() : null;
      final modifiedValue = raw['modifiedAt'];
      final modifiedAt = modifiedValue is num && modifiedValue > 0
          ? DateTime.fromMillisecondsSinceEpoch(modifiedValue.toInt())
          : null;
      final headerBytes = raw['headerBytes'];
      final metadata = isDirectory
          ? null
          : headerBytes is Uint8List
          ? parseMrpMetadataBytes(headerBytes)
          : const MrpMetadata();
      entries.add(
        BrowsableEntry(
          id: id,
          name: name,
          isDirectory: isDirectory,
          treeId: treeId,
          size: size,
          modifiedAt: modifiedAt,
          metadata: metadata,
        ),
      );
    }

    entries.sort(_compareBrowsableEntries);
    return entries;
  }

  @override
  Future<String> copyMrpToDirectory(
    BrowsableEntry entry,
    Directory destinationDir,
  ) async {
    final treeId = entry.treeId;
    if (treeId == null || treeId.isEmpty) {
      throw StateError('Missing treeId for Android SAF entry');
    }
    if (!await destinationDir.exists()) {
      await destinationDir.create(recursive: true);
    }
    final destPath = _targetCopyPath(destinationDir, entry.name);
    final copiedPath = await _channel.invokeMethod<String>('copyToFile', {
      'treeId': treeId,
      'documentId': entry.id,
      'destinationPath': destPath,
    });
    if (copiedPath == null || copiedPath.isEmpty) {
      throw FileSystemException('Failed to copy MRP file', destPath);
    }
    return File(copiedPath).absolute.path;
  }
}

int _compareBrowsableEntries(BrowsableEntry a, BrowsableEntry b) {
  if (a.isDirectory != b.isDirectory) {
    return a.isDirectory ? -1 : 1;
  }
  return a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase());
}

String _baseName(String path) {
  final trimmed = path.endsWith(Platform.pathSeparator) && path.length > 1
      ? path.substring(0, path.length - 1)
      : path;
  final sepIndex = trimmed.lastIndexOf(Platform.pathSeparator);
  return sepIndex == -1 ? trimmed : trimmed.substring(sepIndex + 1);
}

String _folderDisplayName(String path) {
  final name = _baseName(path);
  return name.isEmpty ? path : name;
}

String _targetCopyPath(Directory destinationDir, String fileName) {
  final sanitized = fileName.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
  final safeName = sanitized.isEmpty ? 'imported.mrp' : sanitized;
  return '${destinationDir.path}${Platform.pathSeparator}$safeName';
}
