/// 表示一个流式释放的文本语义块及其释放时间戳。
class StreamingTextChunk {
  const StreamingTextChunk({
    required this.id,
    required this.text,
    required this.revealedAt,
  });

  final int id;
  final String text;
  final Duration revealedAt;
}

/// 流式文本语义分块器（纯逻辑，无 Flutter 依赖，便于单元测试）。
///
/// 职责：
/// - 接收外部持续追加的完整目标文本 [targetText]；
/// - 按自然语义边界（词、短语、标点、换行）将新增文本切分为小块逐步释放，
///   避免逐字闪烁或整行硬切；
/// - 自适应积压长度：网络突发吐出大量文本时自动增大单块粒度，保持流畅且不滞后；
/// - 保护 UTF-16 代理对（如 Emoji），绝不从字符中间截断。
class StreamingChunkBuffer {
  StreamingChunkBuffer({
    String initialText = '',
    this.minChunkChars = 4,
    this.normalChunkChars = 10,
    this.maxChunkChars = 40,
  })  : _targetText = initialText,
        _revealedLength = initialText.length;

  final int minChunkChars;
  final int normalChunkChars;
  final int maxChunkChars;

  String _targetText;
  int _revealedLength;
  int _nextChunkId = 0;

  /// 当前已推进到前端展示的完整可见文本。
  String get visibleText => _revealedLength >= _targetText.length
      ? _targetText
      : _targetText.substring(0, _revealedLength);

  /// 完整目标文本。
  String get targetText => _targetText;

  /// 是否还有尚未释放的待显示文本。
  bool get hasPending => _revealedLength < _targetText.length;

  /// 剩余待释放字符数。
  int get pendingLength =>
      (_targetText.length - _revealedLength).clamp(0, _targetText.length);

  /// 更新目标文本。
  ///
  /// 如果文本发生重置（如切换消息、非前缀变更或缩短），会安全对齐长度。
  void updateTarget(String nextTarget, {bool revealImmediately = false}) {
    final isPrefixGrowth =
        nextTarget.length >= _targetText.length &&
        nextTarget.startsWith(_targetText);

    _targetText = nextTarget;
    if (revealImmediately || !isPrefixGrowth) {
      _revealedLength = nextTarget.length;
    } else if (_revealedLength > nextTarget.length) {
      _revealedLength = nextTarget.length;
    }
  }

  /// 推进释放下一个语义块；如果没有待释放文本则返回 null。
  ///
  /// [drainFast] 为 true 时（例如流式刚结束，正在优雅收尾）会加速释放。
  StreamingTextChunk? revealNext(
    Duration now, {
    bool drainFast = false,
  }) {
    if (!hasPending) return null;

    final pending = _targetText.length - _revealedLength;
    final desiredSize = _computeDesiredChunkSize(pending, drainFast: drainFast);
    final endIndex = _findSemanticBoundary(_targetText, _revealedLength, desiredSize);

    final chunkText = _targetText.substring(_revealedLength, endIndex);
    _revealedLength = endIndex;
    if (chunkText.isEmpty) return null;

    return StreamingTextChunk(
      id: _nextChunkId++,
      text: chunkText,
      revealedAt: now,
    );
  }

  /// 立即释放全部剩余文本。
  StreamingTextChunk? flushAll(Duration now) {
    if (!hasPending) return null;
    final chunkText = _targetText.substring(_revealedLength);
    _revealedLength = _targetText.length;
    if (chunkText.isEmpty) return null;
    return StreamingTextChunk(
      id: _nextChunkId++,
      text: chunkText,
      revealedAt: now,
    );
  }

