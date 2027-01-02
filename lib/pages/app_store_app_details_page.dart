import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../l10n/l10n.dart';
import '../models/mrp_resolution.dart';
import '../services/app_store_api.dart';
import '../widgets/app_store_app_tile.dart';

typedef RunMrpCallback = void Function(String path, {String? resolution});
typedef DownloadedMrpCallback =
    Future<void> Function(String path, {String? iconPath});

class AppStoreAppDetailsPage extends StatefulWidget {
  const AppStoreAppDetailsPage({
    super.key,
    required this.app,
    required this.client,
    required this.mrpDir,
    required this.onRunMrp,
    required this.onDownloaded,
    this.initialResolution,
  });

  final AppStoreApp app;
  final AppStoreClient client;
  final String? mrpDir;
  final RunMrpCallback onRunMrp;
  final DownloadedMrpCallback onDownloaded;
  final String? initialResolution;

  @override
  State<AppStoreAppDetailsPage> createState() => _AppStoreAppDetailsPageState();
}

class _AppStoreAppDetailsPageState extends State<AppStoreAppDetailsPage> {
  List<AppStoreVersion> _versions = const [];
  String? _selectedResolution;
  String? _error;
  bool _loading = true;
  bool _downloading = false;
  bool _checkingDownloaded = false;
  double? _downloadProgress;
  File? _downloadedFile;
  int _downloadCheckGeneration = 0;

  @override
  void initState() {
    super.initState();
    _selectedResolution = widget.initialResolution;
    unawaited(_loadVersions());
  }

