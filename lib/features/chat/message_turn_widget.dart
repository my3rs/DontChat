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
  });

  final ChatMessage message;
  final String modelName;
  final ValueChanged<ArtifactItem> onOpenArtifact;
  final bool isLatest;
  final String? activeArtifactId;
  final VoidCallback? onOpenSettings;
  final VoidCallback? onRegenerate;
  final VoidCallback? onBranch;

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
  bool _hovered = false;
  bool _copied = false;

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
              onEnter: (_) => setState(() => _hovered = true),
              onExit: (_) => setState(() => _hovered = false),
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
                  IgnorePointer(
                    ignoring: !_hovered && !_copied,
                    child: AnimatedOpacity(
                      opacity: (_hovered || _copied) ? 1.0 : 0.0,
                      duration: DontChatTokens.duration(
                        context,
                        DontChatTokens.fastDuration,
                      ),
                      curve: DontChatTokens.easeOut,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          M3eIconButton(
                            icon: _copied ? LucideIcons.check : LucideIcons.copy,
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
  });

  final ChatMessage message;
  final ValueChanged<ArtifactItem> onOpenArtifact;
  final String? activeArtifactId;
  final VoidCallback? onOpenSettings;
  final VoidCallback? onRegenerate;
  final VoidCallback? onBranch;

  @override
  State<_AssistantTurn> createState() => _AssistantTurnState();
}

class _AssistantTurnState extends State<_AssistantTurn> {
  bool _thinkingExpanded = false;
  bool _userToggledThinking = false;
  bool _copied = false;
  bool _turnHovered = false;

  bool _isStreamingThinking(ChatMessage message) =>
      message.isStreaming &&
      message.thinking.isNotEmpty &&
      message.content.isEmpty;

  @override
  void initState() {
    super.initState();
    _thinkingExpanded = _isStreamingThinking(widget.message);
  }

