import 'package:flutter/rendering.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/dontchat_colors.dart';
import '../../core/theme/dontchat_theme.dart';
import '../../core/widgets/m3e_widgets.dart';
import '../../models/chat_models.dart';

/// 消息视口的对外控制器，仅暴露领域语义操作，隐藏底层滚动坐标系细节。
class ChatMessageViewportController {
  _ChatMessageViewportState? _state;

  void _attach(_ChatMessageViewportState state) {
    _state = state;
  }

  void _detach(_ChatMessageViewportState state) {
    if (_state == state) {
      _state = null;
    }
  }

  /// 将视口定位到最新消息底部。
  void scrollToBottom({bool animate = true}) {
    _state?._scrollToBottom(animate: animate);
  }
}

/// 声明式底部锚定的聊天消息视口。
///
/// 架构不变式：
/// 1. 使用 `CustomScrollView(reverse: true)` 使 `offset == 0` 恒定代表最新消息底部，
///    打开或切换任意长度的对话均在首帧 O(1) 精准定位到底部，零闪烁、零估算竞态。
/// 2. 短对话（消息数不超过阈值）配合 `Align(topCenter)` + `shrinkWrap: true`，
///    不足一屏时从顶部自然向下排布，超过一屏后无缝过渡到底部锚定。
/// 3. 调用方应传入 `ValueKey(thread.id)`，利用框架生命周期隔离各会话的视口状态。
class ChatMessageViewport extends StatefulWidget {
  const ChatMessageViewport({
    super.key,
    required this.messages,
    required this.itemBuilder,
    this.controller,
    this.onSelectionChanged,
  });

  final List<ChatMessage> messages;
  final Widget Function(BuildContext context, ChatMessage message, int index)
      itemBuilder;
  final ChatMessageViewportController? controller;
  final ValueChanged<SelectedContent?>? onSelectionChanged;

  @override
  State<ChatMessageViewport> createState() => _ChatMessageViewportState();
}

class _ChatMessageViewportState extends State<ChatMessageViewport> {
  /// 短对话启用 shrinkWrap 以实现不足一屏时顶部对齐的消息数与字符数上限。
  /// 一旦消息数/总字数超出阈值，或首帧实测内容已超出一屏可滚动，立即切回标准 O(1) RenderViewport。
  static const int _shrinkWrapThreshold = 12;
  static const int _shrinkWrapCharThreshold = 1200;
  static const int _shrinkWrapNewlineThreshold = 22;

  /// 距底部超过该阈值（像素）时展示“回到底部”悬浮按钮。
  static const double _showScrollToBottomThreshold = 120.0;

  /// 距底部不超过该阈值（像素）时，新消息/流式增长会以 M3E 曲线平滑吸附回底。
  static const double _autoFollowSnapThreshold = 80.0;

  /// 滚动期间重新采样用户消息全局坐标的最小位移步长（像素），避免 120Hz 每微米重复矩阵换算。
  static const double _activeTurnMeasureStep = 12.0;

  static final RegExp _whitespaceRe = RegExp(r'\s+');

  final ScrollController _scrollController = ScrollController();
  final Map<String, GlobalKey> _turnKeys = {};

  /// 使用 ValueNotifier 局部驱动悬浮按钮与右侧导航轨，避免滚动期间 setState 重建整个视口
  final ValueNotifier<bool> _showScrollToBottom = ValueNotifier<bool>(false);
  final ValueNotifier<int> _activeTurnIndex = ValueNotifier<int>(0);

  List<ChatMessage> _userMessages = const [];
  List<String> _userTurnLabels = const [];
  bool _confirmedScrollable = false;
  double _lastMeasuredScrollPixels = 0.0;
  bool _playedEntryGlide = false;
  int _lastTailSignature = 0;

