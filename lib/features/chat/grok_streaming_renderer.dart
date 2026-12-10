import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../core/theme/dontchat_theme.dart';

/// 活跃段落内单个正在淡入的语义块片段。
class ActiveParagraphChunk {
  const ActiveParagraphChunk({
    required this.startOffset,
    required this.endOffset,
    required this.revealedAt,
  });

  /// 该 chunk 在当前活跃块文本中的起始偏移。
  final int startOffset;

  /// 该 chunk 在当前活跃块文本中的结束偏移（开区间）。
  final int endOffset;

  /// 释放时间戳（相对于流式动画 Ticker 起点）。
  final Duration revealedAt;
}

/// 判断一个 Markdown 块是否为纯文本段落（不含块级或行内 Markdown 语法标记）。
///
/// 纯文本段落使用 [GrokStreamingParagraph] 进行 Chunk 级柔焦淡入；
/// 一旦出现 Markdown 语法标记，则无缝交回标准 MarkdownBody 渲染，避免暴露原始符号。
bool isPlainStreamingParagraph(String block) {
  if (block.isEmpty) return false;
  // 检测行内 Markdown 触发符
  if (block.contains('`') ||
      block.contains('*') ||
      block.contains('_') ||
      block.contains('[') ||
      block.contains('~~') ||
      block.contains('\\') ||
      block.contains('http://') ||
      block.contains('https://')) {
    return false;
  }

  final orderedListRe = RegExp(r'^\s*\d+[.)]\s');
  final unorderedListRe = RegExp(r'^\s*[-*+]\s');
  final headingRe = RegExp(r'^\s*#{1,6}(\s|$)');
  final hrRe = RegExp(r'^\s*([-*_])\1{2,}\s*$');

  for (final line in block.split('\n')) {
    final trimmed = line.trimLeft();
    if (trimmed.isEmpty) continue;
    if (trimmed.startsWith('>') ||
        trimmed.startsWith('|') ||
        trimmed.startsWith('```') ||
        trimmed.startsWith('~~~') ||
        headingRe.hasMatch(trimmed) ||
        orderedListRe.hasMatch(line) ||
        unorderedListRe.hasMatch(line) ||
        hrRe.hasMatch(trimmed)) {
      return false;
    }
  }
  return true;
}

/// Grok 风格的顶级 Markdown 块入场动画：
/// 透明度 0→1 + 轻微上浮 5px→0 + 极轻柔焦 1.8px→0。
///
/// 动画完成后自动移除所有滤镜与变换包装，零额外光栅化开销。
class GrokRevealBlock extends StatefulWidget {
  const GrokRevealBlock({
    super.key,
    required this.animate,
    required this.child,
    this.duration = const Duration(milliseconds: 300),
  });

  final bool animate;
  final Widget child;
  final Duration duration;

  @override
  State<GrokRevealBlock> createState() => _GrokRevealBlockState();
}

class _GrokRevealBlockState extends State<GrokRevealBlock>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  bool _completed = false;

  @override
  void initState() {
    super.initState();
    if (!widget.animate) {
      _completed = true;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_completed || _controller != null) return;

    final effectiveDuration = DontChatTokens.duration(context, widget.duration);
    if (effectiveDuration == Duration.zero) {
      _completed = true;
      return;
    }

    _controller = AnimationController(
      vsync: this,
      duration: effectiveDuration,
    )
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          setState(() => _completed = true);
        }
      })
      ..forward();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_completed || _controller == null) {
      return widget.child;
    }

    return AnimatedBuilder(
      animation: _controller!,
      child: widget.child,
      builder: (context, child) {
        final t = DontChatTokens.easeOut.transform(_controller!.value);
        final blurSigma = (1.0 - t) * 1.8;
        final dy = (1.0 - t) * 5.0;

        Widget content = child!;
        if (blurSigma > 0.08) {
          content = ImageFiltered(
            imageFilter: ui.ImageFilter.blur(
              sigmaX: blurSigma,
              sigmaY: blurSigma,
              tileMode: ui.TileMode.decal,
            ),
            child: content,
          );
        }

        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, dy),
            child: content,
          ),
        );
      },
    );
  }
}

/// Grok 风格的活跃纯文本段落渲染器：
/// 将新释放的语义块（Chunk）以纯 [TextSpan] 渲染，通过透明度渐变 + 随进度消散的
/// 同色微偏移柔焦光晕实现“一块一块丝滑浮现”，同时 100% 保持原生折行与文本选中，
/// 彻底避免 WidgetSpan 造成的行尾回跳。
class GrokStreamingParagraph extends StatelessWidget {
  const GrokStreamingParagraph({
    super.key,
    required this.text,
    required this.style,
    required this.elapsed,
    required this.activeChunks,
    this.chunkFadeDuration = const Duration(milliseconds: 320),
  });

  final String text;
  final TextStyle style;
  final Duration elapsed;
  final List<ActiveParagraphChunk> activeChunks;
  final Duration chunkFadeDuration;

