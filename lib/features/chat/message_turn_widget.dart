import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/dontchat_colors.dart';
import '../../core/theme/dontchat_theme.dart';
import '../../core/widgets/m3e_widgets.dart';
import '../../models/chat_models.dart';
import 'markdown_message_view.dart';

class MessageTurnWidget extends StatelessWidget {
  const MessageTurnWidget({
    super.key,
    required this.message,
    required this.modelName,
    required this.onOpenArtifact,
    this.isLatest = false,
    this.activeArtifactId,
    this.onOpenSettings,
    this.onRegenerate,
    this.onBranch,
    this.defaultCollapseThinking = false,
    this.autoCollapseThinkingAfterComplete = true,
  });

  final ChatMessage message;
  final String modelName;
  final ValueChanged<ArtifactItem> onOpenArtifact;
  final bool isLatest;
  final String? activeArtifactId;
  final VoidCallback? onOpenSettings;
  final VoidCallback? onRegenerate;
  final VoidCallback? onBranch;
  /// 是否默认折叠思考内容（开启后流式与历史消息均默认收起）。
  final bool defaultCollapseThinking;
  /// 是否在完成推理后自动折叠思考内容（仅在未开启默认折叠时生效）。
  final bool autoCollapseThinkingAfterComplete;

  @override
  Widget build(BuildContext context) {
    if (message.role == MessageRole.user) {
      return _UserTurn(
        message: message,
        onRegenerate: onRegenerate,
        onBranch: onBranch,
      );
    }
    return _AssistantTurn(
      message: message,
      onOpenArtifact: onOpenArtifact,
      activeArtifactId: activeArtifactId,
      onOpenSettings: onOpenSettings,
      onRegenerate: onRegenerate,
      onBranch: onBranch,
      defaultCollapseThinking: defaultCollapseThinking,
      autoCollapseThinkingAfterComplete: autoCollapseThinkingAfterComplete,
    );
  }
}

class _UserTurn extends StatefulWidget {
  const _UserTurn({
    required this.message,
    this.onRegenerate,
    this.onBranch,
  });

  final ChatMessage message;
  final VoidCallback? onRegenerate;
  final VoidCallback? onBranch;

  @override
  State<_UserTurn> createState() => _UserTurnState();
}

class _UserTurnState extends State<_UserTurn> {
  /// 使用 ValueNotifier 局部驱动底部操作栏显隐，避免鼠标移入/滚过时重建气泡文本
  final ValueNotifier<bool> _hovered = ValueNotifier<bool>(false);
  bool _copied = false;

  @override
  void dispose() {
    _hovered.dispose();
    super.dispose();
  }

