import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/l10n.dart';
import '../services/emulator_settings.dart';
import '../services/github_app_update.dart';
import 'changelog_page.dart';

typedef AppVersionLoader = Future<String> Function();
typedef ExternalUrlLauncher = Future<bool> Function(Uri uri);

const _githubRepositoryUrl = 'https://github.com/open-skyengine';
const _githubIssuesUrl =
    'https://github.com/open-skyengine/skyengine-flutter/issues';

class AboutPage extends StatefulWidget {
  final Future<void> Function()? onCheckForUpdate;
  final bool checkingForUpdate;
  final ValueListenable<bool>? checkingForUpdateListenable;
  final AppVersionLoader? versionLoader;
  final ChangelogLoader? changelogLoader;
  final ExternalUrlLauncher? externalUrlLauncher;
  final EmulatorSettings? emulatorSettings;
  final bool? showAppUpdateChannel;

  const AboutPage({
    super.key,
    this.onCheckForUpdate,
    this.checkingForUpdate = false,
    this.checkingForUpdateListenable,
    this.versionLoader,
    this.changelogLoader,
    this.externalUrlLauncher,
    this.emulatorSettings,
    this.showAppUpdateChannel,
  });

  @override
  State<AboutPage> createState() => _AboutPageState();
}

class _AboutPageState extends State<AboutPage> {
  late final Future<String> _version;
  late final EmulatorSettings _settings =
      widget.emulatorSettings ?? EmulatorSettings.instance;
  bool _checkingLocally = false;

  bool get _showAppUpdateChannel =>
      widget.showAppUpdateChannel ?? Platform.isAndroid;

  @override
  void initState() {
    super.initState();
    _version = (widget.versionLoader ?? _loadAppVersion)();
    if (_showAppUpdateChannel) {
      _settings.addListener(_onSettingsChanged);
      unawaited(
        _settings.ensureLoaded().then((_) {
          if (mounted) {
            setState(() {});
          }
        }),
      );
    }
  }

  @override
  void dispose() {
    if (_showAppUpdateChannel) {
      _settings.removeListener(_onSettingsChanged);
    }
    super.dispose();
  }

  void _onSettingsChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _checkForUpdate() async {
    final check = widget.onCheckForUpdate;
    final checkingExternally =
        widget.checkingForUpdateListenable?.value ?? widget.checkingForUpdate;
    if (_checkingLocally || checkingExternally || check == null) {
      return;
    }
    setState(() => _checkingLocally = true);
    try {
      await check();
    } finally {
      if (mounted) {
        setState(() => _checkingLocally = false);
      }
    }
  }

  Future<void> _openGitHub(String url) async {
    final uri = Uri.parse(url);
    try {
      final opened = await (widget.externalUrlLauncher ?? _launchExternal)(uri);
      if (!opened && mounted) {
        _showOpenUrlError();
      }
    } catch (_) {
      if (mounted) {
        _showOpenUrlError();
      }
    }
  }

  void _showOpenUrlError() {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(context.l10n.openGitHubFailed)));
  }

  @override
  Widget build(BuildContext context) {
    final checkingListenable = widget.checkingForUpdateListenable;
    if (checkingListenable == null) {
      return _buildPage(widget.checkingForUpdate || _checkingLocally);
    }
    return ValueListenableBuilder<bool>(
      valueListenable: checkingListenable,
      builder: (context, checkingExternally, _) {
        return _buildPage(checkingExternally || _checkingLocally);
      },
    );
  }

  Widget _buildPage(bool checkingForUpdate) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.about)),
      body: ListView(
        children: [
          ListTile(
            leading: const Icon(Icons.history),
            title: Text(l10n.currentVersion),
            subtitle: FutureBuilder<String>(
              future: _version,
              builder: (context, snapshot) {
                if (snapshot.hasData) {
                  return Text(l10n.versionLabel(snapshot.data!));
                }
                if (snapshot.hasError) {
                  return Text(l10n.versionInfoUnavailable);
                }
                return Text(l10n.versionReading);
              },
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) =>
                      ChangelogPage(changelogLoader: widget.changelogLoader),
                ),
              );
            },
          ),
          if (_showAppUpdateChannel)
            ListTile(
              leading: const Icon(Icons.tune),
              title: Text(l10n.appUpdateChannel),
              trailing: DropdownButton<AppUpdateChannel>(
                value: _settings.updateChannel,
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
                    unawaited(_settings.setUpdateChannel(channel));
                  }
                },
              ),
            ),
          ListTile(
            leading: const Icon(Icons.system_update_alt),
            title: Text(l10n.checkForUpdates),
            subtitle: checkingForUpdate ? Text(l10n.checkingForUpdates) : null,
            trailing: checkingForUpdate
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh),
            onTap: checkingForUpdate || widget.onCheckForUpdate == null
                ? null
                : () => unawaited(_checkForUpdate()),
          ),
          ListTile(
            leading: const Icon(Icons.feedback_outlined),
            title: Text(l10n.feedback),
            subtitle: Text(l10n.feedbackDescription),
            trailing: const Icon(Icons.open_in_new),
            onTap: () => unawaited(_openGitHub(_githubIssuesUrl)),
          ),
          ListTile(
            leading: const Icon(Icons.code),
            title: const Text('Github'),
            subtitle: const Text('github.com/open-skyengine'),
            trailing: const Icon(Icons.open_in_new),
            onTap: () => unawaited(_openGitHub(_githubRepositoryUrl)),
          ),
        ],
      ),
    );
  }
}

Future<String> _loadAppVersion() async {
  final packageInfo = await PackageInfo.fromPlatform();
  final version = packageInfo.version.trim();
  final buildNumber = packageInfo.buildNumber.trim();
  if (buildNumber.isEmpty) {
    return version;
  }
  return '$version ($buildNumber)';
}

Future<bool> _launchExternal(Uri uri) {
  return launchUrl(uri, mode: LaunchMode.externalApplication);
}
