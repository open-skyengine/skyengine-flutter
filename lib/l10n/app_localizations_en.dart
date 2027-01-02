// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get about => 'About';

  @override
  String get all => 'All';

  @override
  String get app => 'App';

  @override
  String get appId => 'App ID';

  @override
  String get appIntroduction => 'Description';

  @override
  String get appType => 'App type';

  @override
  String get appStoreLoadFailed => 'Failed to load the app store';

  @override
  String get back => 'Back';

  @override
  String get backToSearchHistory => 'Back to search history';

  @override
  String get cancel => 'Cancel';

  @override
  String get changeLog => 'Changelog';

  @override
  String get changeLogLoadFailed => 'Unable to load the changelog';

  @override
  String get checkForUpdates => 'Check for updates';

  @override
  String get appUpdateChannel => 'App update channel';

  @override
  String get engineUpdateChannel => 'Engine update channel';

  @override
  String get updateChannelStable => 'Stable';

  @override
  String get updateChannelPreview => 'Preview';

  @override
  String get checkingForUpdates => 'Checking...';

  @override
  String get clearKeyLog => 'Clear log';

  @override
  String get clearSearchHistory => 'Clear search history';

  @override
  String get close => 'Close';

  @override
  String get collapseFilters => 'Collapse filters';

  @override
  String get confirm => 'OK';

  @override
  String get copyKeyLog => 'Copy log';

  @override
  String get currentPlatformUpdateUnsupported =>
      'In-app updates are not supported on this platform';

  @override
  String get currentVersion => 'Current version';

  @override
  String get darkMode => 'Dark mode';

  @override
  String get darkModeFollowSystem => 'Follow system appearance';

  @override
  String get darkModeSettings => 'Appearance';

  @override
  String get debug => 'Debug';

  @override
  String get delete => 'Delete';

  @override
  String get deleteFailed => 'Failed to delete the file';

  @override
  String deleteFileQuestion(String name) {
    return 'Delete $name?';
  }

  @override
  String get deleteFileWarning => 'The file will also be deleted.';

  @override
  String get defaultSort => 'Default order';

  @override
  String get description => 'Description';

  @override
  String get details => 'View details';

  @override
  String get directionalKeys => 'D-pad';

  @override
  String get directionalJoystick => 'Directional joystick';

  @override
  String get downloadAndRun => 'Download and run';

  @override
  String get downloadCompleteOpening => 'Download complete. Opening...';

  @override
  String get downloadFailed => 'Download failed';

  @override
  String downloadCount(int count) {
    return '$count downloads';
  }

  @override
  String get downloadNotificationDescription =>
      'Download progress will appear in notifications once notifications are enabled';

  @override
  String get downloadedOpening => 'Already downloaded. Opening...';

  @override
  String get downloading => 'Downloading';

  @override
  String downloadingProgress(int percent) {
    return 'Downloading $percent%';
  }

  @override
  String get emulatorSettings => 'Emulator settings';

  @override
  String get emptyStore => 'No content available';

  @override
  String get engineRestoreBundled => 'Restore the built-in engine';

  @override
  String get engineRestoreBundledDescription =>
      'Remove the downloaded engine if apps misbehave';

  @override
  String get engineUpdated =>
      'Engine updated. It takes effect the next time an app starts.';

  @override
  String engineUpdatePrompt(String size) {
    return 'Download and update the engine? ($size MB)';
  }

  @override
  String get engineVersion => 'Engine version';

  @override
  String engineVersionBundled(String version) {
    return '$version (built-in)';
  }

  @override
  String engineVersionDownloaded(String version) {
    return '$version (downloaded)';
  }

  @override
  String get errorLogs => 'Error logs';

  @override
  String get errorLogsDescription =>
      'Crashes, blank screens and other errors, kept on this device only';

  @override
  String get errorLogsEmpty => 'No error logs';

  @override
  String get errorLogCopied => 'Error log copied. Paste it into your feedback';

  @override
  String get errorLogKindEngine => 'App error';

  @override
  String get errorLogKindStart => 'Failed to start';

  @override
  String get errorLogKindEarlyExit => 'Exited right after starting';

  @override
  String get errorLogKindBlankScreen => 'Screen stuck on a single color';

  @override
  String get errorLogKindProcess => 'Emulator crashed';

  @override
  String get errorLogKindApp => 'Interface error';

  @override
  String get mrpCrashedLogSaved =>
      'The app stopped unexpectedly. An error log was saved';

  @override
  String get previousCrashLogSaved =>
      'The emulator stopped unexpectedly last time. An error log was saved';

  @override
  String get view => 'View';

  @override
  String get shareErrorLog => 'Share log and MRP (zip)';

  @override
  String get errorLogMrpMissing =>
      'Some MRP files no longer exist, so they are missing from the zip';

  @override
  String get errorLogShareFailed => 'Failed to share the error log';

  @override
  String get enableNotifications => 'Enable notifications';

  @override
  String get enterFullscreen => 'Enter fullscreen';

  @override
  String get expandFilters => 'Expand filters';

  @override
  String get exitFullscreen => 'Exit fullscreen';

  @override
  String fileDeleted(String name) {
    return 'File deleted: $name';
  }

  @override
  String get fileHeaderName => 'Package file name';

  @override
  String get fileName => 'File name';

  @override
  String fileNotFoundRemoved(String name) {
    return 'File not found and removed from the list: $name';
  }

  @override
  String get fullKeypad => 'Full keypad';

  @override
  String get game => 'Games';

  @override
  String get goEnable => 'Open settings';

  @override
  String get imageProcessingMode => 'Image processing';

  @override
  String imageProcessingModeValue(String mode) {
    return 'Image processing: $mode';
  }

  @override
  String get importMrpFile => 'Import MRP file';

  @override
  String get input => 'Input';

  @override
  String get installerOpened => 'Installer opened';

  @override
  String joinedAt(String date) {
    return 'Added $date';
  }

  @override
  String get joinedTime => 'Added';

  @override
  String get joystick => 'Joystick';

  @override
  String get keyLogCopied => 'Key log copied';

  @override
  String get keyTest => 'Key test';

  @override
  String get keyTestDescription => 'Record physical keys and soft-key mappings';

  @override
  String get latest => 'Latest';

  @override
  String latestVersion(String version) {
    return 'Latest version $version';
  }

  @override
  String get left => 'Left';

  @override
  String get leftSoftKey => 'Left soft key';

  @override
  String get loadMoreFailed => 'Failed to load the next page';

  @override
  String get local => 'Local';

  @override
  String get memorySize => 'Memory size';

  @override
  String get memorySizeDescription =>
      'Memory visible to apps; takes effect the next time an app starts';

  @override
  String get more => 'More';

  @override
  String get mrpDirectoryNotReady => 'The MRP directory is not ready yet';

  @override
  String get mrpHeader => 'MRP header';

  @override
  String get newVersionAvailable => 'New version available';

  @override
  String newVersionAvailableWithVersion(String version) {
    return 'New version $version available';
  }

  @override
  String newEngineAvailable(String version) {
    return 'New engine $version available';
  }

  @override
  String get noKeypad => 'No keypad';

  @override
  String get noMrpFiles =>
      'No MRP files. Use the button at the top right to import one.';

  @override
  String get noSearchResults => 'No matching apps or games found';

  @override
  String get noVersionsAvailable => 'No versions available';

  @override
  String get newest => 'Newest';

  @override
  String get notRecognized => 'Not recognized';

  @override
  String get numericKeypad => '9-key keypad';

  @override
  String get feedback => 'Feedback';

  @override
  String get feedbackDescription =>
      'Report issues or suggestions on GitHub Issues';

  @override
  String get openGitHubFailed => 'Unable to open GitHub';

  @override
  String get path => 'Path';

  @override
  String get mostDownloaded => 'Most downloaded';

  @override
  String get pressPhysicalKeyForLog =>
      'Press a physical key to show its log here';

  @override
  String publishedAt(String date) {
    return 'Published $date';
  }

  @override
  String get releaseDate => 'Release date';

  @override
  String get resolution => 'Resolution';

  @override
  String get retry => 'Retry';

  @override
  String get right => 'Right';

  @override
  String get rightSoftKey => 'Right soft key';

  @override
  String get run => 'Run';

  @override
  String get search => 'Search';

  @override
  String get searchAppsHint => 'Search apps or games';

  @override
  String get searchFailed => 'Search failed';

  @override
  String get searchHistory => 'Search history';

  @override
  String get searchResults => 'Search results';

  @override
  String get settings => 'Settings';

  @override
  String get software => 'Software';

  @override
  String get sort => 'Sort';

  @override
  String get store => 'Store';

  @override
  String get switchImageProcessingMode => 'Image processing';

  @override
  String get switchKeypad => 'Switch keypad';

  @override
  String get switchResolution => 'Switch resolution';

  @override
  String get switchToDarkMode => 'Switch to dark mode';

  @override
  String get switchToLightMode => 'Switch to light mode';

  @override
  String get themeFollowSystemDisabled =>
      'Theme changed and system appearance following was turned off';

  @override
  String get unknownManufacturer => 'Unknown manufacturer';

  @override
  String get up => 'Up';

  @override
  String get upToDate => 'You are up to date';

  @override
  String get update => 'Update';

  @override
  String get updateCheckFailed =>
      'Unable to check for updates. Try again later.';

  @override
  String get updateDownloadPrompt => 'Download and install the update?';

  @override
  String get updateFailed => 'Update failed';

  @override
  String get valid => 'Valid';

  @override
  String get vendor => 'Vendor';

  @override
  String get versionAndResolution => 'Version and resolution';

  @override
  String get versionInfoUnavailable => 'Version information unavailable';

  @override
  String versionLabel(String version) {
    return 'Version $version';
  }

  @override
  String get versionLoadFailed => 'Failed to load versions';

  @override
  String get versionNumber => 'Version';

  @override
  String get versionReading => 'Reading version...';

  @override
  String get waitForKey => 'Waiting for a key';

  @override
  String get updateLater => 'Later';

  @override
  String get goToNotificationSettings => 'Open settings';

  @override
  String get allowInstallThenContinue =>
      'Installation will continue after permission is granted';

  @override
  String get storeEndReached => 'You\'ve reached the end';

  @override
  String get down => 'Down';

  @override
  String get browseLocalFolder => 'Browse local folder';

  @override
  String get localFolder => 'Local folder';

  @override
  String get chooseFolder => 'Choose folder';

  @override
  String get switchFolder => 'Switch folder';

  @override
  String get chooseFolderPrompt => 'Choose a local folder containing MRP files';

  @override
  String get folderEmptyNoMrp => 'No MRP files in this folder';

  @override
  String get folderLoadFailed => 'Failed to read folder';

  @override
  String get filterMrpHint => 'Filter by name, filename, or vendor';

  @override
  String get imported => 'Imported';

  @override
  String get importToLocal => 'Import';

  @override
  String get importAndRun => 'Import and run';

  @override
  String importSelected(int count) {
    return 'Import selected ($count)';
  }

  @override
  String selectedCount(int count) {
    return '$count selected';
  }

  @override
  String get selectAll => 'Select all';

  @override
  String get multiSelect => 'Multi-select';

  @override
  String importedMrpCount(int count) {
    return 'Imported $count MRP file(s)';
  }

  @override
  String get importFailed => 'Import failed';

  @override
  String get fileSize => 'File size';

  @override
  String get mrpPreview => 'MRP Preview';
}
