import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';
import 'package:re_highlight/languages/bash.dart';
import 'package:re_highlight/languages/c.dart';
import 'package:re_highlight/languages/cpp.dart';
import 'package:re_highlight/languages/css.dart';
import 'package:re_highlight/languages/dart.dart';
import 'package:re_highlight/languages/diff.dart';
import 'package:re_highlight/languages/go.dart';
import 'package:re_highlight/languages/java.dart';
import 'package:re_highlight/languages/javascript.dart';
import 'package:re_highlight/languages/json.dart';
import 'package:re_highlight/languages/kotlin.dart';
import 'package:re_highlight/languages/markdown.dart';
import 'package:re_highlight/languages/python.dart';
import 'package:re_highlight/languages/rust.dart';
import 'package:re_highlight/languages/shell.dart';
import 'package:re_highlight/languages/sql.dart';
import 'package:re_highlight/languages/swift.dart';
import 'package:re_highlight/languages/typescript.dart';
import 'package:re_highlight/languages/xml.dart';
import 'package:re_highlight/languages/yaml.dart';
import 'package:re_highlight/re_highlight.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/dontchat_colors.dart';
import '../../core/theme/dontchat_theme.dart';
import 'grok_streaming_renderer.dart';
import 'streaming_chunk_buffer.dart';

/// 支持 Grok 风格流式语义分块动画与块级冻结的 Markdown 渲染视图：
/// - 历史/静态消息直接零开销渲染，不触发动画；
/// - 流式输出时通过 [StreamingChunkBuffer] 按语义块节拍平滑释放，杜绝逐字闪烁或整行硬切；
/// - 新产生的顶级 Markdown 块执行 Grok 风格入场（淡入 + 轻上浮 + 柔焦消散）；
/// - 活跃纯文本段落内新增语义块执行 Chunk 级柔焦淡入；复杂 Markdown 块执行平滑高度与底部柔边展开；
/// - 自动临时闭合未闭合的 ``` 代码围栏，并利用 RepaintBoundary 冻结已定型前序块。
class MarkdownMessageView extends StatefulWidget {
  const MarkdownMessageView({
    super.key,
    required this.data,
    this.isStreaming = false,
  });

  final String data;
  final bool isStreaming;

  @override
  State<MarkdownMessageView> createState() => _MarkdownMessageViewState();

  /// Splits Markdown on blank lines outside of fenced code blocks (``` / ~~~),
  /// while keeping loose lists (e.g. `1. ... \n\n 2. ...`) and consecutive
  /// blockquotes together so list numbering never resets to `1.`.
  static List<String> splitMarkdownBlocks(String source) =>
      _splitMarkdownBlocks(source);

  static List<String> _splitMarkdownBlocks(String source) {
    final lines = source.split('\n');
    final blocks = <String>[];
    final current = StringBuffer();
    String? activeFence;
    var currentHasList = false;
    var currentIsBlockquote = false;

    final orderedListRe = RegExp(r'^\s*\d+[.)]\s+');
    final unorderedListRe = RegExp(r'^\s*[-*+]\s+');
    final blockquoteRe = RegExp(r'^\s*>');
    final indentedContRe = RegExp(r'^(?:\s{2,}|\t)\S');

    String? peekNextNonEmpty(int from) {
      for (var j = from; j < lines.length; j++) {
        if (lines[j].trim().isNotEmpty) return lines[j];
      }
      return null;
    }

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final trimmed = line.trimLeft();
      if (activeFence == null) {
        if (trimmed.startsWith('```')) {
          activeFence = '```';
        } else if (trimmed.startsWith('~~~')) {
          activeFence = '~~~';
        }
      } else if (trimmed.startsWith(activeFence)) {
        activeFence = null;
      }

      if (activeFence == null && line.trim().isEmpty) {
        final next = peekNextNonEmpty(i + 1);
        final keepListTogether = currentHasList &&
            next != null &&
            (orderedListRe.hasMatch(next) ||
                unorderedListRe.hasMatch(next) ||
                indentedContRe.hasMatch(next));
        final keepQuoteTogether =
            currentIsBlockquote && next != null && blockquoteRe.hasMatch(next);

        if (keepListTogether || keepQuoteTogether) {
          if (current.isNotEmpty) current.writeln();
          continue;
        }

        final chunk = current.toString().trimRight();
        if (chunk.isNotEmpty) {
          blocks.add(chunk);
          current.clear();
          currentHasList = false;
          currentIsBlockquote = false;
        }
      } else {
        if (activeFence == null) {
          if (orderedListRe.hasMatch(line) || unorderedListRe.hasMatch(line)) {
            currentHasList = true;
          }
          if (current.isEmpty && blockquoteRe.hasMatch(line)) {
            currentIsBlockquote = true;
          }
        }
        if (current.isNotEmpty) current.writeln();
        current.write(line);
      }
    }

