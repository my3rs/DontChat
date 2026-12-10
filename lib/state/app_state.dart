import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/pi/pi_rpc_event.dart';
import '../core/pi/pi_runtime_service.dart';
import '../core/window/settings_window_service.dart';
import '../data/database/dontchat_database.dart';
import '../data/network/provider_probe_service.dart';
import '../data/network/title_generation_service.dart';
import '../data/network/web_search_service.dart';
import '../data/security/secure_key_store.dart';
import '../models/chat_models.dart';

enum MainViewMode { chat, settings }

enum SettingsTab { general, appearance, models, mcp }

enum TitleGenerationTiming { firstMessage, everyMessage }

class AppState {
  const AppState({
    required this.themeMode,
    required this.sidebarCollapsed,
    required this.mainViewMode,
    required this.settingsTab,
    required this.searchQuery,
    required this.ftsMatchedThreadIds,
    required this.threads,
    required this.activeThreadId,
    required this.providers,
    required this.selectedProviderId,
    this.activeModel,
    required this.mcpServers,
    required this.artifactPanelOpen,
    required this.activeArtifact,
    required this.piStatus,
    this.piBinaryPath,
    this.piError,
    this.probingProviderId,
    this.probeStatusMessage,
    this.refreshingModelsProviderId,
    this.pendingApproval,
    this.autoApproveTools = false,
    this.pendingAttachments = const [],
    this.autoGenerateTitle = true,
    this.titleModelKey,
    this.titleGenerationTiming = TitleGenerationTiming.firstMessage,
    this.thinkingLevel = ThinkingLevel.medium,
    this.lastActiveThinkingLevel = ThinkingLevel.medium,
    this.defaultCollapseThinking = false,
    this.autoCollapseThinkingAfterComplete = true,
    this.webSearchEnabled = true,
    this.webSearchConfig = const WebSearchConfig(),
  });

  final ThemeMode themeMode;
  final bool sidebarCollapsed;
  final MainViewMode mainViewMode;
  final SettingsTab settingsTab;
  final String searchQuery;
  final Set<String> ftsMatchedThreadIds;
  final List<ConversationThread> threads;
  final String activeThreadId;
  final List<ProviderConfig> providers;
  final String selectedProviderId;
  final ModelInfo? activeModel;
  final List<McpServerConfig> mcpServers;
  final bool artifactPanelOpen;
  final ArtifactItem? activeArtifact;
  final PiRuntimeStatus piStatus;
  final String? piBinaryPath;
  final String? piError;
  final String? probingProviderId;
  final String? probeStatusMessage;
  final String? refreshingModelsProviderId;
  final PendingApprovalRequest? pendingApproval;
  final bool autoApproveTools;
  final List<ChatAttachment> pendingAttachments;
  final bool autoGenerateTitle;
  final String? titleModelKey;
  final TitleGenerationTiming titleGenerationTiming;
  final ThinkingLevel thinkingLevel;
  final ThinkingLevel lastActiveThinkingLevel;
  /// 是否默认折叠思考内容。
  final bool defaultCollapseThinking;
  /// 是否在完成推理后自动折叠思考内容。
  final bool autoCollapseThinkingAfterComplete;
  /// 是否开启联网搜索（全局持久化）。
  final bool webSearchEnabled;
  /// 联网搜索引擎与 API Key 配置。
  final WebSearchConfig webSearchConfig;

  ConversationThread get activeThread => threads.firstWhere(
        (t) => t.id == activeThreadId,
        orElse: () => threads.first,
      );

  ProviderConfig? get selectedProvider =>
      providers.where((p) => p.id == selectedProviderId).firstOrNull ??
      providers.firstOrNull;

  List<ModelInfo> get allEnabledModels => [
        for (final p in providers)
          if (p.enabled)
            for (final m in p.models)
              if (m.enabled && m.id.trim().isNotEmpty) m,
      ];

  List<ConversationThread> get filteredThreads {
    final q = searchQuery.trim().toLowerCase();
    if (q.isEmpty) return threads;
    return threads.where((t) {
      if (ftsMatchedThreadIds.contains(t.id)) return true;
      final matchTitle = t.title.toLowerCase().contains(q);
      final matchMsg =
          t.messages.any((m) => m.content.toLowerCase().contains(q));
      return matchTitle || matchMsg;
    }).toList();
  }

  bool get isGenerating =>
      activeThread.messages.isNotEmpty && activeThread.messages.last.isStreaming;

  AppState copyWith({
    ThemeMode? themeMode,
    bool? sidebarCollapsed,
    MainViewMode? mainViewMode,
    SettingsTab? settingsTab,
    String? searchQuery,
    Set<String>? ftsMatchedThreadIds,
    List<ConversationThread>? threads,
    String? activeThreadId,
    List<ProviderConfig>? providers,
    String? selectedProviderId,
    ModelInfo? activeModel,
    bool clearActiveModel = false,
    List<McpServerConfig>? mcpServers,
    bool? artifactPanelOpen,
    ArtifactItem? activeArtifact,
    bool clearArtifact = false,
    PiRuntimeStatus? piStatus,
    String? piBinaryPath,
    String? piError,
    bool clearPiError = false,
    String? probingProviderId,
    bool clearProbingProvider = false,
    String? probeStatusMessage,
    bool clearProbeStatusMessage = false,
    String? refreshingModelsProviderId,
    bool clearRefreshingModels = false,
    PendingApprovalRequest? pendingApproval,
    bool clearPendingApproval = false,
    bool? autoApproveTools,
    List<ChatAttachment>? pendingAttachments,
    bool? autoGenerateTitle,
    String? titleModelKey,
    bool clearTitleModelKey = false,
    TitleGenerationTiming? titleGenerationTiming,
    ThinkingLevel? thinkingLevel,
    ThinkingLevel? lastActiveThinkingLevel,
    bool? defaultCollapseThinking,
    bool? autoCollapseThinkingAfterComplete,
    bool? webSearchEnabled,
    WebSearchConfig? webSearchConfig,
  }) {
    return AppState(
      themeMode: themeMode ?? this.themeMode,
      sidebarCollapsed: sidebarCollapsed ?? this.sidebarCollapsed,
      mainViewMode: mainViewMode ?? this.mainViewMode,
      settingsTab: settingsTab ?? this.settingsTab,
      searchQuery: searchQuery ?? this.searchQuery,
      ftsMatchedThreadIds: ftsMatchedThreadIds ?? this.ftsMatchedThreadIds,
      threads: threads ?? this.threads,
      activeThreadId: activeThreadId ?? this.activeThreadId,
      providers: providers ?? this.providers,
      selectedProviderId: selectedProviderId ?? this.selectedProviderId,
      activeModel: clearActiveModel ? null : (activeModel ?? this.activeModel),
      mcpServers: mcpServers ?? this.mcpServers,
      artifactPanelOpen: artifactPanelOpen ?? this.artifactPanelOpen,
      activeArtifact:
          clearArtifact ? null : (activeArtifact ?? this.activeArtifact),
      piStatus: piStatus ?? this.piStatus,
      piBinaryPath: piBinaryPath ?? this.piBinaryPath,
      piError: clearPiError ? null : (piError ?? this.piError),
      probingProviderId: clearProbingProvider
          ? null
          : (probingProviderId ?? this.probingProviderId),
      probeStatusMessage: clearProbeStatusMessage
          ? null
          : (probeStatusMessage ?? this.probeStatusMessage),
      refreshingModelsProviderId: clearRefreshingModels
          ? null
          : (refreshingModelsProviderId ?? this.refreshingModelsProviderId),
      pendingApproval: clearPendingApproval
          ? null
          : (pendingApproval ?? this.pendingApproval),
      autoApproveTools: autoApproveTools ?? this.autoApproveTools,
      pendingAttachments: pendingAttachments ?? this.pendingAttachments,
      autoGenerateTitle: autoGenerateTitle ?? this.autoGenerateTitle,
      titleModelKey:
          clearTitleModelKey ? null : (titleModelKey ?? this.titleModelKey),
      titleGenerationTiming:
          titleGenerationTiming ?? this.titleGenerationTiming,
      thinkingLevel: thinkingLevel ?? this.thinkingLevel,
      lastActiveThinkingLevel:
          lastActiveThinkingLevel ?? this.lastActiveThinkingLevel,
      defaultCollapseThinking:
          defaultCollapseThinking ?? this.defaultCollapseThinking,
      autoCollapseThinkingAfterComplete: autoCollapseThinkingAfterComplete ??
          this.autoCollapseThinkingAfterComplete,
      webSearchEnabled: webSearchEnabled ?? this.webSearchEnabled,
      webSearchConfig: webSearchConfig ?? this.webSearchConfig,
    );
  }
}

final piRuntimeServiceProvider = Provider<PiRuntimeService>((ref) {
  final service = PiRuntimeService();
  ref.onDispose(() {
    service.dispose();
  });
  return service;
});

final secureKeyStoreProvider = Provider<SecureKeyStore>((ref) {
  return SecureKeyStore();
});

final providerProbeServiceProvider = Provider<ProviderProbeService>((ref) {
  return ProviderProbeService();
});

final titleGenerationServiceProvider = Provider<TitleGenerationService>((ref) {
  return TitleGenerationService();
});

final webSearchServiceProvider = Provider<WebSearchService>((ref) {
  return WebSearchService();
});

final appStateProvider = NotifierProvider<AppStateNotifier, AppState>(
  AppStateNotifier.new,
);

class AppStateNotifier extends Notifier<AppState> {
  DontChatDatabase? _db;
  StreamSubscription<PiRpcEvent>? _eventSub;
  StreamSubscription<PiRuntimeStatus>? _statusSub;
  StreamSubscription<SettingsSyncEvent>? _windowSyncSub;
  StreamSubscription<String>? _windowTabSub;
  StreamSubscription<void>? _windowRestartPiSub;
  Timer? _flushTimer;
  Timer? _searchDebounce;
  final StringBuffer _pendingTextDelta = StringBuffer();
  final StringBuffer _pendingThinkingDelta = StringBuffer();
  String? _runningThreadId;
  String? _runningWorkingDir;
  bool? _runningToolsEnabled;
  bool? _runningWebSearchEnabled;
  int _runningWebSearchSignature = 0;
  final Set<String> _deletedBuiltinProviderIds = {};
  int _runningProvidersSignature = 0;
  int _modelUidSeq = 0;
  int _branchSeq = 0;
  int _generationSeq = 0;
  int? _activeGenerationId;
  String? _activeGenerationThreadId;
  String? _activeGenerationMessageId;
  bool _ignoreEventsUntilAgentEnd = false;