  @override
  void didUpdateWidget(covariant _AssistantTurn oldWidget) {
    super.didUpdateWidget(oldWidget);
    final isStreamingThinking = _isStreamingThinking(widget.message);
    if (oldWidget.message.id != widget.message.id) {
      _userToggledThinking = false;
      _thinkingExpanded = isStreamingThinking;
      return;
    }

    final wasStreamingThinking = _isStreamingThinking(oldWidget.message);
    if (!_userToggledThinking) {
      if (isStreamingThinking && !_thinkingExpanded) {
        _thinkingExpanded = true;
      } else if (wasStreamingThinking && !isStreamingThinking && _thinkingExpanded) {
        _thinkingExpanded = false;
      }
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
    final showActions = _turnHovered || _copied;
    final hasError = msg.errorMessage != null && msg.errorMessage!.isNotEmpty;

    return MouseRegion(
      onEnter: (_) => setState(() => _turnHovered = true),
      onExit: (_) => setState(() => _turnHovered = false),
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
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final tool in msg.toolCalls) _ToolPill(tool: tool),
              ],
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
          if (!msg.isStreaming && (msg.content.isNotEmpty || hasError)) ...[
            const SizedBox(height: 10),
            IgnorePointer(
              ignoring: !showActions,
              child: AnimatedOpacity(
                opacity: showActions ? 1.0 : 0.0,
                duration: DontChatTokens.duration(
                  context,
                  DontChatTokens.fastDuration,
                ),
                curve: DontChatTokens.easeOut,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        if (msg.content.isNotEmpty) ...[
                          M3eIconButton(
                            icon: _copied ? LucideIcons.check : LucideIcons.copy,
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
              ),
            ),
          ],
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
    return Container(
      decoration: BoxDecoration(
        color: dc.slotBg,
        borderRadius: BorderRadius.circular(DontChatTokens.radiusMd),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: onToggle,
            hoverColor: dc.slotHover,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      isStreaming ? '深度思考中...' : '深度思考',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: dc.textSecondary,
                      ),
                    ),
                  ),
                  AnimatedRotation(
                    turns: expanded ? 0.5 : 0,
                    duration: DontChatTokens.duration(
                      context,
                      DontChatTokens.fastDuration,
                    ),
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
          AnimatedSize(
            duration:
                DontChatTokens.duration(context, DontChatTokens.normalDuration),
            curve: DontChatTokens.easeOut,
            alignment: Alignment.topCenter,
            child: expanded
                ? Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(13, 10, 13, 12),
                    child: DefaultTextStyle.merge(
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
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}

class _ToolPill extends StatefulWidget {
  const _ToolPill({required this.tool});

  final ToolCallItem tool;

  @override
  State<_ToolPill> createState() => _ToolPillState();
}

class _ToolPillState extends State<_ToolPill>
    with SingleTickerProviderStateMixin {
  bool _expanded = false;
  bool _hovered = false;
  bool _reduceMotion = false;
  AnimationController? _pulseController;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (_reduceMotion != reduceMotion || _pulseController == null) {
      _reduceMotion = reduceMotion;
      _syncPulse();
    }
  }

  @override
  void didUpdateWidget(covariant _ToolPill oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tool.status != widget.tool.status) {
      _syncPulse();
    }
  }

  void _syncPulse() {
    if (widget.tool.status == ToolExecutionStatus.running && !_reduceMotion) {
      _pulseController ??= AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 900),
      )..repeat(reverse: true);
    } else {
      _pulseController?.dispose();
      _pulseController = null;
    }
  }

  @override
  void dispose() {
    _pulseController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    final tool = widget.tool;
    final dotColor = switch (tool.status) {
      ToolExecutionStatus.running => dc.warningDot,
      ToolExecutionStatus.completed => dc.successDot,
      ToolExecutionStatus.failed => dc.dangerDot,
    };
    final detailText = (tool.output != null && tool.output!.trim().isNotEmpty)
        ? tool.output!.trim()
        : tool.summary;

    Widget statusDot = Container(
      width: 6,
      height: 6,
      decoration: BoxDecoration(
        color: dotColor,
        shape: BoxShape.circle,
      ),
    );
    if (_pulseController != null) {
      statusDot = FadeTransition(
        opacity: Tween<double>(begin: 0.3, end: 1.0).animate(_pulseController!),
        child: statusDot,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            onTap: () => setState(() => _expanded = !_expanded),
            child: AnimatedContainer(
              duration:
                  DontChatTokens.duration(context, DontChatTokens.fastDuration),
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
              decoration: BoxDecoration(
                color: _hovered || _expanded ? dc.slotHover : dc.slotBg,
                borderRadius: BorderRadius.circular(DontChatTokens.radiusSm),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  statusDot,
                  const SizedBox(width: 7),
                  Flexible(
                    child: Text(
                      tool.summary,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, color: dc.textSecondary),
                    ),
                  ),
                  const SizedBox(width: 6),
                  AnimatedRotation(
                    turns: _expanded ? 0.5 : 0,
                    duration: DontChatTokens.duration(
                      context,
                      DontChatTokens.fastDuration,
                    ),
                    child: Icon(
                      LucideIcons.chevronDown,
                      size: 12,
                      color: dc.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration:
              DontChatTokens.duration(context, DontChatTokens.normalDuration),
          curve: DontChatTokens.easeOut,
          alignment: Alignment.topLeft,
          child: _expanded
              ? Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(top: 6),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: dc.slotBg,
                    borderRadius: BorderRadius.circular(DontChatTokens.radiusSm),
                    border: Border.all(color: dc.dividerSoft),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '工具：${tool.name} · ${switch (tool.status) {
                          ToolExecutionStatus.running => '运行中',
                          ToolExecutionStatus.completed => '已完成',
                          ToolExecutionStatus.failed => '执行失败',
                        }}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: dc.textMuted,
                        ),
                      ),
                      const SizedBox(height: 6),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 180),
                        child: SingleChildScrollView(
                          child: Text(
                            detailText,
                            style: DontChatTokens.monoStyle(
                              fontSize: 12,
                              height: 1.5,
                              color: dc.textSecondary,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              : const SizedBox.shrink(),
        ),
      ],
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
