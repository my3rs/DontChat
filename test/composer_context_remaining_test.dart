import 'package:dontchat/core/theme/dontchat_theme.dart';
import 'package:dontchat/features/chat/chat_surface.dart';
import 'package:dontchat/models/chat_models.dart';
import 'package:dontchat/state/app_state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('输入框上下文已用展示', () {
    testWidgets('显示在输入框底部发送按钮左侧，弱化样式且不再显示在窗口右上角', (
      WidgetTester tester,
    ) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: DontChatTheme.light(),
            home: const Scaffold(
              body: SizedBox(width: 960, height: 760, child: ChatSurface()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 旧的右上角 "/ 200k" 指示器已移除
      expect(find.textContaining('/ 200k'), findsNothing);

      // 新的已用指示器位于输入框底部，初始为空会话 -> 0%
      final badgeFinder = find.byKey(
        const ValueKey('composer_context_usage_badge'),
      );
      expect(badgeFinder, findsOneWidget);
      expect(
        find.descendant(of: badgeFinder, matching: find.text('0%')),
        findsOneWidget,
      );

      final textFieldRect = tester.getRect(find.byType(TextField));
      final attachRect = tester.getRect(
        find.byKey(const ValueKey('composer_attach_button')),
      );
      final badgeRect = tester.getRect(badgeFinder);

      // 确认在输入框下方工具栏行（远低于顶部 54px Header）
      expect(badgeRect.top, greaterThan(textFieldRect.bottom));
      expect(badgeRect.left, greaterThan(attachRect.right));
      expect(badgeRect.top, greaterThan(100));

      // Tooltip 文案包含已用与剩余信息
      final tooltipFinder = find.descendant(
        of: badgeFinder,
        matching: find.byType(Tooltip),
      );
      expect(tooltipFinder, findsOneWidget);
      final tooltip = tester.widget<Tooltip>(tooltipFinder);
      expect(tooltip.message, contains('上下文已用：'));
      expect(tooltip.message, contains('0%'));
    });

    testWidgets('随会话内容增加动态上涨已用比例，窄宽下自动折叠进度条且不溢出', (
      WidgetTester tester,
    ) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      // 写入约 128000 * 25% 估算 token 的文本（约 112,000 字符 -> 估算 32,000 tokens -> 已用 25%）
      final notifier = container.read(appStateProvider.notifier);
      final current = container.read(appStateProvider);
      final active = current.activeThread;
      final heavyText = 'a' * 112000;
      final updatedThread = active.copyWith(
        messages: [
          ChatMessage(
            id: 'm1',
            role: MessageRole.assistant,
            content: '已收到',
            thinking: heavyText,
            createdAt: DateTime(2026),
          ),
        ],
      );
      notifier.state = current.copyWith(
        threads: current.threads
            .map((t) => t.id == active.id ? updatedThread : t)
            .toList(),
      );

      // 宽屏：展示细进度条 + 25%
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: DontChatTheme.light(),
            home: const Scaffold(
              body: SizedBox(width: 960, height: 760, child: ChatSurface()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final badgeFinder = find.byKey(
        const ValueKey('composer_context_usage_badge'),
      );
      expect(
        find.descendant(of: badgeFinder, matching: find.text('25%')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: badgeFinder,
          matching: find.byType(AnimatedFractionallySizedBox),
        ),
        findsOneWidget,
      );

      // 窄屏（< 420px）：折叠进度条，仅展示 25%
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: DontChatTheme.light(),
            home: const Scaffold(
              body: SizedBox(width: 390, height: 760, child: ChatSurface()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.descendant(of: badgeFinder, matching: find.text('25%')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: badgeFinder,
          matching: find.byType(AnimatedFractionallySizedBox),
        ),
        findsNothing,
      );
    });
  });
}
