import 'package:dontchat/core/theme/dontchat_theme.dart';
import 'package:dontchat/features/chat/chat_surface.dart';
import 'package:dontchat/features/chat/message_turn_widget.dart';
import 'package:dontchat/models/chat_models.dart';
import 'package:dontchat/state/app_state.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

class _SeededAppStateNotifier extends AppStateNotifier {
  _SeededAppStateNotifier(this._seedThreads, this._seedActiveId);

  final List<ConversationThread> _seedThreads;
  final String _seedActiveId;

  @override
  AppState build() {
    final base = super.build();
    return base.copyWith(
      threads: _seedThreads,
      activeThreadId: _seedActiveId,
    );
  }
}

List<ChatMessage> _sampleMessages() {
  final t0 = DateTime(2026, 12, 8, 10, 0);
  return [
    ChatMessage(
      id: 'u_1',
      role: MessageRole.user,
      content: '第一轮问题：什么是 CRDT？',
      createdAt: t0,
    ),
    ChatMessage(
      id: 'a_1',
      role: MessageRole.assistant,
      thinking: '先介绍定义，再举常见类型',
      content: 'CRDT 是无冲突复制数据类型，支持多端离线协作。',
      createdAt: t0.add(const Duration(seconds: 2)),
      modelName: 'Claude Sonnet',
    ),
    ChatMessage(
      id: 'u_2',
      role: MessageRole.user,
      content: '第二轮问题：Yjs 和 Automerge 有什么区别？',
      createdAt: t0.add(const Duration(seconds: 10)),
    ),
    ChatMessage(
      id: 'a_2',
      role: MessageRole.assistant,
      content: 'Yjs 性能极佳，Automerge 强调 JSON 文档模型与跨语言支持。',
      createdAt: t0.add(const Duration(seconds: 15)),
      modelName: 'Claude Sonnet',
    ),
  ];
}

