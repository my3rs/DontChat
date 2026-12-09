import 'package:dontchat/app.dart';
import 'package:dontchat/core/theme/dontchat_theme.dart';
import 'package:dontchat/features/chat/message_turn_widget.dart';
import 'package:dontchat/models/chat_models.dart';
import 'package:dontchat/state/app_state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('ThinkingLevel', () {
    test('fromName parses valid values and falls back safely', () {
      expect(ThinkingLevel.fromName('off'), ThinkingLevel.off);
      expect(ThinkingLevel.fromName('low'), ThinkingLevel.low);
      expect(ThinkingLevel.fromName('medium'), ThinkingLevel.medium);
      expect(ThinkingLevel.fromName('high'), ThinkingLevel.high);
      expect(ThinkingLevel.fromName('max'), ThinkingLevel.max);
      expect(ThinkingLevel.fromName('unknown'), ThinkingLevel.medium);
      expect(
        ThinkingLevel.fromName(null, fallback: ThinkingLevel.high),
        ThinkingLevel.high,
      );
    });

    test('maps enabled state, wire values, and strength bars accurately', () {
      expect(ThinkingLevel.off.isEnabled, isFalse);
      expect(ThinkingLevel.off.levelBars, 0);
      expect(ThinkingLevel.low.isEnabled, isTrue);
      expect(ThinkingLevel.low.levelBars, 1);
      expect(ThinkingLevel.medium.levelBars, 2);
      expect(ThinkingLevel.high.levelBars, 3);
      expect(ThinkingLevel.max.levelBars, 4);
      expect(ThinkingLevel.max.piValue, 'max');
    });
  });

  group('AppStateNotifier thinking level', () {
    test('toggling off and on restores last active intensity', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(appStateProvider.notifier);
      expect(container.read(appStateProvider).thinkingLevel, ThinkingLevel.medium);

      notifier.setThinkingLevel(ThinkingLevel.high);
      expect(container.read(appStateProvider).thinkingLevel, ThinkingLevel.high);
      expect(
        container.read(appStateProvider).lastActiveThinkingLevel,
        ThinkingLevel.high,
      );

      notifier.toggleThinking();
      expect(container.read(appStateProvider).thinkingLevel, ThinkingLevel.off);
      expect(
        container.read(appStateProvider).lastActiveThinkingLevel,
        ThinkingLevel.high,
      );

      notifier.toggleThinking();
      expect(container.read(appStateProvider).thinkingLevel, ThinkingLevel.high);
    });
  });

  group('Composer deep thinking UI', () {
    testWidgets('supports toggling on/off and choosing intensity levels',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(const ProviderScope(child: DontChatApp()));
      await tester.pumpAndSettle();

      final toggleFinder = find.byKey(const ValueKey('thinking_toggle_button'));
      final levelFinder = find.byKey(const ValueKey('thinking_level_button'));

      expect(toggleFinder, findsOneWidget);
      expect(levelFinder, findsOneWidget);
      expect(
        find.descendant(of: toggleFinder, matching: find.text('深度思考 · 中')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: levelFinder, matching: find.byType(Text)),
        findsNothing,
      );

      // Click left side to turn deep thinking off.
      await tester.tap(toggleFinder);
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: toggleFinder, matching: find.text('深度思考')),
        findsOneWidget,
      );

      // Click left side again to restore previous intensity (中).
      await tester.tap(toggleFinder);
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: toggleFinder, matching: find.text('深度思考 · 中')),
        findsOneWidget,
      );

      // Open intensity popover and select "高".
      await tester.tap(levelFinder);
      await tester.pumpAndSettle();
      expect(find.text('深度思考强度'), findsOneWidget);
      expect(find.byKey(const ValueKey('thinking_option_off')), findsOneWidget);
      expect(find.byKey(const ValueKey('thinking_option_low')), findsOneWidget);
      expect(find.byKey(const ValueKey('thinking_option_medium')), findsOneWidget);
      expect(find.byKey(const ValueKey('thinking_option_high')), findsOneWidget);
      expect(find.byKey(const ValueKey('thinking_option_max')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('thinking_option_high')));
      await tester.pumpAndSettle();
      expect(find.text('深度思考强度'), findsNothing);
      expect(
        find.descendant(of: toggleFinder, matching: find.text('深度思考 · 高')),
        findsOneWidget,
      );

      // Toggle off then back on: should remember "高".
      await tester.tap(toggleFinder);
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: toggleFinder, matching: find.text('深度思考')),
        findsOneWidget,
      );

      await tester.tap(toggleFinder);
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: toggleFinder, matching: find.text('深度思考 · 高')),
        findsOneWidget,
      );

      // Open popover and turn off via "关闭" option.
      await tester.tap(levelFinder);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('thinking_option_off')));
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: toggleFinder, matching: find.text('深度思考')),
        findsOneWidget,
      );
    });
  });

  group('Assistant thinking auto-collapse', () {
    Widget buildTurn(ChatMessage message) {
      return MaterialApp(
        theme: DontChatTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: MessageTurnWidget(
              message: message,
              modelName: 'Test Model',
              isLatest: true,
              onOpenArtifact: (_) {},
            ),
          ),
        ),
      );
    }

    testWidgets('expands while thinking streams and auto-collapses when done',
        (WidgetTester tester) async {
      final now = DateTime(2026, 12, 8, 18, 0);
      final thinkingMsg = ChatMessage(
        id: 'a_1',
        role: MessageRole.assistant,
        content: '',
        thinking: '正在分析问题结构...',
        createdAt: now,
        isStreaming: true,
      );

      await tester.pumpWidget(buildTurn(thinkingMsg));
      await tester.pump(const Duration(milliseconds: 300));

      // Expanded during streaming thinking.
      expect(find.text('深度思考中...'), findsOneWidget);
      expect(find.text('正在分析问题结构...'), findsOneWidget);

      // Once answer content starts arriving, thinking auto-collapses.
      final answeringMsg = thinkingMsg.copyWith(content: '这是最终回答。');
      await tester.pumpWidget(buildTurn(answeringMsg));
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('深度思考'), findsOneWidget);
      expect(find.text('正在分析问题结构...'), findsNothing);
      expect(find.text('这是最终回答。'), findsOneWidget);

      // User can still manually expand it and subsequent updates respect that.
      await tester.tap(find.text('深度思考'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('正在分析问题结构...'), findsOneWidget);

      final doneMsg = answeringMsg.copyWith(
        content: '这是最终回答，补充完毕。',
        isStreaming: false,
      );
      await tester.pumpWidget(buildTurn(doneMsg));
      await tester.pumpAndSettle();
      expect(find.text('正在分析问题结构...'), findsOneWidget);
    });
  });
}
