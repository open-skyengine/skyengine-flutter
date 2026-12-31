import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../services/emulator_settings.dart';
import '../services/theme_settings.dart';
import 'about_page.dart';
import 'changelog_page.dart';
import 'dark_mode_settings_page.dart';
import 'debug_page.dart';
import 'emulator_settings_page.dart';

export 'about_page.dart';

class SettingsPage extends StatelessWidget {
  final ThemeSettings? themeSettings;
  final Future<void> Function()? onCheckForUpdate;
  final bool checkingForUpdate;
  final ValueListenable<bool>? checkingForUpdateListenable;
  final AppVersionLoader? versionLoader;
  final ChangelogLoader? changelogLoader;
  final ExternalUrlLauncher? externalUrlLauncher;
  final EmulatorSettings? emulatorSettings;
  final bool? showAppUpdateChannel;

  const SettingsPage({
    super.key,
    this.themeSettings,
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
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ListView(
      children: [
        ListTile(
          leading: const Icon(Icons.settings),
          title: Text(l10n.emulatorSettings),
          trailing: const Icon(Icons.chevron_right),
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const EmulatorSettingsPage()),
            );
          },
        ),
        ListTile(
          leading: const Icon(Icons.dark_mode),
          title: Text(l10n.darkModeSettings),
          trailing: const Icon(Icons.chevron_right),
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => DarkModeSettingsPage(
                  settings: themeSettings ?? ThemeSettings.instance,
                ),
              ),
            );
          },
        ),
        ListTile(
          leading: const Icon(Icons.bug_report),
          title: Text(l10n.debug),
          trailing: const Icon(Icons.chevron_right),
          onTap: () {
            Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const DebugToolsPage()));
          },
        ),
        ListTile(
          leading: const Icon(Icons.info_outline),
          title: Text(l10n.about),
          trailing: const Icon(Icons.chevron_right),
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => AboutPage(
                  onCheckForUpdate: onCheckForUpdate,
                  checkingForUpdate: checkingForUpdate,
                  checkingForUpdateListenable: checkingForUpdateListenable,
                  versionLoader: versionLoader,
                  changelogLoader: changelogLoader,
                  externalUrlLauncher: externalUrlLauncher,
                  emulatorSettings: emulatorSettings,
                  showAppUpdateChannel: showAppUpdateChannel,
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}
