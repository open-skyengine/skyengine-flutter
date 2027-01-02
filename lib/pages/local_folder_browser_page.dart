import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../services/local_folder_browser.dart';
import '../services/local_mrp_files.dart';

class LocalFolderBrowserPage extends StatefulWidget {
  const LocalFolderBrowserPage({
    super.key,
    required this.browser,
    required this.mrpDir,
    required this.onImported,
    required this.onRunMrp,
    this.existingFileNames = const {},
    this.initialFolder,
  });

  final LocalFolderBrowser browser;
  final String mrpDir;
  final Future<void> Function(String path) onImported;
  final void Function(String path, {String? resolution}) onRunMrp;
  final Set<String> existingFileNames;
  final BrowsableFolder? initialFolder;

  @override
  State<LocalFolderBrowserPage> createState() => _LocalFolderBrowserPageState();
}

class _LocalFolderBrowserPageState extends State<LocalFolderBrowserPage> {
  final TextEditingController _filterController = TextEditingController();
  final List<BrowsableFolder> _folderStack = [];
  List<BrowsableEntry> _entries = const [];
  late Set<String> _importedNames;
  final Set<String> _selectedIds = {};
  bool _multiSelect = false;
  bool _loading = false;
  bool _importing = false;
  String? _error;
  String _filterQuery = '';

  BrowsableFolder? get _currentFolder =>
      _folderStack.isEmpty ? null : _folderStack.last;

