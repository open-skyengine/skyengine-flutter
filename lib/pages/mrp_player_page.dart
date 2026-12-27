import 'dart:async';
import 'dart:io';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../models/keypad_mode.dart';
import '../services/emulator_settings.dart';
import '../services/emulator_runtime_config.dart';
import '../services/engine_library.dart';
import '../services/error_log.dart';
import '../services/local_mrp_files.dart';
import '../models/mrp_resolution.dart';
import '../platform/android_screen_orientation.dart';
import '../platform/android_vibration.dart';
import '../skyengine/blank_screen_monitor.dart';
import '../skyengine/skyengine_engine.dart';
import '../skyengine/skyengine_motion_sensor.dart';
import '../skyengine/skyengine_vibration.dart';
import '../skyengine/skyengine_widget.dart';
import '../widgets/virtual_joystick.dart';
import 'error_log_page.dart';

String runtimeMrpPathForWorkDir(String mrpPath, String workDir) {
  final normalizedMrpPath = mrpPath.replaceAll('\\', '/');
  var normalizedWorkDir = workDir.replaceAll('\\', '/');
  while (normalizedWorkDir.endsWith('/')) {
    normalizedWorkDir = normalizedWorkDir.substring(
      0,
      normalizedWorkDir.length - 1,
    );
  }

  final mrpPathForCompare = Platform.isWindows
      ? normalizedMrpPath.toLowerCase()
      : normalizedMrpPath;
  final workDirForCompare = Platform.isWindows
      ? normalizedWorkDir.toLowerCase()
      : normalizedWorkDir;
  final workDirPrefix = '$workDirForCompare/';

  if (mrpPathForCompare.startsWith(workDirPrefix)) {
    final relativePath = normalizedMrpPath.substring(
      normalizedWorkDir.length + 1,
    );
    if (relativePath.toLowerCase().startsWith('mythroad/')) {
      return relativePath;
    }
  }
  return mrpPath;
}

String mrpPlayerTitleForPath(String mrpPath, {String? title}) {
  final explicitTitle = title?.trim();
  if (explicitTitle != null && explicitTitle.isNotEmpty) {
    return explicitTitle;
  }

  final localFiles = LocalMrpFiles();
  final metadata = localFiles.readMetadata(mrpPath);
  if (metadata.name.isNotEmpty) {
    return metadata.name;
  }
  return fileNameWithoutExtension(localFiles.fileName(mrpPath));
}

extension on SkyEngineImageProcessingMode {
  String get label => switch (this) {
    SkyEngineImageProcessingMode.native => 'Native',
    SkyEngineImageProcessingMode.opencv => 'OpenCV',
  };
}

class MrpPlayerPage extends StatefulWidget {
  final String mrpPath;
  final String? title;
  final String? dnsMap;
  final int screenWidth;
  final int screenHeight;
  final KeypadMode initialKeypadMode;
  final ValueChanged<String>? onResolutionChanged;
  final ValueChanged<KeypadMode>? onKeypadModeChanged;
  final EmulatorRuntimeConfigProvider runtimeConfigProvider;

  const MrpPlayerPage({
    super.key,
    required this.mrpPath,
    this.title,
    this.dnsMap,
    this.screenWidth = 240,
    this.screenHeight = 320,
    this.initialKeypadMode = defaultKeypadMode,
    this.onResolutionChanged,
    this.onKeypadModeChanged,
    this.runtimeConfigProvider = const BuiltInEmulatorRuntimeConfigProvider(),
  });

  @override
  State<MrpPlayerPage> createState() => _MrpPlayerPageState();
}

enum _PlayerMenuAction {
  toggleFullscreen,
  switchKeyboard,
  switchResolution,
  switchImageProcessing,
}

class _EditTextDialog extends StatefulWidget {
  final String initialText;

  const _EditTextDialog({required this.initialText});

  @override
  State<_EditTextDialog> createState() => _EditTextDialogState();
}

class _EditTextDialogState extends State<_EditTextDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialText);
    _controller.selection = TextSelection.collapsed(
      offset: _controller.text.length,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(context.l10n.input),
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: TextInputType.multiline,
        minLines: 3,
        maxLines: 8,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.l10n.cancel),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, _controller.text),
          child: Text(context.l10n.confirm),
        ),
      ],
    );
  }
}