  @override
  void initState() {
    super.initState();
    _syncUserMessages(resetActiveToLatest: true);
    _lastTailSignature = _computeTailSignature(widget.messages);
    _scrollController.addListener(_handleScroll);
    widget.controller?._attach(this);
    // 2B 风格：打开或切换长会话时，以 M3E Spatial 曲线轻柔滑入最新消息底部
    if (widget.messages.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _promoteToStandardViewportIfOverflowing();
        _playEntryGlideIfNeeded();
      });
    }
  }

  /// 判断消息内容在静态估算下是否已必然超出一屏高度（无需启用昂贵的 shrinkWrap 视口）
  static bool _isStaticallyOverflowing(List<ChatMessage> messages) {
    if (messages.length > _shrinkWrapThreshold) return true;
    var totalChars = 0;
    var totalNewlines = 0;
    for (final m in messages) {
      final text = m.content;
      totalChars += text.length;
      if (totalChars > _shrinkWrapCharThreshold) return true;
      for (var i = 0; i < text.length; i++) {
        if (text.codeUnitAt(i) == 0x0A) {
          totalNewlines++;
          if (totalNewlines > _shrinkWrapNewlineThreshold) return true;
        }
      }
    }
    return false;
  }

  /// 若首帧测量发现实际内容已超出一屏（maxScrollExtent > 0），切回标准高性能 RenderViewport
  void _promoteToStandardViewportIfOverflowing() {
    if (_confirmedScrollable || !mounted || !_scrollController.hasClients) {
      return;
    }
    if (_scrollController.position.maxScrollExtent > 0.5) {
      setState(() => _confirmedScrollable = true);
    }
  }

  static int _computeTailSignature(List<ChatMessage> messages) {
    if (messages.isEmpty) return 0;
    final last = messages.last;
    var toolSig = 0;
    for (final tc in last.toolCalls) {
      toolSig = toolSig * 31 +
          tc.id.hashCode +
          tc.status.index * 17 +
          (tc.output?.length ?? 0);
    }
    return messages.length * 1000003 +
        last.content.length +
        last.thinking.length +
        (last.errorMessage?.length ?? 0) +
        toolSig;
  }

  void _playEntryGlideIfNeeded() {
    if (_playedEntryGlide || !mounted || !_scrollController.hasClients) return;
    _playedEntryGlide = true;
    if (MediaQuery.disableAnimationsOf(context)) return;

    final maxExtent = _scrollController.position.maxScrollExtent;
    // 仅对可滚动会话执行轻柔入场滑入，不影响短对话顶部对齐
    if (maxExtent <= 24.0 || _scrollController.position.pixels > 1.0) return;

    final startOffset = maxExtent < 40.0 ? maxExtent : 40.0;
    _scrollController.jumpTo(startOffset);
    _scrollController.animateTo(
      0.0,
      duration: DontChatTokens.spatialDefaultDuration,
      curve: DontChatTokens.spatialDefaultCurve,
    );
  }

  @override
  void didUpdateWidget(covariant ChatMessageViewport oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?._detach(this);
      widget.controller?._attach(this);
    }
    if (widget.messages.length < oldWidget.messages.length) {
      _confirmedScrollable = false;
    }
    final prevUserCount = _userMessages.length;
    _syncUserMessages(resetActiveToLatest: false);
    // 有新用户消息加入且当前位于底部时，自动将导航轨高亮推进到最新一轮
    if (_userMessages.length > prevUserCount && !_showScrollToBottom.value) {
      _activeTurnIndex.value = _userMessages.length - 1;
    } else if (_userMessages.isEmpty) {
      _activeTurnIndex.value = 0;
    } else if (_activeTurnIndex.value >= _userMessages.length) {
      _activeTurnIndex.value = _userMessages.length - 1;
    }

    // 流式输出/新消息/工具调用更新时，若处于底部吸附区内则以 M3E 曲线平滑跟滚回底
    final nextTailSignature = _computeTailSignature(widget.messages);
    if (nextTailSignature != _lastTailSignature) {
      _lastTailSignature = nextTailSignature;
      if (!_confirmedScrollable) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _promoteToStandardViewportIfOverflowing();
        });
      }
      if (_scrollController.hasClients) {
        final offset = _scrollController.position.pixels;
        if (offset > 1.0 && offset <= _autoFollowSnapThreshold) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted || !_scrollController.hasClients) return;
            final current = _scrollController.position.pixels;
            if (current > 1.0 && current <= _autoFollowSnapThreshold) {
              _scrollToBottom(animate: true);
            }
          });
        }
      }
    }
  }

  @override
  void dispose() {
    widget.controller?._detach(this);
    _scrollController.removeListener(_handleScroll);
    _scrollController.dispose();
    _showScrollToBottom.dispose();
    _activeTurnIndex.dispose();
    super.dispose();
  }

  static String _buildTruncatedTurnLabel(int index, String raw) {
    // 仅截取头部前 80 个字符压缩空白，避免用户粘贴超长代码/日志时对数万字符执行正则替换
    final head = raw.length > 80 ? raw.substring(0, 80) : raw;
    final singleLine = head.replaceAll(_whitespaceRe, ' ').trim();
    final clipped =
        singleLine.length > 28 ? '${singleLine.substring(0, 28)}…' : singleLine;
    return '${index + 1}. $clipped';
  }

  void _syncUserMessages({required bool resetActiveToLatest}) {
    final users = <ChatMessage>[];
    final userIds = <String>{};
    for (final m in widget.messages) {
      if (m.role == MessageRole.user) {
        users.add(m);
        userIds.add(m.id);
      }
    }
    _userMessages = users;
    _userTurnLabels = [
      for (var i = 0; i < users.length; i++)
        _buildTruncatedTurnLabel(i, users[i].content),
    ];
    // 清理已移除消息的 GlobalKey，避免长期会话产生残留引用
    _turnKeys.removeWhere((id, _) => !userIds.contains(id));

    if (resetActiveToLatest) {
      _activeTurnIndex.value = _userMessages.isEmpty ? 0 : _userMessages.length - 1;
    }
  }

  void _handleScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    // reverse: true 坐标系下，pixels 即距最新消息底部的精确距离
    final distanceFromBottom = pos.pixels.clamp(0.0, double.infinity);
    final nextShowBtn = distanceFromBottom > _showScrollToBottomThreshold;
    if (nextShowBtn != _showScrollToBottom.value) {
      _showScrollToBottom.value = nextShowBtn;
    }

    // 滚动位移达到步长或抵达首尾边界时才重新测量可见用户消息坐标，降低 120Hz 滚动 CPU 开销
    final movedEnough =
        (pos.pixels - _lastMeasuredScrollPixels).abs() >= _activeTurnMeasureStep;
    final atEdge = pos.pixels <= 1.0 || pos.pixels >= pos.maxScrollExtent - 1.0;
    if (movedEnough || atEdge) {
      _lastMeasuredScrollPixels = pos.pixels;
      final nextActive = _computeActiveTurnIndex();
      if (nextActive != _activeTurnIndex.value) {
        _activeTurnIndex.value = nextActive;
      }
    }
  }

  int _computeActiveTurnIndex() {
    if (_userMessages.isEmpty) return 0;
    int? lastAboveAnchor;
    int? firstVisible;
    for (var i = 0; i < _userMessages.length; i++) {
      final ctx = _turnKeys[_userMessages[i].id]?.currentContext;
      if (ctx == null) continue;
      final box = ctx.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) continue;
      final dy = box.localToGlobal(Offset.zero).dy;
      firstVisible ??= i;
      if (dy <= 180) {
        lastAboveAnchor = i;
      }
    }
    return lastAboveAnchor ?? firstVisible ?? _activeTurnIndex.value;
  }

  void _scrollToBottom({bool animate = true}) {
    if (!_scrollController.hasClients) return;
    if (animate && !MediaQuery.disableAnimationsOf(context)) {
      _scrollController.animateTo(
        0.0,
        duration: DontChatTokens.spatialDefaultDuration,
        curve: DontChatTokens.spatialDefaultCurve,
      );
    } else {
      _scrollController.jumpTo(0.0);
    }
    if (_showScrollToBottom.value) {
      _showScrollToBottom.value = false;
    }
  }

  void _scrollToMessage(String id, int index) {
    _activeTurnIndex.value = index;
    final ctx = _turnKeys[id]?.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        duration:
            DontChatTokens.duration(context, DontChatTokens.normalDuration),
        curve: DontChatTokens.easeOut,
        alignment: 0.08,
      );
      return;
    }

    // 长对话懒加载兜底：按倒序坐标系估算偏移量，待目标节点构建后再精准对齐
    if (!_scrollController.hasClients) return;
    final total = _userMessages.length;
    final reverseRatio =
        total <= 1 ? 0.0 : ((total - 1 - index) / (total - 1)).clamp(0.0, 1.0);
    final maxExtent = _scrollController.position.maxScrollExtent;
    final estimated = (maxExtent * reverseRatio).clamp(0.0, maxExtent);
    _scrollController.jumpTo(estimated);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final retryCtx = _turnKeys[id]?.currentContext;
      if (retryCtx != null && mounted) {
        Scrollable.ensureVisible(
          retryCtx,
          duration:
              DontChatTokens.duration(context, DontChatTokens.normalDuration),
          curve: DontChatTokens.easeOut,
          alignment: 0.08,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    final count = widget.messages.length;
    final useShrinkWrap =
        !_confirmedScrollable && !_isStaticallyOverflowing(widget.messages);

    return Stack(
      children: [
        SelectionArea(
          onSelectionChanged: widget.onSelectionChanged,
          child: Align(
            alignment: Alignment.topCenter,
            child: CustomScrollView(
              controller: _scrollController,
              reverse: true,
              shrinkWrap: useShrinkWrap,
              slivers: [
                // reverse: true 中列表开头位于视觉底部，为悬浮输入框预留空间
                const SliverPadding(padding: EdgeInsets.only(bottom: 176)),
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 36),
                  sliver: SliverList.separated(
                    itemCount: count,
                    separatorBuilder: (_, _) => const SizedBox(height: 24),
                    itemBuilder: (context, revIndex) {
                      final index = count - 1 - revIndex;
                      final msg = widget.messages[index];
                      // 仅为需要轮次定位跳转的 user 消息分配 GlobalKey，其余使用轻量 ValueKey
                      final Key itemKey = msg.role == MessageRole.user
                          ? _turnKeys.putIfAbsent(msg.id, () => GlobalKey())
                          : ValueKey<String>(msg.id);
                      return Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 740),
                          child: KeyedSubtree(
                            key: itemKey,
                            child: widget.itemBuilder(context, msg, index),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                // 视觉顶部留白
                const SliverPadding(padding: EdgeInsets.only(top: 24)),
              ],
            ),
          ),
        ),
        if (_userMessages.isNotEmpty)
          Positioned(
            right: 14,
            top: 0,
            bottom: 120,
            child: RepaintBoundary(
              child: ValueListenableBuilder<int>(
                valueListenable: _activeTurnIndex,
                builder: (context, activeIndex, _) {
                  return _TurnNavigationRail(
                    turns: _userMessages,
                    labels: _userTurnLabels,
                    activeIndex: activeIndex,
                    onJump: _scrollToMessage,
                  );
                },
              ),
            ),
          ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 138,
          child: RepaintBoundary(
            child: ValueListenableBuilder<bool>(
              valueListenable: _showScrollToBottom,
              child: Center(
                child: M3eIconButton(
                  icon: LucideIcons.arrowDown,
                  tooltip: '回到底部',
                  variant: M3eIconButtonVariant.outlined,
                  size: 34,
                  iconSize: 16,
                  backgroundColor: dc.cardBg,
                  hoverBackgroundColor: dc.slotBg,
                  borderColor: dc.divider,
                  boxShadow: [
                    BoxShadow(
                      color: dc.popoverShadowColor,
                      blurRadius: 14,
                      offset: const Offset(0, 4),
                    ),
                  ],
                  onPressed: () => _scrollToBottom(animate: true),
                ),
              ),
              builder: (context, showBtn, buttonChild) {
                return IgnorePointer(
                  ignoring: !showBtn,
                  child: AnimatedOpacity(
                    opacity: showBtn ? 1.0 : 0.0,
                    duration: DontChatTokens.duration(
                      context,
                      DontChatTokens.fastDuration,
                    ),
                    curve: DontChatTokens.easeOut,
                    child: AnimatedScale(
                      scale: showBtn ? 1.0 : 0.85,
                      duration: DontChatTokens.duration(
                        context,
                        DontChatTokens.fastDuration,
                      ),
                      curve: DontChatTokens.easeOut,
                      child: buttonChild,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

/// 右侧轮次导航轨：悬浮横向刻度线（12x4 -> 18x4 激活态）。
class _TurnNavigationRail extends StatelessWidget {
  const _TurnNavigationRail({
    required this.turns,
    required this.labels,
    required this.activeIndex,
    required this.onJump,
  });

  final List<ChatMessage> turns;
  final List<String> labels;
  final int activeIndex;
  final void Function(String id, int index) onJump;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SizedBox(
        width: 24,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < turns.length; i++)
              _TurnTick(
                label: i < labels.length ? labels[i] : '${i + 1}.',
                active: i == activeIndex,
                onTap: () => onJump(turns[i].id, i),
              ),
          ],
        ),
      ),
    );
  }
}

class _TurnTick extends StatefulWidget {
  const _TurnTick({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  State<_TurnTick> createState() => _TurnTickState();
}

class _TurnTickState extends State<_TurnTick> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    final highlighted = widget.active || _hovered;
    return Tooltip(
      message: widget.label,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: AnimatedContainer(
              duration:
                  DontChatTokens.duration(context, DontChatTokens.fastDuration),
              curve: DontChatTokens.easeSpring,
              width: highlighted ? 18 : 12,
              height: 4,
              decoration: BoxDecoration(
                color: highlighted ? dc.accent : dc.divider,
                borderRadius: BorderRadius.circular(DontChatTokens.radiusPill),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
