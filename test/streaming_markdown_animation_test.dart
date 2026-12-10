import 'package:dontchat/core/theme/dontchat_theme.dart';
import 'package:dontchat/features/chat/chat_surface.dart';
import 'package:dontchat/features/chat/grok_streaming_renderer.dart';
import 'package:dontchat/features/chat/markdown_message_view.dart';
import 'package:dontchat/features/chat/message_turn_widget.dart';
import 'package:dontchat/features/chat/streaming_chunk_buffer.dart';
import 'package:dontchat/models/chat_models.dart';
import 'package:dontchat/state/app_state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

class _TestAppStateNotifier extends AppStateNotifier {
  _TestAppStateNotifier(this._threads, this._activeId);

  final List<ConversationThread> _threads;
  final String _activeId;

  @override
  AppState build() => super.build().copyWith(
        threads: _threads,
        activeThreadId: _activeId,
      );

  void appendStreamContent(String delta) {
    final active = state.activeThread;
    final last = active.messages.last;
    final updatedMessages = [
      ...active.messages.sublist(0, active.messages.length - 1),
      last.copyWith(content: '${last.content}$delta'),
    ];
    state = state.copyWith(
      threads: [
        for (final t in state.threads)
          if (t.id == active.id) t.copyWith(messages: updatedMessages) else t,
      ],
    );
  }

  void switchThread(String id) {
    state = state.copyWith(activeThreadId: id);
  }
}

List<ChatMessage> _longMessages(String prefix, int count, {bool lastStreaming = false}) {
  final base = DateTime(2026, 12, 10, 10, 0);
  return [
    for (var i = 0; i < count; i++)
      ChatMessage(
        id: '${prefix}_m_$i',
        role: i.isEven ? MessageRole.user : MessageRole.assistant,
        content: '$prefix 第 $i 条消息内容，包含足够多的文本行来撑开列表高度。\n'
            '第二行补充内容用于确保 ListView 可以发生明显滚动。\n'
            '第三行补充内容用于验证自动定位到最新消息底部。',
        isStreaming: lastStreaming && i == count - 1,
        createdAt: base.add(Duration(minutes: i)),
      ),
  ];
}