class _MrpPlayerPageState extends State<MrpPlayerPage>
    with WidgetsBindingObserver {
  static const MethodChannel _hapticsChannel = MethodChannel(
    'skyengine/haptics',
  );
  static const MethodChannel _hardwareKeysChannel = MethodChannel(
    'skyengine/hardware_keys',
  );
  static const Duration _virtualKeyHapticDebounce = Duration(milliseconds: 80);
  static const double _keypadGap = 18;
  static const double _keypadColumnGap = 18;
  static const double _fullKeypadColumnGap = 8;
  static const double _fullKeypadSectionGap = 18;
  static const double _keypadRowGap = 10;
  static const double _keypadButtonWidth = 84;
  static const double _keypadButtonHeight = 44;
  static const double _joystickSize = 152;
  static const double _joystickActionGap = 64;
  static const double _landscapeKeypadGap = 12;
  static const double _landscapeKeypadColumnGap = 6;
  static const double _landscapeKeypadMinWidth = 120;
  static const double _landscapeKeypadMaxWidth = 170;
  static const Duration _earlyExitLimit = Duration(seconds: 5);
  SkyEngineEngine? _engine;
  Timer? _blankScreenTimer;
  Timer? _relatedMrpTimer;
  final FocusNode _keyboardFocusNode = FocusNode();
  final SkyEngineVibrationController _engineVibration =
      SkyEngineVibrationController(
        vibrate: AndroidVibration.vibrate,
        cancel: AndroidVibration.cancel,
      );
  final Map<PhysicalKeyboardKey, int> _pressedKeyboardKeys = {};
  late KeypadMode _keypadMode;
  String? _error;
  bool _exiting = false;
  bool _disposedEngine = false;
  bool _editDialogOpen = false;
  bool _isFullscreen = false;
  late MrpResolution _currentResolution;
  late final String _title;
  SkyEngineImageProcessingMode _imageProcessingMode =
      SkyEngineImageProcessingMode.native;
  DateTime? _lastVirtualKeyHapticAt;
  bool _appInForeground = true;

  double get _keypadReservedHeight {
    return switch (_keypadMode) {
      KeypadMode.directional => _keypadButtonHeight * 3 + _keypadRowGap * 2,
      KeypadMode.joystick => _joystickSize,
      KeypadMode.numeric => _keypadButtonHeight * 4 + _keypadRowGap * 3,
      KeypadMode.full => _keypadButtonHeight * 4 + _keypadRowGap * 3,
      KeypadMode.none => 0,
    };
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _keypadMode = widget.initialKeypadMode;
    _hardwareKeysChannel.setMethodCallHandler(_handleHardwareKeyCall);
    unawaited(_setHardwareKeyCapture(true));
    _currentResolution = MrpResolution(widget.screenWidth, widget.screenHeight);
    _title = _resolveTitle();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      _keyboardFocusNode.requestFocus();
      _startEngineAfterRouteTransition();
    });
  }

  // engine.init()/start() are synchronous FFI calls that block the UI thread;
  // starting them before the push transition finishes freezes the animation,
  // so the page first paints its loading state and the engine starts after
  // the route settles.
  void _startEngineAfterRouteTransition() {
    final animation = ModalRoute.of(context)?.animation;
    if (animation == null || animation.isCompleted) {
      Future.delayed(Duration.zero, _startEngine);
      return;
    }
    late final AnimationStatusListener listener;
    listener = (status) {
      if (status == AnimationStatus.completed) {
        animation.removeStatusListener(listener);
        Future.delayed(Duration.zero, _startEngine);
      } else if (status == AnimationStatus.dismissed) {
        animation.removeStatusListener(listener);
      }
    };
    animation.addStatusListener(listener);
  }

  String _resolveTitle() {
    return mrpPlayerTitleForPath(widget.mrpPath, title: widget.title);
  }

  Future<void> _startEngine() async {
    await EmulatorSettings.instance.ensureLoaded();
    await EngineLibrary.instance.ensureLoaded();
    if (!mounted || _disposedEngine) {
      return;
    }
    final file = File(widget.mrpPath);
    if (!file.existsSync()) {
      unawaited(_setHardwareKeyCapture(false));
      setState(() => _error = 'MRP file not found:\n${widget.mrpPath}');
      return;
    }

    EmulatorRuntimeConfig runtimeConfig;
    try {
      runtimeConfig = await emulatorRuntimeConfigForMrp(
        widget.mrpPath,
        provider: widget.runtimeConfigProvider,
      );
    } catch (error, stackTrace) {
      // A future remote provider must not make a local MRP unplayable when
      // its network/config service is unavailable.
      debugPrintStack(stackTrace: stackTrace);
      debugPrint('Failed to resolve MRP runtime config: $error');
      runtimeConfig = const EmulatorRuntimeConfig();
    }
    if (!mounted || _disposedEngine) {
      return;
    }

    debugPrint('[ENGINE] mrpPath: ${widget.mrpPath}');
    debugPrint('[ENGINE] file size: ${file.lengthSync()} bytes');
    final workDir = _workDirForMrp(widget.mrpPath);
    final runtimeMrpPath = runtimeMrpPathForWorkDir(widget.mrpPath, workDir);
    final dnsMap = widget.dnsMap?.trim();
    debugPrint('[ENGINE] workDir: $workDir');
    debugPrint('[ENGINE] runtimeMrpPath: $runtimeMrpPath');
    debugPrint(
      '[ENGINE] dnsMap: '
      '${dnsMap == null || dnsMap.isEmpty ? '(empty)' : dnsMap}',
    );

    final memoryKb =
        runtimeConfig.memoryKb ?? EmulatorSettings.instance.memoryMb * 1024;
    await ErrorLog.instance.beginRun({
      'mrp': _title,
      'path': widget.mrpPath,
      'resolution': _currentResolution.label,
      'memory': memoryKb % 1024 == 0
          ? '${memoryKb ~/ 1024} MB'
          : '$memoryKb KB',
    });
    if (!mounted || _disposedEngine) {
      ErrorLog.instance.endRun();
      return;
    }

    final engine = SkyEngineEngine(
      screenWidth: _currentResolution.width,
      screenHeight: _currentResolution.height,
      motionSampleStreamFactory: Platform.isAndroid
          ? androidMotionSampleStream
          : null,
      libraryPath: EngineLibrary.instance.installed?.path,
    );

    final initRet = engine.init();
    debugPrint('[ENGINE] init() returned $initRet');
    if (initRet != 0) {
      _failStart(engine, 'Engine init failed: ${engine.lastError}');
      return;
    }

    // 应用专属配置（如 gcqdxb 的 768K）优先于用户设置。
    final memoryRet = engine.setMemoryKb(memoryKb);
    debugPrint('[ENGINE] setMemoryKb($memoryKb) returned $memoryRet');
    if (memoryRet != 0) {
      // 设置失败时引擎沿用默认内存，不阻断启动。
      debugPrint('[ENGINE] set memory failed: ${engine.lastError}');
    }

    final deviceDateRet = engine.setDeviceDate(runtimeConfig.deviceDate);
    debugPrint(
      '[ENGINE] setDeviceDate(${runtimeConfig.deviceDate}) returned '
      '$deviceDateRet',
    );
    if (deviceDateRet != 0) {
      // Keep the existing startup behavior for older native libraries while
      // making the failure visible in logs. The native API validates dates.
      debugPrint('[ENGINE] set device date failed: ${engine.lastError}');
    }

    final imageModeRet = engine.setImageProcessingMode(_imageProcessingMode);
    if (imageModeRet != 0) {
      _failStart(engine, 'Set image processing failed: ${engine.lastError}');
      return;
    }

    final startRet = engine.start(
      runtimeMrpPath,
      workDir: workDir,
      dnsMap: dnsMap,
    );
    debugPrint('[ENGINE] start() returned $startRet');
    if (startRet != 0) {
      _failStart(engine, 'Engine start failed: ${engine.lastError}');
      return;
    }

    engine.onEditRequest.listen((_) {
      if (identical(_engine, engine)) {
        _showEditDialog();
      }
    });
    engine.onShakeRequest.listen((request) {
      if (identical(_engine, engine)) {
        unawaited(_handleEngineVibrationRequest(request));
      }
    });
    final runTime = Stopwatch()..start();
    engine.onExit.listen((_) {
      if (identical(_engine, engine)) {
        _reportExit(engine, runTime.elapsed);
        _closePlayer();
      }
    });
    engine.onScreenGeometryChanged.listen((geometry) {
      if (identical(_engine, engine)) {
        unawaited(
          AndroidScreenOrientation.setEngineRotation(
            geometry.rotation,
            landscape: _isLandscapeRotation(engine, geometry.rotation),
          ),
        );
      }
    });
    setState(() => _engine = engine);
    _watchBlankScreen(engine);
    _watchRelatedMrps(engine);
    unawaited(
      AndroidScreenOrientation.setEngineRotation(
        engine.screenRotation,
        landscape: _isLandscapeRotation(engine, engine.screenRotation),
      ),
    );
    if (!_appInForeground) {
      engine.pause();
      unawaited(_cancelEngineVibration());
    }
    _keyboardFocusNode.requestFocus();
  }

  void _failStart(SkyEngineEngine engine, String message) {
    _syncRelatedMrps(engine);
    unawaited(ErrorLog.instance.record(ErrorLogKind.start, message));
    ErrorLog.instance.endRun();
    unawaited(_setHardwareKeyCapture(false));
    setState(() => _error = message);
    engine.dispose();
  }

  void _reportExit(SkyEngineEngine engine, Duration runTime) {
    _syncRelatedMrps(engine);
    final error = engine.runtimeError;
    if (error != null) {
      unawaited(
        ErrorLog.instance.record(
          ErrorLogKind.engine,
          '$error\n(after ${runTime.inSeconds} s)',
        ),
      );
      showErrorLogSaved(context, context.l10n.mrpCrashedLogSaved);
    } else if (runTime < _earlyExitLimit) {
      // The user may just have closed it, so this is not worth a message.
      unawaited(
        ErrorLog.instance.record(
          ErrorLogKind.earlyExit,
          'The MRP exited ${runTime.inMilliseconds} ms after it was started',
        ),
      );
    }
  }

  void _watchBlankScreen(SkyEngineEngine engine) {
    final monitor = BlankScreenMonitor();
    var updates = 0;
    engine.onScreenUpdate.listen((_) => updates++);
    _blankScreenTimer?.cancel();
    _blankScreenTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      final screen = _appInForeground && !_editDialogOpen
          ? engine.getScreenRGBA()
          : null;
      if (screen == null) return;
      final color = monitor.sample(screen);
      if (color == null) return;
      timer.cancel();
      _syncRelatedMrps(engine);
      unawaited(
        ErrorLog.instance.record(
          ErrorLogKind.blankScreen,
          'The screen has only shown '
          '#${color.toRadixString(16).padLeft(6, '0')} for '
          '${BlankScreenMonitor.threshold} s\n'
          '(${timer.tick} s after start, $updates screen updates, '
          'last error: ${engine.lastError})',
        ),
      );
    });
  }

  /// MRPs start each other, so the one that fails may not be the one that was
  /// started. The engine is asked often, so that a crash report still has the
  /// MRP that was started just before.
  void _watchRelatedMrps(SkyEngineEngine engine) {
    _relatedMrpTimer?.cancel();
    _relatedMrpTimer = Timer.periodic(
      const Duration(milliseconds: 500),
      (_) => _syncRelatedMrps(engine),
    );
  }

  void _syncRelatedMrps(SkyEngineEngine engine) {
    ErrorLog.instance.updateRelatedMrps(engine.packages);
  }

  bool _isLandscapeRotation(SkyEngineEngine engine, int rotation) {
    if (engine.panelScreenWidth == engine.panelScreenHeight) {
      return engine.screenWidth > engine.screenHeight;
    }
    final panelIsLandscape = engine.panelScreenWidth > engine.panelScreenHeight;
    return panelIsLandscape != rotation.isOdd;
  }

  String _workDirForMrp(String mrpPath) {
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      return File(Platform.resolvedExecutable).parent.path;
    }

    final mrpParent = File(mrpPath).parent;
    if (mrpParent.path.split(Platform.pathSeparator).last.toLowerCase() ==
        'mythroad') {
      return mrpParent.parent.path;
    }
    return mrpParent.path;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _hardwareKeysChannel.setMethodCallHandler(null);
    unawaited(_setHardwareKeyCapture(false));
    if (_isFullscreen) {
      unawaited(_setSystemUiFullscreen(false));
    }
    _shutdownEngine();
    _keyboardFocusNode.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final engine = _engine;
    switch (state) {
      case AppLifecycleState.resumed:
        _appInForeground = true;
        ErrorLog.instance.resumeRun();
        engine?.resume();
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        _appInForeground = false;
        engine?.pause();
        ErrorLog.instance.suspendRun();
        unawaited(_cancelEngineVibration());
      case AppLifecycleState.inactive:
        // Android emits inactive briefly while opening system UI. Keep the VM
        // alive until hidden/paused so notification and installer transitions
        // do not interrupt a running MRP.
        break;
    }
  }

  @override
  Future<AppExitResponse> didRequestAppExit() async {
    // Closing the desktop window ends the process without disposing the page.
    ErrorLog.instance.endRun();
    return AppExitResponse.exit;
  }

  Future<void> _handleHardwareKeyCall(MethodCall call) async {
    final keyCode = call.arguments;
    if (keyCode is! int) {
      return;
    }

    final engine = _engine;
    if (engine == null) {
      return;
    }

    switch (call.method) {
      case 'keyDown':
        engine.sendKeyDown(keyCode);
      case 'keyUp':
        engine.sendKeyUp(keyCode);
    }
  }

  Future<void> _setHardwareKeyCapture(bool enabled) async {
    if (!Platform.isAndroid) {
      return;
    }

    try {
      await _hardwareKeysChannel.invokeMethod<void>('setEnabled', enabled);
    } on PlatformException catch (error) {
      debugPrint(
        '[ENGINE] hardware key capture failed: '
        '${error.code}, ${error.message}, ${error.details}',
      );
    } on MissingPluginException catch (error) {
      debugPrint('[ENGINE] hardware key capture channel missing: $error');
    } catch (error, stackTrace) {
      debugPrintStack(stackTrace: stackTrace);
      debugPrint('[ENGINE] hardware key capture failed: $error');
    }
  }

  int? _keyCodeForKeyEvent(KeyEvent event) {
    final character = event.character;
    if (character != null && character.length == 1) {
      final keyCode = _keyCodeForCharacter(character);
      if (keyCode != null) {
        return keyCode;
      }
    }
    return _keyCodeForLogicalKey(event.logicalKey);
  }

  int? _keyCodeForCharacter(String character) {
    return switch (character) {
      '0' => SkyEngineKey.key0,
      '1' => SkyEngineKey.key1,
      '2' => SkyEngineKey.key2,
      '3' => SkyEngineKey.key3,
      '4' => SkyEngineKey.key4,
      '5' => SkyEngineKey.key5,
      '6' => SkyEngineKey.key6,
      '7' => SkyEngineKey.key7,
      '8' => SkyEngineKey.key8,
      '9' => SkyEngineKey.key9,
      '*' => SkyEngineKey.star,
      '#' => SkyEngineKey.pound,
      _ => null,
    };
  }

  int? _keyCodeForLogicalKey(LogicalKeyboardKey key) {
    if (key == LogicalKeyboardKey.arrowUp || key == LogicalKeyboardKey.keyW) {
      return SkyEngineKey.up;
    }
    if (key == LogicalKeyboardKey.arrowDown || key == LogicalKeyboardKey.keyS) {
      return SkyEngineKey.down;
    }
    if (key == LogicalKeyboardKey.arrowLeft || key == LogicalKeyboardKey.keyA) {
      return SkyEngineKey.left;
    }
    if (key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.keyD) {
      return SkyEngineKey.right;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      return SkyEngineKey.select;
    }
    if (key == LogicalKeyboardKey.keyQ) {
      return SkyEngineKey.softLeft;
    }
    if (key == LogicalKeyboardKey.keyE) {
      return SkyEngineKey.softRight;
    }
    if (key == LogicalKeyboardKey.digit0 || key == LogicalKeyboardKey.numpad0) {
      return SkyEngineKey.key0;
    }
    if (key == LogicalKeyboardKey.digit1 || key == LogicalKeyboardKey.numpad1) {
      return SkyEngineKey.key1;
    }
    if (key == LogicalKeyboardKey.digit2 || key == LogicalKeyboardKey.numpad2) {
      return SkyEngineKey.key2;
    }
    if (key == LogicalKeyboardKey.digit3 || key == LogicalKeyboardKey.numpad3) {
      return SkyEngineKey.key3;
    }
    if (key == LogicalKeyboardKey.digit4 || key == LogicalKeyboardKey.numpad4) {
      return SkyEngineKey.key4;
    }
    if (key == LogicalKeyboardKey.digit5 || key == LogicalKeyboardKey.numpad5) {
      return SkyEngineKey.key5;
    }
    if (key == LogicalKeyboardKey.digit6 || key == LogicalKeyboardKey.numpad6) {
      return SkyEngineKey.key6;
    }
    if (key == LogicalKeyboardKey.digit7 || key == LogicalKeyboardKey.numpad7) {
      return SkyEngineKey.key7;
    }
    if (key == LogicalKeyboardKey.digit8 || key == LogicalKeyboardKey.numpad8) {
      return SkyEngineKey.key8;
    }
    if (key == LogicalKeyboardKey.digit9 || key == LogicalKeyboardKey.numpad9) {
      return SkyEngineKey.key9;
    }
    if (key == LogicalKeyboardKey.asterisk ||
        key == LogicalKeyboardKey.numpadMultiply) {
      return SkyEngineKey.star;
    }
    if (key == LogicalKeyboardKey.numberSign) {
      return SkyEngineKey.pound;
    }
    return null;
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    final engine = _engine;
    if (engine == null) {
      return KeyEventResult.ignored;
    }

    if (event is KeyDownEvent) {
      final pressedKeyCode = _pressedKeyboardKeys[event.physicalKey];
      if (pressedKeyCode != null) {
        return KeyEventResult.handled;
      }
      final keyCode = _keyCodeForKeyEvent(event);
      if (keyCode == null) {
        return KeyEventResult.ignored;
      }
      _pressedKeyboardKeys[event.physicalKey] = keyCode;
      engine.sendKeyDown(keyCode);
      return KeyEventResult.handled;
    }

    if (event is KeyRepeatEvent) {
      final keyCode =
          _pressedKeyboardKeys[event.physicalKey] ?? _keyCodeForKeyEvent(event);
      return keyCode == null ? KeyEventResult.ignored : KeyEventResult.handled;
    }

    if (event is KeyUpEvent) {
      final keyCode =
          _pressedKeyboardKeys.remove(event.physicalKey) ??
          _keyCodeForKeyEvent(event);
      if (keyCode == null) {
        return KeyEventResult.ignored;
      }
      engine.sendKeyUp(keyCode);
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  void _releasePressedKeyboardKeys() {
    final engine = _engine;
    if (engine != null) {
      for (final keyCode in _pressedKeyboardKeys.values) {
        engine.sendKeyUp(keyCode);
      }
    }
    _pressedKeyboardKeys.clear();
  }

  void _handleKeyboardFocusChange(bool hasFocus) {
    if (!hasFocus) {
      _releasePressedKeyboardKeys();
    }
  }

  Future<void> _showEditDialog() async {
    _releasePressedKeyboardKeys();
    await _setHardwareKeyCapture(false);
    if (!mounted || _disposedEngine) {
      return;
    }
    _editDialogOpen = true;
    final result = await showDialog<String>(
      context: context,
      builder: (_) =>
          _EditTextDialog(initialText: _engine?.getEditText() ?? ''),
    );
    _editDialogOpen = false;

    if (mounted && !_disposedEngine) {
      unawaited(_setHardwareKeyCapture(true));
      _keyboardFocusNode.requestFocus();
    }

    if (result != null) {
      _engine?.confirmEdit(result);
    } else {
      _engine?.cancelEdit();
    }
  }

  void _closePlayer() {
    if (_exiting || !mounted) return;
    _exiting = true;
    if (_isFullscreen) {
      setState(() => _isFullscreen = false);
      unawaited(_setSystemUiFullscreen(false));
    }
    _shutdownEngine();
    _schedulePlayerPop();
  }

  void _handleBack() {
    if (_exiting || !mounted) {
      return;
    }
    _exiting = true;
    if (_isFullscreen) {
      setState(() => _isFullscreen = false);
      unawaited(_setSystemUiFullscreen(false));
    }
    _shutdownEngine();
    _schedulePlayerPop();
  }

  void _schedulePlayerPop() {
    // Engine exit events can arrive when no further frame will be rendered.
    scheduleMicrotask(() {
      if (mounted) {
        Navigator.of(context).pop();
      }
    });
  }

  void _shutdownEngine() {
    if (_disposedEngine) {
      return;
    }
    _disposedEngine = true;
    unawaited(_cancelEngineVibration());
    unawaited(_setHardwareKeyCapture(false));
    unawaited(AndroidScreenOrientation.clearEngineRotation());
    _releasePressedKeyboardKeys();
    _blankScreenTimer?.cancel();
    _relatedMrpTimer?.cancel();
    final engine = _engine;
    _engine = null;
    engine?.dispose();
    ErrorLog.instance.endRun();
  }

  void _disposeCurrentEngineForRestart() {
    unawaited(_cancelEngineVibration());
    unawaited(_setHardwareKeyCapture(false));
    _releasePressedKeyboardKeys();
    _blankScreenTimer?.cancel();
    _relatedMrpTimer?.cancel();
    final engine = _engine;
    _engine = null;
    engine?.dispose();
    ErrorLog.instance.endRun();
  }

  void _handleMenuAction(_PlayerMenuAction action) {
    switch (action) {
      case _PlayerMenuAction.toggleFullscreen:
        unawaited(_setFullscreen(!_isFullscreen));
      case _PlayerMenuAction.switchKeyboard:
        unawaited(_showKeyboardDialog());
      case _PlayerMenuAction.switchResolution:
        unawaited(_showResolutionDialog());
      case _PlayerMenuAction.switchImageProcessing:
        unawaited(_showImageProcessingDialog());
    }
  }

  Future<void> _setFullscreen(bool enabled) async {
    if (!mounted || _isFullscreen == enabled) {
      _keyboardFocusNode.requestFocus();
      return;
    }
    setState(() => _isFullscreen = enabled);
    await _setSystemUiFullscreen(enabled);
    if (mounted) {
      _keyboardFocusNode.requestFocus();
    }
  }

  Future<void> _setSystemUiFullscreen(bool enabled) async {
    try {
      if (enabled) {
        await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      } else {
        await SystemChrome.setEnabledSystemUIMode(
          SystemUiMode.manual,
          overlays: SystemUiOverlay.values,
        );
      }
    } on PlatformException catch (error) {
      debugPrint(
        '[ENGINE] set fullscreen system UI failed: '
        '${error.code}, ${error.message}, ${error.details}',
      );
    } catch (error, stackTrace) {
      debugPrintStack(stackTrace: stackTrace);
      debugPrint('[ENGINE] set fullscreen system UI failed: $error');
    }
  }

  Future<void> _showKeyboardDialog() async {
    final selected = await showDialog<KeypadMode>(
      context: context,
      builder: (ctx) {
        return SimpleDialog(
          title: Text(ctx.l10n.switchKeypad),
          children: [
            for (final mode in KeypadMode.values)
              SimpleDialogOption(
                onPressed: () => Navigator.of(ctx).pop(mode),
                child: Row(
                  children: [
                    SizedBox(
                      width: 32,
                      child: mode == _keypadMode
                          ? const Icon(Icons.check, size: 20)
                          : null,
                    ),
                    Text(mode.localizedLabel(ctx.l10n)),
                  ],
                ),
              ),
          ],
        );
      },
    );

    if (!mounted || selected == null || selected == _keypadMode) {
      _keyboardFocusNode.requestFocus();
      return;
    }
    setState(() => _keypadMode = selected);
    widget.onKeypadModeChanged?.call(selected);
    _keyboardFocusNode.requestFocus();
  }

  List<MrpResolution> get _resolutionOptions {
    if (kCommonMrpResolutions.contains(_currentResolution)) {
      return kCommonMrpResolutions;
    }
    return [_currentResolution, ...kCommonMrpResolutions];
  }

  Future<void> _showResolutionDialog() async {
    final selected = await showDialog<MrpResolution>(
      context: context,
      builder: (ctx) {
        return SimpleDialog(
          title: Text(ctx.l10n.switchResolution),
          children: [
            for (final resolution in _resolutionOptions)
              SimpleDialogOption(
                onPressed: () => Navigator.of(ctx).pop(resolution),
                child: Row(
                  children: [
                    SizedBox(
                      width: 32,
                      child: resolution == _currentResolution
                          ? const Icon(Icons.check, size: 20)
                          : null,
                    ),
                    Text(resolution.label),
                  ],
                ),
              ),
          ],
        );
      },
    );

    if (!mounted || selected == null || selected == _currentResolution) {
      _keyboardFocusNode.requestFocus();
      return;
    }
    _restartEngineWithResolution(selected);
  }

  void _restartEngineWithResolution(MrpResolution resolution) {
    // skyengine_api_init() owns the screen buffer size, so changing resolution must
    // recreate the engine before start() instead of only resizing the widget.
    _disposeCurrentEngineForRestart();
    setState(() {
      _currentResolution = resolution;
      _error = null;
    });
    widget.onResolutionChanged?.call(resolution.label);
    unawaited(_setHardwareKeyCapture(true));
    Future.delayed(Duration.zero, _startEngine);
    _keyboardFocusNode.requestFocus();
  }

  Future<void> _showImageProcessingDialog() async {
    final selected = await showDialog<SkyEngineImageProcessingMode>(
      context: context,
      builder: (ctx) {
        return SimpleDialog(
          title: Text(ctx.l10n.imageProcessingMode),
          children: [
            for (final mode in SkyEngineImageProcessingMode.values)
              SimpleDialogOption(
                onPressed: () => Navigator.of(ctx).pop(mode),
                child: Row(
                  children: [
                    SizedBox(
                      width: 32,
                      child: mode == _imageProcessingMode
                          ? const Icon(Icons.check, size: 20)
                          : null,
                    ),
                    Text(mode.label),
                  ],
                ),
              ),
          ],
        );
      },
    );

    if (!mounted || selected == null || selected == _imageProcessingMode) {
      _keyboardFocusNode.requestFocus();
      return;
    }

    final engine = _engine;
    if (engine != null && engine.setImageProcessingMode(selected) != 0) {
      setState(
        () => _error = 'Set image processing failed: ${engine.lastError}',
      );
      _keyboardFocusNode.requestFocus();
      return;
    }

    setState(() => _imageProcessingMode = selected);
    engine?.requestScreenRefresh();
    _keyboardFocusNode.requestFocus();
  }

  Future<void> _vibrateVirtualKey() async {
    final now = DateTime.now();
    final last = _lastVirtualKeyHapticAt;
    if (last != null && now.difference(last) < _virtualKeyHapticDebounce) {
      return;
    }
    if (!Platform.isAndroid) {
      return;
    }
    _lastVirtualKeyHapticAt = now;

    try {
      await _hapticsChannel.invokeMethod<void>('virtualKeyVibrate');
    } on PlatformException catch (error) {
      debugPrint(
        '[ENGINE] virtual key vibration failed: '
        '${error.code}, ${error.message}, ${error.details}',
      );
    } on MissingPluginException catch (error) {
      debugPrint('[ENGINE] virtual key vibration channel missing: $error');
    } catch (error, stackTrace) {
      debugPrintStack(stackTrace: stackTrace);
      debugPrint('[ENGINE] virtual key vibration failed: $error');
    }
  }

  Future<void> _handleEngineVibrationRequest(int request) async {
    try {
      await _engineVibration.handleRequest(request);
    } on PlatformException catch (error) {
      debugPrint(
        '[ENGINE] vibration request failed: '
        '${error.code}, ${error.message}, ${error.details}',
      );
    } on MissingPluginException catch (error) {
      debugPrint('[ENGINE] vibration channel missing: $error');
    } catch (error, stackTrace) {
      debugPrintStack(stackTrace: stackTrace);
      debugPrint('[ENGINE] vibration request failed: $error');
    }
  }

  Future<void> _cancelEngineVibration() async {
    try {
      await _engineVibration.cancel();
    } catch (error, stackTrace) {
      debugPrintStack(stackTrace: stackTrace);
      debugPrint('[ENGINE] cancel vibration failed: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLandscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    return PopScope(
      canPop: !_isFullscreen,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _isFullscreen) {
          unawaited(_setFullscreen(false));
          return;
        }
        if (didPop) {
          _shutdownEngine();
        }
      },
      child: Scaffold(
        appBar: _isFullscreen || isLandscape ? null : _buildAppBar(),
        body: Focus(
          focusNode: _keyboardFocusNode,
          autofocus: true,
          onKeyEvent: _handleKeyEvent,
          onFocusChange: _handleKeyboardFocusChange,
          child: Stack(
            children: [
              ColoredBox(
                color: _isFullscreen
                    ? Colors.black
                    : Theme.of(context).scaffoldBackgroundColor,
                child: _buildPlayerBody(),
              ),
              if (isLandscape)
                _buildLandscapeNavigationControls()
              else if (_isFullscreen)
                _buildFullscreenExitButton(),
            ],
          ),
        ),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      title: Text(_title),
      leading: BackButton(
        key: const ValueKey('mrp-player-back'),
        onPressed: _handleBack,
      ),
      actions: [_buildMoreButton()],
    );
  }

  Widget _buildLandscapeNavigationControls() {
    return Positioned.fill(
      child: SafeArea(
        minimum: const EdgeInsets.all(8),
        child: Stack(
          children: [
            Align(
              alignment: Alignment.topLeft,
              child: Material(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(4),
                child: IconButton(
                  key: const ValueKey('mrp-player-back'),
                  tooltip: context.l10n.back,
                  color: Colors.white,
                  icon: const Icon(Icons.arrow_back),
                  onPressed: _handleBack,
                ),
              ),
            ),
            Align(
              alignment: Alignment.topRight,
              child: Material(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(4),
                child: _buildMoreButton(iconColor: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMoreButton({Color? iconColor}) {
    return PopupMenuButton<_PlayerMenuAction>(
      tooltip: context.l10n.more,
      iconColor: iconColor,
      icon: const Icon(Icons.more_vert),
      onSelected: _handleMenuAction,
      itemBuilder: (_) => _buildPlayerMenuItems(),
    );
  }

  List<PopupMenuEntry<_PlayerMenuAction>> _buildPlayerMenuItems() {
    return [
      PopupMenuItem(
        value: _PlayerMenuAction.toggleFullscreen,
        child: Row(
          children: [
            Icon(_isFullscreen ? Icons.fullscreen_exit : Icons.fullscreen),
            const SizedBox(width: 12),
            Text(
              _isFullscreen
                  ? context.l10n.exitFullscreen
                  : context.l10n.enterFullscreen,
            ),
          ],
        ),
      ),
      PopupMenuItem(
        value: _PlayerMenuAction.switchKeyboard,
        child: Row(
          children: [
            Icon(
              _keypadMode == KeypadMode.none
                  ? Icons.keyboard_hide
                  : Icons.keyboard,
            ),
            const SizedBox(width: 12),
            Text(context.l10n.switchKeypad),
          ],
        ),
      ),
      PopupMenuItem(
        value: _PlayerMenuAction.switchResolution,
        child: Row(
          children: [
            const Icon(Icons.aspect_ratio),
            const SizedBox(width: 12),
            Text(context.l10n.switchResolution),
          ],
        ),
      ),
      PopupMenuItem(
        value: _PlayerMenuAction.switchImageProcessing,
        child: Row(
          children: [
            const Icon(Icons.image),
            const SizedBox(width: 12),
            Text(
              context.l10n.imageProcessingModeValue(_imageProcessingMode.label),
            ),
          ],
        ),
      ),
    ];
  }

  Widget _buildPlayerBody() {
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 48, color: Colors.red),
              const SizedBox(height: 16),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: TextStyle(color: _isFullscreen ? Colors.white : null),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _handleBack,
                child: Text(context.l10n.back),
              ),
            ],
          ),
        ),
      );
    }

    if (_engine == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final engine = _engine!;
    return StreamBuilder<SkyEngineScreenGeometry>(
      stream: engine.onScreenGeometryChanged,
      initialData: engine.screenGeometry,
      builder: (context, _) => LayoutBuilder(
        builder: (context, constraints) {
          final hasVirtualKeypad =
              !_isFullscreen && _keypadMode != KeypadMode.none;
          final usesLandscapeKeypad =
              hasVirtualKeypad && engine.screenWidth > engine.screenHeight;
          if (usesLandscapeKeypad) {
            return _buildLandscapePlayer(engine, constraints);
          }

          final keypadHeight = hasVirtualKeypad ? _keypadReservedHeight : 0.0;
          final gap = hasVirtualKeypad ? _keypadGap : 0.0;
          final maxScreenWidth = constraints.maxWidth;
          final maxScreenHeight = constraints.maxHeight - keypadHeight - gap;
          final maxScale = _isFullscreen ? double.infinity : 2.0;
          final scale = [
            maxScreenWidth / engine.screenWidth,
            maxScreenHeight > 0 ? maxScreenHeight / engine.screenHeight : 0.1,
            maxScale,
          ].reduce((a, b) => a < b ? a : b);
          final screenWidth = engine.screenWidth * scale;
          final screenHeight = engine.screenHeight * scale;

          return Align(
            alignment: _isFullscreen ? Alignment.center : Alignment.topCenter,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SkyEngineWidget(
                  engine: engine,
                  width: screenWidth,
                  height: screenHeight,
                ),
                if (hasVirtualKeypad) ...[
                  SizedBox(height: gap),
                  _buildKeypad(),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildLandscapePlayer(
    SkyEngineEngine engine,
    BoxConstraints constraints,
  ) {
    final sideWidth = (constraints.maxWidth * 0.2).clamp(
      _landscapeKeypadMinWidth,
      _landscapeKeypadMaxWidth,
    );
    final maxScreenWidth =
        constraints.maxWidth - sideWidth * 2 - _landscapeKeypadGap * 2;
    final maxScale = _isFullscreen ? double.infinity : 2.0;
    final scale = [
      maxScreenWidth > 0 ? maxScreenWidth / engine.screenWidth : 0.1,
      constraints.maxHeight > 0
          ? constraints.maxHeight / engine.screenHeight
          : 0.1,
      maxScale,
    ].reduce((a, b) => a < b ? a : b);
    final screenWidth = engine.screenWidth * scale;
    final screenHeight = engine.screenHeight * scale;

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        _buildLandscapeKeypadSide(
          width: sideWidth,
          height: constraints.maxHeight,
          child: _buildLandscapeLeftKeypad(sideWidth),
        ),
        const SizedBox(width: _landscapeKeypadGap),
        SkyEngineWidget(
          engine: engine,
          width: screenWidth,
          height: screenHeight,
        ),
        const SizedBox(width: _landscapeKeypadGap),
        _buildLandscapeKeypadSide(
          width: sideWidth,
          height: constraints.maxHeight,
          child: _buildLandscapeRightKeypad(sideWidth),
        ),
      ],
    );
  }

  Widget _buildLandscapeKeypadSide({
    required double width,
    required double height,
    required Widget child,
  }) {
    return SizedBox(
      width: width,
      height: height,
      child: FittedBox(fit: BoxFit.scaleDown, child: child),
    );
  }

  Widget _buildLandscapeLeftKeypad(double sideWidth) {
    final threeColumnButtonWidth =
        (sideWidth - _landscapeKeypadColumnGap * 2) / 3;
    final twoColumnButtonWidth = (sideWidth - _landscapeKeypadColumnGap) / 2;
    return switch (_keypadMode) {
      KeypadMode.directional => _buildDirectionalPad(
        buttonWidth: threeColumnButtonWidth,
        columnGap: _landscapeKeypadColumnGap,
      ),
      KeypadMode.joystick => _buildJoystick(),
      KeypadMode.numeric => _buildNumericKeypadHalf(const [
        [('1', SkyEngineKey.key1), ('2', SkyEngineKey.key2)],
        [('4', SkyEngineKey.key4), ('5', SkyEngineKey.key5)],
        [('7', SkyEngineKey.key7), ('8', SkyEngineKey.key8)],
        [('*', SkyEngineKey.star), ('0', SkyEngineKey.key0)],
      ], buttonWidth: twoColumnButtonWidth),
      KeypadMode.full => _buildDirectionalKeypad(
        buttonWidth: threeColumnButtonWidth,
        columnGap: _landscapeKeypadColumnGap,
      ),
      KeypadMode.none => const SizedBox.shrink(),
    };
  }

  Widget _buildLandscapeRightKeypad(double sideWidth) {
    final threeColumnButtonWidth =
        (sideWidth - _landscapeKeypadColumnGap * 2) / 3;
    return switch (_keypadMode) {
      KeypadMode.directional => _buildSoftKeypad(),
      KeypadMode.joystick => _buildJoystickConfirmKey(),
      KeypadMode.numeric => _buildNumericKeypadHalf(const [
        [('3', SkyEngineKey.key3)],
        [('6', SkyEngineKey.key6)],
        [('9', SkyEngineKey.key9)],
        [('#', SkyEngineKey.pound)],
      ], buttonWidth: threeColumnButtonWidth),
      KeypadMode.full => _buildNumericKeypad(
        buttonWidth: threeColumnButtonWidth,
        columnGap: _landscapeKeypadColumnGap,
      ),
      KeypadMode.none => const SizedBox.shrink(),
    };
  }

  Widget _buildDirectionalPad({
    required double buttonWidth,
    required double columnGap,
  }) {
    return SizedBox(
      width: buttonWidth * 3 + columnGap * 2,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _keypadRow([
            SizedBox(width: buttonWidth),
            _keyButton(context.l10n.up, SkyEngineKey.up, width: buttonWidth),
            SizedBox(width: buttonWidth),
          ], columnGap: columnGap),
          const SizedBox(height: _keypadRowGap),
          _keypadRow([
            _keyButton(
              context.l10n.left,
              SkyEngineKey.left,
              width: buttonWidth,
            ),
            _keyButton(
              context.l10n.confirm,
              SkyEngineKey.select,
              width: buttonWidth,
            ),
            _keyButton(
              context.l10n.right,
              SkyEngineKey.right,
              width: buttonWidth,
            ),
          ], columnGap: columnGap),
          const SizedBox(height: _keypadRowGap),
          _keypadRow([
            SizedBox(width: buttonWidth),
            _keyButton(
              context.l10n.down,
              SkyEngineKey.down,
              width: buttonWidth,
            ),
            SizedBox(width: buttonWidth),
          ], columnGap: columnGap),
        ],
      ),
    );
  }

  Widget _buildSoftKeypad() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _keyButton(context.l10n.leftSoftKey, SkyEngineKey.softLeft),
        const SizedBox(height: _keypadRowGap),
        _keyButton(context.l10n.rightSoftKey, SkyEngineKey.softRight),
      ],
    );
  }

  Widget _buildNumericKeypadHalf(
    List<List<(String, int)>> rows, {
    required double buttonWidth,
  }) {
    return SizedBox(
      width: buttonWidth * 2 + _landscapeKeypadColumnGap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            _keypadRow([
              for (final key in rows[i])
                _keyButton(key.$1, key.$2, width: buttonWidth),
            ], columnGap: _landscapeKeypadColumnGap),
            if (i < rows.length - 1) const SizedBox(height: _keypadRowGap),
          ],
        ],
      ),
    );
  }

  Widget _buildFullscreenExitButton() {
    return Positioned(
      top: 0,
      right: 0,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Material(
            color: Colors.black54,
            borderRadius: BorderRadius.circular(4),
            child: IconButton(
              tooltip: context.l10n.exitFullscreen,
              color: Colors.white,
              icon: const Icon(Icons.fullscreen_exit),
              onPressed: () => unawaited(_setFullscreen(false)),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildKeypad() {
    return switch (_keypadMode) {
      KeypadMode.directional => _buildDirectionalKeypad(),
      KeypadMode.joystick => _buildJoystickKeypad(),
      KeypadMode.numeric => _buildNumericKeypad(),
      KeypadMode.full => _buildFullKeypad(),
      KeypadMode.none => const SizedBox.shrink(),
    };
  }

  Widget _buildJoystickKeypad() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildJoystick(),
        const SizedBox(width: _joystickActionGap),
        _buildJoystickConfirmKey(),
      ],
    );
  }

  Widget _buildJoystick() {
    return VirtualJoystick(
      size: _joystickSize,
      onDirectionPressed: (direction) {
        unawaited(_vibrateVirtualKey());
        _engine?.sendKeyDown(_keyCodeForJoystickDirection(direction));
      },
      onDirectionReleased: (direction) {
        _engine?.sendKeyUp(_keyCodeForJoystickDirection(direction));
      },
    );
  }

  Widget _buildJoystickConfirmKey() {
    return VirtualJoystickConfirmButton(
      size: _keypadButtonWidth,
      onPressed: () {
        unawaited(_vibrateVirtualKey());
        _engine?.sendKeyDown(SkyEngineKey.select);
      },
      onReleased: () => _engine?.sendKeyUp(SkyEngineKey.select),
    );
  }

  int _keyCodeForJoystickDirection(JoystickDirection direction) {
    return switch (direction) {
      JoystickDirection.up => SkyEngineKey.up,
      JoystickDirection.down => SkyEngineKey.down,
      JoystickDirection.left => SkyEngineKey.left,
      JoystickDirection.right => SkyEngineKey.right,
    };
  }

  Widget _buildDirectionalKeypad({
    double buttonWidth = _keypadButtonWidth,
    double columnGap = _keypadColumnGap,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _keypadRow([
          _keyButton(
            context.l10n.leftSoftKey,
            SkyEngineKey.softLeft,
            width: buttonWidth,
          ),
          _keyButton(context.l10n.up, SkyEngineKey.up, width: buttonWidth),
          _keyButton(
            context.l10n.rightSoftKey,
            SkyEngineKey.softRight,
            width: buttonWidth,
          ),
        ], columnGap: columnGap),
        const SizedBox(height: _keypadRowGap),
        _keypadRow([
          _keyButton(context.l10n.left, SkyEngineKey.left, width: buttonWidth),
          _keyButton(
            context.l10n.confirm,
            SkyEngineKey.select,
            width: buttonWidth,
          ),
          _keyButton(
            context.l10n.right,
            SkyEngineKey.right,
            width: buttonWidth,
          ),
        ], columnGap: columnGap),
        const SizedBox(height: _keypadRowGap),
        _keypadRow([
          SizedBox(width: buttonWidth),
          _keyButton(context.l10n.down, SkyEngineKey.down, width: buttonWidth),
          SizedBox(width: buttonWidth),
        ], columnGap: columnGap),
      ],
    );
  }

  Widget _buildNumericKeypad({
    double buttonWidth = _keypadButtonWidth,
    double columnGap = _keypadColumnGap,
  }) {
    const keys = [
      [
        ('1', SkyEngineKey.key1),
        ('2', SkyEngineKey.key2),
        ('3', SkyEngineKey.key3),
      ],
      [
        ('4', SkyEngineKey.key4),
        ('5', SkyEngineKey.key5),
        ('6', SkyEngineKey.key6),
      ],
      [
        ('7', SkyEngineKey.key7),
        ('8', SkyEngineKey.key8),
        ('9', SkyEngineKey.key9),
      ],
      [
        ('*', SkyEngineKey.star),
        ('0', SkyEngineKey.key0),
        ('#', SkyEngineKey.pound),
      ],
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final row in keys) ...[
          _keypadRow([
            for (final key in row)
              _keyButton(key.$1, key.$2, width: buttonWidth),
          ], columnGap: columnGap),
          if (row != keys.last) const SizedBox(height: _keypadRowGap),
        ],
      ],
    );
  }

  Widget _buildFullKeypad() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final availableButtonWidth = constraints.maxWidth.isFinite
            ? (constraints.maxWidth -
                      _fullKeypadSectionGap -
                      _fullKeypadColumnGap * 4) /
                  6
            : _keypadButtonWidth;
        final buttonWidth = availableButtonWidth.clamp(1.0, _keypadButtonWidth);

        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            _buildDirectionalKeypad(
              buttonWidth: buttonWidth,
              columnGap: _fullKeypadColumnGap,
            ),
            const SizedBox(width: _fullKeypadSectionGap),
            _buildNumericKeypad(
              buttonWidth: buttonWidth,
              columnGap: _fullKeypadColumnGap,
            ),
          ],
        );
      },
    );
  }

  Widget _keypadRow(
    List<Widget> children, {
    double columnGap = _keypadColumnGap,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) SizedBox(width: columnGap),
          children[i],
        ],
      ],
    );
  }

  Widget _keyButton(
    String label,
    int keyCode, {
    double width = _keypadButtonWidth,
  }) {
    return GestureDetector(
      onTapDown: (_) {
        unawaited(_vibrateVirtualKey());
        _engine?.sendKeyDown(keyCode);
      },
      onTapUp: (_) => _engine?.sendKeyUp(keyCode),
      onTapCancel: () => _engine?.sendKeyUp(keyCode),
      child: Container(
        width: width,
        height: _keypadButtonHeight,
        decoration: BoxDecoration(
          color: Colors.grey[800],
          borderRadius: BorderRadius.circular(4),
        ),
        alignment: Alignment.center,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white),
          ),
        ),
      ),
    );
  }
}
