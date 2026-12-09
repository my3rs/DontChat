import 'package:dontchat/app.dart';
import 'package:dontchat/core/theme/dontchat_colors.dart';
import 'package:dontchat/core/theme/dontchat_theme.dart';
import 'package:dontchat/features/artifact/artifact_panel.dart';
import 'package:dontchat/features/chat/message_turn_widget.dart';
import 'package:dontchat/features/sidebar/sidebar_view.dart';
import 'package:dontchat/models/chat_models.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
      'Dark theme uses high-contrast accentFg and dangerFg on error, artifact, and markdown links',
      (WidgetTester tester) async {
    final msg = ChatMessage(
      id: 'a_dark_1',
      role: MessageRole.assistant,
      content: '查看 [官方文档](https://example.com) 了解详情。',
      errorMessage: '请求超时',
      artifact: const ArtifactItem(
        id: 'art_1',
        title: 'Demo Preview',
        language: 'html',
        code: '<div>Hi</div>',
      ),
      createdAt: DateTime(2026, 12, 8, 10, 0),
      isStreaming: false,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: DontChatTheme.dark(),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(24),
            child: MessageTurnWidget(
              message: msg,
              modelName: 'Claude Sonnet',
              onOpenArtifact: (_) {},
              onOpenSettings: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final errorTitle = tester.widget<Text>(find.text('生成遇到问题'));
    expect(errorTitle.style?.color, DontChatColors.dark.dangerFg);

    final errorIcon = tester.widget<Icon>(find.byIcon(LucideIcons.circleAlert));
    expect(errorIcon.color, DontChatColors.dark.dangerFg);

    final previewLabel = tester.widget<Text>(find.text('打开预览 →'));
    expect(previewLabel.style?.color, DontChatColors.dark.accentFg);

    final artifactIcon = tester.widget<Icon>(find.byIcon(LucideIcons.globe));
    expect(artifactIcon.color, DontChatColors.dark.accentFg);

    final richTexts = tester.widgetList<RichText>(find.byType(RichText));
    final linkColors = <Color?>[];
    for (final richText in richTexts) {
      richText.text.visitChildren((span) {
        if (span is TextSpan && span.recognizer is TapGestureRecognizer) {
          linkColors.add(span.style?.color);
        }
        return true;
      });
    }
    expect(linkColors, isNotEmpty);
    expect(linkColors, everyElement(DontChatColors.dark.accentFg));
  });

  test('buildArtifactHtmlDocument adapts HTML, SVG, and Mermaid for light and dark themes',
      () {
    const htmlArtifact = ArtifactItem(
      id: 'html_1',
      title: 'Card',
      language: 'html',
      code: '<p>Hello</p>',
    );
    final lightHtml = buildArtifactHtmlDocument(
      htmlArtifact,
      brightness: Brightness.light,
      dc: DontChatColors.light,
    );
    final darkHtml = buildArtifactHtmlDocument(
      htmlArtifact,
      brightness: Brightness.dark,
      dc: DontChatColors.dark,
    );
    expect(lightHtml, contains('color-scheme:light;'));
    expect(lightHtml, contains('background:#FFFFFF;color:#18191C;'));
    expect(darkHtml, contains('color-scheme:dark;'));
    expect(darkHtml, contains('background:#1C1F26;color:#F3F4F6;'));

    const svgArtifact = ArtifactItem(
      id: 'svg_1',
      title: 'Shape',
      language: 'svg',
      code: '<svg><circle r="10"/></svg>',
    );
    final lightSvg = buildArtifactHtmlDocument(
      svgArtifact,
      brightness: Brightness.light,
      dc: DontChatColors.light,
    );
    final darkSvg = buildArtifactHtmlDocument(
      svgArtifact,
      brightness: Brightness.dark,
      dc: DontChatColors.dark,
    );
    expect(lightSvg, contains('background:#F2F3F5;'));
    expect(darkSvg, contains('background:#0E1014;'));

    const mermaidArtifact = ArtifactItem(
      id: 'mmd_1',
      title: 'Flow',
      language: 'mermaid',
      code: 'graph TD; A-->B;',
    );
    final lightMermaid = buildArtifactHtmlDocument(
      mermaidArtifact,
      brightness: Brightness.light,
      dc: DontChatColors.light,
    );
    final darkMermaid = buildArtifactHtmlDocument(
      mermaidArtifact,
      brightness: Brightness.dark,
      dc: DontChatColors.dark,
    );
    expect(lightMermaid, contains("theme:'default'"));
    expect(lightMermaid, contains('background:#FFFFFF;'));
    expect(darkMermaid, contains("theme:'dark'"));
    expect(darkMermaid, contains('background:#1C1F26;'));
  });

  testWidgets(
      'Reduce Motion stops repeating animations and zeroes implicit transition durations',
      (WidgetTester tester) async {
    final streamingMsg = ChatMessage(
      id: 'a_stream_1',
      role: MessageRole.assistant,
      content: '',
      toolCalls: const [
        ToolCallItem(
          id: 't_1',
          name: 'read_file',
          summary: '读取配置中',
          status: ToolExecutionStatus.running,
        ),
      ],
      createdAt: DateTime(2026, 12, 8, 10, 5),
      isStreaming: true,
    );

    final streamingContentMsg = ChatMessage(
      id: 'a_stream_2',
      role: MessageRole.assistant,
      content: '正在输出正文',
      createdAt: DateTime(2026, 12, 8, 10, 6),
      isStreaming: true,
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: MaterialApp(
            theme: DontChatTheme.dark(),
            home: Scaffold(
              body: Row(
                children: [
                  const SidebarView(),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.all(24),
                      children: [
                        MessageTurnWidget(
                          message: streamingMsg,
                          modelName: 'Claude Sonnet',
                          onOpenArtifact: (_) {},
                        ),
                        const SizedBox(height: 16),
                        MessageTurnWidget(
                          message: streamingContentMsg,
                          modelName: 'Claude Sonnet',
                          onOpenArtifact: (_) {},
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    // Would time out if _BentoTypingDots, _StreamingCursor, or _ToolPill pulse
    // kept scheduling infinite frames under disableAnimations: true.
    await tester.pumpAndSettle();

    final sidebarContainer = tester
        .widgetList<AnimatedContainer>(
          find.descendant(
            of: find.byType(SidebarView),
            matching: find.byType(AnimatedContainer),
          ),
        )
        .first;
    expect(sidebarContainer.duration, Duration.zero);
    expect(find.text('正在思考并生成回复...'), findsOneWidget);
    expect(find.text('正在输出正文'), findsOneWidget);
  });

  testWidgets('DontChatApp boots cleanly under dark theme and Reduce Motion',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: DontChatApp(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('新对话'), findsOneWidget);
  });
}
