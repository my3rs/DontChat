import 'dart:async';
import 'dart:ui';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/window_manager.dart';

/// 负责持久化并恢复主窗口尺寸，避免每次启动都重置为默认大小。
class WindowBoundsStore {
  WindowBoundsStore._();

  static final WindowBoundsStore instance = WindowBoundsStore._();

  /// 主窗口默认尺寸（首次启动或无有效记录时使用）。
  static const Size defaultSize = Size(1020, 800);

  /// 主窗口最小尺寸。
  static const Size minSize = Size(840, 560);

  static const String _widthKey = 'dontchat_main_window_width';
  static const String _heightKey = 'dontchat_main_window_height';

  Timer? _saveDebounceTimer;
  ListenerId? _listenerId;
  Window? _attachedWindow;

  /// 读取上次保存的窗口尺寸；无有效记录时返回 [defaultSize]。
  ///
  /// 若传入 [maxSize]，会将恢复的宽高限制在 [minSize] 与 [maxSize] 之间，
  /// 防止外接大屏断开后窗口超出当前屏幕尺寸。
  Future<Size> loadSize({
    Size? maxSize,
    SharedPreferences? preferences,
  }) async {
    final prefs = preferences ?? await SharedPreferences.getInstance();
    final savedWidth = prefs.getDouble(_widthKey);
    final savedHeight = prefs.getDouble(_heightKey);
    if (savedWidth == null ||
        savedHeight == null ||
        !savedWidth.isFinite ||
        !savedHeight.isFinite ||
        savedWidth <= 0 ||
        savedHeight <= 0) {
      return clampSize(defaultSize, maxSize: maxSize);
    }
    return clampSize(Size(savedWidth, savedHeight), maxSize: maxSize);
  }

  /// 保存窗口尺寸到本地配置。
  Future<void> saveSize(
    Size size, {
    SharedPreferences? preferences,
  }) async {
    if (!size.width.isFinite ||
        !size.height.isFinite ||
        size.width < minSize.width ||
        size.height < minSize.height) {
      return;
    }
    final prefs = preferences ?? await SharedPreferences.getInstance();
    await prefs.setDouble(_widthKey, size.width);
    await prefs.setDouble(_heightKey, size.height);
  }

  /// 按最小尺寸与屏幕上限裁剪窗口尺寸。
  static Size clampSize(Size size, {Size? maxSize}) {
    final effectiveMaxWidth = (maxSize != null &&
            maxSize.width.isFinite &&
            maxSize.width >= minSize.width)
        ? maxSize.width
        : double.infinity;
    final effectiveMaxHeight = (maxSize != null &&
            maxSize.height.isFinite &&
            maxSize.height >= minSize.height)
        ? maxSize.height
        : double.infinity;

    final width = size.width.clamp(minSize.width, effectiveMaxWidth).toDouble();
    final height =
        size.height.clamp(minSize.height, effectiveMaxHeight).toDouble();
    return Size(width, height);
  }

  /// 监听主窗口尺寸变化并在拖拽结束后防抖保存，关闭前立即落盘。
  void attach(Window window) {
    detach();
    _attachedWindow = window;
    _listenerId = window.addListener((event) {
      if (event is WindowResizedEvent) {
        if (_shouldSkipPersist(window)) return;
        final nextSize = event.newSize.toSize();
        _scheduleSave(nextSize);
      } else if (event is WindowCloseRequestedEvent) {
        _saveDebounceTimer?.cancel();
        if (!_shouldSkipPersist(window)) {
          unawaited(saveSize(window.size.toSize()));
        }
      }
    });
  }

  /// 取消监听与未触发的防抖计时器。
  void detach() {
    _saveDebounceTimer?.cancel();
    _saveDebounceTimer = null;
    if (_attachedWindow != null && _listenerId != null) {
      try {
        _attachedWindow!.removeListener(_listenerId!);
      } catch (_) {}
    }
    _listenerId = null;
    _attachedWindow = null;
  }

  /// 全屏、最大化、最小化状态下不覆盖用户的常规窗口尺寸。
  bool _shouldSkipPersist(Window window) {
    try {
      return window.isFullScreen || window.isMaximized || window.isMinimized;
    } catch (_) {
      return false;
    }
  }

  void _scheduleSave(Size size) {
    _saveDebounceTimer?.cancel();
    _saveDebounceTimer = Timer(const Duration(milliseconds: 300), () {
      unawaited(saveSize(size));
    });
  }
}
