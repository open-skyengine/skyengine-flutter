import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../l10n/l10n.dart';
import '../services/error_log.dart';
import '../services/error_log_share.dart';

/// Shows [message] with a shortcut to the error logs. It stays visible when the
/// calling page is closed.
void showErrorLogSaved(BuildContext context, String message) {
  final navigator = Navigator.of(context);
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 8),
        persist: false,
        action: SnackBarAction(
          label: context.l10n.view,
          onPressed: () => navigator.push(
            MaterialPageRoute(builder: (_) => const ErrorLogPage()),
          ),
        ),
      ),
    );
}

Future<void> _share(
  BuildContext context,
  ErrorLogEntry entry,
  ErrorLogSharer sharer,
) async {
  final l10n = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  String? message;
  try {
    final package = await ErrorLogPackage.create(entry);
    if (entry.mrpPath != null && !package.includesMrp) {
      message = l10n.errorLogMrpMissing;
    }
    await sharer(package);
  } catch (error, stackTrace) {
    debugPrintStack(stackTrace: stackTrace);
    debugPrint('Failed to share the error log: $error');
    message = l10n.errorLogShareFailed;
  }
  if (message == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

extension on ErrorLogKind {
  String label(AppLocalizations l10n) => switch (this) {
    ErrorLogKind.engine => l10n.errorLogKindEngine,
    ErrorLogKind.start => l10n.errorLogKindStart,
    ErrorLogKind.earlyExit => l10n.errorLogKindEarlyExit,
    ErrorLogKind.blankScreen => l10n.errorLogKindBlankScreen,
    ErrorLogKind.process => l10n.errorLogKindProcess,
    ErrorLogKind.app => l10n.errorLogKindApp,
  };
}

class ErrorLogPage extends StatefulWidget {
  final ErrorLog? errorLog;
  final ErrorLogSharer sharer;

  const ErrorLogPage({
    super.key,
    this.errorLog,
    this.sharer = shareErrorLogPackage,
  });

  @override
  State<ErrorLogPage> createState() => _ErrorLogPageState();
}

class _ErrorLogPageState extends State<ErrorLogPage> {
  late final ErrorLog _errorLog = widget.errorLog ?? ErrorLog.instance;
  List<ErrorLogEntry>? _entries;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    var entries = <ErrorLogEntry>[];
    try {
      entries = await _errorLog.entries();
    } catch (error, stackTrace) {
      debugPrintStack(stackTrace: stackTrace);
      debugPrint('Failed to read the error logs: $error');
    }
    if (mounted) setState(() => _entries = entries);
  }

  Future<void> _clear() async {
    try {
      await _errorLog.clear();
    } catch (error, stackTrace) {
      debugPrintStack(stackTrace: stackTrace);
      debugPrint('Failed to clear the error logs: $error');
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final entries = _entries;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.errorLogs),
        actions: [
          IconButton(
            tooltip: l10n.clearKeyLog,
            onPressed: entries == null || entries.isEmpty
                ? null
                : () => unawaited(_clear()),
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
      body: entries == null
          ? const Center(child: CircularProgressIndicator())
          : entries.isEmpty
          ? Center(child: Text(l10n.errorLogsEmpty))
          : ListView.builder(
              itemCount: entries.length,
              itemBuilder: (context, index) {
                final entry = entries[index];
                final mrp = entry.mrp;
                final label = entry.kind.label(l10n);
                return ListTile(
                  title: Text(mrp == null ? label : '$mrp - $label'),
                  subtitle: Text('${entry.time}'.split('.').first),
                  trailing: IconButton(
                    tooltip: l10n.shareErrorLog,
                    onPressed: () =>
                        unawaited(_share(context, entry, widget.sharer)),
                    icon: const Icon(Icons.share),
                  ),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => _ErrorLogDetailPage(
                        entry: entry,
                        sharer: widget.sharer,
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}

class _ErrorLogDetailPage extends StatelessWidget {
  final ErrorLogEntry entry;
  final ErrorLogSharer sharer;

  const _ErrorLogDetailPage({required this.entry, required this.sharer});

  Future<void> _copy(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: entry.content));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(context.l10n.errorLogCopied)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: Text(entry.kind.label(l10n)),
        actions: [
          IconButton(
            tooltip: l10n.copyKeyLog,
            onPressed: () => unawaited(_copy(context)),
            icon: const Icon(Icons.copy),
          ),
          IconButton(
            tooltip: l10n.shareErrorLog,
            onPressed: () => unawaited(_share(context, entry, sharer)),
            icon: const Icon(Icons.share),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: SelectableText(
            entry.content,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          ),
        ),
      ),
    );
  }
}
