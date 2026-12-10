import 'dart:async';

import 'package:dontchat/core/pi/pi_rpc_event.dart';
import 'package:dontchat/core/pi/pi_runtime_service.dart';
import 'package:dontchat/core/theme/dontchat_theme.dart';
import 'package:dontchat/data/database/dontchat_database.dart';
import 'package:dontchat/features/chat/chat_surface.dart';
import 'package:dontchat/features/chat/message_turn_widget.dart';
import 'package:dontchat/models/chat_models.dart';
import 'package:dontchat/state/app_state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 可控的假 Pi 运行时，用于测试流式生成、启动中中止、工具审批取消及残余事件隔离。
class _FakePiRuntimeService extends PiRuntimeService {
  final _events = StreamController<PiRpcEvent>.broadcast();
  final _statuses = StreamController<PiRuntimeStatus>.broadcast();

  PiRuntimeStatus _fakeStatus = PiRuntimeStatus.stopped;
  Completer<bool>? pendingStartCompleter;
  final List<String> sentPrompts = [];
  int abortCalls = 0;
  final List<(String requestId, bool cancelled)> uiResponses = [];

  @override
  Stream<PiRpcEvent> get events => _events.stream;

  @override
  Stream<PiRuntimeStatus> get statusStream => _statuses.stream;

  @override
  PiRuntimeStatus get status => _fakeStatus;

  void _emitStatus(PiRuntimeStatus next) {
    _fakeStatus = next;
    if (!_statuses.isClosed) _statuses.add(next);
  }

  void emitEvent(PiRpcEvent event) {
    if (!_events.isClosed) _events.add(event);
  }

  @override
  Future<String?> resolvePiBinary() async => '/fake/pi';

  @override
  Future<bool> start({
    String? workingDirectory,
    String? modelSpec,
    String? thinkingLevel,
    bool enableTools = true,
    bool enableWebSearch = false,
    List<ProviderConfig> providers = const [],
    Map<String, String>? extraEnvironment,
    String? appendSystemPrompt,
  }) async {
    _emitStatus(PiRuntimeStatus.starting);
    if (pendingStartCompleter != null) {
      final ok = await pendingStartCompleter!.future;
      pendingStartCompleter = null;
      _emitStatus(ok ? PiRuntimeStatus.ready : PiRuntimeStatus.error);
      return ok;
    }
    _emitStatus(PiRuntimeStatus.ready);
    return true;
  }

  @override
  void sendPrompt(String message) {
    sentPrompts.add(message);
  }

  @override
  void abort() {
    abortCalls++;
  }

  @override
  void respondUiRequest(
    String requestId, {
    bool? confirmed,
    String? value,
    bool cancelled = false,
  }) {
    uiResponses.add((requestId, cancelled));
  }

  @override
  Future<void> stop() async {
    _emitStatus(PiRuntimeStatus.stopped);
  }

  @override
  Future<void> dispose() async {
    await _events.close();
    await _statuses.close();
  }
}

