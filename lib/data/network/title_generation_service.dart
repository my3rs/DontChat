import 'package:dio/dio.dart';

import '../../models/chat_models.dart';

/// Generates concise conversation titles asynchronously via OpenAI-compatible,
/// Anthropic, or Google Gemini HTTP APIs.
class TitleGenerationService {
  TitleGenerationService({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 8),
                receiveTimeout: const Duration(seconds: 18),
                validateStatus: (status) => status != null && status < 500,
              ),
            );

  final Dio _dio;

  static const String _systemPrompt =
      '你是一个对话标题生成助手。请根据用户的对话内容，提炼一个简洁、准确的对话标题。'
      '要求：使用与对话相同的语言；中文不超过14个字，英文不超过6个词；'
      '仅输出纯标题文本，不要包含引号、书名号、前缀（如「标题：」）或结尾句号。';

  static bool isLocalBaseUrl(String baseUrl) {
    final uri = Uri.tryParse(baseUrl.trim());
    final host = uri?.host.toLowerCase() ?? '';
    return host == 'localhost' ||
        host == '127.0.0.1' ||
        host == '::1' ||
        host == '0.0.0.0';
  }

  static bool canInvokeProvider(ProviderConfig provider) {
    return provider.apiKey.trim().isNotEmpty ||
        provider.isLocal ||
        isLocalBaseUrl(provider.baseUrl);
  }

  static String buildUserPrompt({
    required List<ChatMessage> recentMessages,
    required String latestUserText,
  }) {
    final relevant = recentMessages
        .where((m) => m.content.trim().isNotEmpty)
        .toList();
    final slice = relevant.length > 6
        ? relevant.sublist(relevant.length - 6)
        : relevant;

    if (slice.isEmpty) {
      return '请为以下用户输入生成一个简短标题：\n${_clip(latestUserText, 400)}';
    }

    final buffer = StringBuffer('请根据以下对话内容生成一个简短标题：\n');
    for (final msg in slice) {
      final roleLabel = msg.role == MessageRole.user ? '用户' : '助手';
      buffer.writeln('$roleLabel：${_clip(msg.content, 280)}');
    }
    return buffer.toString().trim();
  }

  /// Generates a sanitized title, or returns `null` on failure/empty output.
  Future<String?> generateTitle({
    required ProviderConfig provider,
    required ModelInfo model,
    required List<ChatMessage> recentMessages,
    required String latestUserText,
  }) async {
    if (!canInvokeProvider(provider)) return null;
    final base = _trimSlash(provider.baseUrl.trim());
    if (base.isEmpty) return null;

    final userPrompt = buildUserPrompt(
      recentMessages: recentMessages,
      latestUserText: latestUserText,
    );

    try {
      // 按供应商配置的协议格式分发标题生成请求
      final raw = await switch (provider.apiFormat) {
        ProviderApiFormat.anthropic =>
          _callAnthropic(base, provider, model.id, userPrompt),
        ProviderApiFormat.googleGemini =>
          _callGemini(base, provider, model.id, userPrompt),
        ProviderApiFormat.openaiCompatible =>
          _callOpenAiCompatible(base, provider, model.id, userPrompt),
      };
      if (raw == null) return null;
      return sanitizeTitle(raw);
    } catch (_) {
      return null;
    }
  }

  Future<String?> _callAnthropic(
    String base,
    ProviderConfig provider,
    String modelId,
    String userPrompt,
  ) async {
    final res = await _dio.post<dynamic>(
      '$base/messages',
      options: Options(
        headers: {
          if (provider.apiKey.trim().isNotEmpty)
            'x-api-key': provider.apiKey.trim(),
          'anthropic-version': '2023-06-01',
          'content-type': 'application/json',
        },
      ),
      data: {
        'model': modelId,
        'max_tokens': 64,
        'system': _systemPrompt,
        'messages': [
          {'role': 'user', 'content': userPrompt},
        ],
      },
    );
    final code = res.statusCode ?? 0;
    if (code < 200 || code >= 300) return null;

    final data = res.data;
    if (data is Map<String, dynamic>) {
      final content = data['content'];
      if (content is List) {
        for (final item in content.whereType<Map<String, dynamic>>()) {
          if (item['type'] == 'text' && item['text'] is String) {
            return item['text'] as String;
          }
        }
      }
    }
    return null;
  }

  Future<String?> _callGemini(
    String base,
    ProviderConfig provider,
    String modelId,
    String userPrompt,
  ) async {
    final res = await _dio.post<dynamic>(
      '$base/models/$modelId:generateContent',
      queryParameters: {
        if (provider.apiKey.trim().isNotEmpty) 'key': provider.apiKey.trim(),
      },
      options: Options(
        headers: const {'content-type': 'application/json'},
      ),
      data: {
        'systemInstruction': {
          'parts': [
            {'text': _systemPrompt},
          ],
        },
        'contents': [
          {
            'role': 'user',
            'parts': [
              {'text': userPrompt},
            ],
          },
        ],
        'generationConfig': {
          'maxOutputTokens': 64,
          'temperature': 0.3,
        },
      },
    );
    final code = res.statusCode ?? 0;
    if (code < 200 || code >= 300) return null;

    final data = res.data;
    if (data is Map<String, dynamic>) {
      final candidates = data['candidates'];
      if (candidates is List && candidates.isNotEmpty) {
        final first = candidates.first;
        if (first is Map<String, dynamic>) {
          final content = first['content'];
          if (content is Map<String, dynamic>) {
            final parts = content['parts'];
            if (parts is List) {
              for (final part in parts.whereType<Map<String, dynamic>>()) {
                if (part['text'] is String) {
                  return part['text'] as String;
                }
              }
            }
          }
        }
      }
    }
    return null;
  }

  Future<String?> _callOpenAiCompatible(
    String base,
    ProviderConfig provider,
    String modelId,
    String userPrompt,
  ) async {
    final res = await _dio.post<dynamic>(
      '$base/chat/completions',
      options: Options(
        headers: {
          if (provider.apiKey.trim().isNotEmpty)
            'Authorization': 'Bearer ${provider.apiKey.trim()}',
          'content-type': 'application/json',
        },
      ),
      data: {
        'model': modelId,
        'max_tokens': 64,
        'temperature': 0.3,
        'messages': [
          {'role': 'system', 'content': _systemPrompt},
          {'role': 'user', 'content': userPrompt},
        ],
      },
    );
    final code = res.statusCode ?? 0;
    if (code < 200 || code >= 300) return null;

    final data = res.data;
    if (data is Map<String, dynamic>) {
      final choices = data['choices'];
      if (choices is List && choices.isNotEmpty) {
        final first = choices.first;
        if (first is Map<String, dynamic>) {
          final message = first['message'];
          if (message is Map<String, dynamic>) {
            final content = message['content'];
            if (content is String) return content;
            if (content is List) {
              final buffer = StringBuffer();
              for (final part in content.whereType<Map<String, dynamic>>()) {
                if (part['text'] is String) {
                  buffer.write(part['text'] as String);
                }
              }
              return buffer.toString();
            }
          }
        }
      }
    }
    return null;
  }

  /// Cleans raw LLM title output:
  /// - Removes `<think>...</think>` blocks (and unclosed `<think>...` tails)
  /// - Picks the first non-empty line
  /// - Strips common prefixes (`标题：`, `Title:`, markdown headings/bullets)
  /// - Strips surrounding quotes/brackets and trailing punctuation
  /// - Truncates to [maxLength] characters; returns `null` if empty
  static String? sanitizeTitle(String raw, {int maxLength = 28}) {
    var text = raw;

    // 1. Remove closed and unclosed <think> blocks
    text = text.replaceAll(
      RegExp(r'<think\b[^>]*>[\s\S]*?</think>', caseSensitive: false),
      '',
    );
    text = text.replaceAll(
      RegExp(r'<think\b[^>]*>[\s\S]*$', caseSensitive: false),
      '',
    );

    // 2. Strip fenced code block markers if any
    text = text.replaceAll(RegExp(r'```[a-zA-Z0-9_-]*'), '').replaceAll('```', '');

    // 3. Pick first non-empty line
    String? line;
    for (final candidate in text.split(RegExp(r'\r?\n'))) {
      final trimmed = candidate.trim();
      if (trimmed.isNotEmpty) {
        line = trimmed;
        break;
      }
    }
    if (line == null) return null;

    var cleaned = line;

    // 4–6. Iteratively strip prefixes, quotes/brackets, and trailing punctuation
    // until stable (handles nested cases like `标题：《xxx》。` or `"Title: xxx!"`).
    final prefixRe = RegExp(
      r'^(?:#+\s*|[-*•]\s*|(?:对话)?(?:标题|主题|title)\s*[:：]\s*)',
      caseSensitive: false,
    );
    final trailingPunctRe = RegExp(r'[。.!！?？;；:：]+$');
    const quoteChars = {
      '"',
      "'",
      '`',
      '“',
      '”',
      '‘',
      '’',
      '《',
      '》',
      '「',
      '」',
      '『',
      '』',
      '【',
      '】',
    };

    String prev;
    do {
      prev = cleaned;
      while (prefixRe.hasMatch(cleaned)) {
        cleaned = cleaned.replaceFirst(prefixRe, '').trim();
      }
      while (cleaned.isNotEmpty && quoteChars.contains(cleaned[0])) {
        cleaned = cleaned.substring(1).trim();
      }
      while (cleaned.isNotEmpty &&
          quoteChars.contains(cleaned[cleaned.length - 1])) {
        cleaned = cleaned.substring(0, cleaned.length - 1).trim();
      }
      cleaned = cleaned.replaceAll(trailingPunctRe, '').trim();
    } while (cleaned != prev && cleaned.isNotEmpty);

    // 7. Collapse internal whitespace
    cleaned = cleaned.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (cleaned.isEmpty) return null;

    if (cleaned.length > maxLength) {
      cleaned = cleaned.substring(0, maxLength).trimRight();
    }
    return cleaned.isEmpty ? null : cleaned;
  }

  static String _clip(String text, int maxChars) {
    final normalized = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (normalized.length <= maxChars) return normalized;
    return '${normalized.substring(0, maxChars)}…';
  }

  static String _trimSlash(String url) =>
      url.endsWith('/') ? url.substring(0, url.length - 1) : url;
}