  @override
  void initState() {
    super.initState();
    _importedNames = widget.existingFileNames
        .map((name) => name.toLowerCase())
        .toSet();
    if (widget.initialFolder != null) {
      _folderStack.add(widget.initialFolder!);
      unawaited(_loadCurrentFolder());
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _folderStack.isEmpty) {
          unawaited(_pickRootFolder());
        }
      });
    }
  }

  @override
  void dispose() {
    _filterController.dispose();
    super.dispose();
  }

  Future<void> _pickRootFolder() async {
    try {
      final folder = await widget.browser.pickRootFolder();
      if (!mounted || folder == null) {
        return;
      }
      setState(() {
        _folderStack
          ..clear()
          ..add(folder);
        _multiSelect = false;
        _selectedIds.clear();
        _filterController.clear();
        _filterQuery = '';
      });
      await _loadCurrentFolder();
    } catch (error) {
      if (mounted) {
        setState(() => _error = error.toString());
      }
    }
  }

  Future<void> _loadCurrentFolder() async {
    final folder = _currentFolder;
    if (folder == null) {
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final entries = await widget.browser.listEntries(folder);
      if (!mounted) {
        return;
      }
      setState(() {
        _entries = entries;
        _loading = false;
        _selectedIds.removeWhere(
          (id) => !entries.any((entry) => !entry.isDirectory && entry.id == id),
        );
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error.toString();
          _loading = false;
        });
      }
    }
  }

  void _openSubfolder(BrowsableEntry entry) {
    setState(() {
      _folderStack.add(entry.toFolder());
      _multiSelect = false;
      _selectedIds.clear();
      _filterController.clear();
      _filterQuery = '';
    });
    unawaited(_loadCurrentFolder());
  }

  void _navigateToBreadcrumb(int index) {
    if (index < 0 || index >= _folderStack.length - 1) {
      return;
    }
    setState(() {
      _folderStack.removeRange(index + 1, _folderStack.length);
      _multiSelect = false;
      _selectedIds.clear();
      _filterController.clear();
      _filterQuery = '';
    });
    unawaited(_loadCurrentFolder());
  }

  List<BrowsableEntry> get _filteredEntries {
    final query = _filterQuery.trim().toLowerCase();
    if (query.isEmpty) {
      return _entries;
    }
    return _entries.where((entry) {
      if (entry.name.toLowerCase().contains(query)) {
        return true;
      }
      if (entry.displayName.toLowerCase().contains(query)) {
        return true;
      }
      final metadata = entry.metadata;
      if (metadata == null) {
        return false;
      }
      return metadata.vendor.toLowerCase().contains(query) ||
          metadata.description.toLowerCase().contains(query) ||
          metadata.fileHeaderName.toLowerCase().contains(query);
    }).toList();
  }

  List<BrowsableEntry> get _visibleMrpEntries =>
      _filteredEntries.where((entry) => !entry.isDirectory).toList();

  Future<String?> _importEntry(BrowsableEntry entry) async {
    final destPath = await widget.browser.copyMrpToDirectory(
      entry,
      Directory(widget.mrpDir),
    );
    await widget.onImported(destPath);
    if (mounted) {
      setState(() {
        _importedNames.add(entry.name.toLowerCase());
      });
    }
    return destPath;
  }

  Future<void> _importSelectedEntries() async {
    final selected = _entries
        .where((entry) => !entry.isDirectory && _selectedIds.contains(entry.id))
        .toList();
    if (selected.isEmpty || _importing) {
      return;
    }
    setState(() => _importing = true);
    var importedCount = 0;
    try {
      for (final entry in selected) {
        await _importEntry(entry);
        importedCount++;
      }
      if (!mounted) {
        return;
      }
      setState(() {
        _multiSelect = false;
        _selectedIds.clear();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.importedMrpCount(importedCount))),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.importFailed)),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _importing = false);
      }
    }
  }

  Future<void> _showPreviewDialog(BrowsableEntry entry) async {
    final metadata = entry.metadata ?? const MrpMetadata();
    final l10n = context.l10n;
    final resolutionLabel =
        metadata.screenWidth != null &&
            metadata.screenHeight != null &&
            metadata.screenWidth! > 0 &&
            metadata.screenHeight! > 0
        ? '${metadata.screenWidth}x${metadata.screenHeight}'
        : null;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        var busy = false;
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            Future<void> handleImport({required bool runAfter}) async {
              if (busy) {
                return;
              }
              setDialogState(() => busy = true);
              try {
                final destPath = await _importEntry(entry);
                if (!dialogContext.mounted) {
                  return;
                }
                Navigator.of(dialogContext).pop();
                if (!mounted) {
                  return;
                }
                if (runAfter && destPath != null) {
                  widget.onRunMrp(destPath, resolution: resolutionLabel);
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(l10n.importedMrpCount(1))),
                  );
                }
              } catch (_) {
                if (dialogContext.mounted) {
                  setDialogState(() => busy = false);
                }
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(l10n.importFailed)),
                  );
                }
              }
            }

            return AlertDialog(
              title: Text(entry.displayName),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _detailRow(dialogContext, l10n.fileName, entry.name),
                    if (entry.size != null)
                      _detailRow(
                        dialogContext,
                        l10n.fileSize,
                        _formatFileSize(entry.size!),
                      ),
                    _detailRow(
                      dialogContext,
                      l10n.vendor,
                      _emptyAsDash(metadata.vendor),
                    ),
                    _detailRow(
                      dialogContext,
                      l10n.versionNumber,
                      metadata.version?.toString() ?? '-',
                    ),
                    _detailRow(
                      dialogContext,
                      l10n.fileHeaderName,
                      _emptyAsDash(metadata.fileHeaderName),
                    ),
                    _detailRow(
                      dialogContext,
                      l10n.appId,
                      metadata.appId?.toString() ?? '-',
                    ),
                    _detailRow(
                      dialogContext,
                      l10n.resolution,
                      resolutionLabel ?? '-',
                    ),
                    _detailRow(
                      dialogContext,
                      l10n.description,
                      _emptyAsDash(metadata.description),
                    ),
                    _detailRow(
                      dialogContext,
                      l10n.mrpHeader,
                      metadata.validHeader ? l10n.valid : l10n.notRecognized,
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: busy
                      ? null
                      : () => Navigator.of(dialogContext).pop(),
                  child: Text(l10n.close),
                ),
                OutlinedButton(
                  onPressed: busy ? null : () => handleImport(runAfter: false),
                  child: Text(l10n.importToLocal),
                ),
                FilledButton(
                  onPressed: busy ? null : () => handleImport(runAfter: true),
                  child: Text(l10n.importAndRun),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _detailRow(BuildContext context, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.labelMedium),
          const SizedBox(height: 2),
          Text(value),
        ],
      ),
    );
  }

  String _emptyAsDash(String value) => value.trim().isEmpty ? '-' : value.trim();

  String _formatFileSize(int bytes) {
    if (bytes < 1024) {
      return '$bytes B';
    }
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  String _mrpSummaryLine(BrowsableEntry entry) {
    final l10n = context.l10n;
    final metadata = entry.metadata;
    final parts = <String>[
      if (metadata != null && metadata.vendor.isNotEmpty) metadata.vendor,
      if (metadata?.version != null)
        l10n.versionLabel(metadata!.version.toString()),
      if (metadata?.screenWidth != null &&
          metadata?.screenHeight != null &&
          metadata!.screenWidth! > 0 &&
          metadata.screenHeight! > 0)
        '${metadata.screenWidth}x${metadata.screenHeight}',
      if (entry.size != null) _formatFileSize(entry.size!),
    ];
    return parts.isEmpty ? entry.name : parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final hasMrps = _entries.any((entry) => !entry.isDirectory);

    return PopScope(
      canPop: _folderStack.length <= 1,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _folderStack.length > 1) {
          _navigateToBreadcrumb(_folderStack.length - 2);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_currentFolder?.name ?? l10n.localFolder),
          actions: [
            IconButton(
              tooltip: l10n.switchFolder,
              onPressed: _importing ? null : _pickRootFolder,
              icon: const Icon(Icons.folder_open),
            ),
            if (hasMrps)
              IconButton(
                tooltip: l10n.multiSelect,
                onPressed: _importing
                    ? null
                    : () {
                        setState(() {
                          _multiSelect = !_multiSelect;
                          if (!_multiSelect) {
                            _selectedIds.clear();
                          }
                        });
                      },
                icon: Icon(
                  _multiSelect ? Icons.close : Icons.checklist,
                ),
              ),
            if (_currentFolder != null)
              IconButton(
                tooltip: l10n.retry,
                onPressed: _loading || _importing ? null : _loadCurrentFolder,
                icon: const Icon(Icons.refresh),
              ),
          ],
        ),
        body: _buildBody(),
        bottomNavigationBar: _multiSelect ? _buildMultiSelectBar() : null,
      ),
    );
  }

  Widget _buildBody() {
    final l10n = context.l10n;
    if (_currentFolder == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.folder_open,
                size: 56,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 12),
              Text(
                l10n.chooseFolderPrompt,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _pickRootFolder,
                icon: const Icon(Icons.folder_open),
                label: Text(l10n.chooseFolder),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        _buildBreadcrumbs(),
        if (_entries.isNotEmpty) _buildFilterBar(),
        Expanded(child: _buildListContent()),
      ],
    );
  }

  Widget _buildBreadcrumbs() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (var i = 0; i < _folderStack.length; i++) ...[
              if (i > 0)
                Icon(
                  Icons.chevron_right,
                  size: 18,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              TextButton(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: i == _folderStack.length - 1
                    ? null
                    : () => _navigateToBreadcrumb(i),
                child: Text(_folderStack[i].name),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildFilterBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: TextField(
        controller: _filterController,
        decoration: InputDecoration(
          hintText: context.l10n.filterMrpHint,
          prefixIcon: const Icon(Icons.search),
          suffixIcon: _filterQuery.isEmpty
              ? null
              : IconButton(
                  onPressed: () {
                    _filterController.clear();
                    setState(() => _filterQuery = '');
                  },
                  icon: const Icon(Icons.clear),
                ),
          isDense: true,
          border: const OutlineInputBorder(),
        ),
        onChanged: (value) => setState(() => _filterQuery = value),
      ),
    );
  }

  Widget _buildListContent() {
    final l10n = context.l10n;
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(l10n.folderLoadFailed),
              const SizedBox(height: 8),
              Text(
                _error!,
                style: Theme.of(context).textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _loadCurrentFolder,
                icon: const Icon(Icons.refresh),
                label: Text(l10n.retry),
              ),
            ],
          ),
        ),
      );
    }

    final filtered = _filteredEntries;
    if (filtered.isEmpty) {
      return Center(child: Text(l10n.folderEmptyNoMrp));
    }

    return ListView.builder(
      itemCount: filtered.length,
      itemBuilder: (context, index) {
        final entry = filtered[index];
        if (entry.isDirectory) {
          return ListTile(
            leading: SizedBox.square(
              dimension: 48,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.folder,
                  color: Theme.of(context).colorScheme.onPrimaryContainer,
                ),
              ),
            ),
            title: Text(
              entry.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _openSubfolder(entry),
          );
        }

        final isSelected = _selectedIds.contains(entry.id);
        final isImported = _importedNames.contains(entry.name.toLowerCase());
        return ListTile(
          isThreeLine: true,
          leading: _multiSelect
              ? Checkbox(
                  value: isSelected,
                  onChanged: (_) => _toggleSelected(entry.id),
                )
              : SizedBox.square(
                  dimension: 48,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.grey.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.videogame_asset),
                  ),
                ),
          title: Row(
            children: [
              Expanded(
                child: Text(
                  entry.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (isImported) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    l10n.imported,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: Theme.of(
                        context,
                      ).colorScheme.onSecondaryContainer,
                    ),
                  ),
                ),
              ],
            ],
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _mrpSummaryLine(entry),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Text(
                entry.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
          trailing: IconButton(
            tooltip: l10n.mrpPreview,
            onPressed: () => _showPreviewDialog(entry),
            icon: const Icon(Icons.info_outline),
          ),
          onTap: () {
            if (_multiSelect) {
              _toggleSelected(entry.id);
            } else {
              unawaited(_showPreviewDialog(entry));
            }
          },
          onLongPress: () {
            setState(() {
              _multiSelect = true;
              _selectedIds.add(entry.id);
            });
          },
        );
      },
    );
  }

  void _toggleSelected(String id) {
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
      } else {
        _selectedIds.add(id);
      }
    });
  }

  Widget _buildMultiSelectBar() {
    final l10n = context.l10n;
    final visibleMrps = _visibleMrpEntries;
    final allSelected =
        visibleMrps.isNotEmpty &&
        visibleMrps.every((entry) => _selectedIds.contains(entry.id));

    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
        ),
        child: Row(
          children: [
            Text(l10n.selectedCount(_selectedIds.length)),
            const SizedBox(width: 8),
            TextButton(
              onPressed: visibleMrps.isEmpty
                  ? null
                  : () {
                      setState(() {
                        if (allSelected) {
                          for (final entry in visibleMrps) {
                            _selectedIds.remove(entry.id);
                          }
                        } else {
                          for (final entry in visibleMrps) {
                            _selectedIds.add(entry.id);
                          }
                        }
                      });
                    },
              child: Text(l10n.selectAll),
            ),
            const Spacer(),
            FilledButton(
              onPressed: _selectedIds.isEmpty || _importing
                  ? null
                  : _importSelectedEntries,
              child: _importing
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(l10n.importSelected(_selectedIds.length)),
            ),
          ],
        ),
      ),
    );
  }
}
