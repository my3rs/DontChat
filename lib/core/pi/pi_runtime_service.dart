import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../models/chat_models.dart';
import '../workspace/default_workspace.dart';
import 'pi_rpc_event.dart';
import 'web_search_extension_source.dart';

enum PiRuntimeStatus { stopped, starting, ready, error }

/// Manages the bundled `pi` sidecar binary in `--mode rpc` (JSONL over stdio).
///
/// Resolution order for the executable:
/// 1. Bundled inside macOS `.app/Contents/Resources/bin/pi` (production release)
/// 2. Local project dev bundle `assets/bin/macos/pi`
/// 3. System-installed `/opt/homebrew/bin/pi` or `PATH` fallback (dev convenience)
class PiRuntimeService {
  Process? _process;
  PiRuntimeStatus _status = PiRuntimeStatus.stopped;
  String? _resolvedBinaryPath;
  String? _lastError;
  int _requestCounter = 0;

  final _eventsController = StreamController<PiRpcEvent>.broadcast();
  final _statusController = StreamController<PiRuntimeStatus>.broadcast();

  Stream<PiRpcEvent> get events => _eventsController.stream;
  Stream<PiRuntimeStatus> get statusStream => _statusController.stream;
  PiRuntimeStatus get status => _status;
  String? get resolvedBinaryPath => _resolvedBinaryPath;
  String? get lastError => _lastError;

  Future<String?> resolvePiBinary() async {
    final candidates = <String>[];

    if (Platform.isMacOS) {
      // 1. Inside DontChat.app/Contents/Resources/bin/pi
      final macosDir = File(Platform.resolvedExecutable).parent.path;
      candidates.add(p.normalize(p.join(macosDir, '..', 'Resources', 'bin', 'pi')));
      // 2. Local dev sidecar path
      candidates.add(p.join(Directory.current.path, 'assets', 'bin', 'macos', 'pi'));
      // 3. Homebrew / system fallback
      candidates.add('/opt/homebrew/bin/pi');
      candidates.add('/usr/local/bin/pi');
    } else if (Platform.isWindows) {
      final exeDir = File(Platform.resolvedExecutable).parent.path;
      candidates.add(p.join(exeDir, 'bin', 'pi.exe'));
    } else if (Platform.isLinux) {
      final exeDir = File(Platform.resolvedExecutable).parent.path;
      candidates.add(p.join(exeDir, 'bin', 'pi'));
    }

    for (final path in candidates) {
      if (await File(path).exists()) {
        _resolvedBinaryPath = path;
        return path;
      }
    }

    // Last resort: check PATH via `which pi`
    try {
      final which = await Process.run(Platform.isWindows ? 'where' : 'which', ['pi']);
      if (which.exitCode == 0) {
        final found = which.stdout.toString().trim().split('\n').first.trim();
        if (found.isNotEmpty) {
          _resolvedBinaryPath = found;
          return found;
        }
      }
    } catch (_) {}

    return null;
  }

  /// 构造 `pi --mode rpc` 启动参数（抽离为纯函数便于单元测试覆盖 4 种模式组合）。
  static List<String> buildStartArgs({
    required String agentDirPath,
    required String sessionDirPath,
    required bool enableTools,
    required bool enableWebSearch,
    String? webSearchExtensionPath,
    String? modelSpec,
    String? thinkingLevel,
    String? appendSystemPrompt,
  }) {
    final useWebSearch = enableWebSearch &&
        webSearchExtensionPath != null &&
        webSearchExtensionPath.isNotEmpty;

    return <String>[
      '--mode',
      'rpc',
      '--agent-dir',
      agentDirPath,
      '--session-dir',
      sessionDirPath,
      if (!enableTools && !useWebSearch) ...[
        '--no-tools',
        '--system-prompt',
        'You are Praxis, a helpful, concise AI assistant. Answer the user directly without assuming access to any local workspace or project files.',
      ],
      if (!enableTools && useWebSearch) ...[
        '--no-builtin-tools',
        '-e',
        webSearchExtensionPath,
        '--system-prompt',
        'You are Praxis, a helpful, concise AI assistant. You do not have access to any local workspace or project files, but you can use the web_search and web_fetch tools when up-to-date online information is needed. Cite source URLs when answering with web search results.',
      ],
      if (enableTools && useWebSearch) ...[
        '-e',
        webSearchExtensionPath,
      ],
      if (appendSystemPrompt != null &&
          appendSystemPrompt.trim().isNotEmpty) ...[
        '--append-system-prompt',
        appendSystemPrompt.trim(),
      ],
      if (modelSpec != null && modelSpec.isNotEmpty) ...['--model', modelSpec],
      if (thinkingLevel != null && thinkingLevel.isNotEmpty) ...[
        '--thinking',
        thinkingLevel,
      ],
    ];
  }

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
    await stop();
    _setStatus(PiRuntimeStatus.starting);
    _lastError = null;

