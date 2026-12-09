import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

import '../../core/theme/dontchat_colors.dart';
import '../../core/theme/dontchat_theme.dart';
import '../../core/widgets/bento_pill_segment_bar.dart';
import '../../core/widgets/m3e_widgets.dart';
import '../../models/chat_models.dart';
import '../../state/app_state.dart';
import '../command_palette/command_palette_dialog.dart';

class SidebarView extends ConsumerWidget {
  const SidebarView({
    super.key,
    this.forceCollapsed = false,
    this.expandedWidth,
    this.animateWidth = true,
  });

  final bool forceCollapsed;
  final double? expandedWidth;
  final bool animateWidth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dc = context.dc;
    final state = ref.watch(appStateProvider);
    final notifier = ref.read(appStateProvider.notifier);
    final collapsed = forceCollapsed || state.sidebarCollapsed;
    final targetWidth = collapsed
        ? DontChatTokens.sidebarCollapsedWidth
        : (expandedWidth ?? DontChatTokens.sidebarExpandedWidth);

    final isSettingsOpen = state.mainViewMode == MainViewMode.settings;

    void handleToggleCollapse() {
      if (forceCollapsed) {
        notifier.closeArtifactPanel();
        if (state.sidebarCollapsed) {
          notifier.toggleSidebar();
        }
        return;
      }
      notifier.toggleSidebar();
    }

    return AnimatedContainer(
      duration: animateWidth
          ? DontChatTokens.duration(context, DontChatTokens.normalDuration)
          : Duration.zero,
      curve: DontChatTokens.easeOut,
      width: targetWidth,
      decoration: BoxDecoration(
        color: dc.sidebarBg,
        border: Border(right: BorderSide(color: dc.divider)),
      ),
      child: ClipRect(
        child: OverflowBox(
          alignment: Alignment.topLeft,
          minWidth: targetWidth,
          maxWidth: targetWidth,
          child: Column(
            children: [
              _SidebarTopBar(
                collapsed: collapsed,
                onNewChat: notifier.createNewThread,
                onToggleCollapse: handleToggleCollapse,
              ),
              if (!collapsed) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 2, 10, 8),
                  child: _SidebarSearchInput(
                    value: state.searchQuery,
                    onChanged: notifier.setSearchQuery,
                    onTapKbd: () => showCommandPalette(context),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                  child: BentoPillSegmentBar<ThreadFilter>(
                    inSidebar: true,
                    selected: state.threadFilter,
                    onChanged: notifier.setThreadFilter,
                    items: const [
                      (ThreadFilter.all, '全部'),
                      (ThreadFilter.favorited, '收藏'),
                      (ThreadFilter.agent, '助手'),
                    ],
                  ),
                ),
              ],
              Expanded(
                child: _ThreadList(
                  threads: state.filteredThreads,
                  activeId: isSettingsOpen ? '' : state.activeThreadId,
                  collapsed: collapsed,
                  canDelete: state.threads.length > 1,
                  onSelect: notifier.selectThread,
                  onToggleFavorite: notifier.toggleFavoriteThread,
                  onBranch: notifier.branchThread,
                  onDelete: notifier.deleteThread,
                  onNewChat: notifier.createNewThread,
                ),
              ),
              _SidebarFooter(
                collapsed: collapsed,
                isSettingsOpen: isSettingsOpen,
                onOpenSettings: () => notifier.openSettings(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SidebarTopBar extends StatelessWidget {
  const _SidebarTopBar({
    required this.collapsed,
    required this.onNewChat,
    required this.onToggleCollapse,
  });

  final bool collapsed;
  final VoidCallback onNewChat;
  final VoidCallback onToggleCollapse;

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    if (collapsed) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            height: 40,
            width: double.infinity,
            child: _SidebarWindowDragArea(),
          ),
          M3eIconButton(
            icon: LucideIcons.panelLeft,
            tooltip: '展开侧边栏',
            size: 30,
            iconSize: 16,
            restRadius: DontChatTokens.radiusSm,
            hoverBackgroundColor: dc.sidebarHover,
            onPressed: onToggleCollapse,
          ),
          const SizedBox(height: 6),
          M3eIconButton(
            icon: LucideIcons.plus,
            tooltip: '新建对话 (⌘N)',
            size: 30,
            iconSize: 16,
            restRadius: DontChatTokens.radiusSm,
            hoverBackgroundColor: dc.sidebarHover,
            onPressed: onNewChat,
          ),
          const SizedBox(height: 10),
        ],
      );
    }

    return SizedBox(
      height: 54,
      child: Padding(
        padding: const EdgeInsets.only(left: 78, right: 10),
        child: Row(
          children: [
            const Expanded(
              child: SizedBox(
                height: 54,
                child: _SidebarWindowDragArea(),
              ),
            ),
            M3eIconButton(
              icon: LucideIcons.plus,
              tooltip: '新建对话 (⌘N)',
              size: 30,
              iconSize: 16,
              restRadius: DontChatTokens.radiusSm,
              hoverBackgroundColor: dc.sidebarHover,
              onPressed: onNewChat,
            ),
            const SizedBox(width: 2),
            M3eIconButton(
              icon: LucideIcons.panelLeft,
              tooltip: '收起侧边栏',
              size: 30,
              iconSize: 16,
              restRadius: DontChatTokens.radiusSm,
              hoverBackgroundColor: dc.sidebarHover,
              onPressed: onToggleCollapse,
            ),
          ],
        ),
      ),
    );
  }
}

class _SidebarWindowDragArea extends StatelessWidget {
  const _SidebarWindowDragArea();

