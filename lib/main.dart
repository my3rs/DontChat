import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:macos_window_utils/window_manipulator.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

import 'app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final isDesktop = Platform.isMacOS || Platform.isWindows || Platform.isLinux;
  final window = isDesktop ? WindowManager.instance.getCurrent() : null;

  if (window != null) {
    window.title = 'DontChat';
    window.setSize(const Size(1020, 700).toNative(), false);
    window.minimumSize = const Size(840, 560).toNative();
    window.center();
  }

  if (Platform.isMacOS) {
    await WindowManipulator.initialize();
    await WindowManipulator.makeTitlebarTransparent();
    await WindowManipulator.enableFullSizeContentView();
    await WindowManipulator.hideTitle();
  }

  window?.show();

  runApp(const ProviderScope(child: DontChatApp()));
}