void main() {
  group('Conversation branching state logic', () {
    test('branchFromMessage forks up to target message with fresh IDs and metadata',
        () {
      final parent = ConversationThread(
        id: 't_root',
        title: 'CRDT 研究',
        updatedAt: DateTime(2026, 12, 8, 10, 1),
        favorited: true,
        agentEnabled: true,
        workingDirectory: '/tmp/workspace',
        modelSpec: 'anthropic/claude-sonnet-4-5',
        messages: _sampleMessages(),
      );

      final container = ProviderContainer(
        overrides: [
          appStateProvider.overrideWith(
            () => _SeededAppStateNotifier([parent], parent.id),
          ),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(appStateProvider.notifier);
      final branch = notifier.branchFromMessage('a_1');

      expect(branch, isNotNull);
      final state = container.read(appStateProvider);
      expect(state.threads.length, 2);
      expect(state.activeThreadId, branch!.id);

      // Branch metadata & inherited settings
      expect(branch.title, 'CRDT 研究 · 分支');
      expect(branch.isBranch, isTrue);
      expect(branch.parentThreadId, 't_root');
      expect(branch.parentThreadTitle, 'CRDT 研究');
      expect(branch.branchSourceMessageId, 'a_1');
      expect(branch.branchMessageCount, 2);
      expect(branch.favorited, isFalse);
      expect(branch.agentEnabled, isTrue);
      expect(branch.workingDirectory, '/tmp/workspace');
      expect(branch.modelSpec, 'anthropic/claude-sonnet-4-5');

      // Sliced messages have fresh unique IDs and preserved content/thinking
      expect(branch.messages.length, 2);
      expect(branch.messages[0].content, '第一轮问题：什么是 CRDT？');
      expect(branch.messages[1].content, 'CRDT 是无冲突复制数据类型，支持多端离线协作。');
      expect(branch.messages[1].thinking, '先介绍定义，再举常见类型');
      expect(branch.messages[0].id, isNot('u_1'));
      expect(branch.messages[1].id, isNot('a_1'));

      // Parent thread remains untouched
      final untouchedParent =
          state.threads.firstWhere((t) => t.id == 't_root');
      expect(untouchedParent.messages.length, 4);
    });

    test('branchFromMessage supports user messages and avoids duplicate branch suffixes',
        () {
      final parent = ConversationThread(
        id: 't_root',
        title: 'CRDT 研究',
        updatedAt: DateTime(2026, 12, 8, 10, 1),
        messages: _sampleMessages(),
      );

      final container = ProviderContainer(
        overrides: [
          appStateProvider.overrideWith(
            () => _SeededAppStateNotifier([parent], parent.id),
          ),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(appStateProvider.notifier);
      final b1 = notifier.branchFromMessage('u_2');
      expect(b1, isNotNull);
      expect(b1!.messages.length, 3);
      expect(b1.title, 'CRDT 研究 · 分支');

      // Branching again from the branch produces numbered title instead of "· 分支 · 分支"
      final b2 = notifier.branchFromMessage(b1.messages.first.id);
      expect(b2, isNotNull);
      expect(b2!.title, 'CRDT 研究 · 分支 2');
      expect(b2.parentThreadId, b1.id);
      expect(b2.messages.length, 1);
    });

    test('branchFromMessage is a no-op while streaming or with unknown messageId',
        () {
      final t0 = DateTime(2026, 12, 8, 10, 0);
      final streamingThread = ConversationThread(
        id: 't_stream',
        title: '生成中',
        updatedAt: t0,
        messages: [
          ChatMessage(
            id: 'u_1',
            role: MessageRole.user,
            content: 'hello',
            createdAt: t0,
          ),
          ChatMessage(
            id: 'a_1',
            role: MessageRole.assistant,
            content: 'working...',
            isStreaming: true,
            createdAt: t0,
          ),
        ],
      );

      final container = ProviderContainer(
        overrides: [
          appStateProvider.overrideWith(
            () => _SeededAppStateNotifier([streamingThread], streamingThread.id),
          ),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(appStateProvider.notifier);
      expect(notifier.branchFromMessage('u_1'), isNull);
      expect(container.read(appStateProvider).threads.length, 1);
    });

    test('buildPriorHistoryPrompt formats chronological history and respects maxChars',
        () {
      final msgs = _sampleMessages();
      final fullPrompt = AppStateNotifier.buildPriorHistoryPrompt(msgs);
      expect(fullPrompt, isNotNull);
      expect(fullPrompt, contains('[User]\n第一轮问题：什么是 CRDT？'));
      expect(fullPrompt, contains('[Assistant]\nYjs 性能极佳'));

      final cappedPrompt =
          AppStateNotifier.buildPriorHistoryPrompt(msgs, maxChars: 60);
      expect(cappedPrompt, isNotNull);
      expect(cappedPrompt, contains('[Assistant]\nYjs 性能极佳'));
      expect(cappedPrompt, isNot(contains('第一轮问题')));

      expect(AppStateNotifier.buildPriorHistoryPrompt(const []), isNull);
    });
  });

  group('Conversation branching UI', () {
    testWidgets(
        'MessageTurnWidget invokes onBranch for both assistant and user messages',
        (WidgetTester tester) async {
      var assistantBranched = 0;
      var userBranched = 0;
      final t0 = DateTime(2026, 12, 8, 10, 0);

      await tester.pumpWidget(
        MaterialApp(
          theme: DontChatTheme.light(),
          home: Scaffold(
            body: Column(
              children: [
                MessageTurnWidget(
                  message: ChatMessage(
                    id: 'u_1',
                    role: MessageRole.user,
                    content: '用户消息内容',
                    createdAt: t0,
                  ),
                  modelName: 'Claude',
                  onOpenArtifact: (_) {},
                  onBranch: () => userBranched++,
                ),
                MessageTurnWidget(
                  message: ChatMessage(
                    id: 'a_1',
                    role: MessageRole.assistant,
                    content: '助手回复内容',
                    createdAt: t0,
                  ),
                  modelName: 'Claude',
                  onOpenArtifact: (_) {},
                  onBranch: () => assistantBranched++,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      addTearDown(gesture.removePointer);

      // Hover user message and click branch button
      await gesture.moveTo(tester.getCenter(find.text('用户消息内容')));
      await tester.pumpAndSettle();
      final branchButtons = find.byIcon(LucideIcons.gitBranch);
      expect(branchButtons, findsNWidgets(2));
      await tester.tap(branchButtons.first);
      await tester.pumpAndSettle();
      expect(userBranched, 1);

      // Hover assistant message and click branch button
      await gesture.moveTo(tester.getCenter(find.text('助手回复内容')));
      await tester.pumpAndSettle();
      await tester.tap(branchButtons.last);
      await tester.pumpAndSettle();
      expect(assistantBranched, 1);
    });

    testWidgets(
        'ChatSurface branches from a message, displays branch origin bar & split divider, and returns to parent',
        (WidgetTester tester) async {
      final parent = ConversationThread(
        id: 't_parent',
        title: 'CRDT 研究',
        updatedAt: DateTime(2026, 12, 8, 10, 1),
        messages: _sampleMessages(),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appStateProvider.overrideWith(
              () => _SeededAppStateNotifier([parent], parent.id),
            ),
          ],
          child: MaterialApp(
            theme: DontChatTheme.light(),
            home: const Scaffold(
              body: SizedBox(
                width: 960,
                height: 760,
                child: ChatSurface(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Initially not a branch
      expect(find.textContaining('分支自'), findsNothing);
      expect(find.text('分支起点 · 以上继承自原对话'), findsNothing);

      // Hover over the first assistant message and click its branch button
      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      addTearDown(gesture.removePointer);

      await gesture.moveTo(
        tester.getCenter(find.textContaining('CRDT 是无冲突复制数据类型')),
      );
      await tester.pumpAndSettle();

      final firstAssistantTurn = find.ancestor(
        of: find.textContaining('CRDT 是无冲突复制数据类型'),
        matching: find.byType(MessageTurnWidget),
      );
      final branchBtn = find.descendant(
        of: firstAssistantTurn,
        matching: find.byIcon(LucideIcons.gitBranch),
      );
      await tester.tap(branchBtn);
      await tester.pumpAndSettle();

      // Branch UI elements are visible and later messages were excluded
      expect(find.text('分支自「CRDT 研究」'), findsOneWidget);
      expect(find.text('返回原对话'), findsOneWidget);
      expect(find.text('分支起点 · 以上继承自原对话'), findsOneWidget);
      expect(find.textContaining('Yjs 性能极佳'), findsNothing);

      // Click "返回原对话" to navigate back to parent thread
      await tester.tap(find.text('返回原对话'));
      await tester.pumpAndSettle();

      expect(find.text('分支自「CRDT 研究」'), findsNothing);
      expect(find.textContaining('Yjs 性能极佳'), findsOneWidget);
    });
  });
}