  void _startDrag() {
    if (Platform.isMacOS || Platform.isWindows || Platform.isLinux) {
      try {
        WindowManager.instance.getCurrent()?.startDragging();
      } catch (_) {}
    }
  }

  void _toggleMaximize() {
    if (Platform.isMacOS || Platform.isWindows || Platform.isLinux) {
      try {
        final window = WindowManager.instance.getCurrent();
        if (window == null) return;
        if (window.isMaximized) {
          window.unmaximize();
        } else {
          window.maximize();
        }
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onPanStart: (_) => _startDrag(),
      onDoubleTap: _toggleMaximize,
    );
  }
}

class _SidebarSearchInput extends StatefulWidget {
  const _SidebarSearchInput({
    required this.value,
    required this.onChanged,
    required this.onTapKbd,
  });

  final String value;
  final ValueChanged<String> onChanged;
  final VoidCallback onTapKbd;

  @override
  State<_SidebarSearchInput> createState() => _SidebarSearchInputState();
}

class _SidebarSearchInputState extends State<_SidebarSearchInput> {
  late final TextEditingController _controller;
  final _focusNode = FocusNode();
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.value);
    _focusNode.addListener(() {
      if (mounted) setState(() => _focused = _focusNode.hasFocus);
    });
  }

  @override
  void didUpdateWidget(covariant _SidebarSearchInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != _controller.text) {
      _controller.value = TextEditingValue(
        text: widget.value,
        selection: TextSelection.collapsed(offset: widget.value.length),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    final hasQuery = widget.value.isNotEmpty;
    return AnimatedContainer(
      duration: DontChatTokens.duration(context, DontChatTokens.fastDuration),
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: dc.cardBg,
        borderRadius: BorderRadius.circular(DontChatTokens.radiusSm),
        border: Border.all(
          color: _focused ? dc.accent : dc.accent.withValues(alpha: 0),
        ),
        boxShadow: _focused
            ? [BoxShadow(color: dc.accentSoft, spreadRadius: 3)]
            : null,
      ),
      child: Row(
        children: [
          Icon(LucideIcons.search, size: 15, color: dc.textMuted),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _controller,
              focusNode: _focusNode,
              onChanged: widget.onChanged,
              style: TextStyle(fontSize: 13, color: dc.textPrimary),
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                hintText: '搜索会话或消息...',
                hintStyle: TextStyle(fontSize: 13, color: dc.textMuted),
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
          if (hasQuery)
            Tooltip(
              message: '清除搜索',
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: () {
                    _controller.clear();
                    widget.onChanged('');
                  },
                  child: Container(
                    width: 20,
                    height: 20,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: dc.slotBg,
                      borderRadius:
                          BorderRadius.circular(DontChatTokens.radiusPill),
                    ),
                    child: Icon(
                      LucideIcons.x,
                      size: 12,
                      color: dc.textSecondary,
                    ),
                  ),
                ),
              ),
            )
          else
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: widget.onTapKbd,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(
                    color: dc.slotBg,
                    borderRadius:
                        BorderRadius.circular(DontChatTokens.radiusBadge),
                  ),
                  child: Text(
                    '⌘K',
                    style: TextStyle(fontSize: 11, color: dc.textMuted),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ThreadList extends StatelessWidget {
  const _ThreadList({
    required this.threads,
    required this.activeId,
    required this.collapsed,
    required this.canDelete,
    required this.onSelect,
    required this.onToggleFavorite,
    required this.onBranch,
    required this.onDelete,
    required this.onNewChat,
  });

  final List<ConversationThread> threads;
  final String activeId;
  final bool collapsed;
  final bool canDelete;
  final ValueChanged<String> onSelect;
  final ValueChanged<String> onToggleFavorite;
  final ValueChanged<String> onBranch;
  final ValueChanged<String> onDelete;
  final VoidCallback onNewChat;

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    if (threads.isEmpty) {
      if (collapsed) return const SizedBox.shrink();
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                LucideIcons.messageSquare,
                size: 22,
                color: dc.textMuted.withValues(alpha: 0.7),
              ),
              const SizedBox(height: 8),
              Text(
                '暂无匹配的会话',
                style: TextStyle(fontSize: 12.5, color: dc.textMuted),
              ),
              const SizedBox(height: 12),
              M3ePillButton(
                label: '新建对话',
                icon: LucideIcons.plus,
                variant: M3eButtonVariant.tonal,
                compact: true,
                onPressed: onNewChat,
              ),
            ],
          ),
        ),
      );
    }

    final now = DateTime.now();
    final yesterday = now.subtract(const Duration(days: 1));
    final todayThreads = <ConversationThread>[];
    final yesterdayThreads = <ConversationThread>[];
    final earlierThreads = <ConversationThread>[];
    for (final t in threads) {
      if (t.updatedAt.year == now.year &&
          t.updatedAt.month == now.month &&
          t.updatedAt.day == now.day) {
        todayThreads.add(t);
      } else if (t.updatedAt.year == yesterday.year &&
          t.updatedAt.month == yesterday.month &&
          t.updatedAt.day == yesterday.day) {
        yesterdayThreads.add(t);
      } else {
        earlierThreads.add(t);
      }
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(8, 2, 8, 10),
      children: [
        if (todayThreads.isNotEmpty) ...[
          if (!collapsed) _groupLabel(context, '今天'),
          for (final t in todayThreads)
            _ThreadItemTile(
              thread: t,
              selected: activeId.isNotEmpty && t.id == activeId,
              collapsed: collapsed,
              canDelete: canDelete,
              onTap: () => onSelect(t.id),
              onToggleFavorite: () => onToggleFavorite(t.id),
              onBranch: () => onBranch(t.id),
              onDelete: () => onDelete(t.id),
            ),
        ],
        if (yesterdayThreads.isNotEmpty) ...[
          if (!collapsed) _groupLabel(context, '昨天'),
          for (final t in yesterdayThreads)
            _ThreadItemTile(
              thread: t,
              selected: activeId.isNotEmpty && t.id == activeId,
              collapsed: collapsed,
              canDelete: canDelete,
              onTap: () => onSelect(t.id),
              onToggleFavorite: () => onToggleFavorite(t.id),
              onBranch: () => onBranch(t.id),
              onDelete: () => onDelete(t.id),
            ),
        ],
        if (earlierThreads.isNotEmpty) ...[
          if (!collapsed) _groupLabel(context, '更早'),
          for (final t in earlierThreads)
            _ThreadItemTile(
              thread: t,
              selected: activeId.isNotEmpty && t.id == activeId,
              collapsed: collapsed,
              canDelete: canDelete,
              onTap: () => onSelect(t.id),
              onToggleFavorite: () => onToggleFavorite(t.id),
              onBranch: () => onBranch(t.id),
              onDelete: () => onDelete(t.id),
            ),
        ],
      ],
    );
  }

  Widget _groupLabel(BuildContext context, String label) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 4),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: context.dc.textMuted,
        ),
      ),
    );
  }
}

