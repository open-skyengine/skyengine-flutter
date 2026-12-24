import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'l10n/app_localizations.dart';
import 'l10n/l10n.dart';
import 'pages/app_store_page.dart';
import 'pages/home_page.dart';
import 'pages/mrp_player_page.dart';
import 'services/error_log.dart';
import 'services/theme_settings.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  ErrorLog.instance.install();
  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  final ThemeSettings? themeSettings;

  const MyApp({super.key, this.themeSettings});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  late ThemeSettings _themeSettings;

  @override
  void initState() {
    super.initState();
    _themeSettings = widget.themeSettings ?? ThemeSettings.instance;
    unawaited(_themeSettings.ensureLoaded());
  }

  @override
  void didUpdateWidget(MyApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    final newSettings = widget.themeSettings ?? ThemeSettings.instance;
    if (!identical(newSettings, _themeSettings)) {
      _themeSettings = newSettings;
      unawaited(_themeSettings.ensureLoaded());
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _themeSettings,
      builder: (context, _) {
        return MaterialApp(
          title: 'SkyEngine',
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          localeResolutionCallback: (locale, _) => resolveAppLocale(locale),
          theme: _buildTheme(Brightness.light),
          darkTheme: _buildTheme(Brightness.dark),
          themeMode: _themeSettings.themeMode,
          home: HomePage(
            themeSettings: _themeSettings,
            workingDirectoryProvider: _getWorkingDirectory,
            pickMrpFile: _pickMrpFile,
            appStoreBuilder: (mrpDir, onRunMrp, onDownloaded) {
              return AppStorePage(
                mrpDir: mrpDir,
                onRunMrp: onRunMrp,
                onDownloaded: onDownloaded,
              );
            },
            playerBuilder:
                (
                  request,
                  dnsMap,
                  initialKeypadMode,
                  onResolutionChanged,
                  onKeypadModeChanged,
                ) => MrpPlayerPage(
                  mrpPath: request.path,
                  dnsMap: dnsMap,
                  screenWidth: request.screenWidth ?? 240,
                  screenHeight: request.screenHeight ?? 320,
                  initialKeypadMode: initialKeypadMode,
                  onResolutionChanged: onResolutionChanged,
                  onKeypadModeChanged: onKeypadModeChanged,
                ),
          ),
        );
      },
    );
  }

  ThemeData _buildTheme(Brightness brightness) {
    return ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: Colors.deepPurple,
        brightness: brightness,
      ),
    );
  }
}

Future<Directory> _getWorkingDirectory() async {
  try {
    if (Platform.isAndroid) {
      final externalDir = await getExternalStorageDirectory();
      if (externalDir != null) {
        return externalDir;
      }
    } else {
      return File(Platform.resolvedExecutable).parent;
    }
    return await getApplicationDocumentsDirectory();
  } catch (_) {
    return Directory.systemTemp.createTemp('skyengine_docs_');
  }
}

Future<PickedMrpFile?> _pickMrpFile() async {
  final pickedFile = await FilePicker.pickFile(
    windowsOptions: const WindowsOptions(lockParentWindow: true),
  );
  if (pickedFile == null) return null;

  final path = pickedFile.path;
  if (path == null) return null;

  return PickedMrpFile(path: path, name: pickedFile.name);
}
