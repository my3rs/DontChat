import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/dontchat_colors.dart';
import '../../core/theme/dontchat_theme.dart';
import '../../state/app_state.dart';

bool _isCommandPaletteOpen = false;
NavigatorState? _commandPaletteNavigator;

Future<void> showCommandPalette(BuildContext context) {
  if (_isCommandPaletteOpen) {
    final nav = _commandPaletteNavigator;
    if (nav != null && nav.mounted && nav.canPop()) {
      nav.pop();
    }
    return Future<void>.value();
  }

  _isCommandPaletteOpen = true;
  _commandPaletteNavigator = Navigator.of(context, rootNavigator: true);

  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: '关闭命令面板',
    barrierColor: context.dc.scrim,
    transitionDuration:
        DontChatTokens.duration(context, const Duration(milliseconds: 150)),
    pageBuilder: (_, _, _) => const _CommandPaletteDialog(),
    transitionBuilder: (_, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.96, end: 1.0).animate(curved),
          alignment: Alignment.topCenter,
          child: child,
        ),
      );
    },
  ).whenComplete(() {
    _isCommandPaletteOpen = false;
    _commandPaletteNavigator = null;
  });
}

class _PaletteEntry {
  const _PaletteEntry({
    required this.icon,
    required this.title,
    this.trailing,
    this.isShortcutBadge = false,
    required this.onExecute,
    this.section,
  });

  final IconData icon;
  final String title;
  final String? trailing;
  final bool isShortcutBadge;
  final VoidCallback onExecute;
  final String? section;
}

class _CommandPaletteDialog extends ConsumerStatefulWidget {
  const _CommandPaletteDialog();

  @override
  ConsumerState<_CommandPaletteDialog> createState() =>
      _CommandPaletteDialogState();
}

class _CommandPaletteDialogState extends ConsumerState<_CommandPaletteDialog> {
  late final FocusNode _searchFocusNode;
  final Map<int, GlobalKey> _itemKeys = {};
  String _query = '';
  int _selectedIndex = 0;
  List<_PaletteEntry> _currentEntries = const [];

  @override
  void initState() {
    super.initState();
    _searchFocusNode = FocusNode(onKeyEvent: _handleKeyEvent);
  }

