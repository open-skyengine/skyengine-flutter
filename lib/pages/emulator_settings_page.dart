import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../services/emulator_settings.dart';
import '../services/engine_library.dart';
import '../services/github_app_update.dart';
import '../widgets/engine_update_dialog.dart';

class EmulatorSettingsPage extends StatefulWidget {
  final EmulatorSettings? settings;
  final EngineLibrary? engineLibrary;
  final bool? showEngineOptions;

  const EmulatorSettingsPage({
    super.key,
    this.settings,
    this.engineLibrary,
    this.showEngineOptions,
  });

  @override
  State<EmulatorSettingsPage> createState() => _EmulatorSettingsPageState();
}

class _EmulatorSettingsPageState extends State<EmulatorSettingsPage> {
  late final EmulatorSettings _settings =
      widget.settings ?? EmulatorSettings.instance;
  late final EngineLibrary _engineLibrary =
      widget.engineLibrary ?? EngineLibrary.instance;
  bool _loaded = false;
  bool _checkingEngine = false;

  bool get _showEngineOptions =>
      widget.showEngineOptions ?? (EngineLibrary.platform != null);

  @override
  void initState() {
    super.initState();
    _settings.addListener(_onSettingsChanged);
    _engineLibrary.addListener(_onSettingsChanged);
    unawaited(
      Future.wait([
        _settings.ensureLoaded(),
        _engineLibrary.ensureLoaded(),
      ]).then((_) {
        if (mounted) {
          setState(() => _loaded = true);
        }
      }),
    );
  }

  @override
  void dispose() {
    _settings.removeListener(_onSettingsChanged);
    _engineLibrary.removeListener(_onSettingsChanged);
    super.dispose();
  }

  void _onSettingsChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _checkEngineUpdate() async {
    setState(() => _checkingEngine = true);
    await checkEngineUpdate(context, showResult: true);
    if (mounted) {
      setState(() => _checkingEngine = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.emulatorSettings)),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              children: [
                ListTile(
                  leading: const Icon(Icons.memory),
                  title: Text(l10n.memorySize),
                  subtitle: Text(l10n.memorySizeDescription),
                  trailing: DropdownButton<int>(
                    value: _settings.memoryMb,
                    isDense: true,
                    underline: const SizedBox.shrink(),
                    items: [
                      for (final mb in kEmulatorMemoryOptionsMb)
                        DropdownMenuItem(value: mb, child: Text('${mb}MB')),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        unawaited(_settings.setMemoryMb(value));
                      }
                    },
                  ),
                ),
                if (_showEngineOptions)
                  ListTile(
                    leading: const Icon(Icons.tune),
                    title: Text(l10n.engineUpdateChannel),
                    trailing: DropdownButton<AppUpdateChannel>(
                      value: _settings.engineUpdateChannel,
                      isDense: true,
                      underline: const SizedBox.shrink(),
                      items: [
                        DropdownMenuItem(
                          value: AppUpdateChannel.stable,
                          child: Text(l10n.updateChannelStable),
                        ),
                        DropdownMenuItem(
                          value: AppUpdateChannel.preview,
                          child: Text(l10n.updateChannelPreview),
                        ),
                      ],
                      onChanged: (channel) {
                        if (channel != null) {
                          unawaited(_settings.setEngineUpdateChannel(channel));
                        }
                      },
                    ),
                  ),
                if (_showEngineOptions)
                  ListTile(
                    leading: const Icon(Icons.developer_board),
                    title: Text(l10n.engineVersion),
                    subtitle: Text(
                      _checkingEngine
                          ? l10n.checkingForUpdates
                          : _engineLibrary.installed == null
                          ? l10n.engineVersionBundled(_engineLibrary.version)
                          : l10n.engineVersionDownloaded(
                              _engineLibrary.version,
                            ),
                    ),
                    trailing: _checkingEngine
                        ? const SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh),
                    onTap: _checkingEngine
                        ? null
                        : () => unawaited(_checkEngineUpdate()),
                  ),
                if (_engineLibrary.installed != null)
                  ListTile(
                    leading: const Icon(Icons.settings_backup_restore),
                    title: Text(l10n.engineRestoreBundled),
                    subtitle: Text(l10n.engineRestoreBundledDescription),
                    onTap: () => unawaited(_engineLibrary.restoreBundled()),
                  ),
              ],
            ),
    );
  }
}