  String _nextModelUid() =>
      'm_${DateTime.now().microsecondsSinceEpoch}_${++_modelUidSeq}';

  @override
  AppState build() {
    final pi = ref.read(piRuntimeServiceProvider);
    final windowService = ref.read(settingsWindowServiceProvider);

    _statusSub?.cancel();
    _statusSub = pi.statusStream.listen((status) {
      state = state.copyWith(
        piStatus: status,
        piBinaryPath: pi.resolvedBinaryPath,
        piError: pi.lastError,
        clearPiError: pi.lastError == null,
      );
      if (windowService.isStandaloneWindowActive) {
        unawaited(
          windowService.broadcastSync(
            topic: 'pi_status',
            piStatusPayload: _buildPiStatusPayload(),
          ),
        );
      }
    });

    _eventSub?.cancel();
    _eventSub = pi.events.listen(_handlePiEvent);

    _windowSyncSub?.cancel();
    _windowSyncSub = windowService.syncEvents.listen(_handleWindowSyncEvent);

    _windowTabSub?.cancel();
    _windowTabSub = windowService.selectTabEvents.listen((tabName) {
      final tab = SettingsTab.values.where((t) => t.name == tabName).firstOrNull;
      if (tab != null) {
        setSettingsTab(tab);
      }
    });

    _windowRestartPiSub?.cancel();
    _windowRestartPiSub = windowService.restartPiRequests.listen((_) {
      if (!windowService.isSettingsWindowEngine) {
        unawaited(ensurePiRunning(forceRestart: true));
      }
    });

    ref.onDispose(() {
      _flushTimer?.cancel();
      _searchDebounce?.cancel();
      _eventSub?.cancel();
      _statusSub?.cancel();
      _windowSyncSub?.cancel();
      _windowTabSub?.cancel();
      _windowRestartPiSub?.cancel();
      _db?.close();
    });

    Future.microtask(_bootstrap);

    final initialProviders = _seedProviders();
    final emptyThread = ConversationThread(
      id: 'thread_initial',
      title: '新对话',
      updatedAt: DateTime.now(),
      messages: const [],
      agentEnabled: false,
    );

    return AppState(
      themeMode: ThemeMode.light,
      sidebarCollapsed: false,
      mainViewMode: MainViewMode.chat,
      settingsTab: SettingsTab.models,
      searchQuery: '',
      ftsMatchedThreadIds: const {},
      threads: [emptyThread],
      activeThreadId: emptyThread.id,
      providers: initialProviders,
      selectedProviderId: initialProviders.firstOrNull?.id ?? '',
      activeModel: null,
      mcpServers: _seedMcpServers(),
      artifactPanelOpen: false,
      activeArtifact: null,
      piStatus: PiRuntimeStatus.stopped,
    );
  }

  Future<void> _bootstrap() async {
    if (!ref.mounted) return;
    final pi = ref.read(piRuntimeServiceProvider);
    final keyStore = ref.read(secureKeyStoreProvider);

    final foundBinary = await pi.resolvePiBinary();
    if (!ref.mounted) return;
    state = state.copyWith(piBinaryPath: foundBinary);

    // Open SQLite WAL + FTS5 database (gracefully skipped in widget tests).
    try {
      final db = await DontChatDatabase.open();
      if (!ref.mounted) {
        await db.close();
        return;
      }
      _db = db;

      // Clean up legacy seeded demo threads if present from earlier builds.
      await db.deleteThread('thread_welcome');
      await db.deleteThread('thread_draft');

      final savedThreads = await db.loadThreads();
      if (savedThreads.isNotEmpty) {
        final savedActiveId = await db.getKv('active_thread_id');
        final validActiveId = savedThreads.any((t) => t.id == savedActiveId)
            ? savedActiveId!
            : savedThreads.first.id;
        state = state.copyWith(
          threads: savedThreads,
          activeThreadId: validActiveId,
        );
      }

      await _hydrateSettingsFromStorage(db, keyStore);

      // Restore deep thinking level settings
      final savedThinkingLevel = await db.getKv('thinking_level');
      final savedLastActiveThinking =
          await db.getKv('last_active_thinking_level');
      final restoredThinking = ThinkingLevel.fromName(
        savedThinkingLevel,
        fallback: state.thinkingLevel,
      );
      final parsedLastActive = ThinkingLevel.fromName(
        savedLastActiveThinking,
        fallback: restoredThinking.isEnabled
            ? restoredThinking
            : state.lastActiveThinkingLevel,
      );
      final restoredLastActive = parsedLastActive.isEnabled
          ? parsedLastActive
          : ThinkingLevel.medium;

      state = state.copyWith(
        thinkingLevel: restoredThinking,
        lastActiveThinkingLevel: restoredLastActive,
      );
    } catch (_) {
      // Running in unit/widget test without native path_provider; keep in-memory state.
    }
  }

  /// 从 SQLite 与系统钥匙串加载全部设置项（启动初始化与跨窗口实时同步复用）。
  Future<void> _hydrateSettingsFromStorage(
    DontChatDatabase db,
    SecureKeyStore keyStore,
  ) async {
    // Restore theme mode
    final themeStr = await db.getKv('theme_mode');
    if (themeStr != null) {
      final mode = ThemeMode.values.firstWhere(
        (e) => e.name == themeStr,
        orElse: () => ThemeMode.light,
      );
      state = state.copyWith(themeMode: mode);
    }

    // 恢复思考内容折叠显示设置
    final defaultCollapseStr = await db.getKv('default_collapse_thinking');
    final autoCollapseStr =
        await db.getKv('auto_collapse_thinking_after_complete');
    if (defaultCollapseStr != null || autoCollapseStr != null) {
      state = state.copyWith(
        defaultCollapseThinking: defaultCollapseStr == null
            ? state.defaultCollapseThinking
            : defaultCollapseStr == 'true',
        autoCollapseThinkingAfterComplete: autoCollapseStr == null
            ? state.autoCollapseThinkingAfterComplete
            : autoCollapseStr == 'true',
      );
    }

    // 恢复用户添加的供应商列表（首次启动无任何预置供应商）
    final restoredProviders = <ProviderConfig>[];
    final restoredIds = <String>{};
    final customStr = await db.getKv('custom_providers');
    if (customStr != null && customStr.isNotEmpty) {
      final decoded = jsonDecode(customStr);
      if (decoded is List) {
        for (final item in decoded.whereType<Map<String, dynamic>>()) {
          final id = item['id'] as String? ?? '';
          final name = item['name'] as String? ?? '';
          if (id.isEmpty || name.isEmpty || !restoredIds.add(id)) continue;
          final apiFormat = ProviderApiFormat.fromName(
            item['apiFormat'] as String?,
            legacyProviderId: id,
          );
          final baseUrl = item['baseUrl'] as String? ?? '';
          final isLocal = TitleGenerationService.isLocalBaseUrl(baseUrl);
          final apiKey = await keyStore.readApiKey(id) ?? '';
          final rawModels = item['models'] as List? ?? const [];
          final models = <ModelInfo>[
            for (final m in rawModels.whereType<Map<String, dynamic>>())
              ModelInfo(
                id: m['id'] as String? ?? '',
                name: m['name'] as String? ?? (m['id'] as String? ?? ''),
                providerId: id,
                providerName: name,
                uid: _nextModelUid(),
                isLocal: isLocal,
                enabled: m['enabled'] as bool? ?? true,
                supportsThinking: m['supportsThinking'] as bool? ?? false,
                supportsVision: m['supportsVision'] as bool? ?? true,
                contextWindow:
                    (m['contextWindow'] as num?)?.toInt() ?? 128000,
                maxTokens: (m['maxTokens'] as num?)?.toInt() ?? 16384,
              ),
          ];
          restoredProviders.add(
            ProviderConfig(
              id: id,
              name: name,
              description: item['description'] as String? ??
                  apiFormat.defaultDescription,
              badgeText: item['badgeText'] as String? ??
                  name.substring(0, 1).toUpperCase(),
              baseUrl: baseUrl,
              apiKeyEnvVar: item['apiKeyEnvVar'] as String? ??
                  apiFormat.defaultApiKeyEnvVar,
              apiFormat: apiFormat,
              apiKey: apiKey,
              enabled: item['enabled'] as bool? ?? true,
              isLocal: isLocal,
              isCustom: true,
              models: models,
            ),
          );
        }
      }
    }

    // 兼容迁移：仅当旧版内置供应商曾配置过有效 API Key 或模型时才予以保留，未配置的空预置项不再出现
    final deletedBuiltinStr = await db.getKv('deleted_builtin_providers');
    final deletedIds = <String>{
      if (deletedBuiltinStr != null && deletedBuiltinStr.isNotEmpty)
        ...(jsonDecode(deletedBuiltinStr) as List? ?? const [])
            .whereType<String>(),
    };
    final providersMetaStr = await db.getKv('providers_meta');
    final metaMap = providersMetaStr != null && providersMetaStr.isNotEmpty
        ? (jsonDecode(providersMetaStr) as Map<String, dynamic>?) ?? const {}
        : const <String, dynamic>{};
    for (final legacy in _legacyBuiltinTemplates) {
      if (restoredIds.contains(legacy.id) || deletedIds.contains(legacy.id)) {
        continue;
      }
      final apiKey = (await keyStore.readApiKey(legacy.id) ?? '').trim();
      final meta = metaMap[legacy.id] as Map<String, dynamic>?;
      final savedModelsRaw = meta?['models'] as List? ?? const [];
      if (apiKey.isEmpty && savedModelsRaw.isEmpty) continue;
      final models = <ModelInfo>[
        for (final m in savedModelsRaw.whereType<Map<String, dynamic>>())
          ModelInfo(
            id: m['id'] as String? ?? '',
            name: m['name'] as String? ?? (m['id'] as String? ?? ''),
            providerId: legacy.id,
            providerName: legacy.name,
            uid: _nextModelUid(),
            isLocal: legacy.isLocal,
            enabled: m['enabled'] as bool? ?? true,
            supportsThinking: m['supportsThinking'] as bool? ?? false,
            supportsVision: m['supportsVision'] as bool? ?? true,
            contextWindow: (m['contextWindow'] as num?)?.toInt() ?? 128000,
            maxTokens: (m['maxTokens'] as num?)?.toInt() ?? 16384,
          ),
      ];
      restoredProviders.add(
        legacy.copyWith(
          apiKey: apiKey,
          baseUrl: meta?['baseUrl'] as String? ?? legacy.baseUrl,
          enabled: meta?['enabled'] as bool? ?? legacy.enabled,
          models: models,
        ),
      );
    }

    final validSelectedProviderId =
        restoredProviders.any((p) => p.id == state.selectedProviderId)
            ? state.selectedProviderId
            : (restoredProviders.firstOrNull?.id ?? '');
    state = state.copyWith(
      providers: restoredProviders,
      selectedProviderId: validSelectedProviderId,
    );

    // Restore active model (or fall back to first available enabled model)
    final savedModelSpec = await db.getKv('active_model_spec');
    final enabledModels = state.allEnabledModels;
    ModelInfo? nextActiveModel;
    if (savedModelSpec != null) {
      nextActiveModel = enabledModels
          .where((m) => m.piModelSpec == savedModelSpec)
          .firstOrNull;
    }
    if (nextActiveModel == null && state.activeModel != null) {
      nextActiveModel = enabledModels
          .where((m) => m.piModelSpec == state.activeModel!.piModelSpec)
          .firstOrNull;
    }
    nextActiveModel ??= enabledModels.firstOrNull;
    state = state.copyWith(
      activeModel: nextActiveModel,
      clearActiveModel: nextActiveModel == null,
    );

    // Restore auto title generation settings
    final autoTitleStr = await db.getKv('auto_generate_title');
    final savedTitleModelKey = await db.getKv('title_model_key');
    final timingStr = await db.getKv('title_generation_timing');
    final restoredTiming = timingStr == null
        ? state.titleGenerationTiming
        : TitleGenerationTiming.values.firstWhere(
            (e) => e.name == timingStr,
            orElse: () => TitleGenerationTiming.firstMessage,
          );
    final normalizedTitleModelKey =
        (savedTitleModelKey != null && savedTitleModelKey.isNotEmpty)
            ? savedTitleModelKey
            : null;

    // Restore MCP server toggles
    final mcpEnabledStr = await db.getKv('mcp_servers_enabled');
    var restoredMcpServers = state.mcpServers;
    if (mcpEnabledStr != null && mcpEnabledStr.isNotEmpty) {
      final decoded = jsonDecode(mcpEnabledStr);
      if (decoded is List) {
        final enabledSet = decoded.whereType<String>().toSet();
        restoredMcpServers = [
          for (final s in _seedMcpServers())
            s.copyWith(enabled: enabledSet.contains(s.id)),
        ];
      }
    }

    // 恢复联网搜索开关与搜索引擎配置（API Key 存于安全密钥库）
    final webSearchEnabledStr = await db.getKv('web_search_enabled');
    final webSearchProviderStr = await db.getKv('web_search_provider');
    final webSearchSearxngUrl =
        (await db.getKv('web_search_searxng_url')) ?? '';
    final webSearchApiKeys = <WebSearchProvider, String>{};
    for (final provider in const [
      WebSearchProvider.tavily,
      WebSearchProvider.brave,
      WebSearchProvider.serper,
    ]) {
      final key = await keyStore.readApiKey(provider.keyStoreId);
      if (key != null && key.trim().isNotEmpty) {
        webSearchApiKeys[provider] = key.trim();
      }
    }
    final restoredWebSearchConfig = WebSearchConfig(
      provider: WebSearchProvider.fromName(webSearchProviderStr),
      apiKeys: webSearchApiKeys,
      searxngBaseUrl: webSearchSearxngUrl.trim(),
    );

    state = state.copyWith(
      autoGenerateTitle: autoTitleStr == null
          ? state.autoGenerateTitle
          : autoTitleStr != 'false',
      titleModelKey: normalizedTitleModelKey,
      clearTitleModelKey: normalizedTitleModelKey == null,
      titleGenerationTiming: restoredTiming,
      mcpServers: restoredMcpServers,
      webSearchEnabled: webSearchEnabledStr == null
          ? state.webSearchEnabled
          : webSearchEnabledStr != 'false',
      webSearchConfig: restoredWebSearchConfig,
    );
  }

