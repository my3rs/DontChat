import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:macos_window_utils/window_manipulator.dart';
import 'package:material_ui/material_ui.dart';

import 'core/theme/dontchat_theme.dart';
import 'core/window/settings_window_service.dart';
import 'features/settings/settings_view.dart';
import 'features/shell/desktop_shell.dart';
import 'state/app_state.dart';

/// 独立原生设置窗口的根应用，通过同进程通道与主窗口实时同步主题与配置。
class SettingsWindowApp extends ConsumerStatefulWidget {
  const SettingsWindowApp({super.key});

  @override
  ConsumerState<SettingsWindowApp> createState() => _SettingsWindowAppState();
}

class _SettingsWindowAppState extends ConsumerState<SettingsWindowApp>
    with WidgetsBindingObserver {
  bool? _lastSyncedDark;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final themeMode = ref.read(appStateProvider.select((s) => s.themeMode));
      unawaited(_syncAppearance(_resolveIsDark(themeMode)));
      unawaited(ref.read(settingsWindowServiceProvider).notifySettingsReady());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() {
    super.didChangePlatformBrightness();
    final themeMode = ref.read(appStateProvider.select((s) => s.themeMode));
    if (themeMode == ThemeMode.system) {
      unawaited(_syncAppearance(_resolveIsDark(themeMode)));
    }
  }

  bool _resolveIsDark(ThemeMode themeMode) {
    return switch (themeMode) {
      ThemeMode.dark => true,
      ThemeMode.light => false,
      ThemeMode.system =>
        WidgetsBinding.instance.platformDispatcher.platformBrightness ==
            Brightness.dark,
    };
  }

  Future<void> _syncAppearance(bool isDark) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.macOS) return;
    if (_lastSyncedDark == isDark) return;
    _lastSyncedDark = isDark;
    await ref.read(settingsWindowServiceProvider).setAppearance(dark: isDark);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<ThemeMode>(
      appStateProvider.select((s) => s.themeMode),
      (_, next) => unawaited(_syncAppearance(_resolveIsDark(next))),
    );

    final themeMode = ref.watch(appStateProvider.select((s) => s.themeMode));
    final windowService = ref.read(settingsWindowServiceProvider);

    return MaterialApp(
      title: '设置',
      debugShowCheckedModeBanner: false,
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [
        Locale('zh', 'CN'),
        Locale('en', 'US'),
      ],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: DontChatTheme.light(),
      darkTheme: DontChatTheme.dark(),
      themeMode: themeMode,
      home: CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          const SingleActivator(LogicalKeyboardKey.keyW, meta: true): () {
            unawaited(windowService.closeWindow());
          },
          const SingleActivator(LogicalKeyboardKey.escape): () {
            unawaited(windowService.closeWindow());
          },
        },
        child: const Focus(
          autofocus: true,
          child: Scaffold(
            body: SettingsView(isStandaloneWindow: true),
          ),
        ),
      ),
    );
  }
}

class DontChatApp extends ConsumerStatefulWidget {
  const DontChatApp({super.key});

  @override
  ConsumerState<DontChatApp> createState() => _DontChatAppState();
}

class _DontChatAppState extends ConsumerState<DontChatApp>
    with WidgetsBindingObserver {
  bool? _lastSyncedDark;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final themeMode = ref.read(appStateProvider.select((s) => s.themeMode));
      unawaited(_syncMacOSBrightness(_resolveIsDark(themeMode)));
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() {
    super.didChangePlatformBrightness();
    final themeMode = ref.read(appStateProvider.select((s) => s.themeMode));
    if (themeMode == ThemeMode.system) {
      unawaited(_syncMacOSBrightness(_resolveIsDark(themeMode)));
    }
  }

  bool _resolveIsDark(ThemeMode themeMode) {
    return switch (themeMode) {
      ThemeMode.dark => true,
      ThemeMode.light => false,
      ThemeMode.system =>
        WidgetsBinding.instance.platformDispatcher.platformBrightness ==
            Brightness.dark,
    };
  }

  Future<void> _syncMacOSBrightness(bool isDark) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.macOS) return;
    if (_lastSyncedDark == isDark) return;
    _lastSyncedDark = isDark;
    try {
      await WindowManipulator.overrideMacOSBrightness(dark: isDark);
    } catch (_) {
      // Ignore MissingPluginException in widget tests or non-macOS hosts.
    }
    await ref
        .read(settingsWindowServiceProvider)
        .setAppearance(dark: isDark);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<ThemeMode>(
      appStateProvider.select((s) => s.themeMode),
      (_, next) => unawaited(_syncMacOSBrightness(_resolveIsDark(next))),
    );

    final themeMode = ref.watch(appStateProvider.select((s) => s.themeMode));

    return MaterialApp(
      title: 'DontChat',
      debugShowCheckedModeBanner: false,
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [
        Locale('zh', 'CN'),
        Locale('en', 'US'),
      ],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: DontChatTheme.light(),
      darkTheme: DontChatTheme.dark(),
      themeMode: themeMode,
      home: const DesktopShell(),
    );
  }
}