  Future<void> _loadVersions() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await widget.client.fetchVersions(
        appId: widget.app.appId,
        pageSize: 20,
        resolution: widget.initialResolution,
      );
      if (!mounted) {
        return;
      }
      final resolutions = _packageResolutions(result.items);
      setState(() {
        _versions = result.items;
        if (_selectedResolution == null && resolutions.isNotEmpty) {
          _selectedResolution = resolutions.first;
        }
      });
      await _refreshDownloadedFile();
    } catch (error) {
      if (mounted) {
        setState(() => _error = error.toString());
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _refreshDownloadedFile() async {
    final generation = ++_downloadCheckGeneration;
    final directory = widget.mrpDir;
    final resolution = _selectedResolution ?? kDefaultMrpResolution.label;
    final version = _versionForResolution(_versions, resolution);
    if (directory == null || version == null) {
      if (mounted) {
        setState(() {
          _downloadedFile = null;
          _checkingDownloaded = false;
        });
      }
      return;
    }

    setState(() {
      _downloadedFile = null;
      _checkingDownloaded = true;
    });
    File? downloadedFile;
    try {
      downloadedFile = await widget.client.findDownloadedVersion(
        app: widget.app,
        version: version,
        destinationDir: Directory(directory),
        resolution: resolution,
      );
    } catch (_) {
      // A failed cache lookup should still leave downloading available.
    }
    if (!mounted || generation != _downloadCheckGeneration) {
      return;
    }
    setState(() {
      _downloadedFile = downloadedFile;
      _checkingDownloaded = false;
    });
  }

  Future<void> _runOrDownload() async {
    final downloadedFile = _downloadedFile;
    final resolution = _selectedResolution ?? kDefaultMrpResolution.label;
    if (downloadedFile != null && downloadedFile.existsSync()) {
      final directory = widget.mrpDir;
      if (directory != null &&
          widget.app.iconUrl != null &&
          widget.app.iconUrl!.trim().isNotEmpty) {
        unawaited(_cacheAndUpdateIcon(downloadedFile.path, directory));
      }
      widget.onRunMrp(downloadedFile.path, resolution: resolution);
      return;
    }
    if (downloadedFile != null && mounted) {
      setState(() => _downloadedFile = null);
    }
    await _downloadAndRun();
  }

  Future<String?> _cacheAppIcon(String directory) async {
    try {
      final cached = await widget.client.downloadAppIcon(
        iconUrl: widget.app.iconUrl,
        destinationDir: Directory(
          '$directory${Platform.pathSeparator}.icon_cache',
        ),
      );
      return cached?.path;
    } catch (_) {
      return null;
    }
  }

  Future<void> _cacheAndUpdateIcon(String mrpPath, String directory) async {
    final iconPath = await _cacheAppIcon(directory);
    if (iconPath != null) {
      await widget.onDownloaded(mrpPath, iconPath: iconPath);
    }
  }

  Future<void> _downloadAndRun() async {
    final directory = widget.mrpDir;
    if (directory == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.mrpDirectoryNotReady)),
      );
      return;
    }
    if (_downloading) {
      return;
    }

    final resolution = _selectedResolution ?? kDefaultMrpResolution.label;
    setState(() {
      _downloading = true;
      _downloadProgress = null;
    });
    var lastShownPercent = -1;
    try {
      final downloaded = await widget.client.downloadLatestVersion(
        app: widget.app,
        destinationDir: Directory(directory),
        resolution: resolution,
        onProgress: (downloadedBytes, totalBytes) {
          if (!mounted || totalBytes <= 0) {
            return;
          }
          final value = (downloadedBytes / totalBytes).clamp(0.0, 1.0);
          final percent = (value * 100).floor();
          if (percent != lastShownPercent) {
            lastShownPercent = percent;
            setState(() => _downloadProgress = value);
          }
        },
      );
      final cachedIconPath = await _cacheAppIcon(directory);
      await widget.onDownloaded(downloaded.file.path, iconPath: cachedIconPath);
      if (!mounted) {
        return;
      }
      setState(() => _downloadedFile = downloaded.file);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            downloaded.alreadyDownloaded
                ? context.l10n.downloadedOpening
                : context.l10n.downloadCompleteOpening,
          ),
        ),
      );
      widget.onRunMrp(downloaded.file.path, resolution: resolution);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(context.l10n.downloadFailed)));
      }
    } finally {
      if (mounted) {
        setState(() {
          _downloading = false;
          _downloadProgress = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final l10n = context.l10n;
    final isDownloaded = _downloadedFile != null;
    final displayName = app.name.isEmpty ? app.internalName : app.name;
    return Scaffold(
      appBar: AppBar(title: Text(displayName)),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppStoreAppIcon(app: app, client: widget.client, size: 72),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        displayName,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 4),
                      Text(app.manufacturer?.name ?? l10n.unknownManufacturer),
                      const SizedBox(height: 8),
                      Text(_typeLabel(app.type, l10n)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          _detailRow(l10n.appId, '${app.appId}'),
          if (app.createdAt != null)
            _detailRow(l10n.releaseDate, _formatDateTime(app.createdAt!)),
          if (app.description.trim().isNotEmpty)
            _detailRow(l10n.appIntroduction, app.description.trim()),
          const SizedBox(height: 20),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
            child: Text(
              l10n.versionAndResolution,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          _buildVersionSection(),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: FilledButton.icon(
              onPressed:
                  _loading ||
                      _versions.isEmpty ||
                      _downloading ||
                      _checkingDownloaded
                  ? null
                  : _runOrDownload,
              icon: _downloading
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(isDownloaded ? Icons.play_arrow : Icons.download),
              label: Text(
                _downloading
                    ? _downloadLabel()
                    : isDownloaded
                    ? l10n.run
                    : l10n.downloadAndRun,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVersionSection() {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 32),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Column(
          children: [
            Text(context.l10n.versionLoadFailed),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _loadVersions,
              icon: const Icon(Icons.refresh),
              label: Text(context.l10n.retry),
            ),
          ],
        ),
      );
    }
    if (_versions.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
        child: Text(context.l10n.noVersionsAvailable),
      );
    }

    final latest = _versions.first;
    final resolutions = _packageResolutions(_versions);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.l10n.latestVersion(
              latest.version.isEmpty
                  ? latest.versionCode.toString()
                  : latest.version,
            ),
          ),
          if (latest.publishedAt != null) ...[
            const SizedBox(height: 4),
            Text(
              context.l10n.publishedAt(_formatDateTime(latest.publishedAt!)),
            ),
          ],
          if (latest.changelog.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(latest.changelog.trim()),
          ],
          if (resolutions.isNotEmpty) ...[
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final resolution in resolutions)
                  ChoiceChip(
                    label: Text(resolution),
                    selected: _selectedResolution == resolution,
                    onSelected: (selected) {
                      if (!selected || _selectedResolution == resolution) {
                        return;
                      }
                      setState(() => _selectedResolution = resolution);
                      unawaited(_refreshDownloadedFile());
                    },
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.labelMedium),
          const SizedBox(height: 3),
          Text(value),
        ],
      ),
    );
  }

  String _downloadLabel() {
    final progress = _downloadProgress;
    return progress == null
        ? context.l10n.downloading
        : context.l10n.downloadingProgress((progress * 100).floor());
  }
}

AppStoreVersion? _versionForResolution(
  List<AppStoreVersion> versions,
  String resolution,
) {
  final normalizedResolution = resolution.trim().toLowerCase();
  for (final version in versions) {
    if (version.packages.any(
      (package) =>
          package.resolution?.trim().toLowerCase() == normalizedResolution,
    )) {
      return version;
    }
  }
  return versions.isEmpty ? null : versions.first;
}

List<String> _packageResolutions(List<AppStoreVersion> versions) {
  final values = <String>{};
  for (final version in versions) {
    for (final package in version.packages) {
      final resolution = package.resolution?.trim();
      if (resolution != null && resolution.isNotEmpty) {
        values.add(resolution);
      }
    }
  }
  return values.toList();
}

String _typeLabel(String type, AppLocalizations l10n) {
  return switch (type) {
    'game' => l10n.game,
    'software' => l10n.software,
    _ => l10n.app,
  };
}

String _formatDateTime(DateTime value) {
  final local = value.toLocal();
  String twoDigits(int part) => part.toString().padLeft(2, '0');
  return '${local.year}-${twoDigits(local.month)}-${twoDigits(local.day)} '
      '${twoDigits(local.hour)}:${twoDigits(local.minute)}';
}