  Future<void> _copyContent() async {
    await Clipboard.setData(ClipboardData(text: widget.message.content));
    if (!mounted) return;
    setState(() => _copied = true);
    await Future<void>.delayed(const Duration(seconds: 1));
    if (mounted) setState(() => _copied = false);
  }

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    return SizedBox(
      width: double.infinity,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final bubbleMaxWidth = math.min(600.0, constraints.maxWidth * 0.82);
          return Align(
            alignment: Alignment.centerRight,
            child: MouseRegion(
              onEnter: (_) => _hovered.value = true,
              onExit: (_) => _hovered.value = false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: bubbleMaxWidth),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: dc.slotBg,
                        borderRadius: const BorderRadius.only(
                          topLeft: Radius.circular(16),
                          topRight: Radius.circular(16),
                          bottomLeft: Radius.circular(16),
                          bottomRight: Radius.circular(6),
                        ),
                      ),
                      child: Text(
                        widget.message.content,
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.6,
                          color: dc.textPrimary,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  RepaintBoundary(
                    child: ValueListenableBuilder<bool>(
                      valueListenable: _hovered,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          M3eIconButton(
                            icon:
                                _copied ? LucideIcons.check : LucideIcons.copy,
                            tooltip: _copied ? '已复制' : '复制消息',
                            size: 28,
                            iconSize: 14,
                            color: _copied ? dc.successDot : null,
                            onPressed: _copyContent,
                          ),
                          if (widget.onRegenerate != null) ...[
                            const SizedBox(width: 4),
                            M3eIconButton(
                              icon: LucideIcons.refreshCw,
                              tooltip: '重新生成回复',
                              size: 28,
                              iconSize: 14,
                              onPressed: widget.onRegenerate,
                            ),
                          ],
                          if (widget.onBranch != null) ...[
                            const SizedBox(width: 4),
                            M3eIconButton(
                              icon: LucideIcons.gitBranch,
                              tooltip: '从此处创建分支对话',
                              size: 28,
                              iconSize: 14,
                              onPressed: widget.onBranch,
                            ),
                          ],
                        ],
                      ),
                      builder: (context, hovered, actionRow) {
                        final visible = hovered || _copied;
                        return IgnorePointer(
                          ignoring: !visible,
                          child: AnimatedOpacity(
                            opacity: visible ? 1.0 : 0.0,
                            duration: DontChatTokens.duration(
                              context,
                              DontChatTokens.fastDuration,
                            ),
                            curve: DontChatTokens.easeOut,
                            child: actionRow,
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _AssistantTurn extends StatefulWidget {
  const _AssistantTurn({
    required this.message,
    required this.onOpenArtifact,
    this.activeArtifactId,
    this.onOpenSettings,
    this.onRegenerate,
    this.onBranch,
    this.defaultCollapseThinking = false,
    this.autoCollapseThinkingAfterComplete = true,
  });

  final ChatMessage message;
  final ValueChanged<ArtifactItem> onOpenArtifact;
  final String? activeArtifactId;
  final VoidCallback? onOpenSettings;
  final VoidCallback? onRegenerate;
  final VoidCallback? onBranch;
  final bool defaultCollapseThinking;
  final bool autoCollapseThinkingAfterComplete;

  @override
  State<_AssistantTurn> createState() => _AssistantTurnState();
}

class _AssistantTurnState extends State<_AssistantTurn> {
  bool _thinkingExpanded = false;
  bool _userToggledThinking = false;
  bool _copied = false;
  /// 独立监听悬停状态，避免鼠标划过或滚动经过长回复时重建整棵 Markdown 子树
  final ValueNotifier<bool> _turnHovered = ValueNotifier<bool>(false);

  @override
  void dispose() {
    _turnHovered.dispose();
    super.dispose();
  }

  bool _isStreamingThinking(ChatMessage message) =>
      message.isStreaming &&
      message.thinking.isNotEmpty &&
      message.content.isEmpty;

  /// 根据当前外观设置与消息阶段计算思考卡片的期望展开状态。
  bool _resolveThinkingExpanded(ChatMessage message) {
    if (widget.defaultCollapseThinking) return false;
    if (_isStreamingThinking(message)) return true;
    return !widget.autoCollapseThinkingAfterComplete;
  }

  @override
  void initState() {
    super.initState();
    _thinkingExpanded = _resolveThinkingExpanded(widget.message);
  }

  @override
  void didUpdateWidget(covariant _AssistantTurn oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.message.id != widget.message.id) {
      _userToggledThinking = false;
      _thinkingExpanded = _resolveThinkingExpanded(widget.message);
      return;
    }

    if (_userToggledThinking) return;

    // 外观设置变更时，未手动操作过的消息实时同步折叠状态
    final settingsChanged = oldWidget.defaultCollapseThinking !=
            widget.defaultCollapseThinking ||
        oldWidget.autoCollapseThinkingAfterComplete !=
            widget.autoCollapseThinkingAfterComplete;
    if (settingsChanged) {
      _thinkingExpanded = _resolveThinkingExpanded(widget.message);
      return;
    }

    final isStreamingThinking = _isStreamingThinking(widget.message);
    final wasStreamingThinking = _isStreamingThinking(oldWidget.message);
    if (isStreamingThinking &&
        !widget.defaultCollapseThinking &&
        !_thinkingExpanded) {
      _thinkingExpanded = true;
    } else if (wasStreamingThinking &&
        !isStreamingThinking &&
        !widget.defaultCollapseThinking &&
        widget.autoCollapseThinkingAfterComplete &&
        _thinkingExpanded) {
      _thinkingExpanded = false;
    }
  }

  Future<void> _copyContent() async {
    await Clipboard.setData(ClipboardData(text: widget.message.content));
    if (!mounted) return;
    setState(() => _copied = true);
    await Future<void>.delayed(const Duration(seconds: 1));
    if (mounted) setState(() => _copied = false);
  }

  String _formatTime(DateTime dt) {
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    final msg = widget.message;
    final hasError = msg.errorMessage != null && msg.errorMessage!.isNotEmpty;
    final forceShowActions = _copied || (!msg.isStreaming && msg.isAborted);

    return MouseRegion(
      onEnter: (_) => _turnHovered.value = true,
      onExit: (_) => _turnHovered.value = false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (msg.thinking.isNotEmpty) ...[
            _ThinkingSlot(
              thinking: msg.thinking,
              expanded: _thinkingExpanded,
              isStreaming: msg.isStreaming && msg.content.isEmpty,
              onToggle: () => setState(() {
                _userToggledThinking = true;
                _thinkingExpanded = !_thinkingExpanded;
              }),
            ),
            const SizedBox(height: 10),
          ],
          if (msg.toolCalls.isNotEmpty) ...[
            AnimatedSize(
              duration: DontChatTokens.duration(
                context,
                DontChatTokens.spatialFastDuration,
              ),
              curve: DontChatTokens.spatialDefaultCurve,
              alignment: Alignment.topLeft,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < msg.toolCalls.length; i++) ...[
                    if (i > 0) const SizedBox(height: 8),
                    _ToolPill(
                      key: ValueKey(msg.toolCalls[i].id),
                      tool: msg.toolCalls[i],
                      animateEntry: msg.isStreaming,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
          if (msg.content.isNotEmpty) ...[
            MarkdownMessageView(
              data: msg.content,
              isStreaming: msg.isStreaming,
            ),
            if (msg.isStreaming) ...[
              const SizedBox(height: 6),
              const _StreamingCursor(),
            ],
          ] else if (msg.isStreaming)
            Row(
              children: [
                const _BentoTypingDots(),
                const SizedBox(width: 9),
                Text(
                  '正在思考并生成回复...',
                  style: TextStyle(fontSize: 13, color: dc.textMuted),
                ),
              ],
            ),
          if (!msg.isStreaming && msg.isAborted) ...[
            if (msg.content.isNotEmpty) const SizedBox(height: 8),
            Row(
              key: const ValueKey('message_aborted_notice'),
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  LucideIcons.circleStop,
                  size: 13,
                  color: dc.textMuted,
                ),
                const SizedBox(width: 6),
                Text(
                  '已停止生成',
                  style: TextStyle(fontSize: 12.5, color: dc.textMuted),
                ),
              ],
            ),
          ],
          if (hasError) ...[
            if (msg.content.isNotEmpty) const SizedBox(height: 12),
            _ErrorAlertCard(
              errorMessage: msg.errorMessage!,
              onOpenSettings: widget.onOpenSettings,
            ),
          ],
          if (msg.artifact != null) ...[
            const SizedBox(height: 12),
            _ArtifactEntryCard(
              artifact: msg.artifact!,
              isPreviewing: widget.activeArtifactId != null &&
                  widget.activeArtifactId == msg.artifact!.id,
              onTap: () => widget.onOpenArtifact(msg.artifact!),
            ),
          ],
          if (!msg.isStreaming &&
              (msg.content.isNotEmpty || hasError || msg.isAborted)) ...[
            const SizedBox(height: 10),
            RepaintBoundary(
              child: ValueListenableBuilder<bool>(
                valueListenable: _turnHovered,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        if (msg.content.isNotEmpty) ...[
                          M3eIconButton(
                            icon:
                                _copied ? LucideIcons.check : LucideIcons.copy,
                            tooltip: _copied ? '已复制' : '复制回复',
                            size: 28,
                            iconSize: 14,
                            color: _copied ? dc.successDot : null,
                            onPressed: _copyContent,
                          ),
                          const SizedBox(width: 4),
                        ],
                        M3eIconButton(
                          icon: LucideIcons.refreshCw,
                          tooltip: '重新生成回复',
                          size: 28,
                          iconSize: 14,
                          onPressed: widget.onRegenerate,
                        ),
                        const SizedBox(width: 4),
                        M3eIconButton(
                          icon: LucideIcons.gitBranch,
                          tooltip: '从此处创建分支对话',
                          size: 28,
                          iconSize: 14,
                          onPressed: widget.onBranch,
                        ),
                      ],
                    ),
                    Text(
                      _formatTime(msg.createdAt),
                      style: TextStyle(
                        fontSize: 12,
                        color: dc.textMuted,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                builder: (context, hovered, actionRow) {
                  final showActions = hovered || forceShowActions;
                  return IgnorePointer(
                    ignoring: !showActions,
                    child: AnimatedOpacity(
                      opacity: showActions ? 1.0 : 0.0,
                      duration: DontChatTokens.duration(
                        context,
                        DontChatTokens.fastDuration,
                      ),
                      curve: DontChatTokens.easeOut,
                      child: actionRow,
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 深度思考与工具调用共用的全宽一体化折叠卡片容器。
///
/// 在底部锚定（`AxisDirection.up` / `reverse: true`）的聊天视口中，
/// 用户手动展开或收起卡片时会锚定标题栏的屏幕纵向位置并同步补偿滚动偏移，
/// 使内容自然向下展开/向上收回，避免把标题栏推离当前视野。
class _CollapsibleSlotCard extends StatefulWidget {
  const _CollapsibleSlotCard({
    required this.expanded,
    required this.onToggle,
    required this.title,
    required this.body,
    this.leading,
    this.sizeDuration = DontChatTokens.normalDuration,
    this.sizeCurve = DontChatTokens.easeOut,
    this.bodyKey,
  });

  final bool expanded;
  final VoidCallback onToggle;
  final Widget title;
  final Widget body;
  final Widget? leading;
  final Duration sizeDuration;
  final Curve sizeCurve;
  final Key? bodyKey;

  @override
  State<_CollapsibleSlotCard> createState() => _CollapsibleSlotCardState();
}

class _CollapsibleSlotCardState extends State<_CollapsibleSlotCard>
    with SingleTickerProviderStateMixin {
  final GlobalKey _headerKey = GlobalKey();
  late final AnimationController _controller;
  late CurvedAnimation _sizeAnimation;

  bool _anchoring = false;
  bool _postFrameScheduled = false;
  bool _finishAnchorAfterFrame = false;
  double? _anchorHeaderTop;
  double? _lastAnchoredPixels;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.sizeDuration,
      value: widget.expanded ? 1.0 : 0.0,
    )
      ..addListener(_handleAnimationTick)
      ..addStatusListener(_handleAnimationStatus);
    _sizeAnimation = CurvedAnimation(
      parent: _controller,
      curve: widget.sizeCurve,
      reverseCurve: widget.sizeCurve.flipped,
    );
  }

  @override
  void didUpdateWidget(covariant _CollapsibleSlotCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sizeCurve != widget.sizeCurve) {
      _sizeAnimation.dispose();
      _sizeAnimation = CurvedAnimation(
        parent: _controller,
        curve: widget.sizeCurve,
        reverseCurve: widget.sizeCurve.flipped,
      );
    }

    if (oldWidget.expanded != widget.expanded) {
      final effectiveDuration =
          DontChatTokens.duration(context, widget.sizeDuration);
      _controller.duration = effectiveDuration;
      if (effectiveDuration == Duration.zero) {
        _controller.value = widget.expanded ? 1.0 : 0.0;
        if (_anchoring) {
          _scheduleAnchorCorrection(finishAfter: true);
        }
      } else if (widget.expanded) {
        _controller.forward();
        if (_anchoring) {
          _scheduleAnchorCorrection();
        }
      } else {
        _controller.reverse();
        if (_anchoring) {
          _scheduleAnchorCorrection();
        }
      }
    }
  }

  void _handleTap() {
    // 仅在 reverse: true（AxisDirection.up）视口中记录标题栏锚点，避免内容向上顶开标题
    final scrollable = Scrollable.maybeOf(context);
    if (scrollable != null && scrollable.axisDirection == AxisDirection.up) {
      final headerBox =
          _headerKey.currentContext?.findRenderObject() as RenderBox?;
      if (headerBox != null && headerBox.hasSize) {
        _anchoring = true;
        _finishAnchorAfterFrame = false;
        _anchorHeaderTop = headerBox.localToGlobal(Offset.zero).dy;
        _lastAnchoredPixels = scrollable.position.pixels;
      }
    }
    widget.onToggle();
  }

  void _handleAnimationTick() {
    if (_anchoring) {
      _scheduleAnchorCorrection();
    }
  }

  void _handleAnimationStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed ||
        status == AnimationStatus.dismissed) {
      if (_anchoring) {
        _scheduleAnchorCorrection(finishAfter: true);
      }
      if (mounted) {
        setState(() {});
      }
    }
  }

  void _scheduleAnchorCorrection({bool finishAfter = false}) {
    if (finishAfter) {
      _finishAnchorAfterFrame = true;
    }
    if (_postFrameScheduled) return;
    _postFrameScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _postFrameScheduled = false;
      final shouldFinish = _finishAnchorAfterFrame;
      _finishAnchorAfterFrame = false;
      _applyAnchorCorrection(finishAfter: shouldFinish);
    });
  }

  void _applyAnchorCorrection({required bool finishAfter}) {
    if (!mounted || !_anchoring) return;
    final scrollable = Scrollable.maybeOf(context);
    final headerBox =
        _headerKey.currentContext?.findRenderObject() as RenderBox?;
    if (scrollable == null ||
        scrollable.axisDirection != AxisDirection.up ||
        headerBox == null ||
        !headerBox.hasSize ||
        _anchorHeaderTop == null) {
      _stopAnchoring();
      return;
    }

    final position = scrollable.position;
    // 若用户在动画过程中主动滚动了视口，立即停止锚定，避免抢占滚动
    if (_lastAnchoredPixels != null &&
        (position.pixels - _lastAnchoredPixels!).abs() > 1.0) {
      _stopAnchoring();
      return;
    }

    final currentTop = headerBox.localToGlobal(Offset.zero).dy;
    final delta = _anchorHeaderTop! - currentTop;
    if (delta.abs() > 0.5) {
      final target = (position.pixels + delta).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      );
      if ((target - position.pixels).abs() > 0.5) {
        position.jumpTo(target);
      }
    }
    _lastAnchoredPixels = position.pixels;

    if (finishAfter) {
      _stopAnchoring();
    }
  }

  void _stopAnchoring() {
    _anchoring = false;
    _finishAnchorAfterFrame = false;
    _anchorHeaderTop = null;
    _lastAnchoredPixels = null;
  }

  @override
  void dispose() {
    _sizeAnimation.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    final showBody = widget.expanded || !_controller.isDismissed;
    return Material(
      color: dc.slotBg,
      borderRadius: BorderRadius.circular(DontChatTokens.radiusMd),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            key: _headerKey,
            onTap: _handleTap,
            hoverColor: dc.slotHover,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
              child: Row(
                children: [
                  if (widget.leading != null) ...[
                    widget.leading!,
                    const SizedBox(width: 8),
                  ],
                  Expanded(child: widget.title),
                  const SizedBox(width: 8),
                  AnimatedRotation(
                    turns: widget.expanded ? 0.5 : 0,
                    duration: DontChatTokens.duration(
                      context,
                      DontChatTokens.fastDuration,
                    ),
                    curve: DontChatTokens.spatialDefaultCurve,
                    child: Icon(
                      LucideIcons.chevronDown,
                      size: 14,
                      color: dc.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (showBody)
            SizeTransition(
              sizeFactor: _sizeAnimation,
              alignment: Alignment.topCenter,
              child: Container(
                key: widget.bodyKey,
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(13, 4, 13, 12),
                child: widget.body,
              ),
            ),
        ],
      ),
    );
  }
}

class _ThinkingSlot extends StatelessWidget {
  const _ThinkingSlot({
    required this.thinking,
    required this.expanded,
    required this.isStreaming,
    required this.onToggle,
  });

  final String thinking;
  final bool expanded;
  final bool isStreaming;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    return _CollapsibleSlotCard(
      expanded: expanded,
      onToggle: onToggle,
      bodyKey: const ValueKey('thinking_detail_open'),
      title: Text(
        isStreaming ? '深度思考中...' : '深度思考',
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w500,
          color: dc.textSecondary,
        ),
      ),
      body: DefaultTextStyle.merge(
        style: TextStyle(
          fontSize: 13,
          height: 1.65,
          color: dc.textSecondary,
        ),
        child: MarkdownMessageView(
          data: thinking,
          isStreaming: isStreaming,
        ),
      ),
    );
  }
}

class _ToolPill extends StatefulWidget {
  const _ToolPill({
    super.key,
    required this.tool,
    this.animateEntry = false,
  });

  final ToolCallItem tool;
  final bool animateEntry;

  @override
  State<_ToolPill> createState() => _ToolPillState();
}

class _ToolPillState extends State<_ToolPill> with TickerProviderStateMixin {
  bool _expanded = false;
  bool _reduceMotion = false;
  bool _entryCompleted = false;
  AnimationController? _entryController;
  AnimationController? _runningController;

  @override
  void initState() {
    super.initState();
    _entryCompleted = !widget.animateEntry;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final changed = _reduceMotion != reduceMotion;
    _reduceMotion = reduceMotion;

    // 首次挂载且处于流式输出时播放 M3E 轻弹上浮入场动画
    if (!_entryCompleted && _entryController == null) {
      if (_reduceMotion) {
        _entryCompleted = true;
      } else {
        _entryController = AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 260),
        )
          ..addStatusListener((status) {
            if (status == AnimationStatus.completed && mounted) {
              setState(() => _entryCompleted = true);
            }
          })
          ..forward();
      }
    } else if (changed && _reduceMotion) {
      _entryController?.dispose();
      _entryController = null;
      _entryCompleted = true;
    }

    if (changed || _runningController == null) {
      _syncRunningAnimation();
    }
  }

  @override
  void didUpdateWidget(covariant _ToolPill oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tool.status != widget.tool.status) {
      _syncRunningAnimation();
    }
  }

  void _syncRunningAnimation() {
    if (widget.tool.status == ToolExecutionStatus.running && !_reduceMotion) {
      _runningController ??= AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1400),
      );
      if (!_runningController!.isAnimating) {
        _runningController!.repeat();
      }
    } else {
      // 仅停止动画而不提前 dispose，确保 AnimatedSwitcher 淡出过渡帧中安全可读
      _runningController?.stop();
    }
  }

  @override
  void dispose() {
    _entryController?.dispose();
    _runningController?.dispose();
    super.dispose();
  }

  Widget _buildStatusIndicator(DontChatColors dc) {
    final tool = widget.tool;
    Widget indicator;
    switch (tool.status) {
      case ToolExecutionStatus.running:
        final dot = Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            color: dc.warningDot,
            shape: BoxShape.circle,
          ),
        );
        final runningCtrl = _runningController;
        if (runningCtrl != null && !_reduceMotion) {
          indicator = AnimatedBuilder(
            key: const ValueKey('tool_status_running'),
            animation: runningCtrl,
            child: dot,
            builder: (context, child) {
              final wave = 0.5 - 0.5 * math.cos(runningCtrl.value * math.pi * 2);
              return Transform.scale(
                scale: 0.86 + 0.24 * wave,
                child: Opacity(
                  opacity: 0.45 + 0.55 * wave,
                  child: child,
                ),
              );
            },
          );
        } else {
          indicator = SizedBox(
            key: const ValueKey('tool_status_running'),
            width: 14,
            height: 14,
            child: Center(child: dot),
          );
        }
      case ToolExecutionStatus.completed:
        indicator = Container(
          key: const ValueKey('tool_status_completed'),
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            color: dc.successDot.withValues(alpha: 0.16),
            shape: BoxShape.circle,
          ),
          child: Icon(
            LucideIcons.check,
            size: 9.5,
            color: dc.successDot,
          ),
        );
      case ToolExecutionStatus.failed:
        indicator = Container(
          key: const ValueKey('tool_status_failed'),
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            color: dc.dangerDot.withValues(alpha: 0.16),
            shape: BoxShape.circle,
          ),
          child: Icon(
            LucideIcons.x,
            size: 9.5,
            color: dc.dangerDot,
          ),
        );
    }

    return SizedBox(
      width: 14,
      height: 14,
      child: Center(
        child: AnimatedSwitcher(
          duration: DontChatTokens.duration(
            context,
            DontChatTokens.effectsDefaultDuration,
          ),
          switchInCurve: DontChatTokens.easeSpring,
          switchOutCurve: DontChatTokens.easeOut,
          transitionBuilder: (child, anim) => FadeTransition(
            opacity: anim,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.72, end: 1.0).animate(anim),
              child: child,
            ),
          ),
          child: indicator,
        ),
      ),
    );
  }

  Widget _buildSummaryText(DontChatColors dc) {
    final text = Text(
      widget.tool.summary,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w500,
        color: dc.textSecondary,
      ),
    );

    // 运行态叠加柔和水平扫光（Shimmer），视觉传达“正在执行”
    final runningCtrl = _runningController;
    if (runningCtrl == null ||
        _reduceMotion ||
        widget.tool.status != ToolExecutionStatus.running) {
      return text;
    }

    return AnimatedBuilder(
      animation: runningCtrl,
      child: text,
      builder: (context, child) {
        final sweep = runningCtrl.value * 2.4 - 0.7;
        return ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (bounds) => LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            stops: [
              (sweep - 0.35).clamp(0.0, 1.0),
              sweep.clamp(0.0, 1.0),
              (sweep + 0.35).clamp(0.0, 1.0),
            ],
            colors: [
              dc.textSecondary,
              dc.textPrimary,
              dc.textSecondary,
            ],
          ).createShader(bounds),
          child: child,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    final tool = widget.tool;
    final detailText = (tool.output != null && tool.output!.trim().isNotEmpty)
        ? tool.output!.trim()
        : tool.summary;
    final statusLabel = switch (tool.status) {
      ToolExecutionStatus.running => '运行中',
      ToolExecutionStatus.completed => '已完成',
      ToolExecutionStatus.failed => '执行失败',
    };

    // 与“深度思考”统一采用全宽一体化折叠卡片
    final Widget card = _CollapsibleSlotCard(
      expanded: _expanded,
      onToggle: () => setState(() => _expanded = !_expanded),
      leading: _buildStatusIndicator(dc),
      title: _buildSummaryText(dc),
      sizeDuration: DontChatTokens.spatialDefaultDuration,
      sizeCurve: DontChatTokens.spatialDefaultCurve,
      bodyKey: const ValueKey('tool_detail_open'),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AnimatedSwitcher(
            duration: DontChatTokens.duration(
              context,
              DontChatTokens.effectsFastDuration,
            ),
            child: Text(
              '工具：${tool.name} · $statusLabel',
              key: ValueKey('${tool.name}_$statusLabel'),
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: dc.textMuted,
              ),
            ),
          ),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 180),
            child: SingleChildScrollView(
              child: AnimatedSwitcher(
                duration: DontChatTokens.duration(
                  context,
                  DontChatTokens.effectsDefaultDuration,
                ),
                layoutBuilder: (currentChild, previousChildren) => Stack(
                  alignment: Alignment.topLeft,
                  children: [
                    ...previousChildren,
                    ?currentChild,
                  ],
                ),
                child: Text(
                  detailText,
                  key: ValueKey(detailText.hashCode),
                  style: DontChatTokens.monoStyle(
                    fontSize: 12,
                    height: 1.5,
                    color: dc.textSecondary,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );

    if (_entryCompleted || _entryController == null) {
      return card;
    }

    return AnimatedBuilder(
      animation: _entryController!,
      child: card,
      builder: (context, child) {
        final raw = _entryController!.value;
        final opacity = DontChatTokens.effectsCurve.transform(raw);
        final scale = 0.94 + 0.06 * DontChatTokens.easeSpring.transform(raw);
        final dy = 6.0 * (1.0 - DontChatTokens.spatialDefaultCurve.transform(raw));
        return Opacity(
          opacity: opacity.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, dy),
            child: Transform.scale(
              scale: scale,
              alignment: Alignment.centerLeft,
              child: child,
            ),
          ),
        );
      },
    );
  }
}