  /// 跨窗口收到配置变更通知时，从本地存储重载最新设置。
  Future<void> reloadSettingsFromStorage() async {
    final db = _db;
    if (db == null || !ref.mounted) return;
    final keyStore = ref.read(secureKeyStoreProvider);
    try {
      await _hydrateSettingsFromStorage(db, keyStore);
    } catch (_) {}
  }

  Map<String, dynamic> _buildPiStatusPayload() => {
        'status': state.piStatus.name,
        if (state.piBinaryPath != null) 'binaryPath': state.piBinaryPath,
        if (state.piError != null) 'error': state.piError,
      };

  void _handleWindowSyncEvent(SettingsSyncEvent event) {
    if (!ref.mounted) return;
    if (event.topic == 'theme' && event.themeModeName != null) {
      final mode = ThemeMode.values.firstWhere(
        (e) => e.name == event.themeModeName,
        orElse: () => state.themeMode,
      );
      state = state.copyWith(themeMode: mode);
      return;
    }
    if (event.topic == 'pi_status' && event.piStatusPayload != null) {
      final payload = event.piStatusPayload!;
      final statusName = payload['status'] as String?;
      final status = PiRuntimeStatus.values.firstWhere(
        (e) => e.name == statusName,
        orElse: () => state.piStatus,
      );
      final binaryPath = payload['binaryPath'] as String?;
      final error = payload['error'] as String?;
      state = state.copyWith(
        piStatus: status,
        piBinaryPath: binaryPath ?? state.piBinaryPath,
        piError: error,
        clearPiError: error == null,
      );
      return;
    }
    unawaited(reloadSettingsFromStorage());
  }

  int _computeProvidersSignature() => Object.hashAll([
        for (final p in state.providers)
          Object.hash(
            p.id,
            p.apiFormat,
            p.baseUrl,
            p.apiKey,
            p.enabled,
            Object.hashAll([
              for (final m in p.models)
                Object.hash(
                  m.id,
                  m.name,
                  m.enabled,
                  m.supportsThinking,
                  m.supportsVision,
                  m.contextWindow,
                  m.maxTokens,
                ),
            ]),
          ),
      ]);

  static String? buildPriorHistoryPrompt(
    List<ChatMessage> priorMessages, {
    int maxChars = 24000,
  }) {
    final valid = [
      for (final m in priorMessages)
        if (!m.isStreaming && m.content.trim().isNotEmpty) m,
    ];
    if (valid.isEmpty) return null;

    final formatted = <String>[];
    var totalChars = 0;
    for (var i = valid.length - 1; i >= 0; i--) {
      final msg = valid[i];
      final roleLabel = msg.role == MessageRole.user ? 'User' : 'Assistant';
      final block = '[$roleLabel]\n${msg.content.trim()}';
      if (formatted.isNotEmpty && totalChars + block.length > maxChars) {
        break;
      }
      formatted.add(block);
      totalChars += block.length + 2;
    }

    if (formatted.isEmpty) return null;
    final chronological = formatted.reversed.join('\n\n');
    return 'The following is the prior conversation history leading up to this point. '
        'Continue the conversation naturally with full awareness of this context:\n\n'
        '$chronological';
  }

  Future<bool> ensurePiRunning({
    bool forceRestart = false,
    List<ChatMessage> priorMessages = const [],
  }) async {
    final windowService = ref.read(settingsWindowServiceProvider);
    if (windowService.isSettingsWindowEngine) {
      // 独立设置窗口不直接启动 Pi 子进程，而是转发给主窗口统一管理
      await windowService.requestRestartPi();
      return true;
    }

    final pi = ref.read(piRuntimeServiceProvider);
    final desiredThreadId = state.activeThread.id;
    final desiredTools = state.activeThread.agentEnabled;
    final desiredWebSearch = state.webSearchEnabled;
    final desiredWebSearchSig = state.webSearchConfig.configSignature;
    // 仅对话模式下不挂载自定义工作目录，避免底层进程关联到用户项目目录
    final desiredDir =
        desiredTools ? state.activeThread.workingDirectory : null;
    final providersSig = _computeProvidersSignature();

    if (!forceRestart &&
        pi.status == PiRuntimeStatus.ready &&
        _runningThreadId == desiredThreadId &&
        _runningWorkingDir == desiredDir &&
        _runningToolsEnabled == desiredTools &&
        _runningWebSearchEnabled == desiredWebSearch &&
        _runningWebSearchSignature == desiredWebSearchSig &&
        _runningProvidersSignature == providersSig) {
      return true;
    }

    final env = <String, String>{};
    for (final p in state.providers) {
      if (p.enabled && p.apiKey.trim().isNotEmpty && p.apiKeyEnvVar.isNotEmpty) {
        env[p.apiKeyEnvVar] = p.apiKey.trim();
      }
    }
    if (desiredWebSearch) {
      env.addAll(state.webSearchConfig.toPiEnvironment());
    }

    _runningThreadId = desiredThreadId;
    _runningWorkingDir = desiredDir;
    _runningToolsEnabled = desiredTools;
    _runningWebSearchEnabled = desiredWebSearch;
    _runningWebSearchSignature = desiredWebSearchSig;
    _runningProvidersSignature = providersSig;

    return pi.start(
      workingDirectory: desiredDir,
      modelSpec: state.activeModel?.piModelSpec,
      thinkingLevel: state.thinkingLevel.piValue,
      enableTools: desiredTools,
      enableWebSearch: desiredWebSearch,
      providers: state.providers,
      extraEnvironment: env,
      appendSystemPrompt: buildPriorHistoryPrompt(priorMessages),
    );
  }

  void toggleThemeMode() {
    setThemeMode(
      state.themeMode == ThemeMode.light ? ThemeMode.dark : ThemeMode.light,
    );
  }

  void setThemeMode(ThemeMode mode) {
    state = state.copyWith(themeMode: mode);
    unawaited(() async {
      await _db?.setKv('theme_mode', mode.name);
      await ref.read(settingsWindowServiceProvider).broadcastSync(
            topic: 'theme',
            themeModeName: mode.name,
          );
    }());
  }

  /// 设置是否默认折叠思考内容，并持久化及同步到其他窗口。
  void setDefaultCollapseThinking(bool value) {
    if (state.defaultCollapseThinking == value) return;
    state = state.copyWith(defaultCollapseThinking: value);
    unawaited(() async {
      await _db?.setKv('default_collapse_thinking', value.toString());
      await ref
          .read(settingsWindowServiceProvider)
          .broadcastSync(topic: 'appearance');
    }());
  }

