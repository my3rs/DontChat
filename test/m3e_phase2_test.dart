import 'package:dontchat/core/theme/dontchat_theme.dart';
import 'package:dontchat/core/widgets/m3e_widgets.dart';
import 'package:dontchat/features/chat/chat_surface.dart';
import 'package:dontchat/features/chat/message_turn_widget.dart';
import 'package:dontchat/features/sidebar/sidebar_view.dart';
import 'package:dontchat/models/chat_models.dart';
import 'package:dontchat/state/app_state.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

class _Phase2SeededNotifier extends AppStateNotifier {
  _Phase2SeededNotifier(this._transform);

  final AppState Function(AppState base) _transform;

  @override
  AppState build() => _transform(super.build());
}

void main() {
  testWidgets(
      'M3eIconButton supports press morphing, keyboard activation, semantics, and Reduce Motion',
      (WidgetTester tester) async {
    var tapped = 0;

    await tester.pumpWidget(
      MaterialApp(
        theme: DontChatTheme.light(),
        home: Scaffold(
          body: Center(
            child: M3eIconButton(
              icon: LucideIcons.plus,
              tooltip: '添加操作',
              onPressed: () => tapped++,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('添加操作'), findsOneWidget);
    expect(find.byTooltip('添加操作'), findsOneWidget);

    final containerFinder = find.descendant(
      of: find.byType(M3eIconButton),
      matching: find.byType(AnimatedContainer),
    );
    final restDecoration =
        tester.widget<AnimatedContainer>(containerFinder).decoration!
            as BoxDecoration;
    expect(
      restDecoration.borderRadius,
      BorderRadius.circular(DontChatTokens.radiusPill),
    );

    final center = tester.getCenter(find.byType(M3eIconButton));
    final gesture = await tester.startGesture(center);
    await tester.pump(const Duration(milliseconds: 200));
    final pressedDecoration =
        tester.widget<AnimatedContainer>(containerFinder).decoration!
            as BoxDecoration;
    expect(
      pressedDecoration.borderRadius,
      BorderRadius.circular(DontChatTokens.radiusXs),
    );
    await gesture.up();
    await tester.pumpAndSettle();
    expect(tapped, 1);

    // Keyboard activation via Tab + Enter / Space
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(tapped, 2);

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(tapped, 3);

    // Reduce Motion zeroes transition duration
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: MaterialApp(
          theme: DontChatTheme.light(),
          home: Scaffold(
            body: Center(
              child: M3eIconButton(
                icon: LucideIcons.plus,
                tooltip: '添加操作',
                onPressed: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<AnimatedContainer>(containerFinder).duration,
      Duration.zero,
    );
  });

  testWidgets(
      'M3eSplitButton handles independent segments, menuOpen morphing, and keyboard activation',
      (WidgetTester tester) async {
    var leadingCount = 0;
    var trailingCount = 0;
    var menuOpen = false;

    await tester.pumpWidget(
      MaterialApp(
        theme: DontChatTheme.dark(),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              return Center(
                child: M3eSplitButton(
                  leadingIcon: LucideIcons.brain,
                  leadingLabel: '深度思考 · 中',
                  leadingKey: const ValueKey('split_leading'),
                  onLeadingPressed: () => leadingCount++,
                  trailingKey: const ValueKey('split_trailing'),
                  onTrailingPressed: () {
                    trailingCount++;
                    setState(() => menuOpen = !menuOpen);
                  },
                  active: true,
                  menuOpen: menuOpen,
                ),
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final leadingContainerFinder = find.descendant(
      of: find.byKey(const ValueKey('split_leading')),
      matching: find.byType(AnimatedContainer),
    );
    final rotationFinder = find.descendant(
      of: find.byKey(const ValueKey('split_trailing')),
      matching: find.byType(AnimatedRotation),
    );
    final trailingContainerFinder = find.descendant(
      of: find.byKey(const ValueKey('split_trailing')),
      matching: find.byType(AnimatedContainer),
    );

    // Rest state: leading inner corner is 4px, trailing is D-shaped (4px inner / 999px outer, 32x30)
    final leadingRestDeco = tester
        .widget<AnimatedContainer>(leadingContainerFinder)
        .decoration! as BoxDecoration;
    expect(
      leadingRestDeco.borderRadius,
      const BorderRadius.only(
        topLeft: Radius.circular(DontChatTokens.radiusPill),
        bottomLeft: Radius.circular(DontChatTokens.radiusPill),
        topRight: Radius.circular(DontChatTokens.radius2xs),
        bottomRight: Radius.circular(DontChatTokens.radius2xs),
      ),
    );

    expect(tester.widget<AnimatedRotation>(rotationFinder).turns, 0.0);
    expect(
      tester.getSize(find.byKey(const ValueKey('split_trailing'))),
      const Size(32, 30),
    );
    final closedDecoration = tester
        .widget<AnimatedContainer>(trailingContainerFinder)
        .decoration! as BoxDecoration;
    expect(
      closedDecoration.borderRadius,
      const BorderRadius.only(
        topLeft: Radius.circular(DontChatTokens.radius2xs),
        bottomLeft: Radius.circular(DontChatTokens.radius2xs),
        topRight: Radius.circular(DontChatTokens.radiusPill),
        bottomRight: Radius.circular(DontChatTokens.radiusPill),
      ),
    );

    // Pressing leading expands inner corner from 4px to 8px
    final pressLeading = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('split_leading'))),
    );
    await tester.pump(const Duration(milliseconds: 200));
    final leadingPressedDeco = tester
        .widget<AnimatedContainer>(leadingContainerFinder)
        .decoration! as BoxDecoration;
    expect(
      leadingPressedDeco.borderRadius,
      const BorderRadius.only(
        topLeft: Radius.circular(DontChatTokens.radiusPill),
        bottomLeft: Radius.circular(DontChatTokens.radiusPill),
        topRight: Radius.circular(DontChatTokens.radiusXs),
        bottomRight: Radius.circular(DontChatTokens.radiusXs),
      ),
    );
    await pressLeading.up();
    await tester.pumpAndSettle();
    expect(leadingCount, 1);

    // Expanding trailing morphs D-shape (32x30) into full circle (30x30, 999px) and rotates 180deg
    await tester.tap(find.byKey(const ValueKey('split_trailing')));
    await tester.pumpAndSettle();
    expect(trailingCount, 1);
    expect(tester.widget<AnimatedRotation>(rotationFinder).turns, 0.5);
    expect(
      tester.getSize(find.byKey(const ValueKey('split_trailing'))),
      const Size(30, 30),
    );
    final openDecoration = tester
        .widget<AnimatedContainer>(trailingContainerFinder)
        .decoration! as BoxDecoration;
    expect(
      openDecoration.borderRadius,
      BorderRadius.circular(DontChatTokens.radiusPill),
    );

    // Keyboard activation on leading segment
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(leadingCount, 2);
  });

  testWidgets(
      'Composer send/stop button morphs shape and icon cleanly between idle and generating states',
      (WidgetTester tester) async {
    final t0 = DateTime(2026, 12, 9, 8, 0);
    final idleThread = ConversationThread(
      id: 't_idle',
      title: '测试对话',
      updatedAt: t0,
      messages: const [],
    );
    final generatingThread = ConversationThread(
      id: 't_gen',
      title: '生成中对话',
      updatedAt: t0,
      messages: [
        ChatMessage(
          id: 'u_1',
          role: MessageRole.user,
          content: '你好',
          createdAt: t0,
        ),
        ChatMessage(
          id: 'a_1',
          role: MessageRole.assistant,
          content: '正在输出',
          isStreaming: true,
          createdAt: t0,
        ),
      ],
    );

    // Idle state: circular 17px radius + arrowUp icon
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appStateProvider.overrideWith(
            () => _Phase2SeededNotifier(
              (base) => base.copyWith(
                threads: [idleThread],
                activeThreadId: idleThread.id,
              ),
            ),
          ),
        ],
        child: MaterialApp(
          theme: DontChatTheme.light(),
          home: const Scaffold(
            body: SizedBox(width: 900, height: 700, child: ChatSurface()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('composer_send_icon')), findsOneWidget);
    expect(find.byKey(const ValueKey('composer_stop_icon')), findsNothing);
    final sendBtnContainer = find.descendant(
      of: find.byTooltip('输入消息后发送'),
      matching: find.byType(AnimatedContainer),
    );
    final sendDeco = tester
        .widget<AnimatedContainer>(sendBtnContainer)
        .decoration! as BoxDecoration;
    expect(sendDeco.borderRadius, BorderRadius.circular(17));

    // Generating state (with Reduce Motion): squircle 10px radius + square stop icon
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          appStateProvider.overrideWith(
            () => _Phase2SeededNotifier(
              (base) => base.copyWith(
                threads: [generatingThread],
                activeThreadId: generatingThread.id,
              ),
            ),
          ),
        ],
        child: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: MaterialApp(
            theme: DontChatTheme.light(),
            home: const Scaffold(
              body: SizedBox(width: 900, height: 700, child: ChatSurface()),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('composer_stop_icon')), findsOneWidget);
    expect(find.byKey(const ValueKey('composer_send_icon')), findsNothing);
    final stopBtnContainer = find.descendant(
      of: find.byTooltip('停止生成'),
      matching: find.byType(AnimatedContainer),
    );
    final stopDeco = tester
        .widget<AnimatedContainer>(stopBtnContainer)
        .decoration! as BoxDecoration;
    expect(stopDeco.borderRadius, BorderRadius.circular(10));
  });

  testWidgets(
      'Thinking popover animates cleanly and respects Reduce Motion',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: MaterialApp(
            theme: DontChatTheme.light(),
            home: const Scaffold(
              body: SizedBox(width: 960, height: 760, child: ChatSurface()),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final toggleBtn = find.byKey(const ValueKey('thinking_toggle_button'));
    final levelBtn = find.byKey(const ValueKey('thinking_level_button'));
    await tester.tap(levelBtn);
    await tester.pump();
    expect(find.text('深度思考强度'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('thinking_option_max')));
    await tester.pump();
    expect(find.text('深度思考强度'), findsNothing);
    expect(
      find.descendant(of: toggleBtn, matching: find.text('深度思考 · 最大')),
      findsOneWidget,
    );
  });

  testWidgets(
      'Error card, empty sidebar, and tool approval card all use M3ePillButton instead of legacy Material buttons',
      (WidgetTester tester) async {
    final t0 = DateTime(2026, 12, 9, 8, 30);
    final errorMsg = ChatMessage(
      id: 'err_1',
      role: MessageRole.assistant,
      content: '',
      errorMessage: 'Network unreachable',
      createdAt: t0,
    );

    // 1. Error card uses M3ePillButton
    await tester.pumpWidget(
      MaterialApp(
        theme: DontChatTheme.light(),
        home: Scaffold(
          body: MessageTurnWidget(
            message: errorMsg,
            modelName: 'Claude',
            onOpenArtifact: (_) {},
            onOpenSettings: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(M3ePillButton), findsNWidgets(2));

    // 2. Empty sidebar uses M3ePillButton
    final emptyThread = ConversationThread(
      id: 't_empty',
      title: '空会话',
      updatedAt: t0,
      messages: const [],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appStateProvider.overrideWith(
            () => _Phase2SeededNotifier(
              (base) => base.copyWith(
                threads: [emptyThread],
                activeThreadId: emptyThread.id,
                searchQuery: 'no_such_match_xyz',
              ),
            ),
          ),
        ],
        child: MaterialApp(
          theme: DontChatTheme.light(),
          home: const Scaffold(
            body: SizedBox(width: 300, height: 600, child: SidebarView()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(M3ePillButton), findsOneWidget);

    // 3. Tool approval card uses 3 M3ePillButtons and no legacy Material buttons
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          appStateProvider.overrideWith(
            () => _Phase2SeededNotifier(
              (base) => base.copyWith(
                threads: [emptyThread],
                activeThreadId: emptyThread.id,
                pendingApproval: const PendingApprovalRequest(
                  id: 'req_1',
                  title: '执行命令确认',
                  message: 'rm -rf build',
                ),
              ),
            ),
          ),
        ],
        child: MaterialApp(
          theme: DontChatTheme.light(),
          home: const Scaffold(
            body: SizedBox(width: 960, height: 760, child: ChatSurface()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('执行命令确认'), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
    expect(find.byType(OutlinedButton), findsNothing);
    expect(find.byType(TextButton), findsNothing);
    for (final label in ['拒绝', '本次会话自动允许', '允许执行']) {
      expect(
        find.ancestor(
          of: find.text(label),
          matching: find.byType(M3ePillButton),
        ),
        findsOneWidget,
      );
    }
  });
}
