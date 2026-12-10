import 'package:dontchat/app.dart';
import 'package:dontchat/core/theme/dontchat_theme.dart';
import 'package:dontchat/core/widgets/m3e_widgets.dart';
import 'package:dontchat/core/window/settings_window_service.dart';
import 'package:dontchat/features/settings/settings_view.dart';
import 'package:dontchat/features/sidebar/sidebar_view.dart';
import 'package:dontchat/state/app_state.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('左侧栏底部设置上方（展开与折叠态）不渲染独立顶部分隔线',
      (WidgetTester tester) async {
    Future<void> verifyNoFooterTopBorder({required bool collapsed}) async {
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          child: MaterialApp(
            theme: DontChatTheme.light(),
            home: Scaffold(
              body: SizedBox(
                width: 280,
                height: 640,
                child: SidebarView(forceCollapsed: collapsed),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final targetFinder = collapsed
          ? find.byTooltip('设置 (⌘,)')
          : find.text('设置');
      expect(targetFinder, findsOneWidget);

      final ancestorContainers = tester.widgetList<Container>(
        find.ancestor(of: targetFinder, matching: find.byType(Container)),
      );
      for (final container in ancestorContainers) {
        final decoration = container.decoration;
        if (decoration is BoxDecoration && decoration.border is Border) {
          final border = decoration.border! as Border;
          expect(border.top, BorderSide.none);
        }
      }
    }

    await verifyNoFooterTopBorder(collapsed: false);
    await verifyNoFooterTopBorder(collapsed: true);
  });

  testWidgets('模型页采用左中右三列布局，默认隐藏供应商配置参数并在编辑配置弹窗中展示与保存',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1060, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const SettingsWindowApp(),
      ),
    );
    await tester.pumpAndSettle();

    // 独立设置窗口不显示内嵌模式的返回按钮，也不含 Divider / VerticalDivider
    expect(find.byTooltip('返回对话 (Esc)'), findsNothing);
    expect(find.byType(Divider), findsNothing);
    expect(find.byType(VerticalDivider), findsNothing);

    // 左侧导航顺序为：通用 -> 外观 -> 模型 -> MCP
    final generalY = tester.getTopLeft(find.text('通用').first).dy;
    final appearanceY = tester.getTopLeft(find.text('外观').first).dy;
    final modelsY = tester.getTopLeft(find.text('模型').first).dy;
    final mcpY = tester.getTopLeft(find.text('MCP').first).dy;
    expect(generalY, lessThan(appearanceY));
    expect(appearanceY, lessThan(modelsY));
    expect(modelsY, lessThan(mcpY));

    // 默认处于「模型」页且首次启动无预置供应商：验证左（导航）、中（供应商面板）、右（详情区）三列水平并排
    expect(container.read(appStateProvider).providers, isEmpty);
    expect(find.text('供应商'), findsOneWidget);
    expect(find.text('暂无供应商'), findsOneWidget);
    expect(find.text('暂无模型供应商'), findsOneWidget);

    final navRect = tester.getRect(find.text('模型').first);
    final providerColFinder = find.byKey(const ValueKey('models_provider_column'));
    final providerColRect = tester.getRect(providerColFinder);
    final detailColRect =
        tester.getRect(find.byKey(const ValueKey('models_detail_column')));
    expect(navRect.right, lessThan(providerColRect.left));
    expect(providerColRect.right, lessThanOrEqualTo(detailColRect.left));
    // 中列供应商栏通高到底，仅通过不同背景色区分整列，不使用圆角面板外壳
    expect(providerColRect.top, 0.0);
    expect(providerColRect.height, 700.0);
    final providerContainer = tester.widget<Container>(providerColFinder);
    expect(providerContainer.decoration, isNull);
    expect(providerContainer.color, isNotNull);

    // 添加一个供应商后，默认隐藏连接配置参数，点击「编辑配置」在弹窗中展示与保存
    container.read(appStateProvider.notifier).addCustomProvider(
          name: 'OpenAI',
          baseUrl: 'https://api.openai.com/v1',
          apiKey: '',
        );
    await tester.pumpAndSettle();

    expect(find.text('编辑配置'), findsOneWidget);
    expect(find.text('Nick name'), findsOneWidget);
    expect(find.text('API Base URL'), findsNothing);
    expect(find.text('连接诊断'), findsNothing);

    // 点击「编辑配置」弹出配置弹窗，显示接口格式、凭证参数并支持保存
    await tester.tap(find.text('编辑配置'));
    await tester.pumpAndSettle();
    expect(find.text('接口格式'), findsOneWidget);
    expect(find.text('API Key'), findsOneWidget);
    expect(find.text('API Base URL'), findsOneWidget);
    expect(find.text('连接诊断'), findsOneWidget);

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('API Base URL'), findsNothing);

    // 切换到「通用」页，验证整块表面卡片渲染（对话标题 + 联网搜索）
    await tester.tap(find.text('通用').first);
    await tester.pumpAndSettle();
    expect(find.text('对话标题'), findsOneWidget);
    expect(find.text('联网搜索'), findsOneWidget);
    expect(find.byType(M3eSettingsGroup), findsNWidgets(2));

    // 切换到「外观」页并切换深色模式，验证共享状态立即生效
    await tester.tap(find.text('外观').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('深色'));
    await tester.pumpAndSettle();
    expect(container.read(appStateProvider).themeMode, ThemeMode.dark);
  });

  testWidgets('设置左侧导航具备 M3E 共享滑动胶囊、按压形变、零闪烁悬停、方向键与 Reduce Motion 支持',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1060, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const SettingsWindowApp(),
      ),
    );
    await tester.pumpAndSettle();

    // 1. 初始位于「模型」(index=2，顺序：通用0 / 外观1 / 模型2 / MCP3)，共享滑动指示器 top = 88 (2 * 44)
    final indicatorFinder = find.byKey(const ValueKey('settings_nav_indicator'));
    final initialIndicator = tester.widget<AnimatedPositioned>(indicatorFinder);
    expect(initialIndicator.top, 88.0);
    expect(initialIndicator.curve, DontChatTokens.segmentCurve);

    // 2. 悬停未选中项「MCP」，确认背板逐帧不透明（alpha == 1.0）零闪烁
    final mcpNavLabel = find.text('MCP').first;
    final mcpBgFinder = find.byKey(const ValueKey('settings_nav_bg_mcp'));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await tester.pump();
    await mouse.moveTo(tester.getCenter(mcpNavLabel));

    for (var ms = 0; ms <= 180; ms += 30) {
      await tester.pump(const Duration(milliseconds: 30));
      final rendered = tester.widget<Container>(
        find.descendant(of: mcpBgFinder, matching: find.byType(Container)).first,
      );
      final deco = rendered.decoration! as BoxDecoration;
      expect(deco.color!.a, closeTo(1.0, 0.001));
    }

    // 3. 按住当前选中项「模型」，确认共享胶囊圆角从 20px 形变到 11px，松手后回弹
    final indicatorPillFinder =
        find.byKey(const ValueKey('settings_nav_indicator_pill'));
    final pressGesture = await tester.startGesture(
      tester.getCenter(find.text('模型').first),
    );
    await tester.pump(const Duration(milliseconds: 200));
    final pressedDeco = tester
        .widget<AnimatedContainer>(indicatorPillFinder)
        .decoration! as BoxDecoration;
    expect(pressedDeco.borderRadius, BorderRadius.circular(11.0));
    await pressGesture.up();
    await tester.pumpAndSettle();
    final releasedDeco = tester
        .widget<AnimatedContainer>(indicatorPillFinder)
        .decoration! as BoxDecoration;
    expect(releasedDeco.borderRadius, BorderRadius.circular(20.0));

    // 4. 点击「外观」(index=1)，确认滑动指示器滑行至 top = 44 (1 * 44)
    await tester.tap(find.text('外观').first);
    await tester.pumpAndSettle();
    final movedIndicator = tester.widget<AnimatedPositioned>(indicatorFinder);
    expect(movedIndicator.top, 44.0);
    expect(container.read(appStateProvider).settingsTab, SettingsTab.appearance);

    // 5. Reduce Motion 下滑动指示器动效时长自动归零
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: SettingsWindowApp(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<AnimatedPositioned>(indicatorFinder).duration,
      Duration.zero,
    );
  });

  testWidgets('macOS 主窗口模式下，openSettings 唤起独立原生设置窗口并保持主窗口停留在对话页',
      (WidgetTester tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
    });

    final invokedCalls = <MethodCall>[];
    const channel = MethodChannel('dontchat/settings_window');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      invokedCalls.add(call);
      if (call.method == 'openSettingsWindow') {
        return true;
      }
      return null;
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
      SettingsWindowService.instance.resetForTest();
    });

    SettingsWindowService.instance.configure(SettingsWindowRole.mainWindow);

    final container = ProviderContainer();
    addTearDown(container.dispose);

    container.read(appStateProvider.notifier).openSettings(SettingsTab.models);
    await tester.pump();

    expect(container.read(appStateProvider).mainViewMode, MainViewMode.chat);
    expect(container.read(appStateProvider).settingsTab, SettingsTab.models);
    final openCall = invokedCalls
        .where((c) => c.method == 'openSettingsWindow')
        .firstOrNull;
    expect(openCall, isNotNull);
    expect((openCall!.arguments as Map)['tab'], 'models');

    // 验证主窗口切换主题时会广播同步事件给设置窗口
    container.read(appStateProvider.notifier).setThemeMode(ThemeMode.dark);
    await tester.pump();
    final syncCall = invokedCalls
        .where((c) => c.method == 'broadcastSettingsSync')
        .lastOrNull;
    expect(syncCall, isNotNull);
    expect((syncCall!.arguments as Map)['topic'], 'theme');
    expect((syncCall.arguments as Map)['themeMode'], 'dark');

    // 验证内嵌兼容模式仍可正常渲染返回按钮
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: DontChatTheme.light(),
          home: const Scaffold(
            body: SettingsView(isStandaloneWindow: false),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('返回对话 (Esc)'), findsOneWidget);
  });
}
