enum MessageRole { user, assistant }

enum ToolExecutionStatus { running, completed, failed }

enum ThinkingLevel {
  off,
  low,
  medium,
  high,
  max;

  bool get isEnabled => this != ThinkingLevel.off;

  /// Wire value expected by `pi --thinking <level>` and RPC `set_thinking_level`.
  String get piValue => name;

  int get levelBars => switch (this) {
        ThinkingLevel.off => 0,
        ThinkingLevel.low => 1,
        ThinkingLevel.medium => 2,
        ThinkingLevel.high => 3,
        ThinkingLevel.max => 4,
      };

  String get label => switch (this) {
        ThinkingLevel.off => '关闭',
        ThinkingLevel.low => '低',
        ThinkingLevel.medium => '中',
        ThinkingLevel.high => '高',
        ThinkingLevel.max => '最大',
      };

  String get shortLabel => switch (this) {
        ThinkingLevel.off => '关',
        ThinkingLevel.low => '低',
        ThinkingLevel.medium => '中',
        ThinkingLevel.high => '高',
        ThinkingLevel.max => '最大',
      };

  String get description => switch (this) {
        ThinkingLevel.off => '直接回复，不启用推理过程',
        ThinkingLevel.low => '轻量思考，响应更快',
        ThinkingLevel.medium => '均衡思考，适合大多数问题',
        ThinkingLevel.high => '深度推理，适合复杂分析与编程',
        ThinkingLevel.max => '极致思考预算，全力攻克难题',
      };

  static ThinkingLevel fromName(
    String? value, {
    ThinkingLevel fallback = ThinkingLevel.medium,
  }) {
    if (value == null || value.isEmpty) return fallback;
    return ThinkingLevel.values.firstWhere(
      (e) => e.name == value,
      orElse: () => fallback,
    );
  }
}

class ModelInfo {
  const ModelInfo({
    required this.id,
    required this.name,
    required this.providerId,
    required this.providerName,
    this.uid = '',
    this.isLocal = false,
    this.supportsThinking = false,
    this.supportsVision = true,
    this.contextWindow = 128000,
    this.maxTokens = 16384,
    this.enabled = true,
  });

  final String id;
  final String name;
  final String providerId;
  final String providerName;
  final String uid;
  final bool isLocal;
  final bool supportsThinking;
  final bool supportsVision;
  final int contextWindow;
  final int maxTokens;
  final bool enabled;

  /// Human-readable label shown in selectors (falls back to [id] when nickname is blank).
  String get displayName => name.trim().isNotEmpty ? name.trim() : id.trim();

  /// Pi CLI `--model` format: `<provider>/<model-id>`
  String get piModelSpec => '$providerId/${id.trim()}';

  ModelInfo copyWith({
    String? id,
    String? name,
    String? uid,
    bool? isLocal,
    bool? supportsThinking,
    bool? supportsVision,
    int? contextWindow,
    int? maxTokens,
    bool? enabled,
  }) =>
      ModelInfo(
        id: id ?? this.id,
        name: name ?? this.name,
        providerId: providerId,
        providerName: providerName,
        uid: uid ?? this.uid,
        isLocal: isLocal ?? this.isLocal,
        supportsThinking: supportsThinking ?? this.supportsThinking,
        supportsVision: supportsVision ?? this.supportsVision,
        contextWindow: contextWindow ?? this.contextWindow,
        maxTokens: maxTokens ?? this.maxTokens,
        enabled: enabled ?? this.enabled,
      );
}

/// 供应商接口协议格式。
enum ProviderApiFormat {
  openaiCompatible,
  anthropic,
  googleGemini;

  /// Pi `models.json` 所需的 `api` 协议标识。
  String get piApiProtocol => switch (this) {
        ProviderApiFormat.openaiCompatible => 'openai-completions',
        ProviderApiFormat.anthropic => 'anthropic-messages',
        ProviderApiFormat.googleGemini => 'google-generative-ai',
      };

  /// 界面展示名称。
  String get label => switch (this) {
        ProviderApiFormat.openaiCompatible => 'OpenAI 兼容',
        ProviderApiFormat.anthropic => 'Anthropic',
        ProviderApiFormat.googleGemini => 'Google Gemini',
      };

