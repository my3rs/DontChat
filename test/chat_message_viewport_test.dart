import 'package:dontchat/core/theme/dontchat_theme.dart';
import 'package:dontchat/features/chat/chat_message_viewport.dart';
import 'package:dontchat/features/chat/message_turn_widget.dart';
import 'package:dontchat/models/chat_models.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

List<ChatMessage> _buildMessages(String prefix, int count) {
  return [
    for (var i = 0; i < count; i++)
      ChatMessage(
        id: '${prefix}_$i',
        role: i.isEven ? MessageRole.user : MessageRole.assistant,
        content: '${prefix}_MSG_$i',
        createdAt: DateTime(2026, 12, 10, 10, i % 60),
      ),
  ];
}

Widget _wrapViewport(Widget child) {
  return MaterialApp(
    theme: DontChatTheme.light(),
    home: Scaffold(
      body: SizedBox(
        width: 800,
        height: 600,
        child: child,
      ),
    ),
  );
}

void main() {
  testWidgets('短对话不足一屏时顶部对齐，且跨消息 SelectionArea 选区保持正序',
      (tester) async {
    final messages = _buildMessages('S', 3);
    SelectedContent? selected;

    await tester.pumpWidget(
      _wrapViewport(
        ChatMessageViewport(
          key: const ValueKey('short_thread'),
          messages: messages,
          onSelectionChanged: (content) => selected = content,
          itemBuilder: (_, msg, _) => SizedBox(
            height: 40,
            child: Align(
              alignment: Alignment.topLeft,
              child: Text(msg.content),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final rect0 = tester.getRect(find.text('S_MSG_0'));
    final rect1 = tester.getRect(find.text('S_MSG_1'));
    final rect2 = tester.getRect(find.text('S_MSG_2'));

    // 顶部留白 24px，第一条消息应靠近顶部而非贴底
    expect(rect0.top, closeTo(24.0, 2.0));
    expect(rect0.bottom, lessThan(rect1.top));
    expect(rect1.bottom, lessThan(rect2.top));

    // 验证跨消息框选文本顺序为时间正序
    final gesture = await tester.startGesture(
      Offset(rect0.left + 2, rect0.center.dy),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump();
    await gesture.moveTo(Offset(rect2.right - 2, rect2.center.dy));
    await tester.pump();
    await gesture.up();
    await tester.pump();

    expect(selected?.plainText, contains('S_MSG_0'));
    expect(
      selected!.plainText.indexOf('S_MSG_0'),
      lessThan(selected!.plainText.indexOf('S_MSG_2')),
    );
  });

  testWidgets('长对话首帧直接定位到最新消息底部，且懒加载不构建顶部历史',
      (tester) async {
    final messages = _buildMessages('L', 40);

    await tester.pumpWidget(
      _wrapViewport(
        ChatMessageViewport(
          key: const ValueKey('long_thread'),
          messages: messages,
          itemBuilder: (_, msg, _) => SizedBox(
            height: 70,
            child: Text(msg.content),
          ),
        ),
      ),
    );
    // 仅首帧 pump，验证确定性定位不依赖多帧收敛
    await tester.pump();

    expect(find.text('L_MSG_39'), findsOneWidget);
    expect(find.text('L_MSG_0'), findsNothing);

    // 处于底部时“回到底部”按钮应隐藏
    final opacity = tester.widget<AnimatedOpacity>(
      find.ancestor(
        of: find.byIcon(LucideIcons.arrowDown),
        matching: find.byType(AnimatedOpacity),
      ),
    );
    expect(opacity.opacity, 0.0);
  });

  testWidgets('向上翻阅历史后切换对话，新对话立即位于最新消息底部', (tester) async {
    final threadA = _buildMessages('A', 40);
    final threadB = _buildMessages('B', 40);

    await tester.pumpWidget(
      _wrapViewport(
        ChatMessageViewport(
          key: const ValueKey('thread_A'),
          messages: threadA,
          itemBuilder: (_, msg, _) => SizedBox(
            height: 70,
            child: Text(msg.content),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('A_MSG_39'), findsOneWidget);

    // 在对话 A 中向上滑动查看历史消息（reverse 列表中向下拖拽手指/滚轮向上）
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 800));
    await tester.pumpAndSettle();

    // 离开底部后应显示“回到底部”按钮
    final opacityA = tester.widget<AnimatedOpacity>(
      find.ancestor(
        of: find.byIcon(LucideIcons.arrowDown),
        matching: find.byType(AnimatedOpacity),
      ),
    );
    expect(opacityA.opacity, 1.0);

    // 切换到对话 B（通过 ValueKey 隔离生命周期）
    await tester.pumpWidget(
      _wrapViewport(
        ChatMessageViewport(
          key: const ValueKey('thread_B'),
          messages: threadB,
          itemBuilder: (_, msg, _) => SizedBox(
            height: 70,
            child: Text(msg.content),
          ),
        ),
      ),
    );
    await tester.pump();

    // 对话 B 首帧即在最底部，且“回到底部”按钮隐藏
    expect(find.text('B_MSG_39'), findsOneWidget);
    expect(find.text('B_MSG_0'), findsNothing);
    final opacityB = tester.widget<AnimatedOpacity>(
      find.ancestor(
        of: find.byIcon(LucideIcons.arrowDown),
        matching: find.byType(AnimatedOpacity),
      ),
    );
    expect(opacityB.opacity, 0.0);
  });

  testWidgets('点击“回到底部”按钮或通过控制器触发可回到最新消息', (tester) async {
    final controller = ChatMessageViewportController();
    final messages = _buildMessages('C', 40);

    await tester.pumpWidget(
      _wrapViewport(
        ChatMessageViewport(
          key: const ValueKey('thread_C'),
          controller: controller,
          messages: messages,
          itemBuilder: (_, msg, _) => SizedBox(
            height: 70,
            child: Text(msg.content),
          ),
        ),
      ),
    );
    await tester.pump();

    // 向上翻阅历史，使最新消息滚出视口
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 1200));
    await tester.pumpAndSettle();
    expect(find.text('C_MSG_39'), findsNothing);

    // 点击“回到底部”按钮
    await tester.tap(find.byIcon(LucideIcons.arrowDown));
    await tester.pumpAndSettle();
    expect(find.text('C_MSG_39'), findsOneWidget);

    // 再次上滑并通过控制器回底
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 1200));
    await tester.pumpAndSettle();
    expect(find.text('C_MSG_39'), findsNothing);

    controller.scrollToBottom(animate: false);
    await tester.pump();
    expect(find.text('C_MSG_39'), findsOneWidget);
  });

  testWidgets('位于底部时追加新消息自动保持在最新消息底部', (tester) async {
    final initial = _buildMessages('D', 20);
    final updated = [
      ...initial,
      ChatMessage(
        id: 'D_20',
        role: MessageRole.assistant,
        content: 'D_MSG_NEW_LATEST',
        createdAt: DateTime(2026, 12, 10, 11, 0),
      ),
    ];

    await tester.pumpWidget(
      _wrapViewport(
        ChatMessageViewport(
          key: const ValueKey('thread_D'),
          messages: initial,
          itemBuilder: (_, msg, _) => SizedBox(
            height: 70,
            child: Text(msg.content),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('D_MSG_19'), findsOneWidget);

    // 追加最新消息
    await tester.pumpWidget(
      _wrapViewport(
        ChatMessageViewport(
          key: const ValueKey('thread_D'),
          messages: updated,
          itemBuilder: (_, msg, _) => SizedBox(
            height: 70,
            child: Text(msg.content),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('D_MSG_NEW_LATEST'), findsOneWidget);
  });

  testWidgets('长对话中展开与收起思考/工具卡片时标题栏保持原地不动、内容向下展开',
      (tester) async {
    final longThinking = List.generate(16, (i) => '思考步骤 ${i + 1}：分析上下文与依赖关系。')
        .join('\n\n');
    final longToolOutput = List.generate(14, (i) => 'line ${i + 1}: output data')
        .join('\n');

    final messages = [
      ..._buildMessages('E', 18),
      ChatMessage(
        id: 'E_18',
        role: MessageRole.assistant,
        thinking: longThinking,
        content: '最终回答内容。',
        createdAt: DateTime(2026, 12, 10, 13, 45),
        toolCalls: [
          ToolCallItem(
            id: 'tc_down',
            name: 'read_file',
            summary: '读取 lib/features/chat/chat_message_viewport.dart',
            status: ToolExecutionStatus.completed,
            output: longToolOutput,
          ),
        ],
      ),
    ];

    await tester.pumpWidget(
      _wrapViewport(
        ChatMessageViewport(
          key: const ValueKey('thread_expand_down'),
          messages: messages,
          itemBuilder: (_, msg, _) => MessageTurnWidget(
            message: msg,
            modelName: 'Test',
            onOpenArtifact: (_) {},
            defaultCollapseThinking: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 1. 验证深度思考卡片向下展开且标题位置固定
    final thinkingFinder = find.text('深度思考');
    final thinkingBeforeRect = tester.getRect(thinkingFinder);

    await tester.tapAt(thinkingBeforeRect.center);
    await tester.pumpAndSettle();

    final thinkingExpandedRect = tester.getRect(thinkingFinder);
    expect(thinkingExpandedRect.top, closeTo(thinkingBeforeRect.top, 2.0));
    expect(find.byKey(const ValueKey('thinking_detail_open')), findsOneWidget);

    // 无需滚动，直接在原位置再次点击即可关闭
    await tester.tapAt(thinkingBeforeRect.center);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('thinking_detail_open')), findsNothing);
    expect(
      tester.getRect(thinkingFinder).top,
      closeTo(thinkingBeforeRect.top, 2.0),
    );

    // 2. 验证工具卡片向下展开且标题位置固定
    final toolFinder =
        find.text('读取 lib/features/chat/chat_message_viewport.dart');
    final toolBeforeRect = tester.getRect(toolFinder);

    await tester.tapAt(toolBeforeRect.center);
    await tester.pumpAndSettle();

    final toolExpandedRect = tester.getRect(toolFinder);
    expect(toolExpandedRect.top, closeTo(toolBeforeRect.top, 2.0));
    expect(find.byKey(const ValueKey('tool_detail_open')), findsOneWidget);

    // 无需滚动，直接在原位置再次点击即可关闭
    await tester.tapAt(toolBeforeRect.center);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('tool_detail_open')), findsNothing);
    expect(
      tester.getRect(toolFinder).top,
      closeTo(toolBeforeRect.top, 2.0),
    );
  });

  testWidgets('少轮次长文本对话（消息数 <= 12 但超出一屏）自动切换为标准非 shrinkWrap 视口，且滚动不触发消息重建',
      (tester) async {
    final longAnswer = List.generate(
      45,
      (i) => '第 ${i + 1} 行：这是一段长篇技术方案分析与代码解读内容，用于撑满并超过单屏高度。',
    ).join('\n');

    final messages = <ChatMessage>[
      ChatMessage(
        id: 'P_0',
        role: MessageRole.user,
        content: '请详细分析滚动性能瓶颈',
        createdAt: DateTime(2026, 12, 10, 14, 0),
      ),
      ChatMessage(
        id: 'P_1',
        role: MessageRole.assistant,
        content: longAnswer,
        createdAt: DateTime(2026, 12, 10, 14, 1),
      ),
      ChatMessage(
        id: 'P_2',
        role: MessageRole.user,
        content: '给出第二轮深入方案',
        createdAt: DateTime(2026, 12, 10, 14, 2),
      ),
      ChatMessage(
        id: 'P_3',
        role: MessageRole.assistant,
        content: longAnswer,
        createdAt: DateTime(2026, 12, 10, 14, 3),
      ),
    ];

    var buildCount = 0;

    await tester.pumpWidget(
      _wrapViewport(
        ChatMessageViewport(
          key: const ValueKey('thread_perf_scroll'),
          messages: messages,
          itemBuilder: (_, msg, _) {
            buildCount++;
            return Text(msg.content);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 仅 4 条消息（<= 12），但内容超出一屏，应自动使用标准高性能视口（shrinkWrap: false）
    final scrollView =
        tester.widget<CustomScrollView>(find.byType(CustomScrollView));
    expect(scrollView.shrinkWrap, isFalse);

    final buildsBeforeScroll = buildCount;

    // 滚动跨越 120px 阈值触发“回到底部”按钮显隐与导航轨轮次更新，不应重建已挂载的消息子项
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 320));
    await tester.pumpAndSettle();

    final opacity = tester.widget<AnimatedOpacity>(
      find.ancestor(
        of: find.byIcon(LucideIcons.arrowDown),
        matching: find.byType(AnimatedOpacity),
      ),
    );
    expect(opacity.opacity, 1.0);
    expect(buildCount, equals(buildsBeforeScroll));
  });
}
