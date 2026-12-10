import 'dart:convert';
import 'dart:io';

import '../../models/chat_models.dart';

/// 联网搜索连通性测试结果。
class WebSearchProbeResult {
  const WebSearchProbeResult({
    required this.ok,
    required this.engineLabel,
    required this.message,
    this.latencyMs,
  });

  final bool ok;
  final String engineLabel;
  final String message;
  final int? latencyMs;
}

/// 用于设置页测试当前联网搜索配置是否可用的轻量服务。
class WebSearchService {
  static const _timeout = Duration(seconds: 10);

  /// 使用当前配置执行一次轻量测试查询，验证 Key / 地址与网络连通性。
  Future<WebSearchProbeResult> testConnection(WebSearchConfig config) async {
    final engineId = config.effectiveEngineId;
    final engineLabel = config.effectiveEngineLabel;
    final sw = Stopwatch()..start();
    final client = HttpClient()..connectionTimeout = _timeout;

    try {
      final count = switch (engineId) {
        'tavily' => await _probeTavily(
            client,
            config.apiKeyFor(WebSearchProvider.tavily),
          ),
        'brave' => await _probeBrave(
            client,
            config.apiKeyFor(WebSearchProvider.brave),
          ),
        'serper' => await _probeSerper(
            client,
            config.apiKeyFor(WebSearchProvider.serper),
          ),
        'searxng' => await _probeSearxng(client, config.searxngBaseUrl.trim()),
        _ => await _probeDuckDuckGo(client),
      };
      sw.stop();
      return WebSearchProbeResult(
        ok: true,
        engineLabel: engineLabel,
        latencyMs: sw.elapsedMilliseconds,
        message: '连接成功（$engineLabel · ${sw.elapsedMilliseconds}ms · 返回 $count 条结果）',
      );
    } catch (e) {
      sw.stop();
      return WebSearchProbeResult(
        ok: false,
        engineLabel: engineLabel,
        latencyMs: sw.elapsedMilliseconds,
        message: '连接失败（$engineLabel）：$e',
      );
    } finally {
      client.close(force: true);
    }
  }

  Future<int> _probeTavily(HttpClient client, String apiKey) async {
    final req = await client
        .postUrl(Uri.parse('https://api.tavily.com/search'))
        .timeout(_timeout);
    req.headers.contentType = ContentType.json;
    req.write(
      jsonEncode({
        'api_key': apiKey,
        'query': 'Flutter',
        'max_results': 1,
      }),
    );
    final res = await req.close().timeout(_timeout);
    final body = await res.transform(utf8.decoder).join().timeout(_timeout);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw HttpException('HTTP ${res.statusCode}: ${_clip(body)}');
    }
    final decoded = jsonDecode(body);
    final list = decoded is Map<String, dynamic> ? decoded['results'] : null;
    return list is List ? list.length : 0;
  }

  Future<int> _probeBrave(HttpClient client, String apiKey) async {
    final req = await client
        .getUrl(
          Uri.parse(
            'https://api.search.brave.com/res/v1/web/search?q=Flutter&count=1',
          ),
        )
        .timeout(_timeout);
    req.headers.set('Accept', 'application/json');
    req.headers.set('X-Subscription-Token', apiKey);
    final res = await req.close().timeout(_timeout);
    final body = await res.transform(utf8.decoder).join().timeout(_timeout);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw HttpException('HTTP ${res.statusCode}: ${_clip(body)}');
    }
    final decoded = jsonDecode(body);
    final web = decoded is Map<String, dynamic> ? decoded['web'] : null;
    final list = web is Map<String, dynamic> ? web['results'] : null;
    return list is List ? list.length : 0;
  }

  Future<int> _probeSerper(HttpClient client, String apiKey) async {
    final req = await client
        .postUrl(Uri.parse('https://google.serper.dev/search'))
        .timeout(_timeout);
    req.headers.contentType = ContentType.json;
    req.headers.set('X-API-KEY', apiKey);
    req.write(jsonEncode({'q': 'Flutter', 'num': 1}));
    final res = await req.close().timeout(_timeout);
    final body = await res.transform(utf8.decoder).join().timeout(_timeout);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw HttpException('HTTP ${res.statusCode}: ${_clip(body)}');
    }
    final decoded = jsonDecode(body);
    final list = decoded is Map<String, dynamic> ? decoded['organic'] : null;
    return list is List ? list.length : 0;
  }

  Future<int> _probeSearxng(HttpClient client, String baseUrl) async {
    final normalized = baseUrl.replaceAll(RegExp(r'/+$'), '');
    final uri = Uri.parse('$normalized/search?q=Flutter&format=json');
    final req = await client.getUrl(uri).timeout(_timeout);
    req.headers.set('Accept', 'application/json');
    final res = await req.close().timeout(_timeout);
    final body = await res.transform(utf8.decoder).join().timeout(_timeout);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw HttpException('HTTP ${res.statusCode}: ${_clip(body)}');
    }
    final decoded = jsonDecode(body);
    final list = decoded is Map<String, dynamic> ? decoded['results'] : null;
    return list is List ? list.length : 0;
  }

  Future<int> _probeDuckDuckGo(HttpClient client) async {
    final uri = Uri.parse('https://html.duckduckgo.com/html/?q=Flutter');
    final req = await client.getUrl(uri).timeout(_timeout);
    req.headers.set(
      'User-Agent',
      'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36',
    );
    final res = await req.close().timeout(_timeout);
    final body = await res.transform(utf8.decoder).join().timeout(_timeout);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw HttpException('HTTP ${res.statusCode}');
    }
    final matches = RegExp(r'class="[^"]*result__a[^"]*"').allMatches(body);
    return matches.length;
  }

  String _clip(String text) {
    final trimmed = text.trim();
    return trimmed.length <= 140 ? trimmed : '${trimmed.substring(0, 140)}…';
  }
}