  /// 添加菜单中的副标题说明。
  String get menuSubtitle => switch (this) {
        ProviderApiFormat.openaiCompatible => '支持 OpenAI、DeepSeek、Ollama 等',
        ProviderApiFormat.anthropic => 'Claude Messages 原生格式',
        ProviderApiFormat.googleGemini => 'Gemini 官方及原生代理格式',
      };

  /// 自动预填的官方默认 Base URL。
  String get defaultBaseUrl => switch (this) {
        ProviderApiFormat.openaiCompatible => 'https://api.openai.com/v1',
        ProviderApiFormat.anthropic => 'https://api.anthropic.com/v1',
        ProviderApiFormat.googleGemini =>
          'https://generativelanguage.googleapis.com/v1beta',
      };

  /// 默认关联的环境变量名称。
  String get defaultApiKeyEnvVar => switch (this) {
        ProviderApiFormat.openaiCompatible => 'OPENAI_API_KEY',
        ProviderApiFormat.anthropic => 'ANTHROPIC_API_KEY',
        ProviderApiFormat.googleGemini => 'GEMINI_API_KEY',
      };

  /// 供应商名称输入框占位提示。
  String get nameHint => switch (this) {
        ProviderApiFormat.openaiCompatible => '例如：OpenAI / DeepSeek / Ollama',
        ProviderApiFormat.anthropic => '例如：Anthropic / Claude',
        ProviderApiFormat.googleGemini => '例如：Google Gemini',
      };

  /// API Key 输入框占位提示。
  String get apiKeyHint => switch (this) {
        ProviderApiFormat.openaiCompatible => 'sk-...',
        ProviderApiFormat.anthropic => 'sk-ant-...',
        ProviderApiFormat.googleGemini => 'AIza...',
      };

  /// 默认模型 ID 输入框占位提示。
  String get defaultModelHint => switch (this) {
        ProviderApiFormat.openaiCompatible => '可选，留空可在添加后拉取模型列表',
        ProviderApiFormat.anthropic => '可选，留空可在添加后拉取模型列表',
        ProviderApiFormat.googleGemini => '可选，留空可在添加后拉取模型列表',
      };

  /// 默认供应商描述文案。
  String get defaultDescription => '$label接口';

  /// 从持久化字符串或历史内置供应商 ID 解析协议格式。
  static ProviderApiFormat fromName(
    String? value, {
    String? legacyProviderId,
    ProviderApiFormat fallback = ProviderApiFormat.openaiCompatible,
  }) {
    if (value != null && value.isNotEmpty) {
      for (final item in ProviderApiFormat.values) {
        if (item.name == value || item.piApiProtocol == value) {
          return item;
        }
      }
    }
    return switch (legacyProviderId) {
      'anthropic' => ProviderApiFormat.anthropic,
      'google' => ProviderApiFormat.googleGemini,
      _ => fallback,
    };
  }
}

class ProviderConfig {
  const ProviderConfig({
    required this.id,
    required this.name,
    required this.description,
    required this.badgeText,
    required this.baseUrl,
    required this.apiKeyEnvVar,
    this.apiFormat = ProviderApiFormat.openaiCompatible,
    this.apiKey = '',
    this.enabled = true,
    this.isLocal = false,
    this.isCustom = false,
    this.latencyMs,
    required this.models,
  });

  final String id;
  final String name;
  final String description;
  final String badgeText;
  final String baseUrl;
  final String apiKeyEnvVar;
  final ProviderApiFormat apiFormat;
  final String apiKey;
  final bool enabled;
  final bool isLocal;
  final bool isCustom;
  final int? latencyMs;
  final List<ModelInfo> models;