    final tail = current.toString().trimRight();
    if (tail.isNotEmpty) blocks.add(tail);
    return blocks;
  }

  static String _closeOpenFenceIfNeeded(String text) {
    String? activeFence;
    for (final line in text.split('\n')) {
      final trimmed = line.trimLeft();
      if (activeFence == null) {
        if (trimmed.startsWith('```')) {
          activeFence = '```';
        } else if (trimmed.startsWith('~~~')) {
          activeFence = '~~~';
        }
      } else if (trimmed.startsWith(activeFence)) {
        activeFence = null;
      }
    }
    return activeFence != null ? '$text\n$activeFence' : text;
  }
}

class _GlobalChunkSpan {
  const _GlobalChunkSpan({
    required this.startOffset,
    required this.endOffset,
    required this.revealedAt,
  });

  final int startOffset;
  final int endOffset;
  final Duration revealedAt;
}

class _MarkdownMessageViewState extends State<MarkdownMessageView>
    with SingleTickerProviderStateMixin {
  static const Duration _revealInterval = Duration(milliseconds: 60);
  static const Duration _drainInterval = Duration(milliseconds: 28);
  static const Duration _chunkFadeDuration = Duration(milliseconds: 320);

  late StreamingChunkBuffer _buffer;
  late final Ticker _ticker;
  final List<_GlobalChunkSpan> _activeChunks = [];

  Duration _elapsed = Duration.zero;
  Duration _lastRevealAt = Duration.zero;
  int _initialBlockCount = 0;
  bool _hasEverStreamed = false;
  bool _reduceMotion = false;

  bool get _isAnimatingStream =>
      !_reduceMotion &&
      (widget.isStreaming || _buffer.hasPending || _activeChunks.isNotEmpty);

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    _hasEverStreamed = widget.isStreaming;

    // 刚进入流式且首包较短时，让首块文字也享有 Grok 淡入；
    // 切换回已在生成中的长消息或历史静态消息时，直接呈现已有内容不重播。
    final shouldAnimateInitial =
        widget.isStreaming && widget.data.isNotEmpty && widget.data.length <= 80;
    if (shouldAnimateInitial) {
      _buffer = StreamingChunkBuffer(initialText: '');
      _buffer.updateTarget(widget.data);
      _initialBlockCount = 0;
      _revealOneChunk(Duration.zero, drainFast: false);
      _ensureTickerRunning();
    } else {
      _buffer = StreamingChunkBuffer(initialText: widget.data);
      _initialBlockCount =
          MarkdownMessageView._splitMarkdownBlocks(widget.data).length;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextReduce = MediaQuery.disableAnimationsOf(context);
    if (nextReduce != _reduceMotion) {
      _reduceMotion = nextReduce;
      if (_reduceMotion) {
        _buffer.flushAll(_elapsed);
        _activeChunks.clear();
        if (_ticker.isActive) _ticker.stop();
      }
    }
  }

  @override
  void didUpdateWidget(covariant MarkdownMessageView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isStreaming) {
      _hasEverStreamed = true;
    }

    final targetChanged = widget.data != oldWidget.data;
    final streamingEnded = oldWidget.isStreaming && !widget.isStreaming;

    if (targetChanged) {
      final isPrefixGrowth = widget.data.length >= oldWidget.data.length &&
          widget.data.startsWith(oldWidget.data);

      if (!isPrefixGrowth) {
        // 内容被重置或替换：安全对齐，避免偏移错位
        _activeChunks.clear();
        _buffer.updateTarget(widget.data, revealImmediately: true);
        _initialBlockCount =
            MarkdownMessageView._splitMarkdownBlocks(widget.data).length;
      } else if (_reduceMotion || (!widget.isStreaming && !_hasEverStreamed)) {
        _activeChunks.clear();
        _buffer.updateTarget(widget.data, revealImmediately: true);
        _initialBlockCount =
            MarkdownMessageView._splitMarkdownBlocks(widget.data).length;
      } else {
        _buffer.updateTarget(widget.data);
        // 若当前没有活跃淡入且到达新文本，立刻释放一块降低首字感知延迟
        if (_activeChunks.isEmpty && _buffer.hasPending) {
          _revealOneChunk(_elapsed, drainFast: !widget.isStreaming);
        }
        _ensureTickerRunning();
      }
    }

    if (streamingEnded && (_buffer.hasPending || _activeChunks.isNotEmpty)) {
      if (_reduceMotion) {
        _buffer.flushAll(_elapsed);
        _activeChunks.clear();
        if (_ticker.isActive) _ticker.stop();
      } else {
        _ensureTickerRunning();
      }
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _ensureTickerRunning() {
    if (_reduceMotion) return;
    if (!_ticker.isActive) {
      _elapsed = Duration.zero;
      _lastRevealAt = Duration.zero;
      // 对齐已有 chunk 的时间戳到新 Ticker 零点，防止重新启动时跳变
      for (var i = 0; i < _activeChunks.length; i++) {
        final c = _activeChunks[i];
        _activeChunks[i] = _GlobalChunkSpan(
          startOffset: c.startOffset,
          endOffset: c.endOffset,
          revealedAt: Duration.zero,
        );
      }
      _ticker.start();
    }
  }

  void _revealOneChunk(Duration now, {required bool drainFast}) {
    final prevLen = _buffer.visibleText.length;
    final chunk = _buffer.revealNext(now, drainFast: drainFast);
    if (chunk == null) return;

    _lastRevealAt = now;
    _activeChunks.add(
      _GlobalChunkSpan(
        startOffset: prevLen,
        endOffset: prevLen + chunk.text.length,
        revealedAt: now,
      ),
    );
  }

  void _onTick(Duration elapsed) {
    _elapsed = elapsed;
    var needsRebuild = _activeChunks.isNotEmpty;

    final interval = widget.isStreaming ? _revealInterval : _drainInterval;
    if (_buffer.hasPending && (elapsed - _lastRevealAt) >= interval) {
      _revealOneChunk(elapsed, drainFast: !widget.isStreaming);
      needsRebuild = true;
    }

    // 清理已经完成淡入的 chunk
    if (_activeChunks.isNotEmpty) {
      _activeChunks.removeWhere(
        (c) => (elapsed - c.revealedAt) >= _chunkFadeDuration,
      );
      needsRebuild = true;
    }

    if (!_buffer.hasPending && _activeChunks.isEmpty) {
      _ticker.stop();
    }

    if (needsRebuild && mounted) {
      setState(() {});
    }
  }

  List<ActiveParagraphChunk> _extractTailChunks(
    String visibleText,
    String tailBlock,
  ) {
    if (_activeChunks.isEmpty || tailBlock.isEmpty) return const [];
    final trimmedLen = visibleText.trimRight().length;
    final blockStart = (trimmedLen - tailBlock.length).clamp(0, visibleText.length);
    final result = <ActiveParagraphChunk>[];

    for (final c in _activeChunks) {
      if (c.endOffset <= blockStart) continue;
      final start = (c.startOffset - blockStart).clamp(0, tailBlock.length);
      final end = (c.endOffset - blockStart).clamp(start, tailBlock.length);
      if (end > start) {
        result.add(
          ActiveParagraphChunk(
            startOffset: start,
            endOffset: end,
            revealedAt: c.revealedAt,
          ),
        );
      }
    }
    return result;
  }

  Widget _buildActiveTailBlock(
    BuildContext context,
    String visibleText,
    String tailBlock,
  ) {
    final dc = context.dc;
    final tailChunks = _extractTailChunks(visibleText, tailBlock);

    if (isPlainStreamingParagraph(tailBlock) && tailChunks.isNotEmpty) {
      return GrokStreamingParagraph(
        text: tailBlock,
        style: _paragraphTextStyle(dc),
        elapsed: _elapsed,
        activeChunks: tailChunks,
        chunkFadeDuration: _chunkFadeDuration,
      );
    }

    final rendered = _isAnimatingStream
        ? MarkdownMessageView._closeOpenFenceIfNeeded(tailBlock)
        : tailBlock;
    return GrokActiveMarkdownBlock(
      contentSignature: tailBlock.length,
      isStreaming: _isAnimatingStream,
      child: _MarkdownBlockChunk(data: rendered),
    );
  }

  @override
  Widget build(BuildContext context) {
    final visibleText = _buffer.visibleText;
    final blocks = MarkdownMessageView._splitMarkdownBlocks(visibleText);
    final animating = _isAnimatingStream;

    if (blocks.isEmpty) {
      return const SizedBox.shrink();
    }

    if (blocks.length == 1) {
      final block = blocks.first;
      if (!animating) {
        return _MarkdownBlockChunk(data: block);
      }
      return GrokRevealBlock(
        key: const ValueKey('md_block_0'),
        animate: _hasEverStreamed && _initialBlockCount == 0,
        child: _buildActiveTailBlock(context, visibleText, block),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < blocks.length; i++) ...[
          if (i > 0) const SizedBox(height: 12),
          RepaintBoundary(
            child: GrokRevealBlock(
              key: ValueKey('md_block_$i'),
              animate: _hasEverStreamed && i >= _initialBlockCount,
              child: (animating && i == blocks.length - 1)
                  ? _buildActiveTailBlock(context, visibleText, blocks[i])
                  : _MarkdownBlockChunk(
                      data: (animating && i == blocks.length - 1)
                          ? MarkdownMessageView._closeOpenFenceIfNeeded(blocks[i])
                          : blocks[i],
                    ),
            ),
          ),
        ],
      ],
    );
  }
}

