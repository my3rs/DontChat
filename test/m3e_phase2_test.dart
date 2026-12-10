import 'package:dontchat/core/theme/dontchat_colors.dart';
import 'package:dontchat/core/theme/dontchat_theme.dart';
import 'package:dontchat/core/widgets/m3e_widgets.dart';
import 'package:dontchat/features/chat/chat_surface.dart';
import 'package:dontchat/features/chat/message_turn_widget.dart';
import 'package:dontchat/features/sidebar/sidebar_view.dart';
import 'package:dontchat/models/chat_models.dart';
import 'package:dontchat/state/app_state.dart';
import 'package:flutter/gestures.dart';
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

    final levelBtn = find.byKey(const ValueKey('thinking_level_button'));
    await tester.tap(levelBtn);
    await tester.pump();
    expect(find.text('深度思考强度'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('thinking_option_max')));
    await tester.pump();
    expect(find.text('深度思考强度'), findsNothing);
    expect(
      find.descendant(of: levelBtn, matching: find.text('深度思考 · 最大')),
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

  testWidgets('M3ePillButton outlined 悬停过渡不经过透明黑色且无过冲闪烁',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: DontChatTheme.light(),
        home: Scaffold(
          body: Center(
            child: M3ePillButton(
              label: '取消',
              variant: M3eButtonVariant.outlined,
              onPressed: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final containerFinder = find.descendant(
      of: find.byType(M3ePillButton),
      matching: find.byType(AnimatedContainer),
    );
    final animated = tester.widget<AnimatedContainer>(containerFinder);
    final restDeco = animated.decoration! as BoxDecoration;
    // 未悬停底色必须与 slotBg 同 RGB（alpha=0），避免 Color.lerp 从透明黑经过深灰
    expect(restDeco.color, DontChatColors.light.slotBg.withValues(alpha: 0));
    expect(animated.curve, DontChatTokens.effectsCurve);
  });

  testWidgets('M3ePillButton danger 悬停过渡始终保持不透明且平滑无闪烁',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: DontChatTheme.light(),
        home: Scaffold(
          body: Center(
            child: M3ePillButton(
              label: '删除所有',
              variant: M3eButtonVariant.danger,
              onPressed: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final containerFinder = find.descendant(
      of: find.byType(M3ePillButton),
      matching: find.byType(AnimatedContainer),
    );
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(gesture.removePointer);
    await gesture.addPointer(location: Offset.zero);
    await tester.pump();
    await gesture.moveTo(tester.getCenter(find.byType(M3ePillButton)));

    // 采样悬停过渡各帧，确认背景色始终保持不透明（alpha == 1.0）避免中途爆红闪烁
    for (var ms = 0; ms <= 180; ms += 30) {
      await tester.pump(const Duration(milliseconds: 30));
      final rendered = tester.widget<Container>(
        find
            .descendant(
              of: containerFinder,
              matching: find.byType(Container),
            )
            .first,
      );
      final deco = rendered.decoration! as BoxDecoration;
      expect(deco.color!.a, closeTo(1.0, 0.001));
    }
  });

  testWidgets('输入框「工作区」胶囊按钮按下过渡平滑且不闪出直角方框', (WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: DontChatTheme.light(),
          home: const Scaffold(
            body: SizedBox(width: 960, height: 760, child: ChatSurface()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 默认处于「仅对话」模式，需先开启「本地工具」才会展示工作区胶囊
    await tester.tap(find.byKey(const ValueKey('agent_mode_toggle_pill')));
    await tester.pumpAndSettle();

    final workspaceContainer = find.ancestor(
      of: find.text('默认工作区'),
      matching: find.byType(AnimatedContainer),
    );
    final animated = tester.widget<AnimatedContainer>(workspaceContainer.first);
    final restDeco = animated.decoration! as BoxDecoration;
    expect(restDeco.borderRadius, BorderRadius.circular(15.0));
    expect(animated.curve, DontChatTokens.effectsCurve);

    // 模拟按住过程并采样多帧，确认实时渲染圆角始终在 [10, 15]，不会过冲变负或变直角
    final gesture =
        await tester.startGesture(tester.getCenter(find.text('默认工作区')));
    for (var ms = 0; ms < 200; ms += 20) {
      await tester.pump(const Duration(milliseconds: 20));
      final renderedContainer = find.descendant(
        of: workspaceContainer.first,
        matching: find.byType(Container),
      );
      final deco = tester
          .widget<Container>(renderedContainer.first)
          .decoration! as BoxDecoration;
      final br = deco.borderRadius! as BorderRadius;
      expect(br.topLeft.x, greaterThanOrEqualTo(DontChatTokens.radiusSm));
      expect(br.topLeft.x, lessThanOrEqualTo(15.0));
    }
    await gesture.cancel();
    await tester.pumpAndSettle();
  });

  testWidgets(
      '消息编辑区能力栏采用 M3E Standard Button Group：支持选中形变、按压邻居挤压与 Reduce Motion',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: DontChatTheme.light(),
          home: const Scaffold(
            body: SizedBox(width: 960, height: 760, child: ChatSurface()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final attachBtn = find.byKey(const ValueKey('composer_attach_button'));
    final webBtn = find.byKey(const ValueKey('web_search_toggle_pill'));
    final thinkBtn = find.byKey(const ValueKey('thinking_level_button'));
    final agentBtn = find.byKey(const ValueKey('agent_mode_toggle_pill'));

    expect(attachBtn, findsOneWidget);
    expect(find.byKey(const ValueKey('composer_capability_button_group')),
        findsOneWidget);
    // 宽屏下附件与所有能力按钮必须横向排列在同一行，且按钮宽度自适应内容不被撑满
    expect(tester.getTopLeft(attachBtn).dx,
        lessThan(tester.getTopLeft(webBtn).dx));
    expect(tester.getTopLeft(webBtn).dy,
        closeTo(tester.getTopLeft(attachBtn).dy, 0.5));
    expect(tester.getTopLeft(thinkBtn).dy,
        closeTo(tester.getTopLeft(webBtn).dy, 0.5));
    expect(tester.getTopLeft(agentBtn).dy,
        closeTo(tester.getTopLeft(webBtn).dy, 0.5));
    expect(tester.getTopLeft(webBtn).dx,
        lessThan(tester.getTopLeft(thinkBtn).dx));
    expect(tester.getTopLeft(thinkBtn).dx,
        lessThan(tester.getTopLeft(agentBtn).dx));
    expect(tester.getSize(webBtn).width, lessThan(180));
    expect(tester.getSize(attachBtn), const Size(30, 30));

    // 1. 选中态为圆角矩形（8px），未选中态为完整胶囊（15px）
    BorderRadius radiusOf(Finder pillFinder) {
      final container = tester.widget<AnimatedContainer>(
        find
            .descendant(of: pillFinder, matching: find.byType(AnimatedContainer))
            .first,
      );
      return (container.decoration! as BoxDecoration).borderRadius!
          as BorderRadius;
    }

    EdgeInsets paddingOf(Finder pillFinder) {
      final padded = tester.widget<AnimatedPadding>(
        find
            .descendant(of: pillFinder, matching: find.byType(AnimatedPadding))
            .first,
      );
      return padded.padding as EdgeInsets;
    }

    expect(radiusOf(webBtn), BorderRadius.circular(DontChatTokens.radiusXs));
    expect(radiusOf(thinkBtn), BorderRadius.circular(DontChatTokens.radiusXs));
    expect(radiusOf(agentBtn), BorderRadius.circular(15.0));

    // 2. 按住首个按钮（联网搜索）：自身扩张（17px），紧邻兄弟（深度思考）缩窄（8px），非邻居（仅对话）保持 11px
    final pressGesture = await tester.startGesture(tester.getCenter(webBtn));
    await tester.pump();
    expect(paddingOf(webBtn).left, closeTo(17.0, 0.01));
    expect(paddingOf(thinkBtn).left, closeTo(8.0, 0.01));
    expect(paddingOf(agentBtn).left, closeTo(11.0, 0.01));

    await pressGesture.cancel();
    await tester.pumpAndSettle();
    expect(paddingOf(webBtn).left, closeTo(11.0, 0.01));
    expect(paddingOf(thinkBtn).left, closeTo(11.0, 0.01));

    // 3. Reduce Motion 启用时，按住按钮不触发邻居宽度挤压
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
    await tester.pump();

    final rmGesture = await tester.startGesture(tester.getCenter(webBtn));
    await tester.pump();
    expect(paddingOf(webBtn).left, closeTo(11.0, 0.01));
    expect(paddingOf(thinkBtn).left, closeTo(11.0, 0.01));
    await rmGesture.cancel();
  });
}