  ProviderConfig copyWith({
    String? name,
    String? description,
    String? badgeText,
    String? baseUrl,
    String? apiKeyEnvVar,
    ProviderApiFormat? apiFormat,
    String? apiKey,
    bool? enabled,
    int? latencyMs,
    List<ModelInfo>? models,
  }) {
    return ProviderConfig(
      id: id,
      name: name ?? this.name,
      description: description ?? this.description,
      badgeText: badgeText ?? this.badgeText,
      baseUrl: baseUrl ?? this.baseUrl,
      apiKeyEnvVar: apiKeyEnvVar ?? this.apiKeyEnvVar,
      apiFormat: apiFormat ?? this.apiFormat,
      apiKey: apiKey ?? this.apiKey,
      enabled: enabled ?? this.enabled,
      isLocal: isLocal,
      isCustom: isCustom,
      latencyMs: latencyMs ?? this.latencyMs,
      models: models ?? this.models,
    );
  }
}

class ToolCallItem {
  const ToolCallItem({
    required this.id,
    required this.name,
    required this.summary,
    this.output,
    this.status = ToolExecutionStatus.running,
  });

  final String id;
  final String name;
  final String summary;
  final String? output;
  final ToolExecutionStatus status;

  ToolCallItem copyWith({
    String? summary,
    String? output,
    ToolExecutionStatus? status,
  }) {
    return ToolCallItem(
      id: id,
      name: name,
      summary: summary ?? this.summary,
      output: output ?? this.output,
      status: status ?? this.status,
    );
  }
}

class ArtifactItem {
  const ArtifactItem({
    required this.id,
    required this.title,
    required this.language,
    required this.code,
    this.subtitle,
  });