  /// 设置是否在完成推理后自动折叠思考内容，并持久化及同步到其他窗口。
  void setAutoCollapseThinkingAfterComplete(bool value) {
    if (state.autoCollapseThinkingAfterComplete == value) return;
    state = state.copyWith(autoCollapseThinkingAfterComplete: value);
    unawaited(() async {
      await _db?.setKv(
        'auto_collapse_thinking_after_complete',
        value.toString(),
      );
      await ref
          .read(settingsWindowServiceProvider)
          .broadcastSync(topic: 'appearance');
    }());
  }

  void toggleSidebar() {
    state = state.copyWith(sidebarCollapsed: !state.sidebarCollapsed);
  }

  void openSettings([SettingsTab? tab]) {
    final windowService = ref.read(settingsWindowServiceProvider);
    if (windowService.isStandaloneWindowActive) {
      final targetTab = tab ?? state.settingsTab;
      // macOS 原生独立窗口模式：保留主窗口在对话页，直接唤起或置顶设置窗口
      state = state.copyWith(
        mainViewMode: MainViewMode.chat,
        settingsTab: targetTab,
        clearProbeStatusMessage: true,
      );
      unawaited(
        windowService.openWindow(
          tabName: targetTab.name,
          piStatusPayload: _buildPiStatusPayload(),
        ),
      );
      return;
    }

    state = state.copyWith(
      mainViewMode: MainViewMode.settings,
      settingsTab: tab ?? state.settingsTab,
      clearProbeStatusMessage: true,
    );
  }

  void backToChat() {
    final windowService = ref.read(settingsWindowServiceProvider);
    if (windowService.isStandaloneWindowActive) {
      unawaited(windowService.closeWindow());
    }
    state = state.copyWith(mainViewMode: MainViewMode.chat);
  }

  void setSettingsTab(SettingsTab tab) {
    state = state.copyWith(settingsTab: tab, clearProbeStatusMessage: true);
  }

  void setSearchQuery(String query) {
    state = state.copyWith(searchQuery: query);
    _searchDebounce?.cancel();
    if (query.trim().isEmpty) {
      state = state.copyWith(ftsMatchedThreadIds: const {});
      return;
    }
    _searchDebounce = Timer(const Duration(milliseconds: 120), () async {
      final db = _db;
      if (db == null) return;
      final hits = await db.searchThreadIds(query);
      if (state.searchQuery == query) {
        state = state.copyWith(ftsMatchedThreadIds: hits);
      }
    });
  }

  void selectThread(String id) {
    state = state.copyWith(
      activeThreadId: id,
      mainViewMode: MainViewMode.chat,
    );
    _db?.setKv('active_thread_id', id);
  }

  void createNewThread() {
    final id = 'thread_${DateTime.now().millisecondsSinceEpoch}';
    final newThread = ConversationThread(
      id: id,
      title: '新对话',
      updatedAt: DateTime.now(),
      messages: const [],
      agentEnabled: false,
      modelSpec: state.activeModel?.piModelSpec,
    );
    state = state.copyWith(
      threads: [newThread, ...state.threads],
      activeThreadId: id,
      mainViewMode: MainViewMode.chat,
      artifactPanelOpen: false,
    );
    _db?.upsertThread(newThread);
    _db?.setKv('active_thread_id', id);
  }

  String _nextBranchTitle(String sourceTitle) {
    final baseTitle = sourceTitle
        .replaceFirst(RegExp(r'\s*·\s*分支(?:\s*\d+)?$'), '')
        .trim();
    final effectiveBase = baseTitle.isEmpty ? '新对话' : baseTitle;
    final existingTitles = {for (final t in state.threads) t.title};
    final firstCandidate = '$effectiveBase · 分支';
    if (!existingTitles.contains(firstCandidate)) {
      return firstCandidate;
    }
    var n = 2;
    while (existingTitles.contains('$effectiveBase · 分支 $n')) {
      n++;
    }
    return '$effectiveBase · 分支 $n';
  }

  /// Creates a new conversation branch forked from [messageId] (inclusive).
  ///
  /// Copies all messages up to and including [messageId] with fresh unique IDs,
  /// preserves branch lineage metadata, persists to SQLite, and switches to the
  /// newly created branch thread.
  ConversationThread? branchFromMessage(
    String messageId, {
    String? sourceThreadId,
  }) {
    if (state.isGenerating) return null;

    final source = sourceThreadId == null
        ? state.activeThread
        : state.threads.where((t) => t.id == sourceThreadId).firstOrNull;
    if (source == null) return null;

    final idx = source.messages.indexWhere((m) => m.id == messageId);
    if (idx < 0) return null;

    final now = DateTime.now();
    final seq = ++_branchSeq;
    final branchId = 'thread_branch_${now.microsecondsSinceEpoch}_$seq';
    final sliced = source.messages.sublist(0, idx + 1);
    final clonedMessages = <ChatMessage>[
      for (var i = 0; i < sliced.length; i++)
        sliced[i].copyWith(
          id: 'bm_${now.microsecondsSinceEpoch}_${seq}_$i',
          isStreaming: false,
        ),
    ];

    final branchThread = ConversationThread(
      id: branchId,
      title: _nextBranchTitle(source.title),
      updatedAt: now,
      messages: clonedMessages,
      favorited: false,
      agentEnabled: source.agentEnabled,
      workingDirectory: source.workingDirectory,
      modelSpec: source.modelSpec ?? state.activeModel?.piModelSpec,
      parentThreadId: source.id,
      parentThreadTitle: source.title,
      branchSourceMessageId: messageId,
      branchMessageCount: clonedMessages.length,
    );

    state = state.copyWith(
      threads: [branchThread, ...state.threads],
      activeThreadId: branchId,
      mainViewMode: MainViewMode.chat,
      artifactPanelOpen: false,
      clearPendingApproval: true,
    );

    _db?.upsertThreadWithMessages(branchThread);
    _db?.setKv('active_thread_id', branchId);
    return branchThread;
  }

  /// Creates a branch from the latest message of [threadId].
  ConversationThread? branchThread(String threadId) {
    final source = state.threads.where((t) => t.id == threadId).firstOrNull;
    if (source == null || source.messages.isEmpty) return null;
    final last = source.messages.last;
    return branchFromMessage(last.id, sourceThreadId: source.id);
  }

  void deleteThread(String id) {
    if (state.threads.length <= 1) return;
    final remaining = state.threads.where((t) => t.id != id).toList();
    final nextActive =
        state.activeThreadId == id ? remaining.first.id : state.activeThreadId;
    state = state.copyWith(threads: remaining, activeThreadId: nextActive);
    _db?.deleteThread(id);
    _db?.setKv('active_thread_id', nextActive);
  }

  void toggleFavoriteThread(String id) {
    ConversationThread? updated;
    state = state.copyWith(
      threads: [
        for (final t in state.threads)
          if (t.id == id)
            (updated = t.copyWith(favorited: !t.favorited))
          else
            t,
      ],
    );
    if (updated != null) _db?.upsertThread(updated);
  }

  void toggleActiveThreadAgentMode() {
    final active = state.activeThread;
    final updated = active.copyWith(agentEnabled: !active.agentEnabled);
    _replaceActiveThread(updated);
    _db?.upsertThread(updated);
  }

  void setActiveThreadWorkingDirectory(String? directoryPath) {
    final active = state.activeThread;
    final trimmed = directoryPath?.trim();
    final hasCustomDir = trimmed != null && trimmed.isNotEmpty;
    final updated = active.copyWith(
      workingDirectory: hasCustomDir ? trimmed : null,
      clearWorkingDirectory: !hasCustomDir,
      agentEnabled: hasCustomDir ? true : active.agentEnabled,
    );
    _replaceActiveThread(updated);
    _db?.upsertThread(updated);
  }

  void selectModel(ModelInfo model) {
    state = state.copyWith(activeModel: model);
    _db?.setKv('active_model_spec', model.piModelSpec);
    final pi = ref.read(piRuntimeServiceProvider);
    if (pi.status == PiRuntimeStatus.ready) {
      pi.setModel(model.providerId, model.id);
      pi.setThinkingLevel(state.thinkingLevel.piValue);
    }
  }

  void toggleThinking() {
    if (state.thinkingLevel.isEnabled) {
      setThinkingLevel(ThinkingLevel.off);
    } else {
      final target = state.lastActiveThinkingLevel.isEnabled
          ? state.lastActiveThinkingLevel
          : ThinkingLevel.medium;
      setThinkingLevel(target);
    }
  }

  void setThinkingLevel(ThinkingLevel level) {
    final nextLastActive = level.isEnabled
        ? level
        : (state.lastActiveThinkingLevel.isEnabled
            ? state.lastActiveThinkingLevel
            : ThinkingLevel.medium);
    state = state.copyWith(
      thinkingLevel: level,
      lastActiveThinkingLevel: nextLastActive,
    );
    _db?.setKv('thinking_level', level.name);
    _db?.setKv('last_active_thinking_level', nextLastActive.name);
    final pi = ref.read(piRuntimeServiceProvider);
    if (pi.status == PiRuntimeStatus.ready) {
      pi.setThinkingLevel(level.piValue);
    }
  }

  void toggleArtifactPanel([ArtifactItem? artifact]) {
    if (artifact != null) {
      state = state.copyWith(
        activeArtifact: artifact,
        artifactPanelOpen: true,
      );
      return;
    }
    state = state.copyWith(artifactPanelOpen: !state.artifactPanelOpen);
  }

  void closeArtifactPanel() {
    state = state.copyWith(artifactPanelOpen: false);
  }

  void selectProvider(String providerId) {
    state = state.copyWith(
      selectedProviderId: providerId,
      clearProbeStatusMessage: true,
    );
  }

  void updateProvider(
    String providerId, {
    String? name,
    ProviderApiFormat? apiFormat,
    String? apiKey,
    String? baseUrl,
    bool? enabled,
    int? latencyMs,
    List<ModelInfo>? models,
  }) {
    final trimmedName = name?.trim();
    state = state.copyWith(
      providers: [
        for (final p in state.providers)
          if (p.id == providerId)
            p.copyWith(
              name: (trimmedName != null && trimmedName.isNotEmpty)
                  ? trimmedName
                  : p.name,
              badgeText: (trimmedName != null && trimmedName.isNotEmpty)
                  ? trimmedName.substring(0, 1).toUpperCase()
                  : p.badgeText,
              apiFormat: apiFormat ?? p.apiFormat,
              apiKeyEnvVar: apiFormat != null
                  ? apiFormat.defaultApiKeyEnvVar
                  : p.apiKeyEnvVar,
              description: (apiFormat != null &&
                      (p.description == p.apiFormat.defaultDescription ||
                          p.description == '自定义 OpenAI 兼容接口' ||
                          p.description == '自定义兼容接口'))
                  ? apiFormat.defaultDescription
                  : p.description,
              apiKey: apiKey ?? p.apiKey,
              baseUrl: baseUrl ?? p.baseUrl,
              enabled: enabled ?? p.enabled,
              latencyMs: latencyMs ?? p.latencyMs,
              models: models ?? p.models,
            )
          else
            p,
      ],
    );

    final keyWrite = apiKey != null
        ? ref.read(secureKeyStoreProvider).writeApiKey(providerId, apiKey)
        : null;
    _persistProvidersMeta(pendingWrite: keyWrite);
  }