enum _ThreadMenuAction { toggleFavorite, branch, delete }

class _ThreadItemTile extends StatefulWidget {
  const _ThreadItemTile({
    required this.thread,
    required this.selected,
    required this.collapsed,
    required this.canDelete,
    required this.onTap,
    required this.onToggleFavorite,
    required this.onBranch,
    required this.onDelete,
  });

  final ConversationThread thread;
  final bool selected;
  final bool collapsed;
  final bool canDelete;
  final VoidCallback onTap;
  final VoidCallback onToggleFavorite;
  final VoidCallback onBranch;
  final VoidCallback onDelete;

  @override
  State<_ThreadItemTile> createState() => _ThreadItemTileState();
}

class _ThreadItemTileState extends State<_ThreadItemTile> {
  bool _hovered = false;
  bool _focused = false;

  String _avatarChar() {
    final spec = widget.thread.modelSpec ?? '';
    if (spec.startsWith('anthropic')) return 'C';
    if (spec.startsWith('google')) return 'G';
    if (spec.startsWith('openai')) return 'O';
    if (spec.startsWith('ollama')) return 'L';
    return 'A';
  }

  String _formatTime(DateTime dt) {
    final now = DateTime.now();
    if (dt.year == now.year && dt.month == now.month && dt.day == now.day) {
      final hh = dt.hour.toString().padLeft(2, '0');
      final mm = dt.minute.toString().padLeft(2, '0');
      return '$hh:$mm';
    }
    final yesterday = now.subtract(const Duration(days: 1));
    if (dt.year == yesterday.year &&
        dt.month == yesterday.month &&
        dt.day == yesterday.day) {
      return '昨天';
    }
    return '${dt.month.toString().padLeft(2, '0')}/${dt.day.toString().padLeft(2, '0')}';
  }

