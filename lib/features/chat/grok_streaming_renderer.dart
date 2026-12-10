import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/dontchat_theme.dart';

/// 极柔和丝滑减速曲线（接近 Apple / OpenAI 桌面端舒展动效，前段轻快柔和、后段极缓静止）。
const Curve _softEaseCurve = Cubic(0.16, 1.0, 0.3, 1.0);

final RegExp _plainOrderedListRe = RegExp(r'^\s*\d+[.)]\s');
final RegExp _plainUnorderedListRe = RegExp(r'^\s*[-*+]\s');
final RegExp _plainHeadingRe = RegExp(r'^\s*#{1,6}(\s|$)');
final RegExp _plainHrRe = RegExp(r'^\s*([-*_])\1{2,}\s*$');

/// 判断一个 Markdown 块是否为纯文本段落（不含块级或行内 Markdown 语法标记）。
bool isPlainStreamingParagraph(String block) {
  if (block.isEmpty) return false;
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

  for (final line in block.split('\n')) {
    final trimmed = line.trimLeft();
    if (trimmed.isEmpty) continue;
    if (trimmed.startsWith('>') ||
        trimmed.startsWith('|') ||
        trimmed.startsWith('```') ||
        trimmed.startsWith('~~~') ||
        _plainHeadingRe.hasMatch(trimmed) ||
        _plainOrderedListRe.hasMatch(line) ||
        _plainUnorderedListRe.hasMatch(line) ||
        _plainHrRe.hasMatch(trimmed)) {
      return false;
    }
  }
  return true;
}

/// 柔和水墨舒展式大段入场容器：
/// - 使用 `SizeTransition`（`600ms`, `_softEaseCurve`）让新大段缓缓撑开空间，
///   彻底消除顶部旧文字被瞬间硬顶上去的生硬跳动；
/// - 配合 `FadeTransition`（`650ms`）与从上到下的柔和渐变羽化遮罩（`ShaderMask`），
///   让新大段像水墨一样无棱角地柔和晕染浮现；
/// - 动画完成后自动卸除全部过渡与遮罩包装，零额外开销。
class GrokRevealBlock extends StatefulWidget {
  const GrokRevealBlock({
    super.key,
    required this.animate,
    required this.child,
    this.duration = const Duration(milliseconds: 650),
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
  Animation<double>? _sizeAnim;
  Animation<double>? _opacityAnim;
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

    final ctrl = AnimationController(
      vsync: this,
      duration: effectiveDuration,
    );
    _controller = ctrl;
    _sizeAnim = CurvedAnimation(
      parent: ctrl,
      curve: const Interval(0.0, 0.88, curve: _softEaseCurve),
    );
    _opacityAnim = CurvedAnimation(
      parent: ctrl,
      curve: const Interval(0.08, 1.0, curve: _softEaseCurve),
    );
    ctrl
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

    return SizeTransition(
      sizeFactor: _sizeAnim!,
      alignment: Alignment.topLeft,
      child: FadeTransition(
        opacity: _opacityAnim!,
        child: AnimatedBuilder(
          animation: _controller!,
          child: widget.child,
          builder: (context, child) {
            final t = _softEaseCurve.transform(_controller!.value);
            if (t >= 0.96) return child!;
            // 柔和垂直羽化：顶部先清晰，底部边缘随展开进度缓缓由透明晕染至实色
            final solidStop = (t * 0.85).clamp(0.0, 1.0);
            final edgeAlpha = (t * t).clamp(0.0, 1.0);
            return ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (bounds) => LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0.0, solidStop, 1.0],
                colors: [
                  Colors.white,
                  Colors.white,
                  Colors.white.withValues(alpha: edgeAlpha),
                ],
              ).createShader(bounds),
              child: child,
            );
          },
        ),
      ),
    );
  }
}

class _FadingSpanSegment {
  const _FadingSpanSegment({
    required this.start,
    required this.end,
    required this.startedAt,
  });

  final int start;
  final int end;
  final Duration startedAt;
}

/// 活跃纯文本段落的柔和重叠淡入组件：
/// - 新增的一大段文字以 `650ms` `_softEaseCurve` 从透明缓缓洇开；
/// - 外层配合 `AnimatedSize`（`550ms`）让折行高度缓缓舒展，绝不把上方文字瞬间硬顶上去；
/// - 动画结束后自动停表，回归静态 [Text]。
class GrokStreamingParagraph extends StatefulWidget {
  const GrokStreamingParagraph({
    super.key,
    required this.text,
    required this.style,
    this.fadeDuration = const Duration(milliseconds: 650),
  });

  final String text;
  final TextStyle style;
  final Duration fadeDuration;

  @override
  State<GrokStreamingParagraph> createState() => _GrokStreamingParagraphState();
}