  /// 使用草稿参数检测接口连通性（供编辑/新建供应商弹窗使用，不提前改写已保存状态）。
  Future<ProviderProbeResult> probeProviderDraft(ProviderConfig draft) {
    return ref.read(providerProbeServiceProvider).pingProvider(draft);
  }

  Future<void> testProviderConnection(String providerId) async {
    final provider = state.providers.firstWhere((p) => p.id == providerId);
    state = state.copyWith(
      probingProviderId: providerId,
      probeStatusMessage: '正在检测连通性...',
    );

    final result =
        await ref.read(providerProbeServiceProvider).pingProvider(provider);
    if (result.ok) {
      updateProvider(providerId, latencyMs: result.latencyMs);
    }
    state = state.copyWith(
      clearProbingProvider: true,
      probeStatusMessage: result.message,
    );
  }

  /// 从远端接口拉取供应商模型列表，不直接写入本地配置，由弹窗供用户挑选
  Future<List<ModelInfo>?> fetchRemoteProviderModels(String providerId) async {
    final provider =
        state.providers.where((p) => p.id == providerId).firstOrNull;
    if (provider == null) return null;

    state = state.copyWith(
      refreshingModelsProviderId: providerId,
      probeStatusMessage: '正在获取模型列表...',
    );

    try {
      final fetched =
          await ref.read(providerProbeServiceProvider).fetchModels(provider);
      if (!ref.mounted) return null;

      if (fetched.isEmpty) {
        state = state.copyWith(
          clearRefreshingModels: true,
          probeStatusMessage: '接口未返回模型列表',
        );
        return null;
      }

      state = state.copyWith(
        clearRefreshingModels: true,
        probeStatusMessage: '已获取 ${fetched.length} 个远端模型，请选择要加入的模型',
      );
      return fetched;
    } catch (e) {
      if (!ref.mounted) return null;
      state = state.copyWith(
        clearRefreshingModels: true,
        probeStatusMessage: '获取失败：$e',
      );
      return null;
    }
  }

  /// 按用户在弹窗中的全量选择结果同步供应商模型：
  /// - 保留未在远端列表中的本地自定义模型
  /// - 保留仍处于开启状态的已有模型及其自定义配置（别名、思考/视觉、窗口大小等）
  /// - 新增新勾选的远端模型，移除在远端列表中被关闭的已有模型
  void syncFetchedProviderModels(
    String providerId, {
    required List<ModelInfo> fetchedModels,
    required Set<String> selectedModelIds,
  }) {
    final provider =
        state.providers.where((p) => p.id == providerId).firstOrNull;
    if (provider == null) return;

    final fetchedIds = {
      for (final m in fetchedModels)
        if (m.id.trim().isNotEmpty) m.id.trim(),
    };
    final normalizedSelected = {
      for (final id in selectedModelIds)
        if (id.trim().isNotEmpty) id.trim(),
    };

    final updatedModels = <ModelInfo>[];
    final keptIds = <String>{};
    var removedCount = 0;

    for (final existing in provider.models) {
      final cleanId = existing.id.trim();
      final managedByRemote = cleanId.isNotEmpty && fetchedIds.contains(cleanId);
      if (managedByRemote && !normalizedSelected.contains(cleanId)) {
        removedCount++;
        continue;
      }
      updatedModels.add(existing);
      if (cleanId.isNotEmpty) keptIds.add(cleanId);
    }

    var addedCount = 0;
    for (final remote in fetchedModels) {
      final cleanId = remote.id.trim();
      if (cleanId.isEmpty ||
          !normalizedSelected.contains(cleanId) ||
          keptIds.contains(cleanId)) {
        continue;
      }
      updatedModels.add(remote.copyWith(uid: _nextModelUid(), enabled: true));
      keptIds.add(cleanId);
      addedCount++;
    }

    final nextProviders = [
      for (final p in state.providers)
        if (p.id == providerId) p.copyWith(models: updatedModels) else p,
    ];

    final currentActive = state.activeModel;
    ModelInfo? nextActive = currentActive;
    var shouldClearActive = false;
    var activeChanged = false;

    if (currentActive != null && currentActive.providerId == providerId) {
      final stillExists = updatedModels.any(
        (m) =>
            m.enabled &&
            ((currentActive.uid.isNotEmpty && m.uid == currentActive.uid) ||
                m.id.trim() == currentActive.id.trim()),
      );
      if (!stillExists) {
        nextActive = _firstEnabledModelIn(nextProviders);
        shouldClearActive = nextActive == null;
        activeChanged = true;
      }
    } else if (currentActive == null) {
      final fallback = _firstEnabledModelIn(nextProviders);
      if (fallback != null) {
        nextActive = fallback;
        activeChanged = true;
      }
    }

    final String statusMessage;
    if (addedCount == 0 && removedCount == 0) {
      statusMessage = '模型列表未做更改';
    } else {
      final summaryParts = [
        if (addedCount > 0) '新增 $addedCount 个',
        if (removedCount > 0) '移除 $removedCount 个',
      ];
      statusMessage = '已更新模型列表：${summaryParts.join('，')}';
    }

    state = state.copyWith(
      providers: nextProviders,
      activeModel: activeChanged ? nextActive : null,
      clearActiveModel: shouldClearActive,
      probeStatusMessage: statusMessage,
    );

    if (activeChanged) {
      _db?.setKv('active_model_spec', nextActive?.piModelSpec ?? '');
    }
    _persistProvidersMeta();
  }

  void addCustomProvider({
    required String name,
    required String baseUrl,
    required String apiKey,
    String defaultModelId = '',
    ProviderApiFormat apiFormat = ProviderApiFormat.openaiCompatible,
    String? description,
  }) {
    final trimmedName = name.trim();
    final trimmedUrl = baseUrl.trim();
    final trimmedModel = defaultModelId.trim();
    if (trimmedName.isEmpty || trimmedUrl.isEmpty) return;

    final id = 'custom_${DateTime.now().microsecondsSinceEpoch}';
    final badge = trimmedName.substring(0, 1).toUpperCase();
    final isLocal = TitleGenerationService.isLocalBaseUrl(trimmedUrl);
    final models = <ModelInfo>[
      if (trimmedModel.isNotEmpty)
        ModelInfo(
          id: trimmedModel,
          name: trimmedModel,
          providerId: id,
          providerName: trimmedName,
          uid: _nextModelUid(),
          isLocal: isLocal,
          enabled: true,
        ),
    ];

    final created = ProviderConfig(
      id: id,
      name: trimmedName,
      description: (description?.trim().isNotEmpty ?? false)
          ? description!.trim()
          : apiFormat.defaultDescription,
      badgeText: badge,
      baseUrl: trimmedUrl,
      apiKeyEnvVar: apiFormat.defaultApiKeyEnvVar,
      apiFormat: apiFormat,
      apiKey: apiKey.trim(),
      enabled: true,
      isLocal: isLocal,
      isCustom: true,
      models: models,
    );

    state = state.copyWith(
      providers: [...state.providers, created],
      selectedProviderId: id,
      activeModel:
          state.activeModel ?? (models.isNotEmpty ? models.first : null),
      clearProbeStatusMessage: true,
    );

    final keyWrite = apiKey.trim().isNotEmpty
        ? ref.read(secureKeyStoreProvider).writeApiKey(id, apiKey.trim())
        : null;
    _persistProvidersMeta(pendingWrite: keyWrite);
  }

  void removeProvider(String providerId) {
    final target =
        state.providers.where((p) => p.id == providerId).firstOrNull;
    if (target == null) return;

    if (!target.isCustom) {
      _deletedBuiltinProviderIds.add(providerId);
      _db?.setKv(
        'deleted_builtin_providers',
        jsonEncode(_deletedBuiltinProviderIds.toList()),
      );
    }

    final remaining =
        state.providers.where((p) => p.id != providerId).toList();
    final nextSelected = state.selectedProviderId == providerId
        ? (remaining.firstOrNull?.id ?? '')
        : state.selectedProviderId;

    final activeBelongsToDeleted =
        state.activeModel?.providerId == providerId;
    ModelInfo? fallbackModel;
    if (activeBelongsToDeleted) {
      for (final p in remaining) {
        if (!p.enabled) continue;
        final enabledModel = p.models.where((m) => m.enabled).firstOrNull;
        if (enabledModel != null) {
          fallbackModel = enabledModel;
          break;
        }
      }
      fallbackModel ??= remaining.expand((p) => p.models).firstOrNull;
    }

    final clearTitleKey = state.titleModelKey != null &&
        state.titleModelKey!.startsWith('$providerId::');

    state = state.copyWith(
      providers: remaining,
      selectedProviderId: nextSelected,
      activeModel: activeBelongsToDeleted ? fallbackModel : null,
      clearActiveModel: activeBelongsToDeleted && fallbackModel == null,
      clearTitleModelKey: clearTitleKey,
      clearProbeStatusMessage: true,
    );

    if (activeBelongsToDeleted) {
      _db?.setKv('active_model_spec', fallbackModel?.piModelSpec ?? '');
    }
    if (clearTitleKey) {
      _db?.setKv('title_model_key', '');
    }

    final keyWrite = ref.read(secureKeyStoreProvider).writeApiKey(providerId, '');
    _persistProvidersMeta(pendingWrite: keyWrite);
  }

  void removeCustomProvider(String providerId) => removeProvider(providerId);

  void _persistProvidersMeta({Future<void>? pendingWrite}) {
    final db = _db;
    final customList = [
      for (final p in state.providers)
        {
          'id': p.id,
          'name': p.name,
          'description': p.description,
          'badgeText': p.badgeText,
          'baseUrl': p.baseUrl,
          'apiKeyEnvVar': p.apiKeyEnvVar,
          'apiFormat': p.apiFormat.name,
          'enabled': p.enabled,
          'models': [
            for (final m in p.models)
              {
                'id': m.id,
                'name': m.name,
                'enabled': m.enabled,
                'supportsThinking': m.supportsThinking,
                'supportsVision': m.supportsVision,
                'contextWindow': m.contextWindow,
                'maxTokens': m.maxTokens,
              },
          ],
        },
    ];

    unawaited(() async {
      if (pendingWrite != null) {
        await pendingWrite;
      }
      if (db != null) {
        await db.setKv('providers_meta', '{}');
        await db.setKv('custom_providers', jsonEncode(customList));
      }
      await ref.read(settingsWindowServiceProvider).broadcastSync(
            topic: 'providers',
            debounce: true,
          );
    }());
  }