  Future<void> _showContextMenu(
    BuildContext context,
    Offset globalPosition,
  ) async {
    final dc = context.dc;
    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (overlay == null) return;

    final action = await showMenu<_ThreadMenuAction>(
      context: context,
      color: dc.cardBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(DontChatTokens.radiusMd),
        side: BorderSide(color: dc.divider),
      ),
      position: RelativeRect.fromRect(
        Rect.fromLTWH(globalPosition.dx, globalPosition.dy, 1, 1),
        Offset.zero & overlay.size,
      ),
      items: [
        PopupMenuItem<_ThreadMenuAction>(
          value: _ThreadMenuAction.toggleFavorite,
          height: 36,
          child: Row(
            children: [
              Icon(
                widget.thread.favorited
                    ? LucideIcons.starOff
                    : LucideIcons.star,
                size: 14,
                color: dc.textSecondary,
              ),
              const SizedBox(width: 8),
              Text(
                widget.thread.favorited ? '取消收藏' : '收藏会话',
                style: TextStyle(fontSize: 13, color: dc.textPrimary),
              ),
            ],
          ),
        ),
        PopupMenuItem<_ThreadMenuAction>(
          value: _ThreadMenuAction.branch,
          enabled: widget.thread.messages.isNotEmpty,
          height: 36,
          child: Row(
            children: [
              Icon(
                LucideIcons.gitBranch,
                size: 14,
                color: widget.thread.messages.isNotEmpty
                    ? dc.textSecondary
                    : dc.textMuted,
              ),
              const SizedBox(width: 8),
              Text(
                '创建对话分支',
                style: TextStyle(
                  fontSize: 13,
                  color: widget.thread.messages.isNotEmpty
                      ? dc.textPrimary
                      : dc.textMuted,
                ),
              ),
            ],
          ),
        ),
        PopupMenuItem<_ThreadMenuAction>(
          value: _ThreadMenuAction.delete,
          enabled: widget.canDelete,
          height: 36,
          child: Row(
            children: [
              Icon(
                LucideIcons.trash2,
                size: 14,
                color: widget.canDelete ? dc.dangerFg : dc.textMuted,
              ),
              const SizedBox(width: 8),
              Text(
                '删除会话',
                style: TextStyle(
                  fontSize: 13,
                  color: widget.canDelete ? dc.dangerFg : dc.textMuted,
                ),
              ),
            ],
          ),
        ),
      ],
    );

