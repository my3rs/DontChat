import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

import 'app.dart';
import 'core/window/settings_window_service.dart';
import 'core/window/window_bounds_store.dart';

/// 读取主屏幕逻辑尺寸（预留顶部菜单栏与 Dock 空间），用于限制恢复窗口尺寸的上限。
Size? _primaryScreenLogicalSize() {
  final displays = WidgetsBinding.instance.platformDispatcher.displays;
  if (displays.isEmpty) return null;
  final primary = displays.first;
  if (primary.devicePixelRatio <= 0) return null;
  return Size(
    primary.size.width / primary.devicePixelRatio,
    primary.size.height / primary.devicePixelRatio - 40,
  );
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (Platform.isMacOS) {
    // macOS 无标题栏与不透明画布已在原生 MainFlutterWindow.awakeFromNib 中直接配置，
    // 此处仅注册主窗口同步通道角色，避免第三方毛玻璃视图包装带来的透明合成开销。
    SettingsWindowService.instance.configure(SettingsWindowRole.mainWindow);
  }

  final isDesktop = Platform.isMacOS || Platform.isWindows || Platform.isLinux;
  final window = isDesktop ? WindowManager.instance.getCurrent() : null;

  if (window != null) {
    final initialSize = await WindowBoundsStore.instance.loadSize(
      maxSize: _primaryScreenLogicalSize(),
    );
    window.title = 'Praxis';
    window.minimumSize = WindowBoundsStore.minSize.toNative();
    window.setSize(initialSize.toNative(), false);
    window.center();
    window.show();
    WindowBoundsStore.instance.attach(window);
  }

  runApp(const ProviderScope(child: DontChatApp()));
}

/// macOS 原生独立设置窗口的独立 Dart 引擎入口。
@pragma('vm:entry-point')
Future<void> settingsMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  SettingsWindowService.instance.configure(SettingsWindowRole.settingsWindow);
  runApp(const ProviderScope(child: SettingsWindowApp()));
}