class _GrokStreamingParagraphState extends State<GrokStreamingParagraph>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final List<_FadingSpanSegment> _segments = [];
  Duration _elapsed = Duration.zero;
  bool _reduceMotion = false;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextReduce = MediaQuery.disableAnimationsOf(context);
    if (nextReduce != _reduceMotion) {
      _reduceMotion = nextReduce;
      if (_reduceMotion) {
        _segments.clear();
        if (_ticker.isActive) _ticker.stop();
      }
    }
  }

  @override
  void didUpdateWidget(covariant GrokStreamingParagraph oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.text == oldWidget.text) return;

    final isPrefixGrowth = widget.text.length > oldWidget.text.length &&
        widget.text.startsWith(oldWidget.text);
    final effective = DontChatTokens.duration(context, widget.fadeDuration);

    if (!isPrefixGrowth || _reduceMotion || effective == Duration.zero) {
      _segments.clear();
      if (_ticker.isActive) _ticker.stop();
      return;
    }

    if (!_ticker.isActive) {
      _elapsed = Duration.zero;
      _segments.clear();
      _segments.add(
        _FadingSpanSegment(
          start: oldWidget.text.length,
          end: widget.text.length,
          startedAt: Duration.zero,
        ),
      );
      _ticker.start();
    } else {
      _segments.add(
        _FadingSpanSegment(
          start: oldWidget.text.length,
          end: widget.text.length,
          startedAt: _elapsed,
        ),
      );
    }
  }

  void _onTick(Duration elapsed) {
    _elapsed = elapsed;
    final fadeDuration = DontChatTokens.duration(context, widget.fadeDuration);
    _segments.removeWhere((s) => (elapsed - s.startedAt) >= fadeDuration);

    if (_segments.isEmpty) {
      _ticker.stop();
    }
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.text.isEmpty) return const SizedBox.shrink();

    final fadeDuration = DontChatTokens.duration(context, widget.fadeDuration);
    final sizeDuration = DontChatTokens.duration(
      context,
      const Duration(milliseconds: 550),
    );

    Widget textWidget;
    if (_reduceMotion || fadeDuration == Duration.zero || _segments.isEmpty) {
      textWidget = Text(widget.text, style: widget.style);
    } else {
      final baseColor = widget.style.color ??
          DefaultTextStyle.of(context).style.color ??
          Colors.black;
      final baseAlpha = baseColor.a;
      final totalUs = fadeDuration.inMicroseconds;

      final spans = <InlineSpan>[];
      var cursor = 0;

      for (final seg in _segments) {
        final start = seg.start.clamp(cursor, widget.text.length);
        final end = seg.end.clamp(start, widget.text.length);
        if (end <= start) continue;

        if (start > cursor) {
          spans.add(
            TextSpan(
              text: widget.text.substring(cursor, start),
              style: widget.style,
            ),
          );
        }

        final dt = (_elapsed - seg.startedAt).inMicroseconds;
        final progress = (dt / totalUs).clamp(0.0, 1.0);
        final t = _softEaseCurve.transform(progress);
        final chunkText = widget.text.substring(start, end);

        spans.add(
          TextSpan(
            text: chunkText,
            style: t >= 0.995
                ? widget.style
                : widget.style.copyWith(
                    color: baseColor.withValues(
                      alpha: (baseAlpha * t).clamp(0.0, 1.0),
                    ),
                  ),
          ),
        );
        cursor = end;
      }

      if (cursor < widget.text.length) {
        spans.add(
          TextSpan(
            text: widget.text.substring(cursor),
            style: widget.style,
          ),
        );
      }

      textWidget = Text.rich(
        TextSpan(children: spans),
        style: widget.style,
      );
    }

    final alignedText = SizedBox(
      width: double.infinity,
      child: textWidget,
    );

    if (sizeDuration == Duration.zero) {
      return alignedText;
    }

    return AnimatedSize(
      duration: sizeDuration,
      curve: _softEaseCurve,
      alignment: Alignment.topLeft,
      child: alignedText,
    );
  }
}

/// 活跃复杂 Markdown 块（列表、代码块、表格、含行内格式段落等）的柔和舒展容器：
/// - 配合低频大段释放（每 ~500ms 一次），用 `AnimatedSize`（`560ms`, `_softEaseCurve`）
///   将新增的多行高度缓缓拉开，绝不瞬间硬顶上方文字；
/// - 仅在文本显著增长时，在底部柔和羽化边缘缓缓显影，不使上方已显示内容闪烁。
class GrokActiveMarkdownBlock extends StatefulWidget {
  const GrokActiveMarkdownBlock({
    super.key,
    required this.contentSignature,
    required this.child,
  });

  final int contentSignature;
  final Widget child;

  @override
  State<GrokActiveMarkdownBlock> createState() =>
      _GrokActiveMarkdownBlockState();
}

class _GrokActiveMarkdownBlockState extends State<GrokActiveMarkdownBlock>
    with SingleTickerProviderStateMixin {
  late final AnimationController _veilController;

  @override
  void initState() {
    super.initState();
    _veilController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 580),
      value: 1.0,
    );
  }

  @override
  void didUpdateWidget(covariant GrokActiveMarkdownBlock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.contentSignature > oldWidget.contentSignature) {
      final effective = DontChatTokens.duration(
        context,
        const Duration(milliseconds: 580),
      );
      if (effective > Duration.zero) {
        _veilController.duration = effective;
        _veilController.forward(from: 0.0);
      } else {
        _veilController.value = 1.0;
      }
    }
  }

  @override
  void dispose() {
    _veilController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sizeDuration = DontChatTokens.duration(
      context,
      const Duration(milliseconds: 560),
    );

    final veiledChild = AnimatedBuilder(
      animation: _veilController,
      child: widget.child,
      builder: (context, child) {
        final t = _softEaseCurve.transform(_veilController.value);
        if (t >= 0.98) return child!;
        // 仅柔和羽化底部刚刚展开的边缘，上方主体保持 100% 稳定不闪烁
        final featherStart = (0.72 + 0.28 * t).clamp(0.0, 1.0);
        final bottomAlpha = (0.15 + 0.85 * t).clamp(0.0, 1.0);
        return ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (bounds) => LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: [0.0, featherStart, 1.0],
            colors: [
              Colors.white,
              Colors.white,
              Colors.white.withValues(alpha: bottomAlpha),
            ],
          ).createShader(bounds),
          child: child,
        );
      },
    );

    final alignedChild = SizedBox(
      width: double.infinity,
      child: veiledChild,
    );

    if (sizeDuration == Duration.zero) {
      return alignedChild;
    }

    return AnimatedSize(
      duration: sizeDuration,
      curve: _softEaseCurve,
      alignment: Alignment.topLeft,
      child: alignedChild,
    );
  }
}