TextStyle _paragraphTextStyle(DontChatColors dc) => TextStyle(
      fontSize: 14,
      color: dc.textPrimary,
      height: 1.65,
      leadingDistribution: TextLeadingDistribution.even,
    );

class _MarkdownBlockChunk extends StatelessWidget {
  const _MarkdownBlockChunk({required this.data});

  final String data;

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final inlineCodeBg = isDark
        ? Colors.white.withValues(alpha: 0.11)
        : Colors.black.withValues(alpha: 0.065);

    return MarkdownBody(
      data: data,
      selectable: false, // Parent ChatSurface wraps SelectionArea globally.
      softLineBreak: true,
      onTapLink: (text, href, title) async {
        if (href == null || href.isEmpty) return;
        final uri = Uri.tryParse(href.trim());
        if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
          return;
        }
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      },
      builders: {
        'code': _InlineCodeElementBuilder(
          backgroundColor: inlineCodeBg,
          fallbackColor: dc.textPrimary,
        ),
        'pre': _CodeBlockElementBuilder(dc: dc),
      },
      styleSheet: MarkdownStyleSheet(
        blockSpacing: 4,
        pPadding: EdgeInsets.zero,
        listIndent: 20,
        listBulletPadding: const EdgeInsets.only(right: 6),
        p: _paragraphTextStyle(dc),
        strong: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: dc.textPrimary,
          height: 1.65,
          leadingDistribution: TextLeadingDistribution.even,
        ),
        a: TextStyle(
          color: dc.accentFg,
          decoration: TextDecoration.underline,
          decorationColor: dc.accentFg.withValues(alpha: 0.55),
        ),
        h1: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: dc.textPrimary,
          height: 1.35,
        ),
        h1Padding: const EdgeInsets.only(top: 6, bottom: 2),
        h2: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: dc.textPrimary,
          height: 1.35,
        ),
        h2Padding: const EdgeInsets.only(top: 4, bottom: 2),
        h3: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: dc.textPrimary,
          height: 1.4,
        ),
        h3Padding: const EdgeInsets.only(top: 3, bottom: 1),
        h4: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: dc.textPrimary,
          height: 1.42,
        ),
        h5: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: dc.textPrimary.withValues(alpha: 0.86),
          height: 1.42,
        ),
        h6: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: dc.textSecondary,
          height: 1.42,
        ),
        listBullet: TextStyle(
          fontSize: 14,
          color: dc.textPrimary,
          height: 1.65,
          leadingDistribution: TextLeadingDistribution.even,
        ),
        blockquote: TextStyle(
          fontSize: 13.5,
          color: dc.textSecondary,
          height: 1.6,
        ),
        blockquotePadding: const EdgeInsets.fromLTRB(14, 8, 12, 8),
        blockquoteDecoration: BoxDecoration(
          color: dc.slotBg,
          border: Border(
            left: BorderSide(color: dc.accent, width: 3),
          ),
        ),
        tableHead: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: dc.textPrimary,
        ),
        tableHeadAlign: TextAlign.left,
        tableHeadCellsDecoration: BoxDecoration(color: dc.slotBg),
        tableBody: TextStyle(fontSize: 13, color: dc.textPrimary, height: 1.5),
        tableBorder: TableBorder.all(
          color: dc.dividerSoft,
          borderRadius: BorderRadius.circular(DontChatTokens.radiusXs),
        ),
        tableColumnWidth: const IntrinsicColumnWidth(),
        tableCellsPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 8,
        ),
        code: DontChatTokens.monoStyle(
          fontSize: 12.5,
          color: dc.textPrimary,
        ),
        codeblockPadding: EdgeInsets.zero,
        codeblockDecoration: const BoxDecoration(),
        horizontalRuleDecoration: BoxDecoration(
          border: Border(top: BorderSide(width: 1, color: dc.dividerSoft)),
        ),
      ),
    );
  }
}

