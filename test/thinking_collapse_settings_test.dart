import 'package:dontchat/app.dart';
import 'package:dontchat/core/theme/dontchat_theme.dart';
import 'package:dontchat/core/widgets/m3e_widgets.dart';
import 'package:dontchat/features/chat/message_turn_widget.dart';
import 'package:dontchat/models/chat_models.dart';
import 'package:dontchat/state/app_state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('外观设置页展示思考内容开关并支持默认折叠与自动折叠联动',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1060, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const SettingsWindowApp(),
      ),
    );
    await tester.pumpAndSettle();

    // 切换到「外观」标签页
    await tester.tap(find.text('外观').first);
    await tester.pumpAndSettle();

    expect(find.text('思考内容'), findsOneWidget);
    expect(find.text('默认折叠思考内容'), findsOneWidget);
    expect(find.text('完成推理后自动折叠思考内容'), findsOneWidget);

    M3eSwitch findSwitchByLabel(String label) {
      return tester.widget<M3eSwitch>(
        find.byWidgetPredicate(
          (w) => w is M3eSwitch && w.label == label,
        ),
      );
    }

    // 初始状态：默认折叠关闭，完成后自动折叠开启且可交互
    expect(container.read(appStateProvider).defaultCollapseThinking, isFalse);
    expect(
      container.read(appStateProvider).autoCollapseThinkingAfterComplete,
      isTrue,
    );
    expect(findSwitchByLabel('默认折叠思考内容').value, isFalse);
    final autoSwitchInitial = findSwitchByLabel('完成推理后自动折叠思考内容');
    expect(autoSwitchInitial.value, isTrue);
    expect(autoSwitchInitial.enabled, isTrue);

    // 开启「默认折叠思考内容」后，「完成推理后自动折叠思考内容」应自动禁用
    await tester.tap(
      find.byWidgetPredicate(
        (w) => w is M3eSwitch && w.label == '默认折叠思考内容',
      ),
    );
    await tester.pumpAndSettle();

    expect(container.read(appStateProvider).defaultCollapseThinking, isTrue);
    expect(findSwitchByLabel('默认折叠思考内容').value, isTrue);
    final autoSwitchDisabled = findSwitchByLabel('完成推理后自动折叠思考内容');
    expect(autoSwitchDisabled.enabled, isFalse);
    expect(autoSwitchDisabled.onChanged, isNull);

    // 关闭「默认折叠思考内容」后，恢复可操作并可切换「完成推理后自动折叠思考内容」
    await tester.tap(
      find.byWidgetPredicate(
        (w) => w is M3eSwitch && w.label == '默认折叠思考内容',
      ),
    );
    await tester.pumpAndSettle();

    expect(container.read(appStateProvider).defaultCollapseThinking, isFalse);
    expect(findSwitchByLabel('完成推理后自动折叠思考内容').enabled, isTrue);

    await tester.tap(
      find.byWidgetPredicate(
        (w) => w is M3eSwitch && w.label == '完成推理后自动折叠思考内容',
      ),
    );
    await tester.pumpAndSettle();

    expect(
      container.read(appStateProvider).autoCollapseThinkingAfterComplete,
      isFalse,
    );
    expect(findSwitchByLabel('完成推理后自动折叠思考内容').value, isFalse);
  });

  testWidgets('默认配置下：流式思考自动展开，推理完成后自动折叠',
      (WidgetTester tester) async {
    Widget buildHarness(ChatMessage message) {
      return MaterialApp(
        theme: DontChatTheme.light(),
        home: Scaffold(
          body: MessageTurnWidget(
            message: message,
            modelName: 'Test Model',
            isLatest: true,
            defaultCollapseThinking: false,
            autoCollapseThinkingAfterComplete: true,
            onOpenArtifact: (_) {},
          ),
        ),
      );
    }

    final streamingThinking = ChatMessage(
      id: 'm_1',
      role: MessageRole.assistant,
      thinking: '第一阶段推理过程',
      content: '',
      createdAt: DateTime(2026, 12, 10, 12, 0),
      isStreaming: true,
    );

    await tester.pumpWidget(buildHarness(streamingThinking));
    await tester.pump();
    expect(find.textContaining('第一阶段推理过程'), findsOneWidget);

    // 开始输出正文，推理阶段结束 -> 自动折叠（正文仍在流式输出中，使用固定时长 pump）
    final answering = streamingThinking.copyWith(content: '最终回答');
    await tester.pumpWidget(buildHarness(answering));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('第一阶段推理过程'), findsNothing);
  });

  testWidgets('关闭完成后自动折叠时：推理完成后思考内容保持展开',
      (WidgetTester tester) async {
    Widget buildHarness(ChatMessage message) {
      return MaterialApp(
        theme: DontChatTheme.light(),
        home: Scaffold(
          body: MessageTurnWidget(
            message: message,
            modelName: 'Test Model',
            isLatest: true,
            defaultCollapseThinking: false,
            autoCollapseThinkingAfterComplete: false,
            onOpenArtifact: (_) {},
          ),
        ),
      );
    }

    final streamingThinking = ChatMessage(
      id: 'm_2',
      role: MessageRole.assistant,
      thinking: '保留展开的推理过程',
      content: '',
      createdAt: DateTime(2026, 12, 10, 12, 1),
      isStreaming: true,
    );

    await tester.pumpWidget(buildHarness(streamingThinking));
    await tester.pump();
    expect(find.textContaining('保留展开的推理过程'), findsOneWidget);

    final completed = streamingThinking.copyWith(
      content: '最终回答',
      isStreaming: false,
    );
    await tester.pumpWidget(buildHarness(completed));
    await tester.pumpAndSettle();
    expect(find.textContaining('保留展开的推理过程'), findsOneWidget);
  });

  testWidgets('开启默认折叠时：流式思考与历史消息均默认保持折叠',
      (WidgetTester tester) async {
    final streamingThinking = ChatMessage(
      id: 'm_3',
      role: MessageRole.assistant,
      thinking: '默认隐藏的流式思考',
      content: '',
      createdAt: DateTime(2026, 12, 10, 12, 2),
      isStreaming: true,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: DontChatTheme.light(),
        home: Scaffold(
          body: MessageTurnWidget(
            message: streamingThinking,
            modelName: 'Test Model',
            isLatest: true,
            defaultCollapseThinking: true,
            autoCollapseThinkingAfterComplete: true,
            onOpenArtifact: (_) {},
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('深度思考中...'), findsOneWidget);
    expect(find.textContaining('默认隐藏的流式思考'), findsNothing);
  });

  testWidgets('未手动操作的消息随设置实时生效，手动切换后锁定状态',
      (WidgetTester tester) async {
    final completedMsg = ChatMessage(
      id: 'm_4',
      role: MessageRole.assistant,
      thinking: '可实时响应的思考内容',
      content: '已完成的正文',
      createdAt: DateTime(2026, 12, 10, 12, 3),
      isStreaming: false,
    );

    Widget buildHarness({
      required bool defaultCollapse,
      required bool autoCollapse,
    }) {
      return MaterialApp(
        theme: DontChatTheme.light(),
        home: Scaffold(
          body: MessageTurnWidget(
            message: completedMsg,
            modelName: 'Test Model',
            isLatest: true,
            defaultCollapseThinking: defaultCollapse,
            autoCollapseThinkingAfterComplete: autoCollapse,
            onOpenArtifact: (_) {},
          ),
        ),
      );
    }

    // 初始默认配置下已完成消息为折叠态
    await tester.pumpWidget(
      buildHarness(defaultCollapse: false, autoCollapse: true),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('可实时响应的思考内容'), findsNothing);

    // 关闭「完成后自动折叠」-> 实时展开
    await tester.pumpWidget(
      buildHarness(defaultCollapse: false, autoCollapse: false),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('可实时响应的思考内容'), findsOneWidget);

    // 开启「默认折叠」-> 实时收起
    await tester.pumpWidget(
      buildHarness(defaultCollapse: true, autoCollapse: false),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('可实时响应的思考内容'), findsNothing);

    // 用户手动点击展开后，锁定手动状态
    await tester.tap(find.text('深度思考'));
    await tester.pumpAndSettle();
    expect(find.textContaining('可实时响应的思考内容'), findsOneWidget);

    // 再次切换设置，不应覆盖用户手动展开的状态
    await tester.pumpWidget(
      buildHarness(defaultCollapse: false, autoCollapse: true),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('可实时响应的思考内容'), findsOneWidget);
  });
}
