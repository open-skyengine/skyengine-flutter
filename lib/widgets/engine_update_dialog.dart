import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../services/emulator_settings.dart';
import '../services/engine_library.dart';
import '../services/engine_update.dart';

typedef EngineInstaller = Future<void> Function(
  EngineUpdate update, {
  ValueChanged<double>? onProgress,
  EngineDownloadCancelToken? cancelToken,
});

bool _checking = false;

/// Looks for a newer engine and offers to install it. Only a check started by
/// the user ([showResult]) reports that there is nothing new or that it failed.
Future<void> checkEngineUpdate(
  BuildContext context, {
  bool showResult = false,
}) async {
  void showMessage(String message) {
    if (!showResult) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  final platform = EngineLibrary.platform;
  if (platform == null) return;
  if (_checking) {
    showMessage(context.l10n.checkingForUpdates);
    return;
  }
  _checking = true;
  try {
    final library = EngineLibrary.instance;
    await library.ensureLoaded();
    final settings = EmulatorSettings.instance;
    await settings.ensureLoaded();
    final channel = settings.engineUpdateChannel;
    final update = await const EngineUpdateClient().check(
      channel: channel,
      installedVersionCode: library.versionCode,
      platform: platform,
    );
    if (!context.mounted || settings.engineUpdateChannel != channel) return;
    if (update == null) {
      showMessage(context.l10n.upToDate);
      return;
    }
    final installed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          EngineUpdateDialog(update: update, install: library.install),
    );
    if (installed == true && context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(context.l10n.engineUpdated)));
    }
  } catch (error, stackTrace) {
    debugPrintStack(stackTrace: stackTrace);
    debugPrint('Failed to check engine update: $error');
    if (context.mounted) {
      showMessage(context.l10n.updateCheckFailed);
    }
  } finally {
    _checking = false;
  }
}

/// Prompts for [update] and stays open while it is being installed. Pops with
/// true once the engine is ready.
class EngineUpdateDialog extends StatefulWidget {
  final EngineUpdate update;
  final EngineInstaller install;

  const EngineUpdateDialog({
    super.key,
    required this.update,
    required this.install,
  });

  @override
  State<EngineUpdateDialog> createState() => _EngineUpdateDialogState();
}

class _EngineUpdateDialogState extends State<EngineUpdateDialog> {
  double? _progress;
  bool _failed = false;
  EngineDownloadCancelToken? _cancelToken;

  @override
  void dispose() {
    _cancelToken?.cancel();
    super.dispose();
  }

  void _cancelDownload() {
    _cancelToken?.cancel();
    if (mounted) {
      Navigator.of(context).pop(false);
    }
  }

  Future<void> _install() async {
    final cancelToken = EngineDownloadCancelToken();
    setState(() {
      _progress = 0;
      _failed = false;
      _cancelToken = cancelToken;
    });
    try {
      await widget.install(
        widget.update,
        onProgress: (value) {
          if (mounted && !cancelToken.isCancelled) {
            setState(() => _progress = value);
          }
        },
        cancelToken: cancelToken,
      );
      if (mounted && !cancelToken.isCancelled) {
        Navigator.of(context).pop(true);
      }
    } on EngineDownloadCancelledException {
      if (mounted) {
        Navigator.of(context).pop(false);
      }
    } catch (error, stackTrace) {
      if (cancelToken.isCancelled) {
        return;
      }
      debugPrintStack(stackTrace: stackTrace);
      debugPrint('Failed to install engine update: $error');
      if (mounted) {
        setState(() {
          _progress = null;
          _failed = true;
          _cancelToken = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final progress = _progress;
    final megabytes = (widget.update.size / (1024 * 1024)).toStringAsFixed(1);
    return PopScope(
      canPop: progress == null,
      child: AlertDialog(
        title: Text(l10n.newEngineAvailable(widget.update.version)),
        content: progress == null
            ? Text(
                _failed ? l10n.updateFailed : l10n.engineUpdatePrompt(megabytes),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.downloadingProgress((progress * 100).floor())),
                  const SizedBox(height: 16),
                  LinearProgressIndicator(value: progress),
                ],
              ),
        actions: progress != null
            ? [
                TextButton(
                  onPressed: _cancelDownload,
                  child: Text(l10n.cancel),
                ),
              ]
            : [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: Text(l10n.updateLater),
                ),
                FilledButton(
                  onPressed: () => unawaited(_install()),
                  child: Text(_failed ? l10n.retry : l10n.update),
                ),
              ],
      ),
    );
  }
}
