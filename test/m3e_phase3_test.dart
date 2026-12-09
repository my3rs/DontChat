import 'package:dontchat/core/theme/dontchat_colors.dart';
import 'package:dontchat/core/theme/dontchat_theme.dart';
import 'package:dontchat/features/chat/chat_surface.dart';
import 'package:dontchat/features/chat/message_turn_widget.dart';
import 'package:dontchat/features/shell/desktop_shell.dart';
import 'package:dontchat/features/sidebar/sidebar_view.dart';
import 'package:dontchat/models/chat_models.dart';
import 'package:dontchat/state/app_state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Phase3SeededNotifier extends AppStateNotifier {
  _Phase3SeededNotifier(this._transform);

  final AppState Function(AppState base) _transform;

  @override
  AppState build() => _transform(super.build());
}

void main() {
  test('DontChatTheme maps full M3E ColorScheme, DialogTheme, Shape Scale, and Motion Scheme',
      () {
    final light = DontChatTheme.light();
    final dark = DontChatTheme.dark();

    expect(light.colorScheme.primaryContainer, DontChatColors.light.accentSoft);
    expect(light.colorScheme.onPrimaryContainer, DontChatColors.light.accentFg);
    expect(light.colorScheme.errorContainer, DontChatColors.light.dangerBg);
    expect(light.colorScheme.onErrorContainer, DontChatColors.light.dangerFg);
    expect(light.colorScheme.scrim, DontChatColors.light.scrim);

    expect(dark.colorScheme.primaryContainer, DontChatColors.dark.accentSoft);
    expect(dark.colorScheme.onPrimaryContainer, DontChatColors.dark.accentFg);
    expect(dark.colorScheme.errorContainer, DontChatColors.dark.dangerBg);
    expect(dark.colorScheme.onErrorContainer, DontChatColors.dark.dangerFg);
    expect(dark.colorScheme.scrim, DontChatColors.dark.scrim);

    final lightDialogShape = light.dialogTheme.shape! as RoundedRectangleBorder;
    expect(
      lightDialogShape.borderRadius,
      BorderRadius.circular(DontChatTokens.radiusXl),
    );
    expect(DontChatTokens.radiusXl, 24);
    expect(DontChatTokens.radiusBadge, 6);
    expect(DontChatTokens.radius2xs, 4);

    final mono = DontChatTokens.monoStyle(fontSize: 13);
    expect(mono.fontFamilyFallback, DontChatTokens.monoFontFallback);
    expect(DontChatTokens.spatialDefaultCurve, DontChatTokens.easeSpatial);
    expect(DontChatTokens.effectsCurve, DontChatTokens.easeOut);
  });

  testWidgets(
      'Empty ChatSurface displays expressive welcome prompts and prefills composer without auto-sending',
      (WidgetTester tester) async {
    final emptyThread = ConversationThread(
      id: 't_empty_welcome',
      title: '测试空会话',
      updatedAt: DateTime(2026, 12, 9, 9, 0),
      messages: const [],
    );

    final container = ProviderContainer(
      overrides: [
        appStateProvider.overrideWith(
          () => _Phase3SeededNotifier(
            (base) => base.copyWith(
              threads: [emptyThread],
              activeThreadId: emptyThread.id,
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
            body: SizedBox(width: 960, height: 760, child: ChatSurface()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('有什么我可以帮你的？'), findsOneWidget);
    expect(find.byType(AnimatedFractionallySizedBox), findsOneWidget);

    const samplePrompt = '帮我梳理系统架构与权衡方案';
    await tester.tap(find.text(samplePrompt));
    await tester.pumpAndSettle();

    // Prompt fills composer TextField without creating a user message turn.
    final composerField = tester.widget<TextField>(find.byType(TextField).last);
    expect(composerField.controller?.text, samplePrompt);
    expect(container.read(appStateProvider).activeThread.messages, isEmpty);
  });

  testWidgets(
      'Sidebar thread tiles and artifact entry cards expose keyboard-accessible button semantics',
      (WidgetTester tester) async {
    final t0 = DateTime(2026, 12, 9, 9, 10);
    final t1 = ConversationThread(
      id: 't_1',
      title: '第一个会话',
      updatedAt: t0,
      messages: const [],
    );
    final t2 = ConversationThread(
      id: 't_2',
      title: '第二个会话',
      updatedAt: t0,
      messages: const [],
    );

    final container = ProviderContainer(
      overrides: [
        appStateProvider.overrideWith(
          () => _Phase3SeededNotifier(
            (base) => base.copyWith(
              threads: [t1, t2],
              activeThreadId: t1.id,
            ),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);

    var openedArtifact = false;

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: DontChatTheme.dark(),
          home: Scaffold(
            body: Row(
              children: [
                const SizedBox(width: 280, child: SidebarView()),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: MessageTurnWidget(
                      message: ChatMessage(
                        id: 'a_art',
                        role: MessageRole.assistant,
                        content: '生成了一个组件。',
                        artifact: const ArtifactItem(
                          id: 'art_k',
                          title: '交互式原型卡片',
                          language: 'html',
                          code: '<div>ok</div>',
                        ),
                        createdAt: t0,
                      ),
                      modelName: 'Claude',
                      onOpenArtifact: (_) => openedArtifact = true,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('第二个会话'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('第二个会话'));
    await tester.pumpAndSettle();
    expect(container.read(appStateProvider).activeThreadId, 't_2');

    expect(find.bySemanticsLabel('交互式原型卡片'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('交互式原型卡片'));
    await tester.pumpAndSettle();
    expect(openedArtifact, isTrue);
  });

  testWidgets(
      'DesktopShell transitions smoothly between ChatSurface, SettingsView, and ArtifactPanel',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 860);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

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

    expect(find.byType(ChatSurface), findsOneWidget);
    expect(find.text('有什么我可以帮你的？'), findsOneWidget);

    // Switch to SettingsView
    container.read(appStateProvider.notifier).openSettings();
    await tester.pumpAndSettle();
    expect(find.text('通用'), findsOneWidget);

    // Return to ChatSurface and toggle ArtifactPanel
    container.read(appStateProvider.notifier).backToChat();
    await tester.pumpAndSettle();
    expect(find.byType(ChatSurface), findsOneWidget);

    container.read(appStateProvider.notifier).toggleArtifactPanel();
    await tester.pumpAndSettle();
    expect(find.text('Artifact 预览'), findsOneWidget);

    // Also verify instant transitions under Reduce Motion
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: MaterialApp(
            theme: DontChatTheme.dark(),
            home: const DesktopShell(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    container.read(appStateProvider.notifier).openSettings();
    await tester.pumpAndSettle();
    expect(find.text('通用'), findsOneWidget);
  });
}