/// 行内代码圆角胶囊构建器（无边框，带紧凑内边距与左右外边距）
class _InlineCodeElementBuilder extends MarkdownElementBuilder {
  _InlineCodeElementBuilder({
    required this.backgroundColor,
    required this.fallbackColor,
  });

  final Color backgroundColor;
  final Color fallbackColor;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final text = element.textContent;
    if (text.isEmpty ||
        text.contains('\n') ||
        element.attributes.containsKey('class')) {
      return null;
    }

    final baseStyle = (parentStyle ?? const TextStyle()).merge(preferredStyle);
    final parentFontSize = parentStyle?.fontSize ?? 14.0;
    final resolvedFontSize = (parentFontSize * 0.90).clamp(11.5, 16.0);
    // 使用紧凑行高避免撑大正文行距，背景改由外层 Container 绘制圆角胶囊
    final effectiveStyle = TextStyle(
      fontFamily: DontChatTokens.monoFontFallback.first,
      fontFamilyFallback: DontChatTokens.monoFontFallback,
      fontSize: resolvedFontSize,
      fontWeight: parentStyle?.fontWeight ?? baseStyle.fontWeight,
      fontStyle: parentStyle?.fontStyle ?? baseStyle.fontStyle,
      decoration: parentStyle?.decoration ?? baseStyle.decoration,
      decorationColor: parentStyle?.decorationColor ?? baseStyle.decorationColor,
      color: parentStyle?.color ?? fallbackColor,
      height: 1.3,
      leadingDistribution: TextLeadingDistribution.even,
    );

