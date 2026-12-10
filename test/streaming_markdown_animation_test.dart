import 'package:dontchat/core/theme/dontchat_theme.dart';
import 'package:dontchat/features/chat/grok_streaming_renderer.dart';
import 'package:dontchat/features/chat/markdown_message_view.dart';
import 'package:dontchat/features/chat/streaming_chunk_buffer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('StreamingChunkBuffer', () {
    test('按自然标点和空格边界分块释放，不截断英文单词', () {
      final buffer = StreamingChunkBuffer(initialText: '');
      buffer.updateTarget('Hello streaming world, this is Grok style animation.');

      final chunks = <String>[];
      var t = Duration.zero;
      while (buffer.hasPending) {
        final chunk = buffer.revealNext(t);
        if (chunk != null) chunks.add(chunk.text);
        t += const Duration(milliseconds: 60);
      }

      expect(chunks.length, greaterThan(1));
      expect(chunks.join(), buffer.targetText);
      // 验证中间块不会把单词 "streaming" 拦腰截断
      expect(chunks.any((c) => c.contains('streaming')), isTrue);
    });

    test('保护 UTF-16 代理对，不从 Emoji 中间截断', () {
      final buffer = StreamingChunkBuffer(
        initialText: '',
        minChunkChars: 3,
        normalChunkChars: 5,
      );
      const text = '你好🚀🎉✨测试流式文本动画效果🔥💡';
      buffer.updateTarget(text);

      final chunks = <String>[];
      var t = Duration.zero;
      while (buffer.hasPending) {
        final chunk = buffer.revealNext(t);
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
        t += const Duration(milliseconds: 60);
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

    testWidgets('流式纯文本按块渐显并在结束后平滑收敛到最终完整文本',
        (WidgetTester tester) async {
      var text = '你好，这是第一块流式文本，用来验证分块柔焦动画效果。';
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

      // 流式初期：使用 GrokStreamingParagraph 进行块内 Chunk 柔焦淡入
      await tester.pump(const Duration(milliseconds: 60));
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
}