void main() {
  ModelInfo makeTestModel() => const ModelInfo(
        id: 'claude-test',
        name: 'Claude Test',
        providerId: 'anthropic',
        providerName: 'Anthropic',
      );

  group('稳健中止状态机与事件隔离', () {
    test('流式回复中点击中止：保留已输出内容、调用 pi.abort，并忽略残余事件与中止报错', () async {
      final fakePi = _FakePiRuntimeService();
      final container = ProviderContainer(
        overrides: [piRuntimeServiceProvider.overrideWithValue(fakePi)],
      );
      addTearDown(container.dispose);

      final notifier = container.read(appStateProvider.notifier);
      notifier.selectModel(makeTestModel());

      await notifier.sendMessage('你好');
      expect(fakePi.sentPrompts, ['你好']);
      expect(container.read(appStateProvider).isGenerating, isTrue);

      // 收到部分增量内容
      fakePi.emitEvent(const PiTextDeltaEvent('第一段内容'));
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(
        container.read(appStateProvider).activeThread.messages.last.content,
        '第一段内容',
      );

      // 用户点击停止
      notifier.abortGeneration();
      expect(fakePi.abortCalls, 1);

      final afterAbort =
          container.read(appStateProvider).activeThread.messages.last;
      expect(afterAbort.isStreaming, isFalse);
      expect(afterAbort.isAborted, isTrue);
      expect(afterAbort.content, '第一段内容');
      expect(afterAbort.errorMessage, isNull);
      expect(container.read(appStateProvider).isGenerating, isFalse);

      // 模拟 Pi 在真正停止前继续吐出残余文本、思考和 abort 报错
      fakePi.emitEvent(const PiTextDeltaEvent('不应该出现的尾巴'));
      fakePi.emitEvent(const PiThinkingDeltaEvent('残余思考'));
      fakePi.emitEvent(const PiErrorEvent('Request was aborted'));
      fakePi.emitEvent(
        const PiRpcResponseEvent(
          id: 'dc_1',
          command: 'prompt',
          success: false,
          error: 'aborted',
        ),
      );
      fakePi.emitEvent(const PiAgentEndEvent());
      await Future<void>.delayed(const Duration(milliseconds: 40));

      final finalMsg =
          container.read(appStateProvider).activeThread.messages.last;
      expect(finalMsg.content, '第一段内容');
      expect(finalMsg.thinking, isEmpty);
      expect(finalMsg.errorMessage, isNull);
      expect(finalMsg.isAborted, isTrue);
    });

    test('Pi 引擎启动期间点击中止：启动完成后不再下发 sendPrompt', () async {
      final fakePi = _FakePiRuntimeService();
      final startCompleter = Completer<bool>();
      fakePi.pendingStartCompleter = startCompleter;

      final container = ProviderContainer(
        overrides: [piRuntimeServiceProvider.overrideWithValue(fakePi)],
      );
      addTearDown(container.dispose);

      final notifier = container.read(appStateProvider.notifier);
      notifier.selectModel(makeTestModel());

      final sendFuture = notifier.sendMessage('测试启动期中止');
      await Future<void>.delayed(Duration.zero);
      expect(container.read(appStateProvider).isGenerating, isTrue);

      // 引擎尚未就绪时点击停止
      notifier.abortGeneration();
      expect(container.read(appStateProvider).isGenerating, isFalse);
      expect(
        container.read(appStateProvider).activeThread.messages.last.isAborted,
        isTrue,
      );

      // 引擎稍后启动完成，不应继续发送 prompt
      startCompleter.complete(true);
      await sendFuture;
      expect(fakePi.sentPrompts, isEmpty);
    });

    test('工具审批与运行中点击中止：取消审批卡片并将运行中工具标记为失败', () async {
      final fakePi = _FakePiRuntimeService();
      final container = ProviderContainer(
        overrides: [piRuntimeServiceProvider.overrideWithValue(fakePi)],
      );
      addTearDown(container.dispose);

      final notifier = container.read(appStateProvider.notifier);
      notifier.selectModel(makeTestModel());

      await notifier.sendMessage('帮我运行命令');

      fakePi.emitEvent(
        const PiToolStartEvent(
          toolCallId: 'tc_1',
          toolName: 'bash',
          args: {'command': 'ls -la'},
        ),
      );
      fakePi.emitEvent(
        const PiUiRequestEvent(
          id: 'req_1',
          method: 'confirm',
          title: '允许执行命令？',
          message: 'ls -la',
        ),
      );
      await Future<void>.delayed(Duration.zero);

      expect(container.read(appStateProvider).pendingApproval, isNotNull);
      expect(
        container
            .read(appStateProvider)
            .activeThread
            .messages
            .last
            .toolCalls
            .first
            .status,
        ToolExecutionStatus.running,
      );

      notifier.abortGeneration();

      expect(container.read(appStateProvider).pendingApproval, isNull);
      expect(fakePi.uiResponses, [('req_1', true)]);
      final tc = container
          .read(appStateProvider)
          .activeThread
          .messages
          .last
          .toolCalls
          .first;
      expect(tc.status, ToolExecutionStatus.failed);
      expect(tc.output, '已中止');
    });

    test('多会话切换时流式内容精准写入原会话，不串写到新会话', () async {
      final fakePi = _FakePiRuntimeService();
      final container = ProviderContainer(
        overrides: [piRuntimeServiceProvider.overrideWithValue(fakePi)],
      );
      addTearDown(container.dispose);

      final notifier = container.read(appStateProvider.notifier);
      notifier.selectModel(makeTestModel());

      final firstThreadId = container.read(appStateProvider).activeThreadId;
      await notifier.sendMessage('原会话消息');

      // 生成期间新建并切换到第二个会话
      notifier.createNewThread();
      final secondThreadId = container.read(appStateProvider).activeThreadId;
      expect(secondThreadId, isNot(firstThreadId));
      expect(container.read(appStateProvider).isGenerating, isFalse);

      // 原会话收到流式回复
      fakePi.emitEvent(const PiTextDeltaEvent('属于原会话的回复'));
      fakePi.emitEvent(const PiAgentEndEvent());
      await Future<void>.delayed(const Duration(milliseconds: 40));

      final threads = container.read(appStateProvider).threads;
      final firstThread = threads.firstWhere((t) => t.id == firstThreadId);
      final secondThread = threads.firstWhere((t) => t.id == secondThreadId);
      expect(firstThread.messages.last.content, '属于原会话的回复');
      expect(firstThread.messages.last.isStreaming, isFalse);
      expect(secondThread.messages, isEmpty);
    });

    test('多轮工具调用中收到 turn_end 不会提前截断，后续轮次内容完整输出直到 agent_end', () async {
      final fakePi = _FakePiRuntimeService();
      final container = ProviderContainer(
        overrides: [piRuntimeServiceProvider.overrideWithValue(fakePi)],
      );
      addTearDown(container.dispose);

      final notifier = container.read(appStateProvider.notifier);
      notifier.selectModel(makeTestModel());

      await notifier.sendMessage('列出 9 次 commit');

      // 第 1 轮：前言 + 工具调用 + turn_end
      fakePi.emitEvent(const PiTextDeltaEvent('补齐：\n'));
      fakePi.emitEvent(
        const PiToolStartEvent(
          toolCallId: 'tc_git',
          toolName: 'bash',
          args: {'command': 'git log --oneline'},
        ),
      );
      fakePi.emitEvent(
        const PiToolEndEvent(
          toolCallId: 'tc_git',
          toolName: 'bash',
          isError: false,
          resultText: 'abc1234 feat',
        ),
      );
      fakePi.emitEvent(const PiTurnEndEvent());
      await Future<void>.delayed(const Duration(milliseconds: 40));

      // 收到 turn_end 后仍处于生成中，不会截断后续轮次
      expect(container.read(appStateProvider).isGenerating, isTrue);

      // 第 2 轮：模型根据工具输出继续生成正文，最后收到 agent_end
      fakePi.emitEvent(const PiTextDeltaEvent('| Commit | 说明 |\n| abc1234 | feat |'));
      fakePi.emitEvent(const PiTurnEndEvent());
      fakePi.emitEvent(const PiAgentEndEvent());
      await Future<void>.delayed(const Duration(milliseconds: 40));

      final msg = container.read(appStateProvider).activeThread.messages.last;
      expect(container.read(appStateProvider).isGenerating, isFalse);
      expect(msg.isStreaming, isFalse);
      expect(msg.content, '补齐：\n| Commit | 说明 |\n| abc1234 | feat |');
    });
  });

  group('UI 与数据库持久化', () {
    testWidgets('点击停止按钮中止回复，空白中止展示「已停止生成」提示并保留「重新生成回复」按钮',
        (WidgetTester tester) async {
      final fakePi = _FakePiRuntimeService();
      final container = ProviderContainer(
        overrides: [piRuntimeServiceProvider.overrideWithValue(fakePi)],
      );
      addTearDown(container.dispose);

      final notifier = container.read(appStateProvider.notifier);
      notifier.selectModel(makeTestModel());

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: MaterialApp(
              theme: DontChatTheme.light(),
              home: const Scaffold(
                body: SizedBox(width: 960, height: 700, child: ChatSurface()),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 发送消息，按钮切换为停止图标
      await notifier.sendMessage('请写一篇长文章');
      await tester.pump();
      expect(find.byKey(const ValueKey('composer_stop_icon')), findsOneWidget);

      // 点击停止按钮
      await tester.tap(find.byTooltip('停止生成'));
      await tester.pumpAndSettle();

      expect(fakePi.abortCalls, 1);
      expect(find.byKey(const ValueKey('composer_send_icon')), findsOneWidget);
      expect(find.byKey(const ValueKey('message_aborted_notice')), findsOneWidget);
      expect(find.text('已停止生成'), findsOneWidget);
      expect(find.byTooltip('重新生成回复'), findsWidgets);
    });

    testWidgets('已有部分正文被中止时同时显示正文与「已停止生成」提示',
        (WidgetTester tester) async {
      var regenerateTapped = false;
      final msg = ChatMessage(
        id: 'a_partial',
        role: MessageRole.assistant,
        content: '这是已经输出的一半内容',
        createdAt: DateTime(2026, 12, 10, 11, 15),
        isStreaming: false,
        isAborted: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: DontChatTheme.light(),
          home: Scaffold(
            body: MessageTurnWidget(
              message: msg,
              modelName: 'Claude Test',
              onOpenArtifact: (_) {},
              onRegenerate: () => regenerateTapped = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('这是已经输出的一半内容'), findsOneWidget);
      expect(find.text('已停止生成'), findsOneWidget);
      expect(find.byTooltip('重新生成回复'), findsOneWidget);

      await tester.tap(find.byTooltip('重新生成回复'));
      expect(regenerateTapped, isTrue);
    });

    test('SQLite 正确持久化并恢复 ChatMessage.isAborted 字段', () async {
      final db = await DontChatDatabase.open(inMemory: true);
      addTearDown(db.close);

      final now = DateTime.now();
      final thread = ConversationThread(
        id: 't_abort_db',
        title: '中止持久化测试',
        updatedAt: now,
        messages: [
          ChatMessage(
            id: 'u_1',
            role: MessageRole.user,
            content: '你好',
            createdAt: now,
          ),
          ChatMessage(
            id: 'a_1',
            role: MessageRole.assistant,
            content: '',
            createdAt: now.add(const Duration(seconds: 1)),
            isAborted: true,
          ),
        ],
      );

      await db.upsertThreadWithMessages(thread);
      final loaded = await db.loadThreads();
      expect(loaded, hasLength(1));
      expect(loaded.first.messages.last.isAborted, isTrue);
      expect(loaded.first.preview, '已停止生成');
    });
  });
}
