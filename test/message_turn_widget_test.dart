import 'package:dontchat/core/theme/dontchat_theme.dart';
import 'package:dontchat/features/chat/message_turn_widget.dart';
import 'package:dontchat/models/chat_models.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
      'Assistant message hides avatar/model name/char count and reveals actions + time only on hover',
      (WidgetTester tester) async {
    final msg = ChatMessage(
      id: 'a_1',
      role: MessageRole.assistant,
      content: '你好，这是一条测试回复。',
      modelName: 'Claude Sonnet',
      createdAt: DateTime(2026, 12, 8, 9, 5),
      isStreaming: false,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: DontChatTheme.light(),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(24),
            child: MessageTurnWidget(
              message: msg,
              modelName: 'Claude Sonnet',
              isLatest: true,
              onOpenArtifact: (_) {},
              onRegenerate: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // No model name, no avatar initial badge, no character count.
    expect(find.text('Claude Sonnet'), findsNothing);
    expect(find.text('C'), findsNothing);
    expect(find.textContaining('字符'), findsNothing);

    // Timestamp is rendered inside the bottom actions row, initially hidden even for isLatest.
    final timeFinder = find.text('09:05');
    expect(timeFinder, findsOneWidget);

    final opacityFinder = find.ancestor(
      of: timeFinder,
      matching: find.byType(AnimatedOpacity),
    );
    expect(tester.widget<AnimatedOpacity>(opacityFinder).opacity, 0.0);

    // Hover over the message turn -> actions and timestamp become visible.
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(gesture.removePointer);

    await gesture.moveTo(tester.getCenter(find.text('你好，这是一条测试回复。')));
    await tester.pumpAndSettle();

    expect(tester.widget<AnimatedOpacity>(opacityFinder).opacity, 1.0);

    // Move mouse away -> actions and timestamp hide again.
    await gesture.moveTo(const Offset(1, 1));
    await tester.pumpAndSettle();

    expect(tester.widget<AnimatedOpacity>(opacityFinder).opacity, 0.0);
  });

  testWidgets('深度思考与工具调用展开后统一为全宽一体化卡片', (WidgetTester tester) async {
    final msg = ChatMessage(
      id: 'a_unified',
      role: MessageRole.assistant,
      thinking: '先分析文件结构，再确定修改方案。',
      content: '已完成排查。',
      modelName: 'Claude Sonnet',
      createdAt: DateTime(2026, 12, 10, 13, 40),
      isStreaming: false,
      toolCalls: const [
        ToolCallItem(
          id: 'tc_1',
          name: 'read_file',
          summary: '读取 lib/features/chat/message_turn_widget.dart',
          status: ToolExecutionStatus.completed,
          output: '共读取 120 行内容',
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: DontChatTheme.light(),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(24),
            child: MessageTurnWidget(
              message: msg,
              modelName: 'Claude Sonnet',
              onOpenArtifact: (_) {},
              defaultCollapseThinking: true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final thinkingCardFinder = find.ancestor(
      of: find.text('深度思考'),
      matching: find.byType(Material),
    ).first;
    final toolCardFinder = find.ancestor(
      of: find.text('读取 lib/features/chat/message_turn_widget.dart'),
      matching: find.byType(Material),
    ).first;

    final thinkingCollapsedRect = tester.getRect(thinkingCardFinder);
    final toolCollapsedRect = tester.getRect(toolCardFinder);

    // 收起状态下，思考卡片与工具卡片均为全宽且宽度一致
    expect(toolCollapsedRect.width, closeTo(thinkingCollapsedRect.width, 0.5));

    // 分别展开深度思考与工具卡片
    await tester.tap(find.text('深度思考'));
    await tester.tap(find.text('读取 lib/features/chat/message_turn_widget.dart'));
    await tester.pumpAndSettle();

    // 展开后的详情与标题共享同一个外层 Material 卡片容器
    final thinkingDetailMaterial = tester.widget<Material>(
      find.ancestor(
        of: find.byKey(const ValueKey('thinking_detail_open')),
        matching: find.byType(Material),
      ).first,
    );
    final toolDetailMaterial = tester.widget<Material>(
      find.ancestor(
        of: find.byKey(const ValueKey('tool_detail_open')),
        matching: find.byType(Material),
      ).first,
    );

    expect(thinkingDetailMaterial, same(tester.widget<Material>(thinkingCardFinder)));
    expect(toolDetailMaterial, same(tester.widget<Material>(toolCardFinder)));

    // 外层卡片的背景色、圆角与展开后宽度完全一致
    expect(toolDetailMaterial.color, thinkingDetailMaterial.color);
    expect(toolDetailMaterial.borderRadius, thinkingDetailMaterial.borderRadius);
    expect(
      tester.getRect(toolCardFinder).width,
      closeTo(toolCollapsedRect.width, 0.5),
    );

    // 详情容器本身不再带有独立的边框或背景卡片装饰
    final toolDetailContainer = tester.widget<Container>(
      find.byKey(const ValueKey('tool_detail_open')),
    );
    expect(toolDetailContainer.decoration, isNull);
    expect(toolDetailContainer.margin, isNull);
  });
}