    final binary = await resolvePiBinary();
    if (binary == null) {
      _lastError = '未找到内置或系统 pi 可执行文件，请运行 scripts/fetch_pi_binary.sh 下载打包。';
      _setStatus(PiRuntimeStatus.error);
      return false;
    }

    try {
      final supportDir = await getApplicationSupportDirectory();
      final agentDir = Directory(p.join(supportDir.path, 'pi-agent'));
      final sessionDir = Directory(p.join(supportDir.path, 'pi-sessions'));
      final emptyWorkspaceDir = Directory(
        p.join(supportDir.path, 'empty-workspace'),
      );
      await agentDir.create(recursive: true);
      await sessionDir.create(recursive: true);
      await emptyWorkspaceDir.create(recursive: true);

      // Sync DontChat's configured providers & models into Pi's isolated models.json.
      // API keys are referenced by env var name so secrets never hit disk in plaintext.
      final providerEnv = <String, String>{};
      final providersJson = <String, dynamic>{};
      for (final provider in providers) {
        if (!provider.enabled || provider.models.isEmpty) continue;
        final safeId =
            provider.id.replaceAll(RegExp(r'[^a-zA-Z0-9_]'), '_').toUpperCase();
        final envVarName = 'DONTCHAT_KEY_$safeId';
        final keyVal = provider.apiKey.trim();
        // Pi requires a non-empty apiKey value for custom providers (even local Ollama).
        providerEnv[envVarName] = keyVal.isNotEmpty ? keyVal : 'no-key-required';

        final apiProtocol = switch (provider.id) {
          'anthropic' => 'anthropic-messages',
          'google' => 'google-generative-ai',
          _ => 'openai-completions',
        };

        final validModels = [
          for (final m in provider.models)
            if (m.enabled && m.id.trim().isNotEmpty)
              {
                'id': m.id.trim(),
                'name': m.displayName,
                'reasoning': m.supportsThinking,
                'input': m.supportsVision ? ['text', 'image'] : ['text'],
                'contextWindow': m.contextWindow,
                'maxTokens': m.maxTokens,
              },
        ];
        if (validModels.isEmpty) continue;

        providersJson[provider.id] = {
          'baseUrl': provider.baseUrl.trim(),
          'api': apiProtocol,
          'apiKey': envVarName,
          'models': validModels,
        };
      }

      final modelsFile = File(p.join(agentDir.path, 'models.json'));
      await modelsFile.writeAsString(
        const JsonEncoder.withIndent('  ').convert({'providers': providersJson}),
      );

      // 按需释放内置零依赖联网搜索扩展脚本（升级 App 时自动覆盖更新）
      String? webSearchExtensionPath;
      if (enableWebSearch) {
        final extensionsDir = Directory(p.join(agentDir.path, 'extensions'));
        await extensionsDir.create(recursive: true);
        final extFile = File(
          p.join(extensionsDir.path, 'dontchat_web_search.js'),
        );
        await extFile.writeAsString(kDontChatWebSearchExtensionSource);
        webSearchExtensionPath = extFile.path;
      }

      final args = buildStartArgs(
        agentDirPath: agentDir.path,
        sessionDirPath: sessionDir.path,
        enableTools: enableTools,
        enableWebSearch: enableWebSearch,
        webSearchExtensionPath: webSearchExtensionPath,
        modelSpec: modelSpec,
        thinkingLevel: thinkingLevel,
        appendSystemPrompt: appendSystemPrompt,
      );

      final env = <String, String>{
        ...Platform.environment,
        'PI_CODING_AGENT_DIR': agentDir.path,
        'PI_CODING_AGENT_SESSION_DIR': sessionDir.path,
        ...providerEnv,
        ...?extraEnvironment,
      };

      // 切回仅对话时使用应用内隔离空目录；开启本地工具但未指定自定义工作区时，
      // 自动使用默认工作区（~/Documents/Praxis默认项目）。
      final String cwd;
      if (!enableTools) {
        cwd = emptyWorkspaceDir.path;
      } else if (workingDirectory != null &&
          workingDirectory.isNotEmpty &&
          Directory(workingDirectory).existsSync()) {
        cwd = workingDirectory;
      } else {
        String fallbackDir = emptyWorkspaceDir.path;
        try {
          fallbackDir = (await ensureDefaultWorkspaceDirectory()).path;
        } catch (e) {
          debugPrint('创建默认工作区目录失败，回退到隔离空目录: $e');
        }
        cwd = fallbackDir;
      }

      final recentStderr = <String>[];

      _process = await Process.start(
        binary,
        args,
        workingDirectory: cwd,
        environment: env,
      );

      _process!.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(_handleStdoutLine);

      _process!.stderr
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen((line) {
        debugPrint('[pi stderr] $line');
        if (line.trim().isNotEmpty) {
          recentStderr.add(line.trim());
          if (recentStderr.length > 5) recentStderr.removeAt(0);
        }
      });

      _process!.exitCode.then((code) {
        if (_status != PiRuntimeStatus.stopped) {
          final detail = recentStderr.isNotEmpty
              ? recentStderr.join('\n')
              : 'pi 进程意外退出 (code: $code)';
          _lastError = detail;
          _setStatus(PiRuntimeStatus.error);
          if (!_eventsController.isClosed) {
            _eventsController.add(PiErrorEvent(detail));
          }
        }
      });

      _setStatus(PiRuntimeStatus.ready);
      return true;
    } catch (e) {
      _lastError = '启动 pi RPC 失败: $e';
      _setStatus(PiRuntimeStatus.error);
      return false;
    }
  }

  void _handleStdoutLine(String line) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) return;
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is Map<String, dynamic>) {
        _eventsController.add(PiRpcEvent.fromJson(decoded));
      }
    } catch (e) {
      debugPrint('[pi stdout non-json] $trimmed');
    }
  }

  String _nextId() => 'dc_${++_requestCounter}';

  void sendPrompt(String message) {
    _sendCommand({'type': 'prompt', 'message': message});
  }

  void steer(String message) {
    _sendCommand({'type': 'steer', 'message': message});
  }

  void abort() {
    _sendCommand({'type': 'abort'});
  }

  void setModel(String provider, String modelId) {
    _sendCommand({
      'type': 'set_model',
      'provider': provider,
      'modelId': modelId,
    });
  }

  void setThinkingLevel(String level) {
    _sendCommand({
      'type': 'set_thinking_level',
      'level': level,
    });
  }

  /// Responds to a `pi --mode rpc` `extension_ui_request` (e.g. tool confirm).
  void respondUiRequest(
    String requestId, {
    bool? confirmed,
    String? value,
    bool cancelled = false,
  }) {
    final proc = _process;
    if (proc == null || _status != PiRuntimeStatus.ready) return;
    final payload = <String, dynamic>{
      'type': 'extension_ui_response',
      'id': requestId,
    };
    if (cancelled) {
      payload['cancelled'] = true;
    } else if (confirmed != null) {
      payload['confirmed'] = confirmed;
    } else if (value != null) {
      payload['value'] = value;
    }
    proc.stdin.writeln(jsonEncode(payload));
  }

  void _sendCommand(Map<String, dynamic> payload) {
    final proc = _process;
    if (proc == null || _status != PiRuntimeStatus.ready) {
      throw StateError('Pi RPC sidecar is not running.');
    }
    final command = <String, dynamic>{'id': _nextId(), ...payload};
    proc.stdin.writeln(jsonEncode(command));
  }

  Future<void> stop() async {
    final proc = _process;
    _process = null;
    _setStatus(PiRuntimeStatus.stopped);
    if (proc != null) {
      // 先关闭 stdin 通知 RPC 进程 EOF，再发 SIGTERM 请求优雅退出
      try {
        await proc.stdin.close().timeout(const Duration(milliseconds: 300));
      } catch (_) {}
      proc.kill(ProcessSignal.sigterm);
      try {
        await proc.exitCode.timeout(const Duration(seconds: 2));
      } catch (_) {
        proc.kill(ProcessSignal.sigkill);
      }
    }
  }

  void _setStatus(PiRuntimeStatus next) {
    _status = next;
    if (!_statusController.isClosed) {
      _statusController.add(next);
    }
  }

  Future<void> dispose() async {
    await stop();
    await _eventsController.close();
    await _statusController.close();
  }
}