    // 通过 Text.rich 包裹 WidgetSpan，使 flutter_markdown_plus 将其合并进同一段落内联排版，
    // 同时保持 SelectionArea 跨行内代码的连续选区与纯净复制。
    return Text.rich(
      TextSpan(
        children: [
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 2),
              padding: const EdgeInsets.symmetric(horizontal: 5.5, vertical: 1.5),
              decoration: BoxDecoration(
                color: backgroundColor,
                borderRadius: BorderRadius.circular(5),
              ),
              child: Text(
                text,
                style: effectiveStyle,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Fenced code block card matching `.code-block` in design/index.html.
class _CodeBlockElementBuilder extends MarkdownElementBuilder {
  _CodeBlockElementBuilder({required this.dc});

  final DontChatColors dc;

  @override
  bool isBlockElement() => true;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    var language = '';
    var codeText = element.textContent;
    final children = element.children;
    if (children != null && children.isNotEmpty) {
      final first = children.first;
      if (first is md.Element && first.tag == 'code') {
        codeText = first.textContent;
        final cls = first.attributes['class'] ?? '';
        if (cls.startsWith('language-')) {
          language = cls.substring('language-'.length).trim();
        }
      }
    }
    if (codeText.endsWith('\n')) {
      codeText = codeText.substring(0, codeText.length - 1);
    }

    return _CodeBlockCard(code: codeText, language: language, dc: dc);
  }
}

class _CodeBlockCard extends StatefulWidget {
  const _CodeBlockCard({
    required this.code,
    required this.language,
    required this.dc,
  });

  final String code;
  final String language;
  final DontChatColors dc;

  @override
  State<_CodeBlockCard> createState() => _CodeBlockCardState();
}

class _CodeBlockCardState extends State<_CodeBlockCard> {
  bool _copied = false;
  Timer? _resetTimer;

  @override
  void dispose() {
    _resetTimer?.cancel();
    super.dispose();
  }

  Future<void> _copyCode() async {
    await Clipboard.setData(ClipboardData(text: widget.code));
    if (!mounted) return;
    setState(() => _copied = true);
    _resetTimer?.cancel();
    _resetTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final dc = widget.dc;
    return Container(
      decoration: BoxDecoration(
        color: dc.codeBg,
        borderRadius: BorderRadius.circular(DontChatTokens.radiusMd),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
            color: dc.codeHeader,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  widget.language.isEmpty ? 'code' : widget.language,
                  style: TextStyle(fontSize: 12, color: dc.codeTextMuted),
                ),
                MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: _copyCode,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                        borderRadius:
                            BorderRadius.circular(DontChatTokens.radiusBadge),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _copied ? LucideIcons.check : LucideIcons.copy,
                            size: 12,
                            color: _copied ? dc.successDot : dc.codeFg,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            _copied ? '已复制' : '复制',
                            style: TextStyle(
                              fontSize: 12,
                              color: dc.codeFg,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: _CodeSyntaxView(
              code: widget.code,
              language: widget.language,
              baseStyle: DontChatTokens.monoStyle(
                fontSize: 12.5,
                height: 1.6,
                color: dc.codeFg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Design-system 5-color dark syntax highlighter powered by `re_highlight`.
class _CodeSyntaxView extends StatelessWidget {
  const _CodeSyntaxView({
    required this.code,
    required this.language,
    required this.baseStyle,
  });

  final String code;
  final String language;
  final TextStyle baseStyle;

  static final Highlight _highlight = _createHighlight();

  static Highlight _createHighlight() {
    final h = Highlight();
    h.registerLanguages({
      'dart': langDart,
      'python': langPython,
      'javascript': langJavascript,
      'typescript': langTypescript,
      'json': langJson,
      'bash': langBash,
      'shell': langShell,
      'sql': langSql,
      'xml': langXml,
      'css': langCss,
      'yaml': langYaml,
      'rust': langRust,
      'go': langGo,
      'java': langJava,
      'kotlin': langKotlin,
      'swift': langSwift,
      'c': langC,
      'cpp': langCpp,
      'markdown': langMarkdown,
      'diff': langDiff,
    });
    return h;
  }

  static const Map<String, String> _aliases = {
    'js': 'javascript',
    'jsx': 'javascript',
    'ts': 'typescript',
    'tsx': 'typescript',
    'py': 'python',
    'sh': 'bash',
    'zsh': 'bash',
    'html': 'xml',
    'svg': 'xml',
    'yml': 'yaml',
    'rs': 'rust',
    'kt': 'kotlin',
    'c++': 'cpp',
    'h': 'c',
    'md': 'markdown',
  };

  /// Matches `.tok-kw`, `.tok-fn`, `.tok-str`, `.tok-num`, `.tok-com` in design/index.html.
  static const Map<String, TextStyle> _theme = {
    // Keywords & types (#93C5FD)
    'keyword': TextStyle(color: Color(0xFF93C5FD)),
    'built_in': TextStyle(color: Color(0xFF93C5FD)),
    'type': TextStyle(color: Color(0xFF93C5FD)),
    'selector-tag': TextStyle(color: Color(0xFF93C5FD)),
    'tag': TextStyle(color: Color(0xFF93C5FD)),
    'name': TextStyle(color: Color(0xFF93C5FD)),
    'meta': TextStyle(color: Color(0xFF93C5FD)),
    'doctag': TextStyle(color: Color(0xFF93C5FD)),
    // Functions, classes, attributes (#C4B5FD)
    'title': TextStyle(color: Color(0xFFC4B5FD)),
    'title.function': TextStyle(color: Color(0xFFC4B5FD)),
    'title.class': TextStyle(color: Color(0xFFC4B5FD)),
    'section': TextStyle(color: Color(0xFFC4B5FD)),
    'attr': TextStyle(color: Color(0xFFC4B5FD)),
    'attribute': TextStyle(color: Color(0xFFC4B5FD)),
    'property': TextStyle(color: Color(0xFFC4B5FD)),
    'symbol': TextStyle(color: Color(0xFFC4B5FD)),
    'variable': TextStyle(color: Color(0xFFC4B5FD)),
    // Strings & additions (#86EFAC)
    'string': TextStyle(color: Color(0xFF86EFAC)),
    'regexp': TextStyle(color: Color(0xFF86EFAC)),
    'addition': TextStyle(color: Color(0xFF86EFAC)),
    'template-tag': TextStyle(color: Color(0xFF86EFAC)),
    // Numbers & literals (#FCD34D)
    'number': TextStyle(color: Color(0xFFFCD34D)),
    'literal': TextStyle(color: Color(0xFFFCD34D)),
    'bullet': TextStyle(color: Color(0xFFFCD34D)),
    'link': TextStyle(color: Color(0xFFFCD34D)),
    // Comments & deletions (#6B7280)
    'comment': TextStyle(color: Color(0xFF6B7280)),
    'quote': TextStyle(color: Color(0xFF6B7280)),
    'deletion': TextStyle(color: Color(0xFF6B7280)),
  };

  @override
  Widget build(BuildContext context) {
    final raw = language.trim().toLowerCase();
    final lang = _aliases[raw] ?? raw;
    if (lang.isEmpty || _highlight.getLanguage(lang) == null) {
      return Text(code, style: baseStyle);
    }
    try {
      final result = _highlight.highlight(code: code, language: lang);
      final renderer = TextSpanRenderer(baseStyle, _theme);
      result.render(renderer);
      final span = renderer.span;
      if (span != null) {
        return Text.rich(span);
      }
    } catch (_) {
      // Gracefully fall back to plain monospace text on unexpected parser edge cases.
    }
    return Text(code, style: baseStyle);
  }
}
