import 'package:dio/dio.dart';

import '../../models/chat_models.dart';

class ProviderProbeResult {
  const ProviderProbeResult({
    required this.ok,
    required this.latencyMs,
    required this.message,
  });

  final bool ok;
  final int latencyMs;
  final String message;
}

/// Probes LLM provider connectivity and fetches remote model catalogs via `dio`.
class ProviderProbeService {
  ProviderProbeService({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 8),
                receiveTimeout: const Duration(seconds: 12),
                validateStatus: (status) => status != null && status < 500,
              ),
            );

  final Dio _dio;

  Future<ProviderProbeResult> pingProvider(ProviderConfig provider) async {
    final base = _trimSlash(provider.baseUrl);
    final sw = Stopwatch()..start();

    try {
      final Response<dynamic> res;
      if (provider.id == 'anthropic') {
        res = await _dio.get<dynamic>(
          '$base/models',
          options: Options(
            headers: {
              if (provider.apiKey.isNotEmpty) 'x-api-key': provider.apiKey,
              'anthropic-version': '2023-06-01',
            },
          ),
        );
      } else if (provider.id == 'google') {
        res = await _dio.get<dynamic>(
          '$base/models',
          queryParameters: {
            if (provider.apiKey.isNotEmpty) 'key': provider.apiKey,
          },
        );
      } else {
        res = await _dio.get<dynamic>(
          '$base/models',
          options: Options(
            headers: {
              if (provider.apiKey.isNotEmpty)
                'Authorization': 'Bearer ${provider.apiKey}',
            },
          ),
        );
      }

      sw.stop();
      final code = res.statusCode ?? 0;
      if (code >= 200 && code < 300) {
        return ProviderProbeResult(
          ok: true,
          latencyMs: sw.elapsedMilliseconds,
          message: '连接成功 (${sw.elapsedMilliseconds}ms)',
        );
      }
      if (code == 401 || code == 403) {
        return ProviderProbeResult(
          ok: false,
          latencyMs: sw.elapsedMilliseconds,
          message: '鉴权失败 (HTTP $code)，请检查 API Key',
        );
      }
      return ProviderProbeResult(
        ok: false,
        latencyMs: sw.elapsedMilliseconds,
        message: '接口返回 HTTP $code',
      );
    } on DioException catch (e) {
      sw.stop();
      return ProviderProbeResult(
        ok: false,
        latencyMs: sw.elapsedMilliseconds,
        message: e.message ?? '无法连接到 $base',
      );
    }
  }

  Future<List<ModelInfo>> fetchModels(ProviderConfig provider) async {
    final base = _trimSlash(provider.baseUrl);
    final Response<dynamic> res;

    if (provider.id == 'anthropic') {
      res = await _dio.get<dynamic>(
        '$base/models',
        options: Options(
          headers: {
            if (provider.apiKey.isNotEmpty) 'x-api-key': provider.apiKey,
            'anthropic-version': '2023-06-01',
          },
        ),
      );
    } else if (provider.id == 'google') {
      res = await _dio.get<dynamic>(
        '$base/models',
        queryParameters: {
          if (provider.apiKey.isNotEmpty) 'key': provider.apiKey,
        },
      );
    } else {
      res = await _dio.get<dynamic>(
        '$base/models',
        options: Options(
          headers: {
            if (provider.apiKey.isNotEmpty)
              'Authorization': 'Bearer ${provider.apiKey}',
          },
        ),
      );
    }

    if ((res.statusCode ?? 0) < 200 || (res.statusCode ?? 0) >= 300) {
      throw Exception('HTTP ${res.statusCode}');
    }

    final data = res.data;
    final items = <ModelInfo>[];
    final seenIds = <String>{};
    if (data is Map<String, dynamic>) {
      final list = (data['data'] ?? data['models']) as List?;
      if (list != null) {
        for (final entry in list.whereType<Map<String, dynamic>>()) {
          final rawId = (entry['id'] ?? entry['name'] ?? '').toString().trim();
          if (rawId.isEmpty) continue;
          final cleanId =
              rawId.startsWith('models/') ? rawId.substring(7).trim() : rawId;
          if (cleanId.isEmpty || !seenIds.add(cleanId)) continue;
          final displayName = (entry['display_name'] ??
                  entry['displayName'] ??
                  cleanId)
              .toString()
              .trim();
          items.add(
            ModelInfo(
              id: cleanId,
              name: displayName.isNotEmpty ? displayName : cleanId,
              providerId: provider.id,
              providerName: provider.name,
              isLocal: provider.isLocal,
              supportsThinking: cleanId.contains('thinking') ||
                  cleanId.contains('reasoner') ||
                  cleanId.contains('r1') ||
                  cleanId.contains('sonnet') ||
                  cleanId.contains('opus') ||
                  cleanId.contains('o3') ||
                  cleanId.contains('2.5'),
              enabled: true,
            ),
          );
        }
      }
    }

    // 返回全部去重后的远端模型，由用户在弹窗中按需筛选加入
    return items;
  }

  static String _trimSlash(String url) =>
      url.endsWith('/') ? url.substring(0, url.length - 1) : url;
}