  String addProviderModel(
    String providerId, {
    String name = '',
    String id = '',
  }) {
    final provider =
        state.providers.where((p) => p.id == providerId).firstOrNull;
    if (provider == null) return '';

    final uid = _nextModelUid();
    final created = ModelInfo(
      id: id,
      name: name,
      providerId: provider.id,
      providerName: provider.name,
      uid: uid,
      isLocal: provider.isLocal,
      enabled: true,
    );

    final updatedModels = [...provider.models, created];
    updateProvider(providerId, models: updatedModels);
    if (state.activeModel == null && created.id.trim().isNotEmpty) {
      selectModel(created);
    }
    return uid;
  }

  void updateProviderModelAt(
    String providerId,
    int index, {
    String? name,
    String? id,
    bool? enabled,
    bool? supportsThinking,
    bool? supportsVision,
    int? contextWindow,
    int? maxTokens,
  }) {
    final provider =
        state.providers.where((p) => p.id == providerId).firstOrNull;
    if (provider == null || index < 0 || index >= provider.models.length) {
      return;
    }

    final oldModel = provider.models[index];
    final updatedModel = oldModel.copyWith(
      name: name,
      id: id,
      enabled: enabled,
      supportsThinking: supportsThinking,
      supportsVision: supportsVision,
      contextWindow: contextWindow,
      maxTokens: maxTokens,
    );

    final updatedModels = [...provider.models];
    updatedModels[index] = updatedModel;

    final nextProviders = [
      for (final p in state.providers)
        if (p.id == providerId) p.copyWith(models: updatedModels) else p,
    ];

    final isSameActive = state.activeModel != null &&
        ((oldModel.uid.isNotEmpty && state.activeModel!.uid == oldModel.uid) ||
            (state.activeModel!.providerId == oldModel.providerId &&
                state.activeModel!.id == oldModel.id));

    ModelInfo? nextActive = state.activeModel;
    var shouldClearActive = false;
    if (isSameActive) {
      if (updatedModel.enabled && updatedModel.id.trim().isNotEmpty) {
        nextActive = updatedModel;
      } else {
        nextActive = _firstEnabledModelIn(nextProviders);
        shouldClearActive = nextActive == null;
      }
    } else if (state.activeModel == null &&
        provider.enabled &&
        updatedModel.enabled &&
        updatedModel.id.trim().isNotEmpty) {
      nextActive = updatedModel;
    }

    state = state.copyWith(
      providers: nextProviders,
      activeModel: nextActive,
      clearActiveModel: shouldClearActive,
    );
    if (isSameActive || state.activeModel != null) {
      _db?.setKv('active_model_spec', state.activeModel?.piModelSpec ?? '');
    }
    _persistProvidersMeta();
  }

  void removeProviderModelAt(String providerId, int index) {
    final provider =
        state.providers.where((p) => p.id == providerId).firstOrNull;
    if (provider == null || index < 0 || index >= provider.models.length) {
      return;
    }

    final removed = provider.models[index];
    final updatedModels = [...provider.models]..removeAt(index);
    final nextProviders = [
      for (final p in state.providers)
        if (p.id == providerId) p.copyWith(models: updatedModels) else p,
    ];

    final wasActive = state.activeModel != null &&
        ((removed.uid.isNotEmpty && state.activeModel!.uid == removed.uid) ||
            (state.activeModel!.providerId == removed.providerId &&
                state.activeModel!.id == removed.id));
    final fallback = wasActive ? _firstEnabledModelIn(nextProviders) : null;

    state = state.copyWith(
      providers: nextProviders,
      activeModel: wasActive ? fallback : null,
      clearActiveModel: wasActive && fallback == null,
    );
    if (wasActive) {
      _db?.setKv('active_model_spec', fallback?.piModelSpec ?? '');
    }
    _persistProvidersMeta();
  }

  void clearProviderModels(String providerId) {
    final provider =
        state.providers.where((p) => p.id == providerId).firstOrNull;
    if (provider == null || provider.models.isEmpty) return;

    final nextProviders = [
      for (final p in state.providers)
        if (p.id == providerId) p.copyWith(models: const []) else p,
    ];

    final wasActive = state.activeModel?.providerId == providerId;
    final fallback = wasActive ? _firstEnabledModelIn(nextProviders) : null;

    state = state.copyWith(
      providers: nextProviders,
      activeModel: wasActive ? fallback : null,
      clearActiveModel: wasActive && fallback == null,
    );
    if (wasActive) {
      _db?.setKv('active_model_spec', fallback?.piModelSpec ?? '');
    }
    _persistProvidersMeta();
  }

  ModelInfo? _firstEnabledModelIn(List<ProviderConfig> list) {
    for (final p in list) {
      if (!p.enabled) continue;
      for (final m in p.models) {
        if (m.enabled && m.id.trim().isNotEmpty) return m;
      }
    }
    return null;
  }

  void toggleModelEnabled(String providerId, String modelId) {
    final provider =
        state.providers.where((p) => p.id == providerId).firstOrNull;
    if (provider == null) return;
    final index = provider.models.indexWhere((m) => m.id == modelId);
    if (index < 0) return;
    updateProviderModelAt(
      providerId,
      index,
      enabled: !provider.models[index].enabled,
    );
  }

  void toggleMcpServer(String id) {
    final nextServers = [
      for (final s in state.mcpServers)
        if (s.id == id) s.copyWith(enabled: !s.enabled) else s,
    ];
    state = state.copyWith(mcpServers: nextServers);
    final enabledIds = [
      for (final s in nextServers)
        if (s.enabled) s.id,
    ];
    unawaited(() async {
      await _db?.setKv('mcp_servers_enabled', jsonEncode(enabledIds));
      await ref
          .read(settingsWindowServiceProvider)
          .broadcastSync(topic: 'mcp');
    }());
  }

  void toggleAutoApproveTools() {
    state = state.copyWith(autoApproveTools: !state.autoApproveTools);
  }

  void setAutoGenerateTitle(bool enabled) {
    state = state.copyWith(autoGenerateTitle: enabled);
    unawaited(() async {
      await _db?.setKv('auto_generate_title', enabled ? 'true' : 'false');
      await ref
          .read(settingsWindowServiceProvider)
          .broadcastSync(topic: 'general');
    }());
  }

  void setTitleModelKey(String? modelKey) {
    final normalized =
        (modelKey != null && modelKey.trim().isNotEmpty) ? modelKey.trim() : null;
    state = state.copyWith(
      titleModelKey: normalized,
      clearTitleModelKey: normalized == null,
    );
    unawaited(() async {
      await _db?.setKv('title_model_key', normalized ?? '');
      await ref
          .read(settingsWindowServiceProvider)
          .broadcastSync(topic: 'general');
    }());
  }

  void setTitleGenerationTiming(TitleGenerationTiming timing) {
    state = state.copyWith(titleGenerationTiming: timing);
    unawaited(() async {
      await _db?.setKv('title_generation_timing', timing.name);
      await ref
          .read(settingsWindowServiceProvider)
          .broadcastSync(topic: 'general');
    }());
  }

  /// 切换联网搜索总开关，并持久化。
  void toggleWebSearch() => setWebSearchEnabled(!state.webSearchEnabled);

  /// 设置联网搜索总开关，并持久化及同步到其他窗口。
  void setWebSearchEnabled(bool enabled) {
    if (state.webSearchEnabled == enabled) return;
    state = state.copyWith(webSearchEnabled: enabled);
    unawaited(() async {
      await _db?.setKv('web_search_enabled', enabled ? 'true' : 'false');
      await ref
          .read(settingsWindowServiceProvider)
          .broadcastSync(topic: 'web_search');
    }());
  }

  /// 设置首选联网搜索引擎，并持久化及跨窗口同步。
  void setWebSearchProvider(WebSearchProvider provider) {
    if (state.webSearchConfig.provider == provider) return;
    state = state.copyWith(
      webSearchConfig: state.webSearchConfig.copyWith(provider: provider),
    );
    unawaited(() async {
      await _db?.setKv('web_search_provider', provider.name);
      await ref
          .read(settingsWindowServiceProvider)
          .broadcastSync(topic: 'web_search');
    }());
  }

  /// 设置指定搜索引擎的 API Key（存入系统安全密钥库，不写入明文数据库）。
  Future<void> setWebSearchApiKey(
    WebSearchProvider provider,
    String apiKey,
  ) async {
    if (!provider.requiresApiKey) return;
    final trimmed = apiKey.trim();
    final nextKeys = Map<WebSearchProvider, String>.from(
      state.webSearchConfig.apiKeys,
    );
    if (trimmed.isEmpty) {
      nextKeys.remove(provider);
    } else {
      nextKeys[provider] = trimmed;
    }
    state = state.copyWith(
      webSearchConfig: state.webSearchConfig.copyWith(apiKeys: nextKeys),
    );
    final keyStore = ref.read(secureKeyStoreProvider);
    await keyStore.writeApiKey(provider.keyStoreId, trimmed);
    await ref
        .read(settingsWindowServiceProvider)
        .broadcastSync(topic: 'web_search');
  }

  /// 设置自建 SearXNG 实例地址，并持久化及跨窗口同步。
  void setWebSearchSearxngBaseUrl(String baseUrl) {
    final normalized = baseUrl.trim();
    if (state.webSearchConfig.searxngBaseUrl == normalized) return;
    state = state.copyWith(
      webSearchConfig:
          state.webSearchConfig.copyWith(searxngBaseUrl: normalized),
    );
    unawaited(() async {
      await _db?.setKv('web_search_searxng_url', normalized);
      await ref
          .read(settingsWindowServiceProvider)
          .broadcastSync(topic: 'web_search');
    }());
  }

  static bool shouldTriggerTitleGeneration({
    required bool autoGenerateTitle,
    required TitleGenerationTiming timing,
    required int existingUserMessageCount,
  }) {
    if (!autoGenerateTitle) return false;
    return switch (timing) {
      TitleGenerationTiming.firstMessage => existingUserMessageCount == 0,
      TitleGenerationTiming.everyMessage => true,
    };
  }

