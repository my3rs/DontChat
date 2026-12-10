import 'package:dontchat/core/theme/dontchat_theme.dart';
import 'package:dontchat/features/chat/markdown_message_view.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('行内代码渲染为无边框圆角芯片且与正文基线对齐', (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: DontChatTheme.light(),
        home: const Scaffold(
          body: Padding(
            padding: EdgeInsets.all(24),
            child: MarkdownMessageView(
              data: '在`markdown_message_view.dart`里修改`TextStyle`。',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final codeFinder = find.text('markdown_message_view.dart');
    expect(codeFinder, findsOneWidget);

    // 验证内部 Text 不再使用直角的 TextStyle.background
    final codeText = tester.widget<Text>(codeFinder);
    expect(codeText.style?.background, isNull);
    expect(codeText.style?.backgroundColor, isNull);
    expect(codeText.style?.height, 1.3);

    // 验证外层圆角无边框胶囊样式
    final chipContainerFinder = find.ancestor(
      of: codeFinder,
      matching: find.byWidgetPredicate(
        (w) =>
            w is Container &&
            w.decoration is BoxDecoration &&
            (w.decoration! as BoxDecoration).borderRadius ==
                BorderRadius.circular(5),
      ),
    );
    expect(chipContainerFinder, findsOneWidget);

    final chipContainer = tester.widget<Container>(chipContainerFinder);
    final decoration = chipContainer.decoration! as BoxDecoration;
    expect(decoration.border, isNull);
    expect(decoration.color, Colors.black.withValues(alpha: 0.065));
    expect(
      chipContainer.padding,
      const EdgeInsets.symmetric(horizontal: 5.5, vertical: 1.5),
    );
    expect(chipContainer.margin, const EdgeInsets.symmetric(horizontal: 2));

    // 验证 WidgetSpan 与前后文字合并在同一段内联排版中，并使用基线对齐
    final richTextFinder = find.byWidgetPredicate(
      (w) =>
          w is Text &&
          w.textSpan is TextSpan &&
          ((w.textSpan! as TextSpan).children?.any((s) => s is WidgetSpan) ??
              false),
    );
    expect(richTextFinder, findsOneWidget);
    final paragraphSpan = tester.widget<Text>(richTextFinder).textSpan! as TextSpan;
    final widgetSpans =
        paragraphSpan.children!.whereType<WidgetSpan>().toList();
    expect(widgetSpans.length, 2);
    for (final span in widgetSpans) {
      expect(span.alignment, PlaceholderAlignment.baseline);
      expect(span.baseline, TextBaseline.alphabetic);
    }
  });

  testWidgets('深色模式下行内代码芯片使用柔和浅色背景', (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: DontChatTheme.dark(),
        home: const Scaffold(
          body: Padding(
            padding: EdgeInsets.all(24),
            child: MarkdownMessageView(data: '执行 `flutter test` 验证。'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final chipContainer = tester.widget<Container>(
      find.ancestor(
        of: find.text('flutter test'),
        matching: find.byWidgetPredicate(
          (w) =>
              w is Container &&
              w.decoration is BoxDecoration &&
              (w.decoration! as BoxDecoration).borderRadius ==
                  BorderRadius.circular(5),
        ),
      ),
    );
    final decoration = chipContainer.decoration! as BoxDecoration;
    expect(decoration.color, Colors.white.withValues(alpha: 0.11));
  });

  testWidgets('SelectionArea 跨行内代码芯片全选时文本连续且无不可见字符',
      (WidgetTester tester) async {
    SelectedContent? selected;

    await tester.pumpWidget(
      MaterialApp(
        theme: DontChatTheme.light(),
        home: Scaffold(
          body: SelectionArea(
            onSelectionChanged: (content) => selected = content,
            child: const Padding(
              padding: EdgeInsets.all(24),
              child: MarkdownMessageView(
                data: '在`foo.dart`里调用`bar()`。',
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final selectableRegionState = tester.state<SelectableRegionState>(
      find.byType(SelectableRegion),
    );
    selectableRegionState.selectAll(SelectionChangedCause.keyboard);
    await tester.pumpAndSettle();

    expect(selected, isNotNull);
    expect(selected!.plainText, '在foo.dart里调用bar()。');
    expect(selected!.plainText.contains('\uFFFC'), isFalse);
  });

  testWidgets('超长行内代码在窄容器下自动折行且不溢出', (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: DontChatTheme.light(),
        home: const Scaffold(
          body: SizedBox(
            width: 240,
            child: MarkdownMessageView(
              data:
                  '路径是 `/Users/example/very/long/path/to/markdown_message_view_implementation.dart` 结束。',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });
}
