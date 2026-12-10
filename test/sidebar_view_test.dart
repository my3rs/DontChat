import 'package:dontchat/core/theme/dontchat_colors.dart';
import 'package:dontchat/core/theme/dontchat_theme.dart';
import 'package:dontchat/core/widgets/m3e_widgets.dart';
import 'package:dontchat/features/sidebar/sidebar_view.dart';
import 'package:dontchat/models/chat_models.dart';
import 'package:dontchat/state/app_state.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

/// 用于注入指定初始状态的测试 Notifier
class _SeededSidebarNotifier extends AppStateNotifier {
  _SeededSidebarNotifier(this._transform);

  final AppState Function(AppState base) _transform;

  @override
  AppState build() => _transform(super.build());
}

void main() {
  testWidgets('左侧对话列表仅显示轻量线性图标和标题，隐藏预览摘要与时间戳', (
    WidgetTester tester,
  ) async {
    final now = DateTime.now();
    final normalThread = ConversationThread(
      id: 't_normal',
      title: '架构评审讨论',
      updatedAt: DateTime(now.year, now.month, now.day, 10, 35),
      modelSpec: 'anthropic/claude-sonnet-4',
      favorited: true,
      messages: [
        ChatMessage(
          id: 'm_1',
          role: MessageRole.user,
          content: '这是不应显示在侧边栏的消息预览文本',
          createdAt: now,
        ),
      ],
    );
    final branchThread = ConversationThread(
      id: 't_branch',
      title: '性能优化分支',
      updatedAt: DateTime(now.year, now.month, now.day, 11, 20),
      modelSpec: 'openai/gpt-4.1',
      parentThreadId: 't_normal',
      branchSourceMessageId: 'm_1',
      messages: [
        ChatMessage(
          id: 'm_2',
          role: MessageRole.assistant,
          content: '分支对话预览内容不应出现',
          createdAt: now,
        ),
      ],
    );

    final container = ProviderContainer(
      overrides: [
        appStateProvider.overrideWith(
          () => _SeededSidebarNotifier(
            (base) => base.copyWith(
              threads: [normalThread, branchThread],
              activeThreadId: normalThread.id,
            ),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: DontChatTheme.light(),
          home: const Scaffold(
            body: SizedBox(width: 280, height: 600, child: SidebarView()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 验证标题和对应线性图标可见
    expect(find.text('架构评审讨论'), findsOneWidget);
    expect(find.text('性能优化分支'), findsOneWidget);
    expect(find.byIcon(LucideIcons.messageSquare), findsOneWidget);
    expect(find.byIcon(LucideIcons.gitBranch), findsOneWidget);

    // 验证不再显示消息预览、时间戳和模型首字母头像
    expect(find.textContaining('不应显示在侧边栏'), findsNothing);
    expect(find.textContaining('分支对话预览内容'), findsNothing);
    expect(find.text('10:35'), findsNothing);
    expect(find.text('11:20'), findsNothing);
    expect(find.text('C'), findsNothing);
    expect(find.text('O'), findsNothing);
  });

  testWidgets('侧边栏折叠态仅显示会话图标并保留点击切换', (WidgetTester tester) async {
    final now = DateTime.now();
    final t1 = ConversationThread(
      id: 't_1',
      title: '会话一',
      updatedAt: now,
      messages: const [],
    );
    final t2 = ConversationThread(
      id: 't_2',
      title: '会话二',
      updatedAt: now,
      parentThreadId: 't_1',
      branchSourceMessageId: 'm_0',
      messages: const [],
    );

    final container = ProviderContainer(
      overrides: [
        appStateProvider.overrideWith(
          () => _SeededSidebarNotifier(
            (base) => base.copyWith(
              sidebarCollapsed: true,
              threads: [t1, t2],
              activeThreadId: t1.id,
            ),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: DontChatTheme.dark(),
          home: const Scaffold(
            body: SizedBox(width: 76, height: 600, child: SidebarView()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 折叠态仅显示图标，不渲染标题文字
    expect(find.text('会话一'), findsNothing);
    expect(find.text('会话二'), findsNothing);
    expect(find.byIcon(LucideIcons.messageSquare), findsOneWidget);
    expect(find.byIcon(LucideIcons.gitBranch), findsOneWidget);

    // 仍可通过图标或语义标签切换会话
    await tester.tap(find.byIcon(LucideIcons.gitBranch));
    await tester.pumpAndSettle();
    expect(container.read(appStateProvider).activeThreadId, 't_2');
  });

  testWidgets('收藏星星按钮悬停过渡保持同色相透明插值，不出现深灰闪烁', (
    WidgetTester tester,
  ) async {
    final now = DateTime.now();
    final t1 = ConversationThread(
      id: 't_1',
      title: '测试悬停过渡',
      updatedAt: now,
      messages: const [],
    );

    final container = ProviderContainer(
      overrides: [
        appStateProvider.overrideWith(
          () => _SeededSidebarNotifier(
            (base) => base.copyWith(
              threads: [t1],
              activeThreadId: t1.id,
            ),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: DontChatTheme.light(),
          home: const Scaffold(
            body: SizedBox(width: 280, height: 600, child: SidebarView()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final starButtonFinder = find.ancestor(
      of: find.byIcon(LucideIcons.star),
      matching: find.byType(M3eIconButton),
    );
    final animContainerFinder = find.descendant(
      of: starButtonFinder,
      matching: find.byType(AnimatedContainer),
    );

    // 未悬停时底色应与浅色 cardBg 保持同 RGB、仅 alpha 为 0，且使用无过冲平滑曲线
    final restContainer = tester.widget<AnimatedContainer>(animContainerFinder);
    expect(restContainer.curve, DontChatTokens.effectsCurve);
    final restColor = (restContainer.decoration! as BoxDecoration).color!;
    expect(restColor, DontChatColors.light.cardBg.withValues(alpha: 0));

    // 悬停到该会话行与星星按钮上，在动画中间帧检查渲染出的实际背景色仍保持纯白 RGB
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(gesture.removePointer);

    await gesture.moveTo(tester.getCenter(find.text('测试悬停过渡')));
    await tester.pumpAndSettle();
    await gesture.moveTo(tester.getCenter(starButtonFinder));
    // 第一帧启动过渡动画，再推进 50ms 检查中间帧颜色
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    final innerContainer = tester.widget<Container>(
      find.descendant(
        of: animContainerFinder,
        matching: find.byType(Container),
      ),
    );
    final midColor = (innerContainer.decoration! as BoxDecoration).color!;
    expect(midColor.r, closeTo(DontChatColors.light.cardBg.r, 0.01));
    expect(midColor.g, closeTo(DontChatColors.light.cardBg.g, 0.01));
    expect(midColor.b, closeTo(DontChatColors.light.cardBg.b, 0.01));
    expect(midColor.a, greaterThan(0));
    expect(midColor.a, lessThan(1));
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
}
