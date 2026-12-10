/// Typed events emitted by `pi --mode rpc` over stdout JSONL.
sealed class PiRpcEvent {
  const PiRpcEvent();

  factory PiRpcEvent.fromJson(Map<String, dynamic> json) {
    final type = json['type'] as String? ?? '';

    if (type == 'response') {
      return PiRpcResponseEvent(
        id: json['id'] as String?,
        command: json['command'] as String? ?? '',
        success: json['success'] as bool? ?? false,
        error: json['error'] as String?,
        data: json['data'],
      );
    }

    if (type == 'message_update') {
      final delta = json['assistantMessageEvent'] as Map<String, dynamic>? ??
          json['delta'] as Map<String, dynamic>? ??
          json;
      final subType = delta['type'] as String? ?? '';
      if (subType == 'thinking_delta') {
        return PiThinkingDeltaEvent(delta['delta'] as String? ?? '');
      }
      if (subType == 'text_delta') {
        return PiTextDeltaEvent(delta['delta'] as String? ?? '');
      }
      if (subType == 'error') {
        return PiErrorEvent(delta['error']?.toString() ?? 'Unknown model error');
      }
    }

    if (type == 'tool_execution_start') {
      return PiToolStartEvent(
        toolCallId: json['toolCallId'] as String? ??
            DateTime.now().microsecondsSinceEpoch.toString(),
        toolName: json['toolName'] as String? ?? 'tool',
        args: json['args'] is Map<String, dynamic>
            ? json['args'] as Map<String, dynamic>
            : const {},
      );
    }

    if (type == 'tool_execution_end') {
      return PiToolEndEvent(
        toolCallId: json['toolCallId'] as String? ?? '',
        toolName: json['toolName'] as String? ?? 'tool',
        isError: json['isError'] as bool? ?? false,
        resultText: _extractResultText(json['result']),
      );
    }

    if (type == 'extension_ui_request') {
      return PiUiRequestEvent(
        id: json['id'] as String? ?? '',
        method: json['method'] as String? ?? 'confirm',
        title: json['title'] as String? ?? '操作权限确认',
        message: json['message'] as String? ?? '',
      );
    }

    if (type == 'agent_end') {
      return const PiAgentEndEvent();
    }

    if (type == 'turn_end') {
      return const PiTurnEndEvent();
    }

    return PiRawEvent(type: type, payload: json);
  }

  static String _extractResultText(dynamic result) {
    if (result == null) return '';
    if (result is String) return result;
    if (result is Map<String, dynamic>) {
      final content = result['content'];
      if (content is List) {
        return content
            .whereType<Map<String, dynamic>>()
            .map((e) => e['text']?.toString() ?? '')
            .where((s) => s.isNotEmpty)
            .join('\n');
      }
      return result.toString();
    }
    return result.toString();
  }
}

class PiRpcResponseEvent extends PiRpcEvent {
  const PiRpcResponseEvent({
    required this.id,
    required this.command,
    required this.success,
    this.error,
    this.data,
  });

  final String? id;
  final String command;
  final bool success;
  final String? error;
  final dynamic data;
}

class PiTextDeltaEvent extends PiRpcEvent {
  const PiTextDeltaEvent(this.delta);
  final String delta;
}

class PiThinkingDeltaEvent extends PiRpcEvent {
  const PiThinkingDeltaEvent(this.delta);
  final String delta;
}

class PiToolStartEvent extends PiRpcEvent {
  const PiToolStartEvent({
    required this.toolCallId,
    required this.toolName,
    required this.args,
  });

  final String toolCallId;
  final String toolName;
  final Map<String, dynamic> args;
}

class PiToolEndEvent extends PiRpcEvent {
  const PiToolEndEvent({
    required this.toolCallId,
    required this.toolName,
    required this.isError,
    required this.resultText,
  });

  final String toolCallId;
  final String toolName;
  final bool isError;
  final String resultText;
}

/// 整轮 Agent 响应（含全部工具调用轮次）最终结束。
class PiAgentEndEvent extends PiRpcEvent {
  const PiAgentEndEvent();
}

/// 单次 LLM 轮次结束（若本轮触发了工具调用，后续还会有新轮次，直至收到 [PiAgentEndEvent]）。
class PiTurnEndEvent extends PiRpcEvent {
  const PiTurnEndEvent();
}

class PiErrorEvent extends PiRpcEvent {
  const PiErrorEvent(this.message);
  final String message;
}

class PiUiRequestEvent extends PiRpcEvent {
  const PiUiRequestEvent({
    required this.id,
    required this.method,
    required this.title,
    required this.message,
  });

  final String id;
  final String method;
  final String title;
  final String message;
}

class PiRawEvent extends PiRpcEvent {
  const PiRawEvent({required this.type, required this.payload});
  final String type;
  final Map<String, dynamic> payload;
}