  (ProviderConfig, ModelInfo)? _resolveTitleTarget() {
    final key = state.titleModelKey;
    if (key != null && key.contains('::')) {
      final sep = key.indexOf('::');
      final providerId = key.substring(0, sep);
      final modelId = key.substring(sep + 2);
      for (final p in state.providers) {
        if (p.id == providerId) {
          for (final m in p.models) {
            if (m.id == modelId && m.enabled) {
              return (p, m);
            }
          }
        }
      }
    }

    final activeModel = state.activeModel;
    if (activeModel != null) {
      for (final p in state.providers) {
        if (p.id == activeModel.providerId) {
          return (p, activeModel);
        }
      }
    }
    return null;
  }

  Future<void> _generateThreadTitleInBackground({
    required String threadId,
    required List<ChatMessage> contextMessages,
    required String latestUserText,
  }) async {
    try {
      final target = _resolveTitleTarget();
      if (target == null) return;
      final (provider, model) = target;
      if (!TitleGenerationService.canInvokeProvider(provider)) return;

      final generated = await ref
          .read(titleGenerationServiceProvider)
          .generateTitle(
            provider: provider,
            model: model,
            recentMessages: contextMessages,
            latestUserText: latestUserText,
          );
      if (generated == null || generated.isEmpty) return;

      ConversationThread? updatedTarget;
      final nextThreads = [
        for (final t in state.threads)
          if (t.id == threadId)
            (updatedTarget = t.copyWith(title: generated))
          else
            t,
      ];
      if (updatedTarget == null) return;

      state = state.copyWith(threads: nextThreads);
      _db?.upsertThread(updatedTarget);
    } catch (_) {
      // Non-blocking background title generation never surfaces errors to chat.
    }
  }

  void respondApproval({required bool approved, bool alwaysAllow = false}) {
    final req = state.pendingApproval;
    if (req == null) return;
    ref.read(piRuntimeServiceProvider).respondUiRequest(
          req.id,
          confirmed: approved,
        );
    state = state.copyWith(
      clearPendingApproval: true,
      autoApproveTools: alwaysAllow ? true : state.autoApproveTools,
    );
  }

  void addAttachments(List<ChatAttachment> items) {
    if (items.isEmpty) return;
    final existingPaths = state.pendingAttachments.map((e) => e.path).toSet();
    final merged = [
      ...state.pendingAttachments,
      for (final item in items)
        if (!existingPaths.contains(item.path)) item,
    ];
    state = state.copyWith(pendingAttachments: merged);
  }

  void removeAttachment(String path) {
    state = state.copyWith(
      pendingAttachments:
          state.pendingAttachments.where((e) => e.path != path).toList(),
    );
  }

  Future<void> sendMessage(String rawText) async {
    final text = rawText.trim();
    final attachments = state.pendingAttachments;
    if ((text.isEmpty && attachments.isEmpty) || state.isGenerating) return;

    final displayContent = attachments.isEmpty
        ? text
        : '${attachments.map((a) => '📎 `${a.name}`').join('  ')}${text.isEmpty ? '' : '\n\n$text'}';
    final piPrompt = attachments.isEmpty
        ? text
        : '${attachments.map((a) => '@${a.path}').join(' ')} $text'.trim();

    if (attachments.isNotEmpty) {
      state = state.copyWith(pendingAttachments: const []);
    }

    final now = DateTime.now();
    final userMsg = ChatMessage(
      id: 'u_${now.microsecondsSinceEpoch}',
      role: MessageRole.user,
      content: displayContent,
      createdAt: now,
    );
    final assistantMsg = ChatMessage(
      id: 'a_${now.microsecondsSinceEpoch + 1}',
      role: MessageRole.assistant,
      content: '',
      createdAt: now,
      isStreaming: true,
      modelName: state.activeModel?.name ?? 'Assistant',
    );

    final active = state.activeThread;
    final existingUserCount =
        active.messages.where((m) => m.role == MessageRole.user).length;
    final titleSource = text.isNotEmpty ? text : attachments.first.name;
    final nextTitle = active.messages.isEmpty
        ? (titleSource.length > 22
            ? '${titleSource.substring(0, 22)}…'
            : titleSource)
        : active.title;

    final updatedThread = active.copyWith(
      title: nextTitle,
      updatedAt: now,
      messages: [...active.messages, userMsg, assistantMsg],
    );
    _replaceActiveThread(updatedThread);
    _db?.upsertThread(updatedThread);
    _db?.upsertMessage(updatedThread.id, userMsg);

    if (shouldTriggerTitleGeneration(
      autoGenerateTitle: state.autoGenerateTitle,
      timing: state.titleGenerationTiming,
      existingUserMessageCount: existingUserCount,
    )) {
      unawaited(
        _generateThreadTitleInBackground(
          threadId: updatedThread.id,
          contextMessages: [...active.messages, userMsg],
          latestUserText: titleSource,
        ),
      );
    }

    if (state.activeModel == null) {
      _updateTargetAssistantMessage(
        threadId: updatedThread.id,
        messageId: assistantMsg.id,
        updater: (m) => m.copyWith(
          isStreaming: false,
          errorMessage: '尚未选择可用模型，请先在「设置 → 模型」中配置 API Key 并刷新或添加模型。',
        ),
        persist: true,
      );
      return;
    }

    final genId = _beginGeneration(updatedThread.id, assistantMsg.id);
    final ok = await ensurePiRunning(priorMessages: active.messages);
    // 若在引擎启动期间用户主动中止或开启了新一轮生成，则不再下发 prompt
    if (!ref.mounted || _activeGenerationId != genId) return;
    if (!ok) {
      _finishGeneration();
      _updateTargetAssistantMessage(
        threadId: updatedThread.id,
        messageId: assistantMsg.id,
        updater: (m) => m.copyWith(
          isStreaming: false,
          errorMessage: state.piError ??
              'Pi RPC 引擎尚未就绪。请先在设置页配置 API Key，或运行 scripts/fetch_pi_binary.sh 内置 pi 二进制。',
        ),
        persist: true,
      );
      return;
    }

    try {
      ref.read(piRuntimeServiceProvider).sendPrompt(piPrompt);
    } catch (e) {
      _finishGeneration();
      _updateTargetAssistantMessage(
        threadId: updatedThread.id,
        messageId: assistantMsg.id,
        updater: (m) => m.copyWith(
          isStreaming: false,
          errorMessage: '发送指令到 Pi 引擎失败：$e',
        ),
        persist: true,
      );
    }
  }

  Future<void> regenerateFromMessage(String messageId) async {
    if (state.isGenerating) return;

    final active = state.activeThread;
    final idx = active.messages.indexWhere((m) => m.id == messageId);
    if (idx < 0) return;

    int userIndex = idx;
    if (active.messages[idx].role == MessageRole.assistant) {
      userIndex = -1;
      for (var i = idx - 1; i >= 0; i--) {
        if (active.messages[i].role == MessageRole.user) {
          userIndex = i;
          break;
        }
      }
    }
    if (userIndex < 0) return;

    final userMsg = active.messages[userIndex];
    final now = DateTime.now();
    final assistantMsg = ChatMessage(
      id: 'a_${now.microsecondsSinceEpoch}',
      role: MessageRole.assistant,
      content: '',
      createdAt: now,
      isStreaming: true,
      modelName: state.activeModel?.name ?? 'Assistant',
    );

    final keptMessages = active.messages.sublist(0, userIndex + 1);
    final updatedThread = active.copyWith(
      updatedAt: now,
      messages: [...keptMessages, assistantMsg],
    );
    _replaceActiveThread(updatedThread);
    await _db?.upsertThreadWithMessages(updatedThread);

    if (state.activeModel == null) {
      _updateTargetAssistantMessage(
        threadId: updatedThread.id,
        messageId: assistantMsg.id,
        updater: (m) => m.copyWith(
          isStreaming: false,
          errorMessage: '尚未选择可用模型，请先在「设置 → 模型」中配置 API Key 并刷新或添加模型。',
        ),
        persist: true,
      );
      return;
    }

    final genId = _beginGeneration(updatedThread.id, assistantMsg.id);
    final ok = await ensurePiRunning(
      forceRestart: true,
      priorMessages: keptMessages.sublist(0, userIndex),
    );
    // 若在引擎重启期间用户主动中止或开启了新一轮生成，则不再下发 prompt
    if (!ref.mounted || _activeGenerationId != genId) return;
    if (!ok) {
      _finishGeneration();
      _updateTargetAssistantMessage(
        threadId: updatedThread.id,
        messageId: assistantMsg.id,
        updater: (m) => m.copyWith(
          isStreaming: false,
          errorMessage: state.piError ??
              'Pi RPC 引擎尚未就绪。请先在设置页配置 API Key，或运行 scripts/fetch_pi_binary.sh 内置 pi 二进制。',
        ),
        persist: true,
      );
      return;
    }

    try {
      ref.read(piRuntimeServiceProvider).sendPrompt(userMsg.content);
    } catch (e) {
      _finishGeneration();
      _updateTargetAssistantMessage(
        threadId: updatedThread.id,
        messageId: assistantMsg.id,
        updater: (m) => m.copyWith(
          isStreaming: false,
          errorMessage: '重新生成失败：$e',
        ),
        persist: true,
      );
    }
  }

  /// 启动新一轮流式生成追踪，返回本次生成的唯一代际编号。
  int _beginGeneration(String threadId, String messageId) {
    _flushTimer?.cancel();
    _flushTimer = null;
    _pendingTextDelta.clear();
    _pendingThinkingDelta.clear();
    final genId = ++_generationSeq;
    _activeGenerationId = genId;
    _activeGenerationThreadId = threadId;
    _activeGenerationMessageId = messageId;
    _ignoreEventsUntilAgentEnd = false;
    return genId;
  }

  /// 结束当前流式生成追踪。
  void _finishGeneration() {
    _activeGenerationId = null;
    _activeGenerationThreadId = null;
    _activeGenerationMessageId = null;
  }

