import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 当前 FlutterEngine 在多窗口架构中的角色。
enum SettingsWindowRole {
  /// 非 macOS 或 Widget Test 单窗口兼容模式。
  none,

  /// 主对话窗口引擎。
  mainWindow,

  /// 独立原生设置窗口引擎（`settingsMain`）。
  settingsWindow,
}

/// 跨窗口状态同步消息载荷。
@immutable
class SettingsSyncEvent {
  const SettingsSyncEvent({
    required this.topic,
    this.themeModeName,
    this.piStatusPayload,
  });

  final String topic;
  final String? themeModeName;
  final Map<String, dynamic>? piStatusPayload;
}

/// 管理 macOS 原生独立设置窗口（双引擎 + 同进程 MethodChannel 同步）的通道服务。
class SettingsWindowService {
  SettingsWindowService._();

  static final SettingsWindowService instance = SettingsWindowService._();

  static const MethodChannel _channel = MethodChannel(
    'dontchat/settings_window',
  );

  final StreamController<SettingsSyncEvent> _syncController =
      StreamController<SettingsSyncEvent>.broadcast();
  final StreamController<String> _selectTabController =
      StreamController<String>.broadcast();
  final StreamController<void> _restartPiController =
      StreamController<void>.broadcast();

  SettingsWindowRole _role = SettingsWindowRole.none;
  bool _handlerRegistered = false;
  Timer? _providersSyncDebounce;

  SettingsWindowRole get role => _role;

  /// 是否已启用 macOS 原生独立设置窗口模式（主窗口侧）。
  bool get isStandaloneWindowActive =>
      _role == SettingsWindowRole.mainWindow &&
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.macOS;

  /// 当前是否运行在独立设置窗口引擎中。
  bool get isSettingsWindowEngine => _role == SettingsWindowRole.settingsWindow;

  /// 是否启用了跨窗口同步（主窗口或设置窗口任一侧）。
  bool get isMultiWindowEnabled =>
      _role != SettingsWindowRole.none &&
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.macOS;

  Stream<SettingsSyncEvent> get syncEvents => _syncController.stream;
  Stream<String> get selectTabEvents => _selectTabController.stream;
  Stream<void> get restartPiRequests => _restartPiController.stream;

  /// 配置当前引擎角色并注册原生消息监听。
  void configure(SettingsWindowRole role) {
    _role = role;
    if (role == SettingsWindowRole.none) {
      _providersSyncDebounce?.cancel();
      return;
    }
    if (_handlerRegistered) return;
    _handlerRegistered = true;
    _channel.setMethodCallHandler(_handleNativeCall);
  }

  /// 仅用于测试重置状态。
  @visibleForTesting
  void resetForTest() {
    _providersSyncDebounce?.cancel();
    _role = SettingsWindowRole.none;
  }

  Future<dynamic> _handleNativeCall(MethodCall call) async {
    switch (call.method) {
      case 'onSettingsSync':
        final args = call.arguments;
        if (args is Map) {
          final topic = args['topic'] as String? ?? 'reload';
          final themeModeName = args['themeMode'] as String?;
          final rawPi = args['piStatus'];
          final piStatus = rawPi is Map
              ? Map<String, dynamic>.from(rawPi)
              : null;
          _syncController.add(
            SettingsSyncEvent(
              topic: topic,
              themeModeName: themeModeName,
              piStatusPayload: piStatus,
            ),
          );
        }
      case 'onSelectSettingsTab':
        final args = call.arguments;
        if (args is Map && args['tab'] is String) {
          _selectTabController.add(args['tab'] as String);
        }
      case 'onRestartPiRequested':
        _restartPiController.add(null);
    }
  }

  /// 主窗口调用：打开或置顶 macOS 原生独立设置窗口。
  Future<bool> openWindow({
    String? tabName,
    Map<String, dynamic>? piStatusPayload,
  }) async {
    if (!isStandaloneWindowActive) return false;
    try {
      final result = await _channel.invokeMethod<bool>('openSettingsWindow', {
        'tab': ?tabName,
        'piStatus': ?piStatusPayload,
      });
      return result ?? true;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }

  /// 设置窗口首帧挂载完成后通知原生补发待切换 Tab 与 Pi 状态。
  Future<void> notifySettingsReady() async {
    if (!isSettingsWindowEngine) return;
    try {
      await _channel.invokeMethod<void>('settingsReady');
    } catch (_) {}
  }

  /// 关闭/隐藏独立设置窗口。
  Future<void> closeWindow() async {
    if (!isMultiWindowEnabled) return;
    try {
      await _channel.invokeMethod<void>('closeSettingsWindow');
    } catch (_) {}
  }

  /// 触发独立设置窗口拖动（仅作用于设置窗口）。
  Future<void> startDragging() async {
    if (!isSettingsWindowEngine) return;
    try {
      await _channel.invokeMethod<void>('startDragging');
    } catch (_) {}
  }

  /// 双击标题栏缩放独立设置窗口。
  Future<void> toggleMaximize() async {
    if (!isSettingsWindowEngine) return;
    try {
      await _channel.invokeMethod<void>('toggleMaximize');
    } catch (_) {}
  }

  /// 同步原生窗口深浅色外观。
  Future<void> setAppearance({required bool dark}) async {
    if (!isMultiWindowEnabled) return;
    try {
      await _channel.invokeMethod<void>('setAppearance', {'dark': dark});
    } catch (_) {}
  }

  /// 广播配置同步事件到另一个窗口引擎。
  Future<void> broadcastSync({
    required String topic,
    String? themeModeName,
    Map<String, dynamic>? piStatusPayload,
    bool debounce = false,
  }) async {
    if (!isMultiWindowEnabled) return;

    Future<void> sendNow() async {
      try {
        await _channel.invokeMethod<void>('broadcastSettingsSync', {
          'topic': topic,
          'themeMode': ?themeModeName,
          'piStatus': ?piStatusPayload,
        });
      } catch (_) {}
    }

    if (debounce) {
      _providersSyncDebounce?.cancel();
      _providersSyncDebounce = Timer(const Duration(milliseconds: 120), () {
        unawaited(sendNow());
      });
      return;
    }

    await sendNow();
  }

  /// 设置窗口请求主窗口重启 Pi 引擎。
  Future<void> requestRestartPi() async {
    if (!isSettingsWindowEngine) return;
    try {
      await _channel.invokeMethod<void>('requestRestartPi');
    } catch (_) {}
  }
}

final settingsWindowServiceProvider = Provider<SettingsWindowService>(
  (ref) => SettingsWindowService.instance,
);
