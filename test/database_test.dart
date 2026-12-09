import 'package:dontchat/data/database/dontchat_database.dart';
import 'package:dontchat/models/chat_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('DontChatDatabase persists threads, messages, and FTS5 search', () async {
    final db = await DontChatDatabase.open(inMemory: true);
    addTearDown(db.close);

    final now = DateTime.now();
    final thread = ConversationThread(
      id: 't_1',
      title: 'Pi Sidecar 集成测试',
      updatedAt: now,
      favorited: true,
      agentEnabled: true,
      workingDirectory: '/Users/demo/project',
      modelSpec: 'anthropic/claude-sonnet-4-5',
      messages: [
        ChatMessage(
          id: 'm_1',
          role: MessageRole.user,
          content: '请帮我分析 SQLite FTS5 倒排索引性能',
          createdAt: now,
        ),
        ChatMessage(
          id: 'm_2',
          role: MessageRole.assistant,
          thinking: '分析 unicode61 分词器',
          content: 'FTS5 在十万条消息内检索延迟低于 5ms。',
          createdAt: now.add(const Duration(seconds: 2)),
        ),
      ],
    );

    await db.upsertThreadWithMessages(thread);

    final loaded = await db.loadThreads();
    expect(loaded.length, 1);
    expect(loaded.first.favorited, isTrue);
    expect(loaded.first.workingDirectory, '/Users/demo/project');
    expect(loaded.first.messages.length, 2);
    expect(loaded.first.messages.last.thinking, '分析 unicode61 分词器');

    final ftsHits = await db.searchThreadIds('FTS5');
    expect(ftsHits, contains('t_1'));

    await db.setKv('theme_mode', 'dark');
    expect(await db.getKv('theme_mode'), 'dark');
  });

  test('upsertThread updates metadata without cascade-deleting messages', () async {
    final db = await DontChatDatabase.open(inMemory: true);
    addTearDown(db.close);

    final t0 = DateTime.now();
    final thread = ConversationThread(
      id: 't_cascade',
      title: '新对话',
      updatedAt: t0,
      messages: const [],
    );
    await db.upsertThread(thread);

    final userMsg = ChatMessage(
      id: 'u_1',
      role: MessageRole.user,
      content: '你好，介绍一下你自己',
      createdAt: t0,
    );
    await db.upsertMessage(thread.id, userMsg);

    // Simulate assistant completion updating thread timestamp + inserting reply.
    final assistantMsg = ChatMessage(
      id: 'a_1',
      role: MessageRole.assistant,
      content: '我是 DontChat 助手。',
      createdAt: t0.add(const Duration(seconds: 1)),
    );
    await db.upsertThread(
      thread.copyWith(updatedAt: t0.add(const Duration(seconds: 1))),
    );
    await db.upsertMessage(thread.id, assistantMsg);

    // Simulate background title generation & favorite toggle updating thread metadata.
    await db.upsertThread(
      thread.copyWith(
        title: '自我介绍',
        favorited: true,
        updatedAt: t0.add(const Duration(seconds: 2)),
      ),
    );

    final loaded = await db.loadThreads();
    expect(loaded.length, 1);
    expect(loaded.first.title, '自我介绍');
    expect(loaded.first.favorited, isTrue);
    expect(loaded.first.messages.map((m) => m.id).toList(), ['u_1', 'a_1']);
  });

  test('DontChatDatabase persists branch metadata and independent branch messages',
      () async {
    final db = await DontChatDatabase.open(inMemory: true);
    addTearDown(db.close);

    final t0 = DateTime(2026, 12, 8, 10, 0);
    final parent = ConversationThread(
      id: 't_parent',
      title: '架构讨论',
      updatedAt: t0,
      messages: [
        ChatMessage(
          id: 'p_u1',
          role: MessageRole.user,
          content: '对比 SQLite 和 DuckDB',
          createdAt: t0,
        ),
        ChatMessage(
          id: 'p_a1',
          role: MessageRole.assistant,
          content: 'SQLite 适合 OLTP，DuckDB 适合 OLAP。',
          createdAt: t0.add(const Duration(seconds: 2)),
        ),
      ],
    );

    final branch = ConversationThread(
      id: 't_branch',
      title: '架构讨论 · 分支',
      updatedAt: t0.add(const Duration(minutes: 1)),
      parentThreadId: 't_parent',
      parentThreadTitle: '架构讨论',
      branchSourceMessageId: 'p_a1',
      branchMessageCount: 2,
      messages: [
        ChatMessage(
          id: 'b_u1',
          role: MessageRole.user,
          content: '对比 SQLite 和 DuckDB',
          createdAt: t0,
        ),
        ChatMessage(
          id: 'b_a1',
          role: MessageRole.assistant,
          content: 'SQLite 适合 OLTP，DuckDB 适合 OLAP。',
          createdAt: t0.add(const Duration(seconds: 2)),
        ),
        ChatMessage(
          id: 'b_u2',
          role: MessageRole.user,
          content: '展开聊聊 DuckDB 扩展生态',
          createdAt: t0.add(const Duration(minutes: 1)),
        ),
      ],
    );

    await db.upsertThreadWithMessages(parent);
    await db.upsertThreadWithMessages(branch);

    final loaded = await db.loadThreads();
    expect(loaded.length, 2);

    final loadedBranch = loaded.firstWhere((t) => t.id == 't_branch');
    expect(loadedBranch.isBranch, isTrue);
    expect(loadedBranch.parentThreadId, 't_parent');
    expect(loadedBranch.parentThreadTitle, '架构讨论');
    expect(loadedBranch.branchSourceMessageId, 'p_a1');
    expect(loadedBranch.branchMessageCount, 2);
    expect(loadedBranch.messages.length, 3);

    final loadedParent = loaded.firstWhere((t) => t.id == 't_parent');
    expect(loadedParent.isBranch, isFalse);
    expect(loadedParent.messages.length, 2);

    final hits = await db.searchThreadIds('DuckDB');
    expect(hits, containsAll(['t_parent', 't_branch']));

    final branchOnlyHits = await db.searchThreadIds('扩展生态');
    expect(branchOnlyHits, equals({'t_branch'}));
  });
}