  /// 主动中止当前正在进行的大模型回复，并收口所有关联状态（增量缓冲、审批卡片、运行中工具）。
  void abortGeneration() {
    _flushDeltasNow();

    String? targetThreadId = _activeGenerationThreadId;
    String? targetMessageId = _activeGenerationMessageId;
    if (targetThreadId == null || targetMessageId == null) {
      final active = state.activeThread;
      if (active.messages.isNotEmpty &&
          active.messages.last.role == MessageRole.assistant &&
          active.messages.last.isStreaming) {
        targetThreadId = active.id;
        targetMessageId = active.messages.last.id;
      }
    }

    final approval = state.pendingApproval;
    if (targetThreadId == null && approval == null) return;

    _finishGeneration();
    _ignoreEventsUntilAgentEnd = true;

    final pi = ref.read(piRuntimeServiceProvider);
    if (approval != null) {
      if (pi.status == PiRuntimeStatus.ready) {
        pi.respondUiRequest(approval.id, cancelled: true);
      }
      state = state.copyWith(clearPendingApproval: true);
    }

    if (pi.status == PiRuntimeStatus.ready) {
      pi.abort();
    }

    if (targetThreadId != null && targetMessageId != null) {
      _updateTargetAssistantMessage(
        threadId: targetThreadId,
        messageId: targetMessageId,
        updater: (m) => m.copyWith(
          isStreaming: false,
          isAborted: true,
          toolCalls: [
            for (final tc in m.toolCalls)
              if (tc.status == ToolExecutionStatus.running)
                tc.copyWith(
                  status: ToolExecutionStatus.failed,
                  output: (tc.output == null || tc.output!.isEmpty)
                      ? '已中止'
                      : tc.output,
                )
              else
                tc,
          ],
        ),
        persist: true,
      );
    }
  }

  void _handlePiEvent(PiRpcEvent event) {
    // 主动中止后忽略本轮残余事件与 abort 报错，直到收到 agent_end 或开始新一轮生成
    if (_activeGenerationId == null) {
      if (event is PiAgentEndEvent) {
        _ignoreEventsUntilAgentEnd = false;
      }
      if (_ignoreEventsUntilAgentEnd) {
        return;
      }
      if (!state.isGenerating) {
        return;
      }
    }

    switch (event) {
      case PiTextDeltaEvent(:final delta):
        _pendingTextDelta.write(delta);
        _scheduleFlush();
      case PiThinkingDeltaEvent(:final delta):
        _pendingThinkingDelta.write(delta);
        _scheduleFlush();
      case PiToolStartEvent(:final toolCallId, :final toolName, :final args):
        _flushDeltasNow();
        final summary = _formatToolSummary(toolName, args);
        _updateLastAssistantMessage(
          (m) => m.copyWith(
            toolCalls: [
              ...m.toolCalls,
              ToolCallItem(
                id: toolCallId,
                name: toolName,
                summary: summary,
                status: ToolExecutionStatus.running,
              ),
            ],
          ),
        );
      case PiToolEndEvent(:final toolCallId, :final isError, :final resultText):
        _flushDeltasNow();
        _updateLastAssistantMessage(
          (m) => m.copyWith(
            toolCalls: [
              for (final tc in m.toolCalls)
                if (tc.id == toolCallId)
                  tc.copyWith(
                    status: isError
                        ? ToolExecutionStatus.failed
                        : ToolExecutionStatus.completed,
                    output: resultText,
                  )
                else
                  tc,
            ],
          ),
          persist: true,
        );
      case PiUiRequestEvent(:final id, :final title, :final message):
        if (state.autoApproveTools) {
          ref
              .read(piRuntimeServiceProvider)
              .respondUiRequest(id, confirmed: true);
        } else {
          state = state.copyWith(
            pendingApproval: PendingApprovalRequest(
              id: id,
              title: title,
              message: message,
            ),
          );
        }
      case PiTurnEndEvent():
        // 单轮 turn_end 可能是工具调用后的中间轮次，仅刷出当前缓冲，等待 agent_end 再结束流式状态
        _flushDeltasNow();
      case PiAgentEndEvent():
        _flushDeltasNow();
        _updateLastAssistantMessage(
          (m) => m.copyWith(
            isStreaming: false,
            artifact: m.artifact ?? _extractArtifactFromMarkdown(m.content),
          ),
          persist: true,
        );
        _finishGeneration();
      case PiErrorEvent(:final message):
        _flushDeltasNow();
        _updateLastAssistantMessage(
          (m) => m.copyWith(
            isStreaming: false,
            errorMessage: message,
          ),
          persist: true,
        );
        _finishGeneration();
      case PiRpcResponseEvent(:final success, :final error):
        if (!success && error != null) {
          _flushDeltasNow();
          _updateLastAssistantMessage(
            (m) => m.copyWith(
              isStreaming: false,
              errorMessage: 'Pi RPC 错误：$error',
            ),
            persist: true,
          );
          _finishGeneration();
        }
      case PiRawEvent():
        break;
    }
  }

  void _scheduleFlush() {
    _flushTimer ??= Timer(const Duration(milliseconds: 24), _flushDeltasNow);
  }

  void _flushDeltasNow() {
    _flushTimer?.cancel();
    _flushTimer = null;
    if (_pendingTextDelta.isEmpty && _pendingThinkingDelta.isEmpty) return;

    final textChunk = _pendingTextDelta.toString();
    final thinkingChunk = _pendingThinkingDelta.toString();
    _pendingTextDelta.clear();
    _pendingThinkingDelta.clear();

    _updateLastAssistantMessage(
      (m) => m.copyWith(
        content: textChunk.isEmpty ? m.content : '${m.content}$textChunk',
        thinking:
            thinkingChunk.isEmpty ? m.thinking : '${m.thinking}$thinkingChunk',
      ),
    );
  }

  void _replaceActiveThread(ConversationThread updated) {
    state = state.copyWith(
      threads: [
        for (final t in state.threads)
          if (t.id == updated.id) updated else t,
      ],
    );
  }

  void _updateLastAssistantMessage(
    ChatMessage Function(ChatMessage) updater, {
    bool persist = false,
  }) {
    final targetThreadId = _activeGenerationThreadId;
    final targetMessageId = _activeGenerationMessageId;
    if (targetThreadId != null && targetMessageId != null) {
      _updateTargetAssistantMessage(
        threadId: targetThreadId,
        messageId: targetMessageId,
        updater: updater,
        persist: persist,
      );
      return;
    }

    final active = state.activeThread;
    if (active.messages.isEmpty) return;
    final last = active.messages.last;
    if (last.role != MessageRole.assistant) return;
    _updateTargetAssistantMessage(
      threadId: active.id,
      messageId: last.id,
      updater: updater,
      persist: persist,
    );
  }

  /// 按会话 ID 与消息 ID 精确定位并更新目标助手消息，避免多会话切换时流式内容串写。
  void _updateTargetAssistantMessage({
    required String threadId,
    required String messageId,
    required ChatMessage Function(ChatMessage) updater,
    bool persist = false,
  }) {
    final threadIndex = state.threads.indexWhere((t) => t.id == threadId);
    if (threadIndex < 0) return;
    final targetThread = state.threads[threadIndex];
    final msgIndex = targetThread.messages.indexWhere((m) => m.id == messageId);
    if (msgIndex < 0) return;
    final targetMsg = targetThread.messages[msgIndex];
    if (targetMsg.role != MessageRole.assistant) return;

    final nextMsg = updater(targetMsg);
    final updatedList = [...targetThread.messages];
    updatedList[msgIndex] = nextMsg;
    final updatedThread = targetThread.copyWith(
      messages: updatedList,
      updatedAt: DateTime.now(),
    );
    _replaceActiveThread(updatedThread);

    if (persist) {
      _db?.upsertThread(updatedThread);
      _db?.upsertMessage(updatedThread.id, nextMsg);
    }
  }

  static ArtifactItem? _extractArtifactFromMarkdown(String content) {
    final regex = RegExp(
      r'```(html|svg|mermaid)\s*\n([\s\S]*?)```',
      caseSensitive: false,
    );
    final match = regex.firstMatch(content);
    if (match == null) return null;
    final lang = (match.group(1) ?? 'html').toLowerCase();
    final code = (match.group(2) ?? '').trim();
    if (code.isEmpty) return null;
    final label = switch (lang) {
      'svg' => 'SVG 图形预览',
      'mermaid' => 'Mermaid 图表预览',
      _ => 'HTML 交互页面预览',
    };
    return ArtifactItem(
      id: 'art_${DateTime.now().millisecondsSinceEpoch}',
      title: label,
      language: lang,
      subtitle: 'Interactive Artifact · ${lang.toUpperCase()} 实时渲染',
      code: code,
    );
  }

  static String _formatToolSummary(String toolName, Map<String, dynamic> args) {
    if (toolName == 'web_search' && args['query'] != null) {
      return '联网搜索 · ${args['query']}';
    }
    if (toolName == 'web_fetch' && args['url'] != null) {
      return '抓取网页 · ${args['url']}';
    }
    if (toolName == 'bash' && args['command'] != null) {
      return 'bash · ${args['command']}';
    }
    if ((toolName == 'read' || toolName == 'write' || toolName == 'edit') &&
        args['path'] != null) {
      return '$toolName · ${args['path']}';
    }
    return toolName;
  }

  /// 首次启动不预置任何供应商，由用户按需选择协议格式添加。
  static List<ProviderConfig> _seedProviders() => const [];

  /// 仅用于迁移旧版本已实际配置过 API Key 或模型的历史内置供应商模板。
  static const List<ProviderConfig> _legacyBuiltinTemplates = [
    ProviderConfig(
      id: 'anthropic',
      name: 'Anthropic',
      description: 'Anthropic接口',
      badgeText: 'A',
      baseUrl: 'https://api.anthropic.com/v1',
      apiKeyEnvVar: 'ANTHROPIC_API_KEY',
      apiFormat: ProviderApiFormat.anthropic,
      isCustom: true,
      models: [],
    ),
    ProviderConfig(
      id: 'openai',
      name: 'OpenAI',
      description: 'OpenAI 兼容接口',
      badgeText: 'O',
      baseUrl: 'https://api.openai.com/v1',
      apiKeyEnvVar: 'OPENAI_API_KEY',
      apiFormat: ProviderApiFormat.openaiCompatible,
      isCustom: true,
      models: [],
    ),
    ProviderConfig(
      id: 'google',
      name: 'Google Gemini',
      description: 'Google Gemini接口',
      badgeText: 'G',
      baseUrl: 'https://generativelanguage.googleapis.com/v1beta',
      apiKeyEnvVar: 'GEMINI_API_KEY',
      apiFormat: ProviderApiFormat.googleGemini,
      isCustom: true,
      models: [],
    ),
    ProviderConfig(
      id: 'ollama',
      name: 'Ollama (本地)',
      description: 'OpenAI 兼容接口',
      badgeText: 'L',
      baseUrl: 'http://127.0.0.1:11434/v1',
      apiKeyEnvVar: 'OLLAMA_API_KEY',
      apiFormat: ProviderApiFormat.openaiCompatible,
      isLocal: true,
      isCustom: true,
      models: [],
    ),
  ];

  static List<McpServerConfig> _seedMcpServers() => const [];
}
