import 'package:dontchat/core/pi/pi_runtime_service.dart';
import 'package:dontchat/core/theme/dontchat_theme.dart';
import 'package:dontchat/data/security/secure_key_store.dart';
import 'package:dontchat/features/chat/chat_surface.dart';
import 'package:dontchat/features/settings/settings_view.dart';
import 'package:dontchat/models/chat_models.dart';
import 'package:dontchat/state/app_state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 内存版密钥存储，避免单元测试触碰系统 Keychain。
class _InMemoryKeyStore extends SecureKeyStore {
  final Map<String, String> _keys = {};

  @override
  Future<String?> readApiKey(String providerId) async => _keys[providerId];

  @override
  Future<void> writeApiKey(String providerId, String apiKey) async {
    if (apiKey.isEmpty) {
      _keys.remove(providerId);
    } else {
      _keys[providerId] = apiKey;
    }
  }
}

class _SeededNotifier extends AppStateNotifier {
  _SeededNotifier([this._transform]);

  final AppState Function(AppState base)? _transform;

  @override
  AppState build() {
    final base = super.build();
    return _transform == null ? base : _transform(base);
  }
}

void main() {
  group('WebSearchConfig 路由与免 Key 回落策略', () {
    test('未配置任何 Key 时自动回落为免 Key DuckDuckGo 引擎', () {
      const cfg = WebSearchConfig();
      expect(cfg.provider, WebSearchProvider.auto);
      expect(cfg.effectiveEngineId, 'duckduckgo');
      expect(
        cfg.toPiEnvironment(),
        {'DONTCHAT_WEB_SEARCH_PROVIDER': 'duckduckgo'},
      );
    });

    test('auto 模式下填写任意搜索引擎 Key 后自动优先使用该引擎', () {
      const cfg = WebSearchConfig(
        provider: WebSearchProvider.auto,
        apiKeys: {WebSearchProvider.brave: 'BSA-test-key'},
      );
      expect(cfg.effectiveEngineId, 'brave');
      expect(
        cfg.toPiEnvironment(),
        {
          'DONTCHAT_WEB_SEARCH_PROVIDER': 'brave',
          'DONTCHAT_WEB_SEARCH_API_KEY': 'BSA-test-key',
        },
      );
    });

    test('指定需 Key 引擎但 Key 留空时自动回落为免 Key 引擎', () {
      const cfg = WebSearchConfig(
        provider: WebSearchProvider.tavily,
        apiKeys: {WebSearchProvider.tavily: '   '},
      );
      expect(cfg.isConfigured(WebSearchProvider.tavily), isFalse);
      expect(cfg.effectiveEngineId, 'duckduckgo');
      expect(
        cfg.toPiEnvironment(),
        {'DONTCHAT_WEB_SEARCH_PROVIDER': 'duckduckgo'},
      );
    });

    test('指定 SearXNG 且配置 URL 时注入 BASE_URL 环境变量', () {
      const cfg = WebSearchConfig(
        provider: WebSearchProvider.searxng,
        searxngBaseUrl: 'https://search.local ',
      );
      expect(cfg.effectiveEngineId, 'searxng');
      expect(
        cfg.toPiEnvironment(),
        {
          'DONTCHAT_WEB_SEARCH_PROVIDER': 'searxng',
          'DONTCHAT_WEB_SEARCH_BASE_URL': 'https://search.local',
        },
      );
    });
  });

  group('PiRuntimeService.buildStartArgs 4 种工具/联网组合', () {
    const extPath = '/tmp/pi-agent/extensions/dontchat_web_search.js';

    test('仅对话 + 联网关闭：传入 --no-tools，不加载扩展', () {
      final args = PiRuntimeService.buildStartArgs(
        agentDirPath: '/tmp/agent',
        sessionDirPath: '/tmp/session',
        enableTools: false,
        enableWebSearch: false,
        webSearchExtensionPath: extPath,
      );
      expect(args, contains('--no-tools'));
      expect(args, isNot(contains('--no-builtin-tools')));
      expect(args, isNot(contains('-e')));
    });

    test('仅对话 + 联网开启：传入 --no-builtin-tools 与 -e 扩展', () {
      final args = PiRuntimeService.buildStartArgs(
        agentDirPath: '/tmp/agent',
        sessionDirPath: '/tmp/session',
        enableTools: false,
        enableWebSearch: true,
        webSearchExtensionPath: extPath,
      );
      expect(args, isNot(contains('--no-tools')));
      expect(args, contains('--no-builtin-tools'));
      expect(args, containsAllInOrder(['-e', extPath]));
    });

    test('本地工具开启 + 联网关闭：保留内置工具且不加载联网扩展', () {
      final args = PiRuntimeService.buildStartArgs(
        agentDirPath: '/tmp/agent',
        sessionDirPath: '/tmp/session',
        enableTools: true,
        enableWebSearch: false,
        webSearchExtensionPath: extPath,
      );
      expect(args, isNot(contains('--no-tools')));
      expect(args, isNot(contains('--no-builtin-tools')));
      expect(args, isNot(contains('-e')));
    });

    test('本地工具开启 + 联网开启：同时保留内置工具并加载联网扩展', () {
      final args = PiRuntimeService.buildStartArgs(
        agentDirPath: '/tmp/agent',
        sessionDirPath: '/tmp/session',
        enableTools: true,
        enableWebSearch: true,
        webSearchExtensionPath: extPath,
      );
      expect(args, isNot(contains('--no-tools')));
      expect(args, isNot(contains('--no-builtin-tools')));
      expect(args, containsAllInOrder(['-e', extPath]));
    });
  });

  group('UI 与 AppState 联动', () {
    testWidgets('ChatSurface 联网搜索按钮切换同步到 AppState', (tester) async {
      final container = ProviderContainer(
        overrides: [
          secureKeyStoreProvider.overrideWithValue(_InMemoryKeyStore()),
          appStateProvider.overrideWith(() => _SeededNotifier()),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: DontChatTheme.light(),
            home: const Scaffold(body: ChatSurface()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(container.read(appStateProvider).webSearchEnabled, isTrue);

      final pill = find.byKey(const ValueKey('web_search_toggle_pill'));
      expect(pill, findsOneWidget);

      await tester.tap(pill);
      await tester.pumpAndSettle();
      expect(container.read(appStateProvider).webSearchEnabled, isFalse);

      await tester.tap(pill);
      await tester.pumpAndSettle();
      expect(container.read(appStateProvider).webSearchEnabled, isTrue);
    });

    testWidgets('设置页通用 Tab 展示联网搜索配置且支持填写各引擎 API Key', (tester) async {
      final keyStore = _InMemoryKeyStore();
      final container = ProviderContainer(
        overrides: [
          secureKeyStoreProvider.overrideWithValue(keyStore),
          appStateProvider.overrideWith(
            () => _SeededNotifier(
              (base) => base.copyWith(settingsTab: SettingsTab.general),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.binding.setSurfaceSize(const Size(1100, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: DontChatTheme.light(),
            home: const Scaffold(body: SettingsView()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('联网搜索'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('web_search_provider_dropdown')),
        findsOneWidget,
      );

      final tavilyField = find.byKey(const ValueKey('web_search_key_tavily'));
      await tester.ensureVisible(tavilyField);
      await tester.enterText(tavilyField, 'tvly-demo-123');
      await tester.pumpAndSettle();

      final cfg = container.read(appStateProvider).webSearchConfig;
      expect(cfg.apiKeyFor(WebSearchProvider.tavily), 'tvly-demo-123');
      expect(cfg.effectiveEngineId, 'tavily');
      expect(
        await keyStore.readApiKey(WebSearchProvider.tavily.keyStoreId),
        'tvly-demo-123',
      );
    });
  });
}