  @override
  Widget build(BuildContext context) {
    if (text.isEmpty) return const SizedBox.shrink();

    final effectiveFade = DontChatTokens.duration(context, chunkFadeDuration);
    if (effectiveFade == Duration.zero || activeChunks.isEmpty) {
      return Text(text, style: style);
    }

    final baseColor = style.color ?? DefaultTextStyle.of(context).style.color ?? Colors.black;
    final baseAlpha = baseColor.a;
    final totalMs = effectiveFade.inMicroseconds;

    final spans = <InlineSpan>[];
    var cursor = 0;

    for (final chunk in activeChunks) {
      final start = chunk.startOffset.clamp(cursor, text.length);
      final end = chunk.endOffset.clamp(start, text.length);
      if (end <= start) continue;

      // 先补齐当前 chunk 之前已经完全定型的稳定前缀
      if (start > cursor) {
        spans.add(
          TextSpan(
            text: text.substring(cursor, start),
            style: style,
          ),
        );
      }

      final dt = (elapsed - chunk.revealedAt).inMicroseconds;
      final rawProgress = (dt / totalMs).clamp(0.0, 1.0);
      final t = DontChatTokens.easeOut.transform(rawProgress);
      final chunkText = text.substring(start, end);

      if (t >= 0.995) {
        spans.add(TextSpan(text: chunkText, style: style));
      } else {
        // Grok 柔焦微上浮光晕：前期略带柔焦偏移，随 t→1 迅速收敛为锐利正文
        final inv = 1.0 - t;
        final textAlpha = (baseAlpha * t).clamp(0.0, 1.0);
        final haloAlpha = (baseAlpha * inv * 0.42).clamp(0.0, 1.0);

        spans.add(
          TextSpan(
            text: chunkText,
            style: style.copyWith(
              color: baseColor.withValues(alpha: textAlpha),
              shadows: haloAlpha > 0.01
                  ? [
                      Shadow(
                        color: baseColor.withValues(alpha: haloAlpha),
                        blurRadius: inv * 5.5,
                        offset: Offset(0, inv * 2.2),
                      ),
                    ]
                  : null,
            ),
          ),
        );
      }
      cursor = end;
    }

    if (cursor < text.length) {
      spans.add(
        TextSpan(
          text: text.substring(cursor),
          style: style,
        ),
      );
    }

    return Text.rich(
      TextSpan(children: spans),
      style: style,
    );
  }
}

/// 复杂活跃 Markdown 块（列表、代码块、表格、含行内格式段落等）的平滑展开容器：
/// - 使用 [AnimatedSize] 缓冲块高度增长，避免换行时下方内容生硬跳动；
/// - 每次文本新增时，在块底部叠加极柔和的渐显柔边遮罩，动画结束后自动卸载。
class GrokActiveMarkdownBlock extends StatefulWidget {
  const GrokActiveMarkdownBlock({
    super.key,
    required this.contentSignature,
    required this.isStreaming,
    required this.child,
  });

  /// 用于感知当前块文本增长的签名（例如字符长度）。
  final int contentSignature;
  final bool isStreaming;
  final Widget child;

  @override
  State<GrokActiveMarkdownBlock> createState() =>
      _GrokActiveMarkdownBlockState();
}

class _GrokActiveMarkdownBlockState extends State<GrokActiveMarkdownBlock>
    with SingleTickerProviderStateMixin {
  late final AnimationController _edgeController;

  @override
  void initState() {
    super.initState();
    _edgeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
      value: 1.0,
    );
  }

  @override
  void didUpdateWidget(covariant GrokActiveMarkdownBlock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isStreaming &&
        widget.contentSignature > oldWidget.contentSignature) {
      final effective = DontChatTokens.duration(
        context,
        const Duration(milliseconds: 240),
      );
      if (effective > Duration.zero) {
        _edgeController.duration = effective;
        _edgeController.forward(from: 0.0);
      } else {
        _edgeController.value = 1.0;
      }
    } else if (!widget.isStreaming && _edgeController.value < 1.0) {
      _edgeController.forward();
    }
  }

  @override
  void dispose() {
    _edgeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sizeDuration = DontChatTokens.duration(
      context,
      const Duration(milliseconds: 170),
    );

    final animatedChild = AnimatedBuilder(
      animation: _edgeController,
      child: widget.child,
      builder: (context, child) {
        final t = DontChatTokens.easeOut.transform(_edgeController.value);
        if (t >= 0.99 || !widget.isStreaming) {
          return child!;
        }
        // 在底部约 18% 区域（最多柔和过渡）呈现从柔淡到完全清晰的渐显波纹
        final bottomAlpha = (0.32 + 0.68 * t).clamp(0.0, 1.0);
        return ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (bounds) {
            final fadeFraction =
                bounds.height > 0 ? (22.0 / bounds.height).clamp(0.08, 0.35) : 0.2;
            return LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: [0.0, (1.0 - fadeFraction).clamp(0.0, 1.0), 1.0],
              colors: [
                Colors.white,
                Colors.white,
                Colors.white.withValues(alpha: bottomAlpha),
              ],
            ).createShader(bounds);
          },
          child: child,
        );
      },
    );

    if (sizeDuration == Duration.zero) {
      return animatedChild;
    }

    return AnimatedSize(
      duration: sizeDuration,
      curve: DontChatTokens.easeOut,
      alignment: Alignment.topCenter,
      child: animatedChild,
    );
  }
}