/// Hush-style 3-dot breathing indicator matching `.typing-dots` in design/index.html.
class _BentoTypingDots extends StatefulWidget {
  const _BentoTypingDots();

  @override
  State<_BentoTypingDots> createState() => _BentoTypingDotsState();
}

class _BentoTypingDotsState extends State<_BentoTypingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _reduceMotion = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (_reduceMotion) {
      if (_controller.isAnimating) {
        _controller.stop();
      }
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    if (_reduceMotion) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(3, (index) {
          return Padding(
            padding: EdgeInsets.only(right: index == 2 ? 0 : 4),
            child: Opacity(
              opacity: 0.85,
              child: Container(
                width: 5,
                height: 5,
                decoration: BoxDecoration(
                  color: dc.accent,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          );
        }),
      );
    }

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(3, (index) {
            final phase = (_controller.value - index * 0.2) % 1.0;
            final wave = phase < 0.5 ? phase * 2 : (1.0 - phase) * 2;
            final scale = 0.75 + 0.45 * wave;
            final opacity = 0.35 + 0.65 * wave;
            return Padding(
              padding: EdgeInsets.only(right: index == 2 ? 0 : 4),
              child: Transform.scale(
                scale: scale,
                child: Opacity(
                  opacity: opacity,
                  child: Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      color: dc.accent,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
            );
          }),
        );
      },
    );
  }
}