    if (!mounted) return;
    switch (action) {
      case _ThreadMenuAction.toggleFavorite:
        widget.onToggleFavorite();
      case _ThreadMenuAction.branch:
        widget.onBranch();
      case _ThreadMenuAction.delete:
        widget.onDelete();
      case null:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    final bg = widget.selected
        ? dc.sidebarSelected
        : (_hovered
            ? dc.sidebarHover
            : dc.sidebarHover.withValues(alpha: 0));

    final overlayBg = widget.selected ? dc.sidebarSelected : dc.sidebarHover;

    final tile = Semantics(
      button: true,
      selected: widget.selected,
      label: widget.thread.title,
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
          onTap: widget.onTap,
          onSecondaryTapDown: (details) =>
              _showContextMenu(context, details.globalPosition),
          child: Container(
            margin: const EdgeInsets.only(bottom: 2),
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                AnimatedContainer(
                  duration: DontChatTokens.duration(
                    context,
                    DontChatTokens.fastDuration,
                  ),
                  padding: widget.collapsed
                      ? const EdgeInsets.symmetric(vertical: 8)
                      : const EdgeInsets.fromLTRB(13, 9, 10, 9),
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius:
                        BorderRadius.circular(DontChatTokens.radiusSm),
                    border: _focused
                        ? Border.all(color: dc.accent, width: 2)
                        : null,
                  ),
                child: widget.collapsed
                    ? Center(child: _buildAvatar(dc))
                    : Row(
                        children: [
                          _buildAvatar(dc),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    if (widget.thread.favorited) ...[
                                      Icon(
                                        LucideIcons.star,
                                        size: 11,
                                        color: dc.accentFg,
                                      ),
                                      const SizedBox(width: 4),
                                    ],
                                    if (widget.thread.isBranch) ...[
                                      Icon(
                                        LucideIcons.gitBranch,
                                        size: 11,
                                        color: widget.selected
                                            ? dc.accentFg
                                            : dc.textMuted,
                                      ),
                                      const SizedBox(width: 4),
                                    ],
                                    Expanded(
                                      child: Text(
                                        widget.thread.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: widget.selected
                                              ? FontWeight.w600
                                              : FontWeight.w500,
                                          color: dc.textPrimary,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    AnimatedOpacity(
                                      duration: DontChatTokens.duration(
                                        context,
                                        DontChatTokens.fastDuration,
                                      ),
                                      opacity: _hovered ? 0 : 1,
                                      child: Text(
                                        _formatTime(widget.thread.updatedAt),
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: dc.textMuted,
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  widget.thread.preview,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: dc.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
              ),
              if (!widget.collapsed)
                Positioned(
                  top: 0,
                  bottom: 0,
                  right: 6,
                  child: IgnorePointer(
                    ignoring: !_hovered,
                    child: AnimatedOpacity(
                      duration: DontChatTokens.duration(
                        context,
                        DontChatTokens.fastDuration,
                      ),
                      opacity: _hovered ? 1 : 0,
                      child: Container(
                        padding: const EdgeInsets.only(left: 18, right: 2),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.centerLeft,
                            end: Alignment.centerRight,
                            colors: [
                              overlayBg.withValues(alpha: 0),
                              overlayBg,
                              overlayBg,
                            ],
                            stops: const [0.0, 0.3, 1.0],
                          ),
                          borderRadius: BorderRadius.horizontal(
                            right: Radius.circular(DontChatTokens.radiusSm),
                          ),
                        ),
                        child: Center(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              M3eIconButton(
                                icon: widget.thread.favorited
                                    ? LucideIcons.starOff
                                    : LucideIcons.star,
                                tooltip: widget.thread.favorited
                                    ? '取消收藏'
                                    : '收藏会话',
                                size: 26,
                                iconSize: 13,
                                color: widget.thread.favorited
                                    ? dc.accentFg
                                    : dc.textSecondary,
                                hoverBackgroundColor: dc.cardBg,
                                onPressed: widget.onToggleFavorite,
                              ),
                              if (widget.canDelete) ...[
                                const SizedBox(width: 2),
                                M3eIconButton(
                                  icon: LucideIcons.trash2,
                                  tooltip: '删除会话',
                                  size: 26,
                                  iconSize: 13,
                                  color: dc.dangerFg,
                                  hoverBackgroundColor: dc.cardBg,
                                  onPressed: widget.onDelete,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              // Hush signature 3.5px blue left bar on selected item
              AnimatedOpacity(
                duration: DontChatTokens.duration(
                  context,
                  DontChatTokens.fastDuration,
                ),
                opacity: widget.selected ? 1 : 0,
                child: AnimatedContainer(
                  duration: DontChatTokens.duration(
                    context,
                    DontChatTokens.normalDuration,
                  ),
                  curve: DontChatTokens.easeSpring,
                  width: 3.5,
                  height: widget.selected ? 18 : 4,
                  decoration: BoxDecoration(
                    color: dc.accent,
                    borderRadius:
                        BorderRadius.circular(DontChatTokens.radius2xs),
                  ),
                ),
              ),
            ],
          ),
        ),
        ),
      ),
    );

    if (widget.collapsed) {
      return Tooltip(
        message: widget.thread.title,
        waitDuration: const Duration(milliseconds: 250),
        child: tile,
      );
    }
    return tile;
  }

  Widget _buildAvatar(DontChatColors dc) {
    return Container(
      width: 30,
      height: 30,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: widget.selected ? dc.cardBg : dc.avatarSlot,
        borderRadius: BorderRadius.circular(DontChatTokens.radiusSm),
      ),
      child: Text(
        _avatarChar(),
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: widget.selected ? dc.accentFg : dc.textSecondary,
        ),
      ),
    );
  }
}

class _SidebarFooter extends StatefulWidget {
  const _SidebarFooter({
    required this.collapsed,
    required this.isSettingsOpen,
    required this.onOpenSettings,
  });

  final bool collapsed;
  final bool isSettingsOpen;
  final VoidCallback onOpenSettings;

  @override
  State<_SidebarFooter> createState() => _SidebarFooterState();
}

class _SidebarFooterState extends State<_SidebarFooter> {
  bool _settingsHovered = false;
  bool _settingsFocused = false;

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;

    if (widget.collapsed) {
      return Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: dc.divider)),
        ),
        child: Center(
          child: M3eIconButton(
            icon: LucideIcons.settings,
            tooltip: '设置 (⌘,)',
            size: 30,
            iconSize: 16,
            restRadius: DontChatTokens.radiusSm,
            selected: widget.isSettingsOpen,
            hoverBackgroundColor: dc.sidebarHover,
            onPressed: widget.onOpenSettings,
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: dc.divider)),
      ),
      child: Semantics(
        button: true,
        selected: widget.isSettingsOpen,
        label: '设置',
        child: FocusableActionDetector(
          mouseCursor: SystemMouseCursors.click,
          onShowHoverHighlight: (v) => setState(() => _settingsHovered = v),
          onShowFocusHighlight: (v) => setState(() => _settingsFocused = v),
          shortcuts: const <ShortcutActivator, Intent>{
            SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
            SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
          },
          actions: <Type, Action<Intent>>{
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                widget.onOpenSettings();
                return null;
              },
            ),
          },
          child: GestureDetector(
            onTap: widget.onOpenSettings,
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                AnimatedContainer(
                  duration: DontChatTokens.duration(
                    context,
                    DontChatTokens.fastDuration,
                  ),
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: 11),
                  decoration: BoxDecoration(
                    color: widget.isSettingsOpen
                        ? dc.sidebarSelected
                        : (_settingsHovered
                            ? dc.sidebarHover
                            : dc.sidebarHover.withValues(alpha: 0)),
                    borderRadius: BorderRadius.circular(DontChatTokens.radiusSm),
                    border: _settingsFocused
                        ? Border.all(color: dc.accent, width: 2)
                        : null,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        LucideIcons.settings,
                        size: 16,
                        color: dc.textSecondary,
                      ),
                      const SizedBox(width: 9),
                      Text(
                        '设置',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: widget.isSettingsOpen
                              ? FontWeight.w600
                              : FontWeight.w500,
                          color: dc.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                AnimatedOpacity(
                  duration: DontChatTokens.duration(
                    context,
                    DontChatTokens.fastDuration,
                  ),
                  opacity: widget.isSettingsOpen ? 1 : 0,
                  child: Container(
                    width: 3.5,
                    height: 16,
                    decoration: BoxDecoration(
                      color: dc.accent,
                      borderRadius:
                          BorderRadius.circular(DontChatTokens.radius2xs),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
