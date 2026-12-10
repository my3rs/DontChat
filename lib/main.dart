import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:macos_window_utils/window_manipulator.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

import 'app.dart';
import 'core/window/settings_window_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final isDesktop = Platform.isMacOS || Platform.isWindows || Platform.isLinux;
  final window = isDesktop ? WindowManager.instance.getCurrent() : null;

  if (window != null) {
    window.title = 'DontChat';
    window.setSize(const Size(1020, 720).toNative(), false);
    window.minimumSize = const Size(840, 560).toNative();
    window.center();
  }

  if (Platform.isMacOS) {
    SettingsWindowService.instance.configure(SettingsWindowRole.mainWindow);
    await WindowManipulator.initialize();
    await WindowManipulator.makeTitlebarTransparent();
    await WindowManipulator.enableFullSizeContentView();
    await WindowManipulator.hideTitle();
  }

  window?.show();

  runApp(const ProviderScope(child: DontChatApp()));
}

/// macOS 原生独立设置窗口的独立 Dart 引擎入口。
@pragma('vm:entry-point')
Future<void> settingsMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  SettingsWindowService.instance.configure(SettingsWindowRole.settingsWindow);
  runApp(const ProviderScope(child: SettingsWindowApp()));
}