void main() {
  group('StreamingChunkBuffer', () {
    test('按完整段落与大语义块攒批释放，不截断英文单词', () {
      final buffer = StreamingChunkBuffer(
        initialText: '',
        minBlockChars: 24,
        targetBlockChars: 48,
      );
      buffer.updateTarget(
        'First complete paragraph about Grok style smooth animation.\n\n'
        'Second streaming paragraph with multiple sentences. It should reveal in large smooth blocks rather than line by line.',
      );

      final chunks = <String>[];
      var t = Duration.zero;
      while (buffer.hasPending) {
        final chunk = buffer.revealNext(t, forcePartial: true);
        if (chunk != null) chunks.add(chunk.text);
        t += const Duration(milliseconds: 220);
      }

      expect(chunks.length, greaterThanOrEqualTo(2));
      expect(chunks.first, contains('First complete paragraph'));
      expect(chunks.join(), buffer.targetText);
      // 验证不会把单词 "streaming" 拦腰截断
      expect(chunks.any((c) => c.contains('streaming')), isTrue);
    });

    test('保护 UTF-16 代理对，不从 Emoji 中间截断', () {
      final buffer = StreamingChunkBuffer(
        initialText: '',
        minBlockChars: 4,
        targetBlockChars: 6,
      );
      const text = '你好🚀🎉✨测试流式文本动画效果🔥💡';
      buffer.updateTarget(text);

      final chunks = <String>[];
      var t = Duration.zero;
      while (buffer.hasPending) {
        final chunk = buffer.revealNext(t, forcePartial: true);
        if (chunk != null) {
          // 每个 chunk 必须是合法 UTF-16，不含孤立代理码元
          for (var i = 0; i < chunk.text.length; i++) {
            final unit = chunk.text.codeUnitAt(i);
            if (unit >= 0xD800 && unit <= 0xDBFF) {
              expect(i + 1, lessThan(chunk.text.length));
              final next = chunk.text.codeUnitAt(i + 1);
              expect(next >= 0xDC00 && next <= 0xDFFF, isTrue);
            }
          }
          chunks.add(chunk.text);
        }
        t += const Duration(milliseconds: 220);
      }

      expect(chunks.join(), text);
    });

    test('文本发生非前缀重置时安全对齐不越界', () {
      final buffer = StreamingChunkBuffer(initialText: '旧消息内容很长很长');
      buffer.updateTarget('新内容');
      expect(buffer.visibleText, '新内容');
      expect(buffer.hasPending, isFalse);
    });
  });

  group('isPlainStreamingParagraph', () {
    test('区分纯文本段落与含 Markdown 语法的块', () {
      expect(isPlainStreamingParagraph('这是一段流畅出现的中文说明，没有任何语法标记。'), isTrue);
      expect(isPlainStreamingParagraph('Hello world, plain streaming text.'), isTrue);
      expect(isPlainStreamingParagraph('这里有 **加粗** 文本'), isFalse);
      expect(isPlainStreamingParagraph('调用 `flutter test` 验证'), isFalse);
      expect(isPlainStreamingParagraph('# 标题'), isFalse);
      expect(isPlainStreamingParagraph('- 列表项'), isFalse);
      expect(isPlainStreamingParagraph('1. 有序列表'), isFalse);
      expect(isPlainStreamingParagraph('> 引用内容'), isFalse);
      expect(isPlainStreamingParagraph('```dart\nvoid main() {}\n```'), isFalse);
    });
  });

  group('MarkdownMessageView Grok 流式动画', () {
    testWidgets('静态历史消息直接全量渲染，不启用流式段落动画', (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: DontChatTheme.light(),
          home: const Scaffold(
            body: MarkdownMessageView(
              data: '第一段历史消息。\n\n第二段历史消息。',
              isStreaming: false,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(GrokStreamingParagraph), findsNothing);
      expect(find.text('第一段历史消息。'), findsOneWidget);
      expect(find.text('第二段历史消息。'), findsOneWidget);
    });

    testWidgets('流式纯文本按大块渐显并在结束后平滑收敛到最终完整文本',
        (WidgetTester tester) async {
      var text = '你好，这是第一大块流式文本，长度足够直接触发整块丝滑淡入，用来验证大块流畅浮现效果。';
      var streaming = true;

      await tester.pumpWidget(
        MaterialApp(
          theme: DontChatTheme.light(),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                return Column(
                  children: [
                    MarkdownMessageView(
                      data: text,
                      isStreaming: streaming,
                    ),
                    TextButton(
                      onPressed: () => setState(() {
                        text = '$text\n\n这是第二段新块，包含 `inline_code` 与 **强调**。';
                        streaming = false;
                      }),
                      child: const Text('finish'),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      );

      // 流式初期：整块释放并使用 GrokRevealBlock + GrokStreamingParagraph 平滑浮现
      await tester.pump(const Duration(milliseconds: 240));
      expect(find.byType(GrokStreamingParagraph), findsOneWidget);
      expect(find.byType(GrokRevealBlock), findsOneWidget);

      // 追加第二段含 Markdown 语法并结束流式，验证优雅收尾与完整渲染
      await tester.tap(find.text('finish'));
      await tester.pump();
      await tester.pumpAndSettle();

      expect(find.byType(GrokStreamingParagraph), findsNothing);
      expect(find.text('inline_code'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('开启系统减弱动态效果时流式文本立即全量显示', (WidgetTester tester) async {
      const fullText = '系统开启减弱动态效果时，这段较长的流式内容应当立即全部显示而不分块延迟。';
      await tester.pumpWidget(
        MaterialApp(
          theme: DontChatTheme.light(),
          home: const MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: Scaffold(
              body: MarkdownMessageView(
                data: fullText,
                isStreaming: true,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text(fullText), findsOneWidget);
    });
  });

  group('ChatSurface 自动跟滚与打开会话定位', () {
    testWidgets('打开长会话及切换会话时自动滑入定位到最新消息底部', (WidgetTester tester) async {
      final threadA = ConversationThread(
        id: 't_a',
        title: '长会话 A',
        updatedAt: DateTime(2026, 12, 10, 10, 0),
        messages: _longMessages('A', 16),
      );
      final threadB = ConversationThread(
        id: 't_b',
        title: '长会话 B',
        updatedAt: DateTime(2026, 12, 10, 11, 0),
        messages: _longMessages('B', 14),
      );
      final notifier = _TestAppStateNotifier([threadA, threadB], threadA.id);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appStateProvider.overrideWith(() => notifier)],
          child: MaterialApp(
            theme: DontChatTheme.light(),
            home: const Scaffold(
              body: SizedBox(width: 900, height: 600, child: ChatSurface()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final scrollViewA =
          tester.widget<CustomScrollView>(find.byType(CustomScrollView));
      final controllerA = scrollViewA.controller!;
      expect(scrollViewA.reverse, isTrue);
      expect(controllerA.position.maxScrollExtent, greaterThan(0));
      expect(controllerA.position.pixels, closeTo(0.0, 1.0));

      // 切换到会话 B（由 ValueKey 隔离生命周期），首帧即位于最新消息底部
      notifier.switchThread(threadB.id);
      await tester.pumpAndSettle();

      final scrollViewB =
          tester.widget<CustomScrollView>(find.byType(CustomScrollView));
      final controllerB = scrollViewB.controller!;
      expect(controllerB.position.maxScrollExtent, greaterThan(0));
      expect(controllerB.position.pixels, closeTo(0.0, 1.0));
    });

    testWidgets('流式内容持续增长时自动平滑跟随到底部', (WidgetTester tester) async {
      final thread = ConversationThread(
        id: 't_stream',
        title: '流式会话',
        updatedAt: DateTime(2026, 12, 10, 10, 0),
        messages: _longMessages('S', 12, lastStreaming: true),
      );
      final notifier = _TestAppStateNotifier([thread], thread.id);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [appStateProvider.overrideWith(() => notifier)],
          child: MaterialApp(
            theme: DontChatTheme.light(),
            home: const Scaffold(
              body: SizedBox(width: 900, height: 600, child: ChatSurface()),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));

      final scrollView =
          tester.widget<CustomScrollView>(find.byType(CustomScrollView));
      final controller = scrollView.controller!;
      final beforeExtent = controller.position.maxScrollExtent;

      // 模拟流式不断追加多段内容
      for (var i = 0; i < 4; i++) {
        notifier.appendStreamContent('\n\n新增第 $i 段流式回复内容，用于验证自动平滑跟滚。');
        await tester.pump(const Duration(milliseconds: 180));
      }
      await tester.pump(const Duration(milliseconds: 600));

      expect(controller.position.maxScrollExtent, greaterThan(beforeExtent));
      expect(controller.position.pixels, closeTo(0.0, 1.0));
    });
  });

  group('工具调用流畅动画 (_ToolPill)', () {
    testWidgets('工具调用支持入场动画、运行态扫光、状态图标平滑切换与详情展开',
        (WidgetTester tester) async {
      var tool = const ToolCallItem(
        id: 'tc_1',
        name: 'read_file',
        summary: '读取 lib/app.dart',
        status: ToolExecutionStatus.running,
      );
      var streaming = true;

      await tester.pumpWidget(
        MaterialApp(
          theme: DontChatTheme.light(),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    MessageTurnWidget(
                      message: ChatMessage(
                        id: 'a_tool',
                        role: MessageRole.assistant,
                        content: '',
                        isStreaming: streaming,
                        toolCalls: [tool],
                        createdAt: DateTime(2026, 12, 10, 11, 0),
                      ),
                      modelName: 'Test',
                      onOpenArtifact: (_) {},
                    ),
                    TextButton(
                      onPressed: () => setState(() {
                        tool = tool.copyWith(
                          status: ToolExecutionStatus.completed,
                          output: '已成功读取 128 行代码',
                        );
                        streaming = false;
                      }),
                      child: const Text('complete_tool'),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      );

      // 运行态：可见工具摘要与扫光 ShaderMask
      await tester.pump(const Duration(milliseconds: 120));
      expect(find.text('读取 lib/app.dart'), findsOneWidget);
      expect(find.byType(ShaderMask), findsOneWidget);

      // 点击展开详情
      await tester.tap(find.text('读取 lib/app.dart'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('工具：read_file · 运行中'), findsOneWidget);

      // 完成工具调用：平滑切换为对勾图标并更新输出详情
      await tester.tap(find.text('complete_tool'));
      await tester.pumpAndSettle();

      expect(find.byIcon(LucideIcons.check), findsOneWidget);
      expect(find.text('工具：read_file · 已完成'), findsOneWidget);
      expect(find.text('已成功读取 128 行代码'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
