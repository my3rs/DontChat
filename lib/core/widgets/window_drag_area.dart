import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

import '../window/settings_window_service.dart';

/// 桌面端自定义透明标题栏的通用窗口拖拽与双击缩放区域。
///
/// 推荐置于标题栏 `Stack` 底层（`Positioned.fill`），让上层具备
/// `HitTestBehavior.opaque` 的交互控件自然拦截自身点击手势，其余空白区零盲区响应拖拽。
class WindowDragArea extends StatelessWidget {
  const WindowDragArea({
    super.key,
    this.isStandaloneSettingsWindow = false,
  });

  /// 是否渲染在独立的 macOS 原生设置窗口中。
  final bool isStandaloneSettingsWindow;

  /// 仅供 Widget 测试拦截验证拖拽触发，生产环境保持为 `null`。
  @visibleForTesting
  static VoidCallback? debugOnStartDrag;

  /// 仅供 Widget 测试拦截验证双击缩放触发，生产环境保持为 `null`。
  @visibleForTesting
  static VoidCallback? debugOnToggleMaximize;

  void _startDrag() {
    if (debugOnStartDrag != null) {
      debugOnStartDrag!();
      return;
    }
    if (isStandaloneSettingsWindow) {
      unawaited(SettingsWindowService.instance.startDragging());
      return;
    }
    if (Platform.isMacOS || Platform.isWindows || Platform.isLinux) {
      try {
        WindowManager.instance.getCurrent()?.startDragging();
      } catch (_) {}
    }
  }

  void _toggleMaximize() {
    if (debugOnToggleMaximize != null) {
      debugOnToggleMaximize!();
      return;
    }
    if (isStandaloneSettingsWindow) {
      unawaited(SettingsWindowService.instance.toggleMaximize());
      return;
    }
    if (Platform.isMacOS || Platform.isWindows || Platform.isLinux) {
      try {
        final window = WindowManager.instance.getCurrent();
        if (window == null) return;
        if (window.isMaximized) {
          window.unmaximize();
        } else {
          window.maximize();
        }
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onPanStart: (_) => _startDrag(),
      onDoubleTap: _toggleMaximize,
    );
  }
}
