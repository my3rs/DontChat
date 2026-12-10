import 'package:dontchat/core/theme/dontchat_theme.dart';
import 'package:dontchat/core/widgets/window_drag_area.dart';
import 'package:dontchat/features/artifact/artifact_panel.dart';
import 'package:dontchat/features/chat/chat_surface.dart';
import 'package:dontchat/features/shell/desktop_shell.dart';
import 'package:dontchat/models/chat_models.dart';
import 'package:dontchat/state/app_state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  tearDown(() {
    WindowDragArea.debugOnStartDrag = null;
    WindowDragArea.debugOnToggleMaximize = null;
  });

  testWidgets('聊天标题栏消除模型名称右下角及四周的拖动盲区，且不干扰模型按钮点击',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 860);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var dragCount = 0;
    WindowDragArea.debugOnStartDrag = () => dragCount++;

    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: DontChatTheme.light(),
          home: const DesktopShell(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final chatRect = tester.getRect(find.byType(ChatSurface));
    final triggerFinder = find.byKey(const ValueKey('header_model_trigger'));
    expect(triggerFinder, findsOneWidget);
    final triggerRect = tester.getRect(triggerFinder);

    // 1. 原盲区：模型名称胶囊右下角（位于原 left: 220 之内、y > 28 的下半区）
    final bottomRightBlindSpot = Offset(
      triggerRect.right + 8,
      triggerRect.bottom + 2,
    );
    expect(bottomRightBlindSpot.dx - chatRect.left, lessThan(220));
    expect(bottomRightBlindSpot.dy, greaterThan(28));
    expect(bottomRightBlindSpot.dy, lessThan(54));

    await tester.dragFrom(bottomRightBlindSpot, const Offset(24, 12));
    await tester.pumpAndSettle();
    expect(dragCount, 1, reason: '模型名称右下角空白区应当触发窗口拖动');

    // 2. 模型胶囊正下方紧邻边缘（y ~ 50）
    final belowTriggerSpot = Offset(triggerRect.center.dx, 50);
    await tester.dragFrom(belowTriggerSpot, const Offset(24, 0));
    await tester.pumpAndSettle();
    expect(dragCount, 2, reason: '模型名称正下方标题栏边缘应当触发窗口拖动');

    // 3. 模型胶囊左侧 16px 内边距下半区
    final leftPaddingSpot = Offset(chatRect.left + 8, 42);
    await tester.dragFrom(leftPaddingSpot, const Offset(24, 0));
    await tester.pumpAndSettle();
    expect(dragCount, 3, reason: '标题栏左侧内边距下半区应当触发窗口拖动');

    // 4. 标题栏最右侧（原 right: 60 盲区）
    final farRightSpot = Offset(chatRect.right - 20, 42);
    await tester.dragFrom(farRightSpot, const Offset(-24, 0));
    await tester.pumpAndSettle();
    expect(dragCount, 4, reason: '标题栏最右侧空白区应当触发窗口拖动');

    // 5. 在模型胶囊内部拖拽不应误触窗口拖动，点击应正常打开模型菜单
    await tester.dragFrom(triggerRect.center, const Offset(24, 12));
    await tester.pumpAndSettle();
    expect(dragCount, 4, reason: '在模型胶囊按钮内部按住移动不应误触窗口拖动');

    await tester.tap(triggerFinder);
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsWidgets);
  });

  testWidgets('长模型名称超过 220px 时不被拖拽层遮挡，且预览面板标题栏支持拖动',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 860);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var dragCount = 0;
    WindowDragArea.debugOnStartDrag = () => dragCount++;

    final container = ProviderContainer();
    addTearDown(container.dispose);

    // 注入一个超长模型名，使其胶囊右边界超过聊天区左侧 220px
    final notifier = container.read(appStateProvider.notifier);
    notifier.addCustomProvider(
      name: 'Enterprise Gateway Provider',
      baseUrl: 'https://api.anthropic.com/v1',
      apiKey: '',
      apiFormat: ProviderApiFormat.anthropic,
    );
    final firstProvider = container.read(appStateProvider).providers.first;
    notifier.selectModel(
      ModelInfo(
        id: 'claude-3-7-sonnet-extended-thinking',
        name: 'Claude 3.7 Sonnet Extended Thinking Preview',
        providerId: firstProvider.id,
        providerName: 'Enterprise Gateway Provider',
      ),
    );
    notifier.toggleArtifactPanel();

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: DontChatTheme.light(),
          home: const DesktopShell(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final chatRect = tester.getRect(find.byType(ChatSurface));
    final triggerFinder = find.byKey(const ValueKey('header_model_trigger'));
    final triggerRect = tester.getRect(triggerFinder);
    expect(triggerRect.right - chatRect.left, greaterThan(220));

    // 点击模型胶囊右半侧（x > 220 区域）应正常打开模型菜单而不被拖拽区拦截
    final rightInsideTrigger = Offset(triggerRect.right - 12, triggerRect.center.dy);
    await tester.dragFrom(rightInsideTrigger, const Offset(20, 0));
    await tester.pumpAndSettle();
    expect(dragCount, 0, reason: '长模型名称右半部分不应被窗口拖拽层遮挡');

    // ArtifactPanel 标题栏左侧标题文字区域应支持拖动窗口
    final artifactRect = tester.getRect(find.byType(ArtifactPanel));
    final artifactHeaderTitleSpot = Offset(artifactRect.left + 40, 36);
    await tester.dragFrom(artifactHeaderTitleSpot, const Offset(24, 0));
    await tester.pumpAndSettle();
    expect(dragCount, 1, reason: 'Artifact 预览面板标题栏应支持拖动窗口');
  });
}