  final String id;
  final String title;
  final String language;
  final String code;
  final String? subtitle;
}

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.role,
    required this.content,
    required this.createdAt,
    this.thinking = '',
    this.isStreaming = false,
    this.isAborted = false,
    this.toolCalls = const [],
    this.artifact,
    this.modelName,
    this.errorMessage,
  });

  final String id;
  final MessageRole role;
  final String content;
  final DateTime createdAt;
  final String thinking;
  final bool isStreaming;
  final bool isAborted;
  final List<ToolCallItem> toolCalls;
  final ArtifactItem? artifact;
  final String? modelName;
  final String? errorMessage;

  ChatMessage copyWith({
    String? id,
    String? content,
    String? thinking,
    bool? isStreaming,
    bool? isAborted,
    List<ToolCallItem>? toolCalls,
    ArtifactItem? artifact,
    String? modelName,
    String? errorMessage,
    bool clearErrorMessage = false,
  }) {
    return ChatMessage(
      id: id ?? this.id,
      role: role,
      content: content ?? this.content,
      createdAt: createdAt,
      thinking: thinking ?? this.thinking,
      isStreaming: isStreaming ?? this.isStreaming,
      isAborted: isAborted ?? this.isAborted,
      toolCalls: toolCalls ?? this.toolCalls,
      artifact: artifact ?? this.artifact,
      modelName: modelName ?? this.modelName,
      errorMessage:
          clearErrorMessage ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class ConversationThread {
  const ConversationThread({
    required this.id,
    required this.title,
    required this.updatedAt,
    required this.messages,
    this.favorited = false,
    this.agentEnabled = true,
    this.workingDirectory,
    this.modelSpec,
    this.parentThreadId,
    this.parentThreadTitle,
    this.branchSourceMessageId,
    this.branchMessageCount,
  });

  final String id;
  final String title;
  final DateTime updatedAt;
  final List<ChatMessage> messages;
  final bool favorited;
  final bool agentEnabled;
  final String? workingDirectory;
  final String? modelSpec;
  final String? parentThreadId;
  final String? parentThreadTitle;
  final String? branchSourceMessageId;
  final int? branchMessageCount;

  bool get isBranch => parentThreadId != null && parentThreadId!.isNotEmpty;

  String get preview {
    if (messages.isEmpty) return '空对话 · 输入消息开始';
    final last = messages.last;
    final text = last.content.replaceAll('\n', ' ').trim();
    if (text.isNotEmpty) return text;
    if (last.isAborted) return '已停止生成';
    return '正在思考...';
  }

  ConversationThread copyWith({
    String? title,
    DateTime? updatedAt,
    List<ChatMessage>? messages,
    bool? favorited,
    bool? agentEnabled,
    String? workingDirectory,
    bool clearWorkingDirectory = false,
    String? modelSpec,
    String? parentThreadId,
    String? parentThreadTitle,
    String? branchSourceMessageId,
    int? branchMessageCount,
  }) {
    return ConversationThread(
      id: id,
      title: title ?? this.title,
      updatedAt: updatedAt ?? this.updatedAt,
      messages: messages ?? this.messages,
      favorited: favorited ?? this.favorited,
      agentEnabled: agentEnabled ?? this.agentEnabled,
      workingDirectory: clearWorkingDirectory
          ? null
          : (workingDirectory ?? this.workingDirectory),
      modelSpec: modelSpec ?? this.modelSpec,
      parentThreadId: parentThreadId ?? this.parentThreadId,
      parentThreadTitle: parentThreadTitle ?? this.parentThreadTitle,
      branchSourceMessageId:
          branchSourceMessageId ?? this.branchSourceMessageId,
      branchMessageCount: branchMessageCount ?? this.branchMessageCount,
    );
  }
}

class McpServerConfig {
  const McpServerConfig({
    required this.id,
    required this.name,
    required this.command,
    required this.description,
    this.enabled = true,
  });

  final String id;
  final String name;
  final String command;
  final String description;
  final bool enabled;

  McpServerConfig copyWith({bool? enabled}) => McpServerConfig(
        id: id,
        name: name,
        command: command,
        description: description,
        enabled: enabled ?? this.enabled,
      );
}

class PendingApprovalRequest {
  const PendingApprovalRequest({
    required this.id,
    required this.title,
    required this.message,
  });

  final String id;
  final String title;
  final String message;
}

class ChatAttachment {
  const ChatAttachment({
    required this.path,
    required this.name,
    required this.sizeBytes,
    this.isImage = false,
  });

  final String path;
  final String name;
  final int sizeBytes;
  final bool isImage;

  String get formattedSize {
    if (sizeBytes < 1024) return '${sizeBytes}B';
    if (sizeBytes < 1024 * 1024) {
      return '${(sizeBytes / 1024).toStringAsFixed(1)}KB';
    }
    return '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)}MB';
  }
}

/// 支持的联网搜索引擎类型。
enum WebSearchProvider {
  auto,
  tavily,
  brave,
  serper,
  searxng;

  String get label => switch (this) {
        WebSearchProvider.auto => '自动（免 Key 开箱即用）',
        WebSearchProvider.tavily => 'Tavily',
        WebSearchProvider.brave => 'Brave Search',
        WebSearchProvider.serper => 'Serper (Google)',
        WebSearchProvider.searxng => 'SearXNG（自建）',
      };

  String get shortLabel => switch (this) {
        WebSearchProvider.auto => '自动',
        WebSearchProvider.tavily => 'Tavily',
        WebSearchProvider.brave => 'Brave',
        WebSearchProvider.serper => 'Serper',
        WebSearchProvider.searxng => 'SearXNG',
      };

  String get description => switch (this) {
        WebSearchProvider.auto =>
          '优先使用已配置的搜索引擎 Key；未配置时自动使用内置免 Key 检索（DuckDuckGo）',
        WebSearchProvider.tavily => '专为 AI 优化的搜索引擎，返回干净摘要，需配置 Tavily API Key',
        WebSearchProvider.brave => '隐私友好的独立搜索索引，需配置 Brave Search API Key',
        WebSearchProvider.serper => '高速 Google 搜索结果接口，需配置 Serper API Key',
        WebSearchProvider.searxng => '连接你自建的 SearXNG 实例（需开启 JSON 输出格式）',
      };

  bool get requiresApiKey =>
      this == WebSearchProvider.tavily ||
      this == WebSearchProvider.brave ||
      this == WebSearchProvider.serper;

  bool get requiresBaseUrl => this == WebSearchProvider.searxng;

  String get keyStoreId => 'web_search_$name';

  String get apiKeyHint => switch (this) {
        WebSearchProvider.tavily => 'tvly-...',
        WebSearchProvider.brave => 'BSA...',
        WebSearchProvider.serper => '输入 Serper API Key',
        WebSearchProvider.auto || WebSearchProvider.searxng => '',
      };

  static WebSearchProvider fromName(
    String? value, {
    WebSearchProvider fallback = WebSearchProvider.auto,
  }) {
    if (value == null || value.isEmpty) return fallback;
    return WebSearchProvider.values.firstWhere(
      (e) => e.name == value,
      orElse: () => fallback,
    );
  }
}

/// 联网搜索配置（包含当前所选引擎、各引擎独立 API Key 及自建 SearXNG 地址）。
class WebSearchConfig {
  const WebSearchConfig({
    this.provider = WebSearchProvider.auto,
    this.apiKeys = const {},
    this.searxngBaseUrl = '',
  });

  final WebSearchProvider provider;
  final Map<WebSearchProvider, String> apiKeys;
  final String searxngBaseUrl;

  /// 获取指定引擎已配置的 API Key（自动去首尾空白）。
  String apiKeyFor(WebSearchProvider target) => (apiKeys[target] ?? '').trim();

  /// 判断指定引擎是否已完成可用配置。
  bool isConfigured(WebSearchProvider target) {
    if (target == WebSearchProvider.auto) return true;
    if (target == WebSearchProvider.searxng) {
      return searxngBaseUrl.trim().isNotEmpty;
    }
    return apiKeyFor(target).isNotEmpty;
  }

  /// 计算当前实际生效的搜索引擎名称（供 Pi 扩展与状态提示使用）。
  /// 未配置任何 Key 时自动回落为 `duckduckgo`（免 Key 策略）。
  String get effectiveEngineId {
    if (provider == WebSearchProvider.auto) {
      for (final candidate in const [
        WebSearchProvider.tavily,
        WebSearchProvider.brave,
        WebSearchProvider.serper,
        WebSearchProvider.searxng,
      ]) {
        if (isConfigured(candidate)) return candidate.name;
      }
      return 'duckduckgo';
    }
    if (isConfigured(provider)) {
      return provider.name;
    }
    return 'duckduckgo';
  }

  /// 当前实际生效引擎的可读展示名。
  String get effectiveEngineLabel => switch (effectiveEngineId) {
        'tavily' => 'Tavily',
        'brave' => 'Brave Search',
        'serper' => 'Serper (Google)',
        'searxng' => 'SearXNG',
        _ => '内置免 Key 检索（DuckDuckGo）',
      };

  /// 生成注入给 Pi 子进程的联网搜索环境变量（密钥仅通过进程环境传递，不落盘）。
  Map<String, String> toPiEnvironment() {
    final engine = effectiveEngineId;
    final env = <String, String>{
      'DONTCHAT_WEB_SEARCH_PROVIDER': engine,
    };
    if (engine == WebSearchProvider.tavily.name) {
      env['DONTCHAT_WEB_SEARCH_API_KEY'] = apiKeyFor(WebSearchProvider.tavily);
    } else if (engine == WebSearchProvider.brave.name) {
      env['DONTCHAT_WEB_SEARCH_API_KEY'] = apiKeyFor(WebSearchProvider.brave);
    } else if (engine == WebSearchProvider.serper.name) {
      env['DONTCHAT_WEB_SEARCH_API_KEY'] = apiKeyFor(WebSearchProvider.serper);
    } else if (engine == WebSearchProvider.searxng.name) {
      env['DONTCHAT_WEB_SEARCH_BASE_URL'] = searxngBaseUrl.trim();
    }
    return env;
  }

  int get configSignature => Object.hash(
        provider,
        apiKeyFor(WebSearchProvider.tavily),
        apiKeyFor(WebSearchProvider.brave),
        apiKeyFor(WebSearchProvider.serper),
        searxngBaseUrl.trim(),
      );

  WebSearchConfig copyWith({
    WebSearchProvider? provider,
    Map<WebSearchProvider, String>? apiKeys,
    String? searxngBaseUrl,
  }) {
    return WebSearchConfig(
      provider: provider ?? this.provider,
      apiKeys: apiKeys ?? this.apiKeys,
      searxngBaseUrl: searxngBaseUrl ?? this.searxngBaseUrl,
    );
  }
}
