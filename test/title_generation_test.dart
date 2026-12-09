import 'package:dontchat/data/network/title_generation_service.dart';
import 'package:dontchat/models/chat_models.dart';
import 'package:dontchat/state/app_state.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('TitleGenerationService.sanitizeTitle', () {
    test('strips <think>...</think> blocks and unclosed <think> tails', () {
      const raw = '<think>\n分析用户意图...\n决定用简短中文标题\n</think>\nSQLite FTS5 搜索架构';
      expect(
        TitleGenerationService.sanitizeTitle(raw),
        'SQLite FTS5 搜索架构',
      );

      const unclosed = '<think>正在思考中，还没闭合...';
      expect(TitleGenerationService.sanitizeTitle(unclosed), isNull);
    });

    test('removes quotes, book brackets, prefixes, and trailing punctuation', () {
      expect(
        TitleGenerationService.sanitizeTitle('标题：《Flutter 桌面端优化指南》。'),
        'Flutter 桌面端优化指南',
      );
      expect(
        TitleGenerationService.sanitizeTitle('Title: "Rust Async SSE Parser"!'),
        'Rust Async SSE Parser',
      );
      expect(
        TitleGenerationService.sanitizeTitle('「对话标题：macOS 透明顶栏实现」'),
        'macOS 透明顶栏实现',
      );
      expect(
        TitleGenerationService.sanitizeTitle('# 本地模型对比？'),
        '本地模型对比',
      );
    });

    test('takes first non-empty line from multi-line output', () {
      const multi = '\n\n  设计本地缓存方案  \n第二行补充说明\n第三行';
      expect(TitleGenerationService.sanitizeTitle(multi), '设计本地缓存方案');
    });

    test('truncates overly long titles and returns null for empty input', () {
      const longTitle = '这是一个非常非常非常非常非常非常非常非常非常非常非常长的对话标题文本';
      final result = TitleGenerationService.sanitizeTitle(longTitle);
      expect(result, isNotNull);
      expect(result!.length, 28);

      expect(TitleGenerationService.sanitizeTitle(''), isNull);
      expect(TitleGenerationService.sanitizeTitle('   \n\t  '), isNull);
      expect(TitleGenerationService.sanitizeTitle('""'), isNull);
    });
  });

  group('AppStateNotifier.shouldTriggerTitleGeneration', () {
    test('returns false when autoGenerateTitle is disabled', () {
      expect(
        AppStateNotifier.shouldTriggerTitleGeneration(
          autoGenerateTitle: false,
          timing: TitleGenerationTiming.firstMessage,
          existingUserMessageCount: 0,
        ),
        isFalse,
      );
      expect(
        AppStateNotifier.shouldTriggerTitleGeneration(
          autoGenerateTitle: false,
          timing: TitleGenerationTiming.everyMessage,
          existingUserMessageCount: 3,
        ),
        isFalse,
      );
    });

    test('firstMessage triggers only on the first user message', () {
      expect(
        AppStateNotifier.shouldTriggerTitleGeneration(
          autoGenerateTitle: true,
          timing: TitleGenerationTiming.firstMessage,
          existingUserMessageCount: 0,
        ),
        isTrue,
      );
      expect(
        AppStateNotifier.shouldTriggerTitleGeneration(
          autoGenerateTitle: true,
          timing: TitleGenerationTiming.firstMessage,
          existingUserMessageCount: 1,
        ),
        isFalse,
      );
    });

    test('everyMessage triggers on every user message', () {
      expect(
        AppStateNotifier.shouldTriggerTitleGeneration(
          autoGenerateTitle: true,
          timing: TitleGenerationTiming.everyMessage,
          existingUserMessageCount: 0,
        ),
        isTrue,
      );
      expect(
        AppStateNotifier.shouldTriggerTitleGeneration(
          autoGenerateTitle: true,
          timing: TitleGenerationTiming.everyMessage,
          existingUserMessageCount: 4,
        ),
        isTrue,
      );
    });
  });

  group('TitleGenerationService.canInvokeProvider', () {
    test('skips cloud provider without API key and allows local endpoints', () {
      const cloudNoKey = ProviderConfig(
        id: 'openai',
        name: 'OpenAI',
        description: '',
        badgeText: 'O',
        baseUrl: 'https://api.openai.com/v1',
        apiKeyEnvVar: 'OPENAI_API_KEY',
        apiKey: '',
        models: [],
      );
      expect(TitleGenerationService.canInvokeProvider(cloudNoKey), isFalse);

      final cloudWithKey = cloudNoKey.copyWith(apiKey: 'sk-test-123');
      expect(TitleGenerationService.canInvokeProvider(cloudWithKey), isTrue);

      const localOllama = ProviderConfig(
        id: 'ollama',
        name: 'Ollama',
        description: '',
        badgeText: 'L',
        baseUrl: 'http://127.0.0.1:11434/v1',
        apiKeyEnvVar: '',
        apiKey: '',
        isLocal: false,
        models: [],
      );
      expect(TitleGenerationService.canInvokeProvider(localOllama), isTrue);
    });
  });
}