/// Subtle pulsing caret shown at the tail of an actively streaming message.
class _StreamingCursor extends StatefulWidget {
  const _StreamingCursor();

  @override
  State<_StreamingCursor> createState() => _StreamingCursorState();
}

class _StreamingCursorState extends State<_StreamingCursor>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _reduceMotion = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (_reduceMotion) {
      if (_controller.isAnimating) {
        _controller.stop();
      }
      _controller.value = 1.0;
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    return FadeTransition(
      opacity: Tween<double>(begin: 0.2, end: 0.95).animate(_controller),
      child: Container(
        width: 7,
        height: 15,
        decoration: BoxDecoration(
          color: dc.accent,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }
}

/// Dedicated Bento Alert card for assistant/runtime errors with copy & settings actions.
class _ErrorAlertCard extends StatefulWidget {
  const _ErrorAlertCard({
    required this.errorMessage,
    this.onOpenSettings,
  });

  final String errorMessage;
  final VoidCallback? onOpenSettings;

  @override
  State<_ErrorAlertCard> createState() => _ErrorAlertCardState();
}

class _ErrorAlertCardState extends State<_ErrorAlertCard> {
  bool _copied = false;

  Future<void> _copyError() async {
    await Clipboard.setData(ClipboardData(text: widget.errorMessage));
    if (!mounted) return;
    setState(() => _copied = true);
    await Future<void>.delayed(const Duration(seconds: 1));
    if (mounted) setState(() => _copied = false);
  }

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: dc.danger.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(DontChatTokens.radiusMd),
        border: Border.all(color: dc.danger.withValues(alpha: 0.28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(LucideIcons.circleAlert, size: 15, color: dc.dangerFg),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  '生成遇到问题',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: dc.dangerFg,
                  ),
                ),
              ),
              M3ePillButton(
                icon: _copied ? LucideIcons.check : LucideIcons.copy,
                label: _copied ? '已复制' : '复制错误',
                variant: M3eButtonVariant.outlined,
                compact: true,
                onPressed: _copyError,
              ),
              if (widget.onOpenSettings != null) ...[
                const SizedBox(width: 6),
                M3ePillButton(
                  icon: LucideIcons.settings,
                  label: '打开设置',
                  variant: M3eButtonVariant.outlined,
                  compact: true,
                  onPressed: widget.onOpenSettings,
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Text(
            widget.errorMessage,
            style: TextStyle(
              fontSize: 13,
              height: 1.55,
              color: dc.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _ArtifactEntryCard extends StatefulWidget {
  const _ArtifactEntryCard({
    required this.artifact,
    required this.isPreviewing,
    required this.onTap,
  });

  final ArtifactItem artifact;
  final bool isPreviewing;
  final VoidCallback onTap;

  @override
  State<_ArtifactEntryCard> createState() => _ArtifactEntryCardState();
}

class _ArtifactEntryCardState extends State<_ArtifactEntryCard> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  IconData _iconForLanguage(String language) {
    return switch (language.trim().toLowerCase()) {
      'html' || 'htm' => LucideIcons.globe,
      'svg' => LucideIcons.shapes,
      'mermaid' => LucideIcons.gitBranch,
      'markdown' || 'md' => LucideIcons.fileText,
      'sql' || 'json' || 'yaml' || 'yml' => LucideIcons.database,
      'jsx' || 'tsx' || 'react' => LucideIcons.layoutDashboard,
      _ => LucideIcons.codeXml,
    };
  }

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    final active = widget.isPreviewing;
    final fastDuration =
        DontChatTokens.duration(context, DontChatTokens.fastDuration);
    return Semantics(
      button: true,
      selected: active,
      label: widget.artifact.title,
      onTap: widget.onTap,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowHoverHighlight: (v) => setState(() => _hovered = v),
        onFocusChange: (v) => setState(() => _focused = v),
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onTap();
              return null;
            },
          ),
          ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
            onInvoke: (_) {
              widget.onTap();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          onTap: widget.onTap,
          child: AnimatedScale(
            scale: _pressed ? 0.985 : 1.0,
            duration: fastDuration,
            curve: DontChatTokens.easeSpring,
            child: AnimatedContainer(
              duration: fastDuration,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: active
                    ? dc.accentSoft
                    : (_hovered ? dc.slotHover : dc.slotBg),
                borderRadius: BorderRadius.circular(DontChatTokens.radiusMd),
                border: _focused
                    ? Border.all(color: dc.accent, width: 2)
                    : Border.all(
                        color: (active || _hovered) ? dc.accent : dc.dividerSoft,
                      ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: active ? dc.accent : dc.cardBg,
                      borderRadius:
                          BorderRadius.circular(DontChatTokens.radiusSm),
                    ),
                child: Icon(
                  _iconForLanguage(widget.artifact.language),
                  size: 18,
                  color: active ? dc.onAccent : dc.accentFg,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.artifact.title,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: dc.textPrimary,
                      ),
                    ),
                    if (widget.artifact.subtitle != null)
                      Text(
                        widget.artifact.subtitle!,
                        style: TextStyle(fontSize: 12, color: dc.textSecondary),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Text(
                active ? '预览中' : '打开预览 →',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: dc.accentFg,
                ),
              ),
            ],
          ),
            ),
          ),
        ),
      ),
    );
  }
}
