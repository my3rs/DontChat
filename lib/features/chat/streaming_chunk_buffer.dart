/// 表示一次流式释放的大段落文本块及其释放时间戳。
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

/// 大段攒批流式分块缓冲器（纯 Dart，便于单元测试）。
///
/// 核心原则：
/// - 让文字“一大段一大段”安静浮现，绝不一行一行或频繁跳动；
/// - 至少攒够 [minBlockChars]（如短标题自动与紧随其后的正文段落合并）；
/// - 常规优先在完整段落（`\n\n`）或约 [targetBlockChars]（4~5 行）句末标点处整段放出；
/// - 绝不截断英文单词与 UTF-16 代理对。
class StreamingChunkBuffer {
  StreamingChunkBuffer({
    String initialText = '',
    this.minBlockChars = 80,
    this.targetBlockChars = 150,
    this.maxBlockChars = 320,
  })  : _targetText = initialText,
        _revealedLength = initialText.length;

  /// 单次常规释放尽量攒够的最小字符数，防止单独吐出一行短标题或碎句。
  final int minBlockChars;

  /// 常规一大段的理想字符数（约 4~5 行正文 / 多条完整列表项）。
  final int targetBlockChars;

  /// 积压较多时的单块上限。
  final int maxBlockChars;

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

  /// 更新目标文本；若发生非前缀替换则安全对齐长度。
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

  /// 判断当前缓冲是否已攒够“一大段”可供从容释放。
  ///
  /// [forcePartial] 为 true（低速模型兜底超时或流式收尾）时直接放行。
  bool isReadyToReveal({bool forcePartial = false}) {
    if (!hasPending) return false;
    if (forcePartial) return true;

    final pending = pendingLength;
    if (pending >= targetBlockChars) return true;

    // 只有攒够最小块长度且遇到完整段落边界 \n\n，才整段放出（避免短标题单独蹦出一行）
    if (pending >= minBlockChars) {
      final paraBreak =
          _targetText.indexOf('\n\n', _revealedLength + minBlockChars ~/ 2);
      if (paraBreak != -1) return true;
    }

    return false;
  }

  /// 推进释放下一大段；尚未攒够且非强制放行时返回 null。
  StreamingTextChunk? revealNext(
    Duration now, {
    bool drainFast = false,
    bool forcePartial = false,
  }) {
    if (!hasPending) return null;
    if (!drainFast && !isReadyToReveal(forcePartial: forcePartial)) {
      return null;
    }

    final pending = _targetText.length - _revealedLength;
    final desiredSize = _computeDesiredBlockSize(pending, drainFast: drainFast);
    final endIndex = _findSectionBoundary(
      _targetText,
      _revealedLength,
      desiredSize,
      minBlockChars: minBlockChars,
    );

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

  int _computeDesiredBlockSize(int pending, {required bool drainFast}) {
    if (drainFast) {
      if (pending <= targetBlockChars) return pending;
      return (pending * 0.6).ceil().clamp(targetBlockChars, maxBlockChars * 2);
    }
    if (pending <= targetBlockChars) return pending;
    if (pending <= 360) return targetBlockChars;
    return (pending * 0.45).ceil().clamp(targetBlockChars, maxBlockChars);
  }

  /// 优先按「达到最小长度后的完整段落 (\n\n) -> 句末标点 -> 换行 -> 词边界」切出一整大段。
  static int _findSectionBoundary(
    String text,
    int start,
    int desiredSize, {
    required int minBlockChars,
  }) {
    final maxEnd = (start + desiredSize).clamp(start, text.length);

    // 1. 优先在 [start + minBlockChars/2, maxEnd + 60] 内寻找完整段落边界 \n\n
    final paraMinStart =
        (start + (minBlockChars ~/ 2)).clamp(start, text.length);
    final paraSearchEnd = (maxEnd + 60).clamp(maxEnd, text.length);
    final paraIdx = text.indexOf('\n\n', paraMinStart);
    if (paraIdx != -1 && paraIdx < paraSearchEnd) {
      var end = paraIdx + 2;
      while (end < text.length && text.codeUnitAt(end) == 0x0A) {
        end++;
      }
      return _avoidSplittingSurrogatePair(text, end);
    }

    if (maxEnd >= text.length) return text.length;

    // 2. 在目标大段附近寻找句末标点，避免半句话断开
    final lookAheadEnd = (maxEnd + 36).clamp(maxEnd, text.length);
    final minSearch =
        (start + (desiredSize * 0.6).floor()).clamp(start + 1, maxEnd);

    for (var i = maxEnd; i < lookAheadEnd; i++) {
      if (_isSentenceEnd(text.codeUnitAt(i))) {
        return _avoidSplittingSurrogatePair(text, i + 1);
      }
    }
    for (var i = maxEnd - 1; i >= minSearch; i--) {
      if (_isSentenceEnd(text.codeUnitAt(i))) {
        return _avoidSplittingSurrogatePair(text, i + 1);
      }
    }

    // 3. 其次在换行处收口（适用于多行列表、长代码块）
    for (var i = maxEnd - 1; i >= minSearch; i--) {
      if (text.codeUnitAt(i) == 0x0A) {
        return _avoidSplittingSurrogatePair(text, i + 1);
      }
    }

    // 4. 最后在空白或软标点处收口，保护英文单词与代理对
    final wordLookAhead = (maxEnd + 12).clamp(maxEnd, text.length);
    for (var i = maxEnd; i < wordLookAhead; i++) {
      final code = text.codeUnitAt(i);
      if (_isWhitespace(code) || _isSoftPunctuation(code)) {
        return _avoidSplittingSurrogatePair(text, i + 1);
      }
    }
    for (var i = maxEnd - 1; i >= minSearch; i--) {
      final code = text.codeUnitAt(i);
      if (_isWhitespace(code) || _isSoftPunctuation(code)) {
        return _avoidSplittingSurrogatePair(text, i + 1);
      }
    }

    return _avoidSplittingSurrogatePair(text, maxEnd);
  }

  static bool _isWhitespace(int codeUnit) =>
      codeUnit == 0x20 || codeUnit == 0x09 || codeUnit == 0x0A || codeUnit == 0x0D;

  static bool _isSentenceEnd(int codeUnit) {
    switch (codeUnit) {
      case 0x3002: // 。
      case 0xFF01: // ！
      case 0xFF1F: // ？
      case 0xFF1B: // ；
      case 0x2E: // .
      case 0x21: // !
      case 0x3F: // ?
      case 0x3B: // ;
        return true;
      default:
        return false;
    }
  }

  static bool _isSoftPunctuation(int codeUnit) {
    switch (codeUnit) {
      case 0x2C: // ,
      case 0x3A: // :
      case 0xFF0C: // ，
      case 0x3001: // 、
      case 0xFF1A: // ：
        return true;
      default:
        return false;
    }
  }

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