  @override
  void dispose() {
    _searchFocusNode.dispose();
    super.dispose();
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final count = _currentEntries.length;
    if (count == 0) {
      return KeyEventResult.ignored;
    }

    if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      final next = (_selectedIndex + 1) % count;
      setState(() => _selectedIndex = next);
      _scrollSelectedIntoView(next, movingDown: true);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      final prev = (_selectedIndex - 1 + count) % count;
      setState(() => _selectedIndex = prev);
      _scrollSelectedIntoView(prev, movingDown: false);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter) {
      final safeIdx = _selectedIndex.clamp(0, count - 1);
      _currentEntries[safeIdx].onExecute();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _scrollSelectedIntoView(int index, {required bool movingDown}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctx = _itemKeys[index]?.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          duration: DontChatTokens.duration(
            context,
            const Duration(milliseconds: 120),
          ),
          curve: Curves.easeOut,
          alignmentPolicy: movingDown
              ? ScrollPositionAlignmentPolicy.keepVisibleAtEnd
              : ScrollPositionAlignmentPolicy.keepVisibleAtStart,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    final state = ref.watch(appStateProvider);
    final notifier = ref.read(appStateProvider.notifier);
    final q = _query.trim().toLowerCase();

    final matchedThreads = state.threads
        .where((t) => q.isEmpty || t.title.toLowerCase().contains(q))
        .take(5)
        .toList();
    final matchedModels = state.allEnabledModels
        .where((m) =>
            q.isEmpty ||
            m.name.toLowerCase().contains(q) ||
            m.providerName.toLowerCase().contains(q))
        .take(4)
        .toList();

    final isDark = state.themeMode == ThemeMode.dark;
    final quickCommands = <({
      IconData icon,
      String title,
      String trailing,
      String keywords,
      VoidCallback onExecute,
    })>[
      (
        icon: LucideIcons.squarePen,
        title: '新建对话',
        trailing: '⌘N',
        keywords: '新建对话 new chat thread',
        onExecute: () {
          notifier.createNewThread();
          Navigator.of(context).pop();
        },
      ),
      (
        icon: isDark ? LucideIcons.sun : LucideIcons.moon,
        title: '切换浅色 / 深色外观',
        trailing: 'Theme',
        keywords: '切换浅色 深色 外观 主题 theme dark light mode',
        onExecute: () {
          notifier.toggleThemeMode();
          Navigator.of(context).pop();
        },
      ),
      (
        icon: LucideIcons.panelRight,
        title: state.artifactPanelOpen ? '收起右侧 Artifact 预览' : '展开右侧 Artifact 预览',
        trailing: 'Artifact',
        keywords: '展开 收起 右侧 artifact 预览 面板 preview panel',
        onExecute: () {
          notifier.toggleArtifactPanel();
          Navigator.of(context).pop();
        },
      ),
      (
        icon: LucideIcons.panelLeft,
        title: state.sidebarCollapsed ? '展开侧边栏' : '折叠侧边栏',
        trailing: '⌘\\',
        keywords: '折叠 展开 收起 侧边栏 sidebar toggle',
        onExecute: () {
          notifier.toggleSidebar();
          Navigator.of(context).pop();
        },
      ),
      (
        icon: LucideIcons.settings,
        title: '打开设置',
        trailing: '⌘,',
        keywords: '打开设置 settings 模型 mcp 外观 preferences',
        onExecute: () {
          notifier.openSettings();
          Navigator.of(context).pop();
        },
      ),
    ];

    final matchedCommands = quickCommands
        .where((c) => q.isEmpty || c.keywords.contains(q))
        .toList();

    final entries = <_PaletteEntry>[
      for (final c in matchedCommands)
        _PaletteEntry(
          icon: c.icon,
          title: c.title,
          trailing: c.trailing,
          isShortcutBadge: true,
          onExecute: c.onExecute,
        ),
      for (var i = 0; i < matchedThreads.length; i++)
        _PaletteEntry(
          icon: LucideIcons.messageSquare,
          title: matchedThreads[i].title,
          section: i == 0 ? '会话' : null,
          onExecute: () {
            notifier.selectThread(matchedThreads[i].id);
            Navigator.of(context).pop();
          },
        ),
      for (var i = 0; i < matchedModels.length; i++)
        _PaletteEntry(
          icon: LucideIcons.sparkles,
          title: matchedModels[i].name,
          trailing: matchedModels[i].providerName,
          section: i == 0 ? '切换模型' : null,
          onExecute: () {
            notifier.selectModel(matchedModels[i]);
            Navigator.of(context).pop();
          },
        ),
    ];

    _currentEntries = entries;
    final safeSelectedIndex = entries.isEmpty
        ? -1
        : _selectedIndex.clamp(0, entries.length - 1);
    if (safeSelectedIndex != _selectedIndex && entries.isNotEmpty) {
      _selectedIndex = safeSelectedIndex;
    }

    final listChildren = <Widget>[];
    for (var i = 0; i < entries.length; i++) {
      final entry = entries[i];
      if (entry.section != null) {
        listChildren.add(_sectionHeader(context, entry.section!));
      }
      final key = _itemKeys.putIfAbsent(i, () => GlobalKey());
      listChildren.add(
        _CommandItem(
          key: key,
          icon: entry.icon,
          title: entry.title,
          trailing: entry.trailing,
          isShortcutBadge: entry.isShortcutBadge,
          selected: i == safeSelectedIndex,
          onHover: () {
            if (_selectedIndex != i) {
              setState(() => _selectedIndex = i);
            }
          },
          onTap: entry.onExecute,
        ),
      );
    }

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 80),
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 440),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
              child: Row(
                children: [
                  Icon(LucideIcons.search, size: 16, color: dc.textMuted),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      focusNode: _searchFocusNode,
                      autofocus: true,
                      onChanged: (v) => setState(() {
                        _query = v;
                        _selectedIndex = 0;
                      }),
                      style: TextStyle(fontSize: 14, color: dc.textPrimary),
                      decoration: InputDecoration(
                        isDense: true,
                        border: InputBorder.none,
                        hintText: '搜索会话、切换模型或执行操作...',
                        hintStyle:
                            TextStyle(fontSize: 13.5, color: dc.textMuted),
                      ),
                    ),
                  ),
                  const _KbdBadge(label: 'ESC'),
                ],
              ),
            ),
            Divider(height: 1, color: dc.divider),
            Flexible(
              child: entries.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 28),
                      child: Center(
                        child: Text(
                          '未找到匹配的会话、模型或操作',
                          style: TextStyle(fontSize: 13, color: dc.textMuted),
                        ),
                      ),
                    )
                  : ListView(
                      shrinkWrap: true,
                      padding: const EdgeInsets.all(8),
                      children: listChildren,
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionHeader(BuildContext context, String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 4),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: context.dc.textMuted,
        ),
      ),
    );
  }
}

class _KbdBadge extends StatelessWidget {
  const _KbdBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: dc.slotBg,
        borderRadius: BorderRadius.circular(DontChatTokens.radiusBadge),
        border: Border.all(color: dc.dividerSoft),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w500,
          color: dc.textSecondary,
        ),
      ),
    );
  }
}

class _CommandItem extends StatelessWidget {
  const _CommandItem({
    super.key,
    required this.icon,
    required this.title,
    this.trailing,
    this.isShortcutBadge = false,
    required this.selected,
    required this.onHover,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String? trailing;
  final bool isShortcutBadge;
  final bool selected;
  final VoidCallback onHover;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => onHover(),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            color: selected ? dc.slotBg : Colors.transparent,
            borderRadius: BorderRadius.circular(DontChatTokens.radiusSm),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              Icon(
                icon,
                size: 15,
                color: selected ? dc.accentFg : dc.textSecondary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                    color: dc.textPrimary,
                  ),
                ),
              ),
              if (trailing != null)
                isShortcutBadge
                    ? _KbdBadge(label: trailing!)
                    : Text(
                        trailing!,
                        style: TextStyle(fontSize: 11.5, color: dc.textMuted),
                      ),
            ],
          ),
        ),
      ),
    );
  }
}