  /// 根据积压量动态决定本次释放的理想字符数。
  int _computeDesiredChunkSize(int pending, {required bool drainFast}) {
    if (drainFast) {
      return (pending / 2).ceil().clamp(normalChunkChars, maxChunkChars * 2);
    }
    if (pending <= minChunkChars) return pending;
    if (pending <= 24) return normalChunkChars;
    if (pending <= 80) return (normalChunkChars * 1.8).round();
    // 大量积压时按比例追赶，避免流式结束后滞后过久
    return (pending * 0.28).ceil().clamp(normalChunkChars * 2, maxChunkChars);
  }

  /// 从 [start] 起寻找不超过 [desiredSize] 附近的自然语义边界。
  static int _findSemanticBoundary(String text, int start, int desiredSize) {
    final maxEnd = (start + desiredSize).clamp(start, text.length);
    if (maxEnd >= text.length) return text.length;

    // 1. 优先检查区间内是否有换行符，遇到段落边界提前收口让块切分更自然
    final newlineIdx = text.indexOf('\n', start);
    if (newlineIdx != -1 && newlineIdx < maxEnd) {
      var end = newlineIdx + 1;
      // 连续换行一并吞入，避免产生空白 chunk
      while (end < text.length && text.codeUnitAt(end) == 0x0A) {
        end++;
      }
      return _avoidSplittingSurrogatePair(text, end);
    }

    // 2. 在目标长度附近向后/向前小范围寻找自然断点（空格、中英文标点）
    final searchStart = (start + (desiredSize * 0.45).floor()).clamp(start + 1, maxEnd);
    final lookAheadEnd = (maxEnd + 6).clamp(maxEnd, text.length);

    // 先在 [maxEnd, lookAheadEnd] 找最近的标点或空白，避免把英文词硬截断
    for (var i = maxEnd; i < lookAheadEnd; i++) {
      final code = text.codeUnitAt(i);
      if (_isBreakAfterChar(code)) {
        return _avoidSplittingSurrogatePair(text, i + 1);
      }
      if (_isWhitespace(code)) {
        return _avoidSplittingSurrogatePair(text, i + 1);
      }
    }

    // 再在 [searchStart, maxEnd] 反向找自然断点
    for (var i = maxEnd - 1; i >= searchStart; i--) {
      final code = text.codeUnitAt(i);
      if (_isBreakAfterChar(code) || _isWhitespace(code)) {
        return _avoidSplittingSurrogatePair(text, i + 1);
      }
    }

    // 若均为连续汉字或无空格长串，直接按目标长度切分并保护代理对
    return _avoidSplittingSurrogatePair(text, maxEnd);
  }

  static bool _isWhitespace(int codeUnit) =>
      codeUnit == 0x20 || codeUnit == 0x09 || codeUnit == 0x0A || codeUnit == 0x0D;

  /// 常见中英文标点，适合在标点后断开。
  static bool _isBreakAfterChar(int codeUnit) {
    switch (codeUnit) {
      case 0x2C: // ,
      case 0x2E: // .
      case 0x3B: // ;
      case 0x3A: // :
      case 0x21: // !
      case 0x3F: // ?
      case 0x3002: // 。
      case 0xFF0C: // ，
      case 0x3001: // 、
      case 0xFF1B: // ；
      case 0xFF1A: // ：
      case 0xFF01: // ！
      case 0xFF1F: // ？
      case 0xFF09: // ）
      case 0x300B: // 》
      case 0x201D: // ”
        return true;
      default:
        return false;
    }
  }

  /// 如果切割点正好落在 UTF-16 高低代理对之间，向后顺延一位避免乱码。
  static int _avoidSplittingSurrogatePair(String text, int index) {
    if (index <= 0 || index >= text.length) return index;
    final prev = text.codeUnitAt(index - 1);
    final curr = text.codeUnitAt(index);
    final isHighSurrogate = prev >= 0xD800 && prev <= 0xDBFF;
    final isLowSurrogate = curr >= 0xDC00 && curr <= 0xDFFF;
    if (isHighSurrogate && isLowSurrogate) {
      return (index + 1).clamp(0, text.length);
    }
    return index;
  }
}
