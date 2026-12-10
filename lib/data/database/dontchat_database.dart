import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_common_ffi.dart';

import '../../models/chat_models.dart';

/// Local-first SQLite WAL + FTS5 persistence engine for DontChat.
class DontChatDatabase {
  DontChatDatabase._(this._db);

  final Database _db;
  static bool _ffiInitialized = false;

  static Future<DontChatDatabase> open({bool inMemory = false}) async {
    if (!_ffiInitialized) {
      sqfliteFfiInit();
      _ffiInitialized = true;
    }

    final String dbPath;
    if (inMemory) {
      dbPath = inMemoryDatabasePath;
    } else {
      final supportDir = await getApplicationSupportDirectory();
      final dataDir = Directory(p.join(supportDir.path, 'data'));
      await dataDir.create(recursive: true);
      dbPath = p.join(dataDir.path, 'dontchat.db');
    }

    final db = await databaseFactoryFfi.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: 5,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
          if (!inMemory) {
            await db.rawQuery('PRAGMA journal_mode = WAL');
            await db.execute('PRAGMA synchronous = NORMAL');
          }
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          if (oldVersion < 2) {
            await db.execute('ALTER TABLE messages ADD COLUMN model_name TEXT');
            await db.execute(
              'ALTER TABLE messages ADD COLUMN error_message TEXT',
            );
          }
          if (oldVersion < 3) {
            await db.execute(
              'ALTER TABLE threads RENAME COLUMN pinned TO favorited',
            );
          }
          if (oldVersion < 4) {
            await db.execute(
              'ALTER TABLE threads ADD COLUMN parent_thread_id TEXT',
            );
            await db.execute(
              'ALTER TABLE threads ADD COLUMN parent_thread_title TEXT',
            );
            await db.execute(
              'ALTER TABLE threads ADD COLUMN branch_source_message_id TEXT',
            );
            await db.execute(
              'ALTER TABLE threads ADD COLUMN branch_message_count INTEGER',
            );
          }
          if (oldVersion < 5) {
            await db.execute(
              'ALTER TABLE messages ADD COLUMN is_aborted INTEGER NOT NULL DEFAULT 0',
            );
          }
        },
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE threads (
              id TEXT PRIMARY KEY,
              title TEXT NOT NULL,
              updated_at INTEGER NOT NULL,
              favorited INTEGER NOT NULL DEFAULT 0,
              agent_enabled INTEGER NOT NULL DEFAULT 1,
              working_directory TEXT,
              model_spec TEXT,
              parent_thread_id TEXT,
              parent_thread_title TEXT,
              branch_source_message_id TEXT,
              branch_message_count INTEGER
            )
          ''');

          await db.execute('''
            CREATE TABLE messages (
              id TEXT PRIMARY KEY,
              thread_id TEXT NOT NULL,
              role TEXT NOT NULL,
              content TEXT NOT NULL,
              thinking TEXT NOT NULL DEFAULT '',
              tool_calls_json TEXT NOT NULL DEFAULT '[]',
              artifact_json TEXT,
              model_name TEXT,
              error_message TEXT,
              is_aborted INTEGER NOT NULL DEFAULT 0,
              created_at INTEGER NOT NULL,
              FOREIGN KEY (thread_id) REFERENCES threads(id) ON DELETE CASCADE
            )
          ''');

          await db.execute('''
            CREATE INDEX idx_messages_thread_created
            ON messages(thread_id, created_at ASC)
          ''');

          await db.execute('''
            CREATE VIRTUAL TABLE messages_fts USING fts5(
              message_id UNINDEXED,
              thread_id UNINDEXED,
              content,
              tokenize = 'unicode61'
            )
          ''');

          await db.execute('''
            CREATE TABLE kv_store (
              key TEXT PRIMARY KEY,
              value TEXT NOT NULL
            )
          ''');
        },
      ),
    );

    return DontChatDatabase._(db);
  }

  Future<List<ConversationThread>> loadThreads() async {
    final threadRows = await _db.query(
      'threads',
      orderBy: 'updated_at DESC',
    );
    if (threadRows.isEmpty) return [];

    final msgRows = await _db.query(
      'messages',
      orderBy: 'created_at ASC',
    );
    final byThread = <String, List<ChatMessage>>{};
    for (final row in msgRows) {
      final threadId = row['thread_id'] as String;
      byThread.putIfAbsent(threadId, () => []).add(_messageFromRow(row));
    }

    return [
      for (final row in threadRows)
        ConversationThread(
          id: row['id'] as String,
          title: row['title'] as String,
          updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updated_at'] as int),
          favorited: (row['favorited'] as int) == 1,
          agentEnabled: (row['agent_enabled'] as int) == 1,
          workingDirectory: row['working_directory'] as String?,
          modelSpec: row['model_spec'] as String?,
          parentThreadId: row['parent_thread_id'] as String?,
          parentThreadTitle: row['parent_thread_title'] as String?,
          branchSourceMessageId: row['branch_source_message_id'] as String?,
          branchMessageCount: (row['branch_message_count'] as num?)?.toInt(),
          messages: byThread[row['id'] as String] ?? const [],
        ),
    ];
  }

  Future<void> upsertThread(ConversationThread thread) async {
    await _upsertThreadRecord(_db, thread);
  }

  Future<void> _upsertThreadRecord(
    DatabaseExecutor executor,
    ConversationThread thread,
  ) async {
    // Use UPSERT (ON CONFLICT DO UPDATE) instead of INSERT OR REPLACE so
    // updating an existing thread never triggers DELETE + ON DELETE CASCADE
    // on the messages table.
    await executor.rawInsert(
      '''
      INSERT INTO threads (
        id,
        title,
        updated_at,
        favorited,
        agent_enabled,
        working_directory,
        model_spec,
        parent_thread_id,
        parent_thread_title,
        branch_source_message_id,
        branch_message_count
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(id) DO UPDATE SET
        title = excluded.title,
        updated_at = excluded.updated_at,
        favorited = excluded.favorited,
        agent_enabled = excluded.agent_enabled,
        working_directory = excluded.working_directory,
        model_spec = excluded.model_spec,
        parent_thread_id = excluded.parent_thread_id,
        parent_thread_title = excluded.parent_thread_title,
        branch_source_message_id = excluded.branch_source_message_id,
        branch_message_count = excluded.branch_message_count
      ''',
      [
        thread.id,
        thread.title,
        thread.updatedAt.millisecondsSinceEpoch,
        thread.favorited ? 1 : 0,
        thread.agentEnabled ? 1 : 0,
        thread.workingDirectory,
        thread.modelSpec,
        thread.parentThreadId,
        thread.parentThreadTitle,
        thread.branchSourceMessageId,
        thread.branchMessageCount,
      ],
    );
  }

  Future<void> upsertThreadWithMessages(ConversationThread thread) async {
    await _db.transaction((txn) async {
      await _upsertThreadRecord(txn, thread);

      await txn.delete(
        'messages_fts',
        where: 'thread_id = ?',
        whereArgs: [thread.id],
      );
      await txn.delete(
        'messages',
        where: 'thread_id = ?',
        whereArgs: [thread.id],
      );

      for (final msg in thread.messages) {
        await _upsertMessageTxn(txn, thread.id, msg);
      }
    });
  }

  Future<void> upsertMessage(String threadId, ChatMessage msg) async {
    await _db.transaction((txn) async {
      await _upsertMessageTxn(txn, threadId, msg);
    });
  }

  Future<void> _upsertMessageTxn(
    Transaction txn,
    String threadId,
    ChatMessage msg,
  ) async {
    await txn.insert(
      'messages',
      {
        'id': msg.id,
        'thread_id': threadId,
        'role': msg.role.name,
        'content': msg.content,
        'thinking': msg.thinking,
        'tool_calls_json': jsonEncode([
          for (final tc in msg.toolCalls)
            {
              'id': tc.id,
              'name': tc.name,
              'summary': tc.summary,
              'output': tc.output,
              'status': tc.status.name,
            },
        ]),
        'artifact_json': msg.artifact == null
            ? null
            : jsonEncode({
                'id': msg.artifact!.id,
                'title': msg.artifact!.title,
                'language': msg.artifact!.language,
                'code': msg.artifact!.code,
                'subtitle': msg.artifact!.subtitle,
              }),
        'model_name': msg.modelName,
        'error_message': msg.errorMessage,
        'is_aborted': msg.isAborted ? 1 : 0,
        'created_at': msg.createdAt.millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );

    await txn.delete(
      'messages_fts',
      where: 'message_id = ?',
      whereArgs: [msg.id],
    );
    if (msg.content.trim().isNotEmpty) {
      await txn.insert('messages_fts', {
        'message_id': msg.id,
        'thread_id': threadId,
        'content': msg.content,
      });
    }
  }

  Future<void> deleteThread(String threadId) async {
    await _db.transaction((txn) async {
      await txn.delete(
        'messages_fts',
        where: 'thread_id = ?',
        whereArgs: [threadId],
      );
      await txn.delete('threads', where: 'id = ?', whereArgs: [threadId]);
    });
  }

  /// Full-text search via SQLite FTS5 returning matching thread IDs.
  Future<Set<String>> searchThreadIds(String query) async {
    final cleaned = query
        .trim()
        .replaceAll('"', ' ')
        .replaceAll("'", ' ')
        .replaceAll('*', ' ');
    if (cleaned.isEmpty) return {};

    final tokens = cleaned
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .map((t) => '"$t"*')
        .join(' AND ');

    try {
      final rows = await _db.rawQuery(
        'SELECT DISTINCT thread_id FROM messages_fts WHERE messages_fts MATCH ?',
        [tokens],
      );
      return {for (final r in rows) r['thread_id'] as String};
    } catch (_) {
      return {};
    }
  }

  Future<String?> getKv(String key) async {
    final rows = await _db.query(
      'kv_store',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['value'] as String?;
  }

  Future<void> setKv(String key, String value) async {
    await _db.insert(
      'kv_store',
      {'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> close() => _db.close();

  static ChatMessage _messageFromRow(Map<String, Object?> row) {
    final toolCallsRaw = jsonDecode(row['tool_calls_json'] as String? ?? '[]');
    final toolCalls = <ToolCallItem>[];
    if (toolCallsRaw is List) {
      for (final item in toolCallsRaw.whereType<Map<String, dynamic>>()) {
        final statusName = item['status'] as String? ?? 'completed';
        final status = ToolExecutionStatus.values.firstWhere(
          (e) => e.name == statusName,
          orElse: () => ToolExecutionStatus.completed,
        );
        toolCalls.add(
          ToolCallItem(
            id: item['id'] as String? ?? '',
            name: item['name'] as String? ?? 'tool',
            summary: item['summary'] as String? ?? '',
            output: item['output'] as String?,
            status: status,
          ),
        );
      }
    }

    ArtifactItem? artifact;
    final artifactStr = row['artifact_json'] as String?;
    if (artifactStr != null && artifactStr.isNotEmpty) {
      final map = jsonDecode(artifactStr);
      if (map is Map<String, dynamic>) {
        artifact = ArtifactItem(
          id: map['id'] as String? ?? '',
          title: map['title'] as String? ?? 'Artifact',
          language: map['language'] as String? ?? 'text',
          code: map['code'] as String? ?? '',
          subtitle: map['subtitle'] as String?,
        );
      }
    }

    return ChatMessage(
      id: row['id'] as String,
      role: (row['role'] as String) == 'user'
          ? MessageRole.user
          : MessageRole.assistant,
      content: row['content'] as String,
      thinking: row['thinking'] as String? ?? '',
      toolCalls: toolCalls,
      artifact: artifact,
      modelName: row['model_name'] as String?,
      errorMessage: row['error_message'] as String?,
      isAborted: (row['is_aborted'] as int? ?? 0) == 1,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row['created_at'] as int),
    );
  }
}
