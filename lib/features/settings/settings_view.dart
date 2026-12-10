import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/pi/pi_runtime_service.dart';
import '../../core/theme/dontchat_colors.dart';
import '../../core/theme/dontchat_theme.dart';
import '../../core/widgets/bento_pill_segment_bar.dart';
import '../../core/widgets/m3e_widgets.dart';
import '../../core/widgets/window_drag_area.dart';
import '../../data/network/provider_probe_service.dart';
import '../../data/network/web_search_service.dart';
import '../../models/chat_models.dart';
import '../../state/app_state.dart';
import 'model_picker_dialog.dart';

/// 方案 2B：M3E 无分隔线左侧导航设置界面，同时适配独立原生窗口与内嵌回退模式。
class SettingsView extends ConsumerStatefulWidget {
  const SettingsView({
    super.key,
    this.isStandaloneWindow = false,
  });

  /// 是否渲染在独立的 macOS 原生设置窗口中。
  final bool isStandaloneWindow;

  @override
  ConsumerState<SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends ConsumerState<SettingsView> {
  int _lastTabIndex = SettingsTab.models.index;
  int _transitionDirection = 1;

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    final state = ref.watch(appStateProvider);
    final notifier = ref.read(appStateProvider.notifier);

    final currentTabIndex = state.settingsTab.index;
    if (currentTabIndex != _lastTabIndex) {
      _transitionDirection = currentTabIndex > _lastTabIndex ? 1 : -1;
      _lastTabIndex = currentTabIndex;
    }

    final switchDuration = DontChatTokens.duration(
      context,
      DontChatTokens.effectsDefaultDuration,
    );

    return ColoredBox(
      color: dc.canvasBg,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SettingsNavSidebar(
            selectedTab: state.settingsTab,
            isStandaloneWindow: widget.isStandaloneWindow,
            onSelectTab: notifier.setSettingsTab,
            onBackToChat: notifier.backToChat,
          ),
          Expanded(
            child: AnimatedSwitcher(
              duration: switchDuration,
              switchInCurve: DontChatTokens.effectsCurve,
              switchOutCurve: DontChatTokens.effectsCurve,
              layoutBuilder: (currentChild, previousChildren) {
                return Stack(
                  fit: StackFit.expand,
                  alignment: Alignment.topCenter,
                  children: [
                    ...previousChildren,
                    ?currentChild,
                  ],
                );
              },
              transitionBuilder: (child, animation) {
                if (MediaQuery.disableAnimationsOf(context)) {
                  return child;
                }
                final isIncoming = child.key == ValueKey(state.settingsTab);
                if (!isIncoming) {
                  return FadeTransition(
                    opacity: animation,
                    child: child,
                  );
                }
                return FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: Offset(0, 0.022 * _transitionDirection),
                      end: Offset.zero,
                    ).animate(animation),
                    child: child,
                  ),
                );
              },
              child: state.settingsTab == SettingsTab.models
                  ? _ModelsTab(
                      key: const ValueKey(SettingsTab.models),
                      state: state,
                      notifier: notifier,
                      isStandaloneWindow: widget.isStandaloneWindow,
                    )
                  : Column(
                      key: ValueKey(state.settingsTab),
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          height: widget.isStandaloneWindow ? 28 : 16,
                          child: WindowDragArea(
                            isStandaloneSettingsWindow:
                                widget.isStandaloneWindow,
                          ),
                        ),
                        Expanded(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(32, 4, 32, 40),
                            child: Center(
                              child: ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 720),
                                child: switch (state.settingsTab) {
                                  SettingsTab.general => _GeneralTab(
                                      state: state,
                                      notifier: notifier,
                                    ),
                                  SettingsTab.appearance => _AppearanceTab(
                                      state: state,
                                      notifier: notifier,
                                    ),
                                  SettingsTab.mcp => _McpTab(
                                      state: state,
                                      notifier: notifier,
                                    ),
                                  SettingsTab.models => const SizedBox.shrink(),
                                },
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SelectPreviousSettingsTabIntent extends Intent {
  const _SelectPreviousSettingsTabIntent();
}

class _SelectNextSettingsTabIntent extends Intent {
  const _SelectNextSettingsTabIntent();
}

/// 设置左侧导航栏：纯靠表面底色差（sidebarBg vs canvasBg）分层，不使用右边框竖线；
/// 采用 M3E 共享纵向滑动胶囊指示器、按压圆角形变与弹性图标微动效。
class _SettingsNavSidebar extends StatefulWidget {
  const _SettingsNavSidebar({
    required this.selectedTab,
    required this.isStandaloneWindow,
    required this.onSelectTab,
    required this.onBackToChat,
  });

  final SettingsTab selectedTab;
  final bool isStandaloneWindow;
  final ValueChanged<SettingsTab> onSelectTab;
  final VoidCallback onBackToChat;

  @override
  State<_SettingsNavSidebar> createState() => _SettingsNavSidebarState();
}

class _SettingsNavSidebarState extends State<_SettingsNavSidebar> {
  static const double _itemHeight = 40;
  static const double _itemGap = 4;
  static const double _restRadius = 20;
  static const double _pressedRadius = 11;

  static const _navItems = <(SettingsTab, String, IconData)>[
    (SettingsTab.general, '通用', LucideIcons.slidersHorizontal),
    (SettingsTab.appearance, '外观', LucideIcons.palette),
    (SettingsTab.models, '模型', LucideIcons.sparkles),
    (SettingsTab.mcp, 'MCP', LucideIcons.plug),
  ];

  late final List<FocusNode> _focusNodes;
  int? _hoveredIndex;
  int? _pressedIndex;
  int? _focusedIndex;

  @override
  void initState() {
    super.initState();
    _focusNodes = List.generate(
      _navItems.length,
      (i) => FocusNode(debugLabel: 'SettingsNav[$i]'),
    );
  }

  @override
  void dispose() {
    for (final node in _focusNodes) {
      node.dispose();
    }
    super.dispose();
  }

  double _topFor(int index) => index * (_itemHeight + _itemGap);

  void _moveSelection(int currentIndex, int delta) {
    final nextIndex =
        (currentIndex + delta + _navItems.length) % _navItems.length;
    _focusNodes[nextIndex].requestFocus();
    widget.onSelectTab(_navItems[nextIndex].$1);
  }

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    final activeIdx =
        _navItems.indexWhere((item) => item.$1 == widget.selectedTab);
    final slideDuration =
        DontChatTokens.duration(context, DontChatTokens.segmentDuration);
    final fastDuration =
        DontChatTokens.duration(context, DontChatTokens.fastDuration);
    final selectedBg = Color.alphaBlend(dc.accentSoft, dc.sidebarBg);
    final totalListHeight =
        _navItems.length * _itemHeight + (_navItems.length - 1) * _itemGap;

    return Container(
      width: 188,
      color: dc.sidebarBg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.isStandaloneWindow) ...[
            // 为 macOS 原生红黄绿窗口控制按钮预留顶部拖动空间
            SizedBox(
              height: 44,
              child: WindowDragArea(
                isStandaloneSettingsWindow: widget.isStandaloneWindow,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 2, 16, 14),
              child: Text(
                '设置',
                style: context.dcText.titleLarge?.copyWith(
                  fontSize: 18,
                  color: dc.textPrimary,
                ),
              ),
            ),
          ] else
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 14, 14, 14),
              child: Row(
                children: [
                  M3eIconButton(
                    icon: LucideIcons.chevronLeft,
                    tooltip: '返回对话 (Esc)',
                    size: 30,
                    iconSize: 17,
                    hoverBackgroundColor: dc.sidebarHover,
                    onPressed: widget.onBackToChat,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '设置',
                    style: context.dcText.titleLarge?.copyWith(
                      fontSize: 17,
                      color: dc.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: FocusTraversalGroup(
                child: SizedBox(
                  height: totalListHeight,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      // Layer 1：未选中项的不透明悬停背板（始终保持 alpha=1 零闪烁）
                      for (var i = 0; i < _navItems.length; i++)
                        Positioned(
                          top: _topFor(i),
                          left: 0,
                          right: 0,
                          height: _itemHeight,
                          child: IgnorePointer(
                            child: AnimatedScale(
                              scale: _pressedIndex == i && i != activeIdx
                                  ? 0.96
                                  : 1.0,
                              duration: fastDuration,
                              curve: DontChatTokens.easeSpring,
                              child: AnimatedContainer(
                                key: ValueKey(
                                  'settings_nav_bg_${_navItems[i].$1.name}',
                                ),
                                duration: fastDuration,
                                curve: DontChatTokens.effectsCurve,
                                decoration: BoxDecoration(
                                  color: i != activeIdx && _hoveredIndex == i
                                      ? dc.sidebarHover
                                      : dc.sidebarBg,
                                  borderRadius: BorderRadius.circular(
                                    _pressedIndex == i
                                        ? _pressedRadius
                                        : _restRadius,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),

                      // Layer 2：M3E 共享纵向滑动激活胶囊（弹簧滑行 + 按压圆角形变）
                      if (activeIdx >= 0)
                        AnimatedPositioned(
                          key: const ValueKey('settings_nav_indicator'),
                          top: _topFor(activeIdx),
                          left: 0,
                          right: 0,
                          height: _itemHeight,
                          duration: slideDuration,
                          curve: DontChatTokens.segmentCurve,
                          child: IgnorePointer(
                            child: AnimatedScale(
                              scale: _pressedIndex == activeIdx ? 0.96 : 1.0,
                              duration: fastDuration,
                              curve: DontChatTokens.easeSpring,
                              child: AnimatedContainer(
                                key: const ValueKey(
                                  'settings_nav_indicator_pill',
                                ),
                                duration: fastDuration,
                                curve: DontChatTokens.effectsCurve,
                                decoration: BoxDecoration(
                                  color: selectedBg,
                                  borderRadius: BorderRadius.circular(
                                    _pressedIndex == activeIdx
                                        ? _pressedRadius
                                        : _restRadius,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),

                      // Layer 3：交互热区、键盘焦点环、弹性图标与平滑文字
                      for (var i = 0; i < _navItems.length; i++)
                        Positioned(
                          top: _topFor(i),
                          left: 0,
                          right: 0,
                          height: _itemHeight,
                          child: _SettingsNavInteractiveLayer(
                            focusNode: _focusNodes[i],
                            label: _navItems[i].$2,
                            icon: _navItems[i].$3,
                            selected: i == activeIdx,
                            pressed: _pressedIndex == i,
                            focused: _focusedIndex == i,
                            radius: _pressedIndex == i
                                ? _pressedRadius
                                : _restRadius,
                            fastDuration: fastDuration,
                            onHoverChanged: (hovered) {
                              setState(() {
                                if (hovered) {
                                  _hoveredIndex = i;
                                } else if (_hoveredIndex == i) {
                                  _hoveredIndex = null;
                                }
                              });
                            },
                            onFocusChanged: (focused) {
                              setState(() {
                                if (focused) {
                                  _focusedIndex = i;
                                } else if (_focusedIndex == i) {
                                  _focusedIndex = null;
                                }
                              });
                            },
                            onPressedChanged: (pressed) {
                              setState(() {
                                if (pressed) {
                                  _pressedIndex = i;
                                } else if (_pressedIndex == i) {
                                  _pressedIndex = null;
                                }
                              });
                            },
                            onTap: () => widget.onSelectTab(_navItems[i].$1),
                            onSelectPrevious: () => _moveSelection(i, -1),
                            onSelectNext: () => _moveSelection(i, 1),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingsNavInteractiveLayer extends StatelessWidget {
  const _SettingsNavInteractiveLayer({
    required this.focusNode,
    required this.label,
    required this.icon,
    required this.selected,
    required this.pressed,
    required this.focused,
    required this.radius,
    required this.fastDuration,
    required this.onHoverChanged,
    required this.onFocusChanged,
    required this.onPressedChanged,
    required this.onTap,
    required this.onSelectPrevious,
    required this.onSelectNext,
  });

  final FocusNode focusNode;
  final String label;
  final IconData icon;
  final bool selected;
  final bool pressed;
  final bool focused;
  final double radius;
  final Duration fastDuration;
  final ValueChanged<bool> onHoverChanged;
  final ValueChanged<bool> onFocusChanged;
  final ValueChanged<bool> onPressedChanged;
  final VoidCallback onTap;
  final VoidCallback onSelectPrevious;
  final VoidCallback onSelectNext;

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    final fg = selected ? dc.accentFg : dc.textPrimary;
    final iconColor = selected ? dc.accentFg : dc.textSecondary;

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      onTap: onTap,
      child: FocusableActionDetector(
        focusNode: focusNode,
        mouseCursor: SystemMouseCursors.click,
        onShowHoverHighlight: onHoverChanged,
        onFocusChange: onFocusChanged,
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.arrowUp):
              _SelectPreviousSettingsTabIntent(),
          SingleActivator(LogicalKeyboardKey.arrowDown):
              _SelectNextSettingsTabIntent(),
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              onTap();
              return null;
            },
          ),
          ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
            onInvoke: (_) {
              onTap();
              return null;
            },
          ),
          _SelectPreviousSettingsTabIntent:
              CallbackAction<_SelectPreviousSettingsTabIntent>(
            onInvoke: (_) {
              onSelectPrevious();
              return null;
            },
          ),
          _SelectNextSettingsTabIntent:
              CallbackAction<_SelectNextSettingsTabIntent>(
            onInvoke: (_) {
              onSelectNext();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => onPressedChanged(true),
          onTapUp: (_) => onPressedChanged(false),
          onTapCancel: () => onPressedChanged(false),
          onTap: onTap,
          child: AnimatedScale(
            scale: pressed ? 0.96 : 1.0,
            duration: fastDuration,
            curve: DontChatTokens.easeSpring,
            child: AnimatedContainer(
              duration: fastDuration,
              curve: DontChatTokens.effectsCurve,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(radius),
                border: focused ? Border.all(color: dc.accent, width: 2) : null,
              ),
              child: Row(
                children: [
                  AnimatedScale(
                    scale: selected ? 1.08 : 1.0,
                    duration: fastDuration,
                    curve: DontChatTokens.easeSpring,
                    child: TweenAnimationBuilder<Color?>(
                      duration: fastDuration,
                      curve: DontChatTokens.effectsCurve,
                      tween: ColorTween(end: iconColor),
                      builder: (context, animatedColor, _) => Icon(
                        icon,
                        size: 16,
                        color: animatedColor ?? iconColor,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: AnimatedDefaultTextStyle(
                      duration: fastDuration,
                      curve: DontChatTokens.effectsCurve,
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.25,
                        fontWeight:
                            selected ? FontWeight.w600 : FontWeight.w500,
                        color: fg,
                      ),
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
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

class _SettingsPageHeader extends StatelessWidget {
  const _SettingsPageHeader({
    required this.title,
    this.subtitle,
  });

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: context.dcText.headlineMedium?.copyWith(
              color: dc.textPrimary,
            ),
          ),
          if (subtitle != null && subtitle!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              subtitle!,
              style: context.dcText.bodySmall?.copyWith(
                color: dc.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ============================================================================
// Tab 1: 通用设置
// ============================================================================

class _GeneralTab extends StatelessWidget {
  const _GeneralTab({required this.state, required this.notifier});

  final AppState state;
  final AppStateNotifier notifier;

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    final enabled = state.autoGenerateTitle;

    final modelItems = <(String, String)>[];
    final seenKeys = <String>{};
    for (final p in state.providers) {
      for (final m in p.models) {
        if (!m.enabled) continue;
        final key = '${p.id}::${m.id}';
        if (seenKeys.add(key)) {
          modelItems.add((key, '${m.name} · ${p.name}'));
        }
      }
    }
    final effectiveModelKey =
        (state.titleModelKey != null && seenKeys.contains(state.titleModelKey))
            ? state.titleModelKey
            : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SettingsPageHeader(
          title: '通用',
          subtitle: '配置会话标题、联网搜索与日常使用偏好',
        ),
        const M3eSectionHeader(
          title: '对话标题',
          subtitle: '在后台自动为会话提炼简短标题',
        ),
        M3eSettingsGroup(
          itemSpacing: 4,
          children: [
            M3eSettingsItem(
              title: '自动生成对话标题',
              subtitle: '发送消息后自动提炼，不阻塞对话回复',
              trailing: M3eSwitch(
                value: enabled,
                label: '启用自动生成对话标题',
                onChanged: notifier.setAutoGenerateTitle,
              ),
            ),
            M3eSettingsItem(
              title: '生成标题模型',
              subtitle: '可选用更轻量快速的模型降低延迟',
              enabled: enabled,
              trailing: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 230),
                child: Container(
                  height: 34,
                  padding: const EdgeInsets.symmetric(horizontal: 11),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: dc.slotBg,
                    borderRadius:
                        BorderRadius.circular(DontChatTokens.radiusSm),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String?>(
                      value: effectiveModelKey,
                      isExpanded: true,
                      isDense: true,
                      dropdownColor: dc.cardBg,
                      borderRadius:
                          BorderRadius.circular(DontChatTokens.radiusMd),
                      icon: Icon(
                        LucideIcons.chevronDown,
                        size: 14,
                        color: dc.textMuted,
                      ),
                      style: TextStyle(fontSize: 12.5, color: dc.textPrimary),
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text(
                            '跟随当前对话模型',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        for (final item in modelItems)
                          DropdownMenuItem<String?>(
                            value: item.$1,
                            child: Text(
                              item.$2,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: enabled ? notifier.setTitleModelKey : null,
                    ),
                  ),
                ),
              ),
            ),
            M3eSettingsItem(
              title: '生成时机',
              subtitle: '首次发送仅在新对话首轮起名；每次发送随话题演进更新',
              enabled: enabled,
              bottom: Align(
                alignment: Alignment.centerLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 320),
                  child: BentoPillSegmentBar<TitleGenerationTiming>(
                    selected: state.titleGenerationTiming,
                    onChanged: notifier.setTitleGenerationTiming,
                    items: const [
                      (TitleGenerationTiming.firstMessage, '首次发送消息'),
                      (TitleGenerationTiming.everyMessage, '每次发送消息'),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 22),
        _WebSearchSettingsSection(
          state: state,
          notifier: notifier,
        ),
      ],
    );
  }
}

/// 通用设置页中的「联网搜索」配置区块：
/// 支持免 Key 开箱即用，也支持填写不同搜索引擎的 API Key 或自建 SearXNG 地址。
class _WebSearchSettingsSection extends ConsumerStatefulWidget {
  const _WebSearchSettingsSection({
    required this.state,
    required this.notifier,
  });

  final AppState state;
  final AppStateNotifier notifier;

  @override
  ConsumerState<_WebSearchSettingsSection> createState() =>
      _WebSearchSettingsSectionState();
}

class _WebSearchSettingsSectionState
    extends ConsumerState<_WebSearchSettingsSection> {
  final Map<WebSearchProvider, TextEditingController> _keyControllers = {};
  final Map<WebSearchProvider, bool> _obscureKeys = {};
  late final TextEditingController _searxngController;

  bool _testing = false;
  WebSearchProbeResult? _probeResult;

  static const _keyProviders = [
    WebSearchProvider.tavily,
    WebSearchProvider.brave,
    WebSearchProvider.serper,
  ];

  @override
  void initState() {
    super.initState();
    final cfg = widget.state.webSearchConfig;
    for (final p in _keyProviders) {
      _keyControllers[p] = TextEditingController(text: cfg.apiKeyFor(p));
      _obscureKeys[p] = true;
    }
    _searxngController = TextEditingController(text: cfg.searxngBaseUrl);
  }

  @override
  void didUpdateWidget(covariant _WebSearchSettingsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    final cfg = widget.state.webSearchConfig;
    for (final p in _keyProviders) {
      final ctrl = _keyControllers[p]!;
      final next = cfg.apiKeyFor(p);
      if (ctrl.text.trim() != next) {
        ctrl.text = next;
      }
    }
    if (_searxngController.text.trim() != cfg.searxngBaseUrl.trim()) {
      _searxngController.text = cfg.searxngBaseUrl;
    }
  }

  @override
  void dispose() {
    for (final ctrl in _keyControllers.values) {
      ctrl.dispose();
    }
    _searxngController.dispose();
    super.dispose();
  }

  Future<void> _runTest() async {
    if (_testing) return;
    setState(() {
      _testing = true;
      _probeResult = null;
    });
    final service = ref.read(webSearchServiceProvider);
    final result = await service.testConnection(widget.state.webSearchConfig);
    if (!mounted) return;
    setState(() {
      _testing = false;
      _probeResult = result;
    });
  }

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    final enabled = widget.state.webSearchEnabled;
    final config = widget.state.webSearchConfig;
    final selected = config.provider;
    final missingSelectedConfig =
        selected != WebSearchProvider.auto && !config.isConfigured(selected);

    final visibleKeyProviders = selected.requiresApiKey
        ? [selected]
        : (selected == WebSearchProvider.auto
            ? _keyProviders
            : const <WebSearchProvider>[]);
    final showSearxngField = selected == WebSearchProvider.searxng ||
        selected == WebSearchProvider.auto;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const M3eSectionHeader(
          title: '联网搜索',
          subtitle: '未填 Key 时默认使用内置免 Key 检索，也可配置专属搜索引擎 Key 提升稳定性',
        ),
        M3eSettingsGroup(
          itemSpacing: 4,
          children: [
            M3eSettingsItem(
              title: '启用联网搜索',
              subtitle: '开启后模型可按需调用联网搜索与网页抓取工具（与输入框按钮同步）',
              trailing: M3eSwitch(
                key: const ValueKey('settings_web_search_switch'),
                value: enabled,
                label: '启用联网搜索',
                onChanged: widget.notifier.setWebSearchEnabled,
              ),
            ),
            M3eSettingsItem(
              title: '首选搜索引擎',
              subtitle: missingSelectedConfig
                  ? '尚未配置 ${selected.label}，当前自动回落至：${config.effectiveEngineLabel}'
                  : '当前实际生效：${config.effectiveEngineLabel}',
              enabled: enabled,
              trailing: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 230),
                child: Container(
                  height: 34,
                  padding: const EdgeInsets.symmetric(horizontal: 11),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: dc.slotBg,
                    borderRadius:
                        BorderRadius.circular(DontChatTokens.radiusSm),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<WebSearchProvider>(
                      key: const ValueKey('web_search_provider_dropdown'),
                      value: selected,
                      isExpanded: true,
                      isDense: true,
                      dropdownColor: dc.cardBg,
                      borderRadius:
                          BorderRadius.circular(DontChatTokens.radiusMd),
                      icon: Icon(
                        LucideIcons.chevronDown,
                        size: 14,
                        color: dc.textMuted,
                      ),
                      style: TextStyle(fontSize: 12.5, color: dc.textPrimary),
                      items: [
                        for (final p in WebSearchProvider.values)
                          DropdownMenuItem<WebSearchProvider>(
                            value: p,
                            child: Text(
                              p.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: enabled
                          ? (value) {
                              if (value != null) {
                                widget.notifier.setWebSearchProvider(value);
                                setState(() => _probeResult = null);
                              }
                            }
                          : null,
                    ),
                  ),
                ),
              ),
            ),
            for (final provider in visibleKeyProviders)
              _buildApiKeyItem(
                context: context,
                provider: provider,
                enabled: enabled,
              ),
            if (showSearxngField)
              _buildSearxngItem(context: context, enabled: enabled),
            M3eSettingsItem(
              title: '连通性测试',
              subtitle: _probeResult?.message ??
                  '验证当前生效引擎（${config.effectiveEngineLabel}）是否可正常返回结果',
              enabled: enabled,
              trailing: M3ePillButton(
                key: const ValueKey('web_search_test_button'),
                label: _testing ? '测试中...' : '测试连接',
                icon: LucideIcons.wifi,
                variant: M3eButtonVariant.surface,
                onPressed: (!enabled || _testing) ? null : _runTest,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildApiKeyItem({
    required BuildContext context,
    required WebSearchProvider provider,
    required bool enabled,
  }) {
    final dc = context.dc;
    final ctrl = _keyControllers[provider]!;
    final obscured = _obscureKeys[provider] ?? true;

    return M3eSettingsItem(
      title: '${provider.label} API Key',
      subtitle: provider.description,
      enabled: enabled,
      bottom: SizedBox(
        height: 36,
        child: TextField(
          key: ValueKey('web_search_key_${provider.name}'),
          controller: ctrl,
          enabled: enabled,
          obscureText: obscured,
          style: TextStyle(fontSize: 12.5, color: dc.textPrimary),
          decoration: InputDecoration(
            isDense: true,
            hintText: '${provider.apiKeyHint}（留空则不启用）',
            hintStyle: TextStyle(fontSize: 12, color: dc.textMuted),
            filled: true,
            fillColor: dc.slotBg,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 11,
              vertical: 9,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(DontChatTokens.radiusSm),
              borderSide: BorderSide.none,
            ),
            suffixIcon: IconButton(
              tooltip: obscured ? '显示 Key' : '隐藏 Key',
              icon: Icon(
                obscured ? LucideIcons.eye : LucideIcons.eyeOff,
                size: 14,
                color: dc.textMuted,
              ),
              onPressed: enabled
                  ? () => setState(() => _obscureKeys[provider] = !obscured)
                  : null,
            ),
          ),
          onChanged: (val) {
            unawaited(widget.notifier.setWebSearchApiKey(provider, val));
          },
        ),
      ),
    );
  }

  Widget _buildSearxngItem({
    required BuildContext context,
    required bool enabled,
  }) {
    final dc = context.dc;
    return M3eSettingsItem(
      title: 'SearXNG 实例地址',
      subtitle: WebSearchProvider.searxng.description,
      enabled: enabled,
      bottom: SizedBox(
        height: 36,
        child: TextField(
          key: const ValueKey('web_search_searxng_url'),
          controller: _searxngController,
          enabled: enabled,
          style: TextStyle(fontSize: 12.5, color: dc.textPrimary),
          decoration: InputDecoration(
            isDense: true,
            hintText: 'https://search.example.com（留空则不启用）',
            hintStyle: TextStyle(fontSize: 12, color: dc.textMuted),
            filled: true,
            fillColor: dc.slotBg,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 11,
              vertical: 9,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(DontChatTokens.radiusSm),
              borderSide: BorderSide.none,
            ),
          ),
          onChanged: widget.notifier.setWebSearchSearxngBaseUrl,
        ),
      ),
    );
  }
}

// ============================================================================
// Tab 3: 模型设置（左中右三列：中列独立底色供应商栏 + 右列模型聚焦区 + 弹窗编辑配置）
// ============================================================================

class _ModelsTab extends StatefulWidget {
  const _ModelsTab({
    super.key,
    required this.state,
    required this.notifier,
    required this.isStandaloneWindow,
  });

  final AppState state;
  final AppStateNotifier notifier;
  final bool isStandaloneWindow;

  @override
  State<_ModelsTab> createState() => _ModelsTabState();
}

class _ModelsTabState extends State<_ModelsTab> {

  Future<void> _fetchAndPickModels(ProviderConfig provider) async {
    final fetched =
        await widget.notifier.fetchRemoteProviderModels(provider.id);
    if (!mounted || fetched == null || fetched.isEmpty) return;

    // 读取异步拉取完成后的最新供应商状态，确保弹窗初始开关状态准确
    final latestProvider = widget.state.providers
            .where((p) => p.id == provider.id)
            .firstOrNull ??
        provider;

    final selectedIds = await showProviderModelPickerDialog(
      context: context,
      provider: latestProvider,
      fetchedModels: fetched,
    );
    if (!mounted || selectedIds == null) return;

    widget.notifier.syncFetchedProviderModels(
      provider.id,
      fetchedModels: fetched,
      selectedModelIds: selectedIds,
    );
  }

  Future<void> _confirmClearAllModels(ProviderConfig provider) async {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierColor: context.dc.scrim,
      builder: (ctx) {
        final dc = ctx.dc;
        return Dialog(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '删除所有模型？',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: dc.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '将清空「${provider.name}」下的全部 ${provider.models.length} 个模型，之后可随时重新新建或拉取。',
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.5,
                      color: dc.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      M3ePillButton(
                        label: '取消',
                        variant: M3eButtonVariant.surface,
                        onPressed: () => Navigator.of(ctx).pop(false),
                      ),
                      const SizedBox(width: 8),
                      M3ePillButton(
                        label: '删除所有',
                        variant: M3eButtonVariant.danger,
                        onPressed: () => Navigator.of(ctx).pop(true),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );

    if (confirmed == true) {
      widget.notifier.clearProviderModels(provider.id);
    }
  }

  Future<void> _showModelSettingsDialog(
    ProviderConfig provider,
    int index,
    ModelInfo model,
  ) async {
    var supportsThinking = model.supportsThinking;
    var supportsVision = model.supportsVision;
    final ctxCtrl = TextEditingController(
      text: model.contextWindow.toString(),
    );
    final maxTokensCtrl = TextEditingController(
      text: model.maxTokens.toString(),
    );

    final saved = await showDialog<bool>(
      context: context,
      barrierColor: context.dc.scrim,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            final dc = ctx.dc;
            return Dialog(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        '模型设置',
                        style: context.dcText.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: dc.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        model.name.isNotEmpty
                            ? '${model.name} (${model.id})'
                            : model.id,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: DontChatTokens.monoStyle(
                          fontSize: 12,
                          color: dc.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 16),
                      M3eSettingsGroup(
                        backgroundColor: dc.canvasBg,
                        children: [
                          M3eSettingsItem(
                            title: '深度思考 / 推理',
                            subtitle: '启用扩展思维链推理能力',
                            trailing: M3eSwitch(
                              value: supportsThinking,
                              label: '深度思考 / 推理',
                              onChanged: (v) => setDialogState(
                                () => supportsThinking = v,
                              ),
                            ),
                          ),
                          M3eSettingsItem(
                            title: '视觉 / 多模态',
                            subtitle: '支持图片与视觉理解输入',
                            trailing: M3eSwitch(
                              value: supportsVision,
                              label: '视觉 / 多模态',
                              onChanged: (v) => setDialogState(
                                () => supportsVision = v,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: _dialogField(
                              ctx,
                              '上下文窗口 (Tokens)',
                              ctxCtrl,
                              hint: '例如：128000',
                              mono: true,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _dialogField(
                              ctx,
                              '最大输出 (Tokens)',
                              maxTokensCtrl,
                              hint: '例如：8192',
                              mono: true,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          M3ePillButton(
                            label: '取消',
                            variant: M3eButtonVariant.surface,
                            onPressed: () => Navigator.of(ctx).pop(false),
                          ),
                          const SizedBox(width: 8),
                          M3ePillButton(
                            label: '保存',
                            variant: M3eButtonVariant.filled,
                            onPressed: () => Navigator.of(ctx).pop(true),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );

    if (saved == true) {
      widget.notifier.updateProviderModelAt(
        provider.id,
        index,
        supportsThinking: supportsThinking,
        supportsVision: supportsVision,
        contextWindow: int.tryParse(ctxCtrl.text.trim()),
        maxTokens: int.tryParse(maxTokensCtrl.text.trim()),
      );
    }

    ctxCtrl.dispose();
    maxTokensCtrl.dispose();
  }

  Future<void> _confirmDeleteProvider(ProviderConfig provider) async {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierColor: context.dc.scrim,
      builder: (ctx) {
        final dc = ctx.dc;
        return Dialog(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '删除提供商「${provider.name}」？',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: dc.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '将移除该提供商的配置、模型列表及已保存在系统钥匙串中的 API Key，该操作无法撤销。',
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.5,
                      color: dc.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      M3ePillButton(
                        label: '取消',
                        variant: M3eButtonVariant.surface,
                        onPressed: () => Navigator.of(ctx).pop(false),
                      ),
                      const SizedBox(width: 8),
                      M3ePillButton(
                        label: '删除',
                        variant: M3eButtonVariant.danger,
                        onPressed: () => Navigator.of(ctx).pop(true),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );

    if (confirmed == true) {
      widget.notifier.removeProvider(provider.id);
    }
  }

  /// 弹窗编辑已有供应商的连接配置（名称、接口协议、API Key、Base URL 与连通性诊断）。
  Future<void> _showEditProviderConfigDialog(ProviderConfig provider) async {
    final result = await showDialog<_EditProviderDialogResult>(
      context: context,
      barrierColor: context.dc.scrim,
      builder: (_) => _EditProviderConfigDialog(
        provider: provider,
        onProbeDraft: widget.notifier.probeProviderDraft,
      ),
    );

    if (result != null) {
      widget.notifier.updateProvider(
        provider.id,
        name: result.name,
        apiFormat: result.apiFormat,
        apiKey: result.apiKey,
        baseUrl: result.baseUrl,
        latencyMs: result.probedLatencyMs,
      );
    }
  }

  /// 点击「添加」按钮时弹出协议格式菜单，选中后进入自动预填对应地址的添加弹窗。
  Future<void> _promptFormatAndAddProvider(BuildContext anchorContext) async {
    final dc = anchorContext.dc;
    final buttonBox = anchorContext.findRenderObject() as RenderBox?;
    final overlay =
        Overlay.of(anchorContext).context.findRenderObject() as RenderBox?;
    if (buttonBox == null || overlay == null) {
      await _showAddProviderDialog(ProviderApiFormat.openaiCompatible);
      return;
    }

    final buttonRect = Rect.fromPoints(
      buttonBox.localToGlobal(Offset.zero, ancestor: overlay),
      buttonBox.localToGlobal(
        buttonBox.size.bottomRight(Offset.zero),
        ancestor: overlay,
      ),
    );

    final selectedFormat = await showMenu<ProviderApiFormat>(
      context: anchorContext,
      color: dc.cardBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(DontChatTokens.radiusMd),
      ),
      position: RelativeRect.fromRect(
        Rect.fromLTWH(
          buttonRect.left,
          buttonRect.bottom + 6,
          buttonRect.width,
          1,
        ),
        Offset.zero & overlay.size,
      ),
      items: [
        for (final format in ProviderApiFormat.values)
          PopupMenuItem<ProviderApiFormat>(
            key: ValueKey('add_provider_format_${format.name}'),
            value: format,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  format.label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: dc.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  format.menuSubtitle,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: dc.textSecondary,
                  ),
                ),
              ],
            ),
          ),
      ],
    );

    if (!mounted || selectedFormat == null) return;
    await _showAddProviderDialog(selectedFormat);
  }

  /// 打开指定协议格式的「添加供应商」配置弹窗，并自动预填该协议的官方 Base URL。
  Future<void> _showAddProviderDialog(ProviderApiFormat format) async {
    final result = await showDialog<_AddProviderDialogResult>(
      context: context,
      barrierColor: context.dc.scrim,
      builder: (_) => _AddProviderDialog(format: format),
    );

    if (result != null) {
      widget.notifier.addCustomProvider(
        name: result.name,
        baseUrl: result.baseUrl,
        apiKey: result.apiKey,
        defaultModelId: result.defaultModelId,
        apiFormat: format,
      );
    }
  }

  Widget _dialogField(
    BuildContext context,
    String label,
    TextEditingController controller, {
    String? hint,
    bool obscure = false,
    bool mono = false,
    Widget? suffixIcon,
  }) =>
      _buildProviderDialogField(
        context,
        label,
        controller,
        hint: hint,
        obscure: obscure,
        mono: mono,
        suffixIcon: suffixIcon,
      );

  /// 中列：以通高独立底色区分整列供应商列表（无圆角外壳、无竖线）。
  Widget _buildProviderColumn(
    BuildContext context,
    ProviderConfig? selected, {
    double width = 224,
  }) {
    final dc = context.dc;
    // 取左侧导航栏 sidebarBg 与右侧画布 canvasBg 的中间表面色，形成平滑的三阶色层
    final columnBg = Color.lerp(dc.sidebarBg, dc.canvasBg, 0.5)!;

    return Container(
      key: const ValueKey('models_provider_column'),
      width: width,
      color: columnBg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: widget.isStandaloneWindow ? 28 : 14,
            child: WindowDragArea(
              isStandaloneSettingsWindow: widget.isStandaloneWindow,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 10, 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '供应商',
                    style: context.dcText.titleSmall?.copyWith(
                      fontSize: 13.5,
                      color: dc.textPrimary,
                    ),
                  ),
                ),
                Builder(
                  builder: (btnCtx) => M3eIconButton(
                    key: const ValueKey('add_provider_column_button'),
                    icon: LucideIcons.plus,
                    tooltip: '添加供应商',
                    size: 28,
                    iconSize: 15,
                    variant: M3eIconButtonVariant.tonal,
                    onPressed: () => _promptFormatAndAddProvider(btnCtx),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: widget.state.providers.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Text(
                        '暂无供应商',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: dc.textMuted,
                        ),
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
                    itemCount: widget.state.providers.length,
                    itemBuilder: (context, index) {
                      final p = widget.state.providers[index];
                      return _ProviderListTile(
                        provider: p,
                        selected: p.id == selected?.id,
                        surfaceBg: columnBg,
                        onTap: () => widget.notifier.selectProvider(p.id),
                        onEditConfig: () => _showEditProviderConfigDialog(p),
                        onDelete: () => _confirmDeleteProvider(p),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  /// 右列：默认不展示 API Key / Base URL 配置参数，完全聚焦当前供应商与可用模型列表。
  Widget _buildDetailContent(BuildContext context, ProviderConfig? provider) {
    final dc = context.dc;
    if (provider == null) {
      return M3eSettingsGroup(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 44),
        children: [
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: dc.slotBg,
                    borderRadius:
                        BorderRadius.circular(DontChatTokens.radiusMd),
                  ),
                  child: Icon(
                    LucideIcons.server,
                    size: 22,
                    color: dc.textMuted,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  '暂无模型供应商',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: dc.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '点击下方按钮选择 OpenAI 兼容、Anthropic 或 Google Gemini 格式添加供应商',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12.5, color: dc.textSecondary),
                ),
                const SizedBox(height: 18),
                Builder(
                  builder: (btnCtx) => M3ePillButton(
                    key: const ValueKey('empty_state_add_provider_button'),
                    label: '添加供应商',
                    icon: LucideIcons.plus,
                    variant: M3eButtonVariant.filled,
                    onPressed: () => _promptFormatAndAddProvider(btnCtx),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    final enabledCount = provider.models.where((m) => m.enabled).length;
    final isRefreshing = widget.state.refreshingModelsProviderId == provider.id;
    final metaLine = [
      provider.description,
      if (provider.latencyMs != null) '延迟 ${provider.latencyMs}ms',
    ].where((s) => s.isNotEmpty).join(' · ');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 无框 Hero Header：展示供应商概览，通过「编辑配置」弹窗按需调整凭证参数
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: dc.accent,
                borderRadius: BorderRadius.circular(DontChatTokens.radiusMd),
              ),
              child: Text(
                provider.badgeText,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: dc.onAccent,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    provider.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.dcText.titleLarge?.copyWith(
                      fontSize: 19,
                      color: dc.textPrimary,
                    ),
                  ),
                  if (metaLine.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      metaLine,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: dc.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 10),
            M3ePillButton(
              label: '编辑配置',
              icon: LucideIcons.slidersHorizontal,
              variant: M3eButtonVariant.surface,
              compact: true,
              onPressed: () => _showEditProviderConfigDialog(provider),
            ),
            const SizedBox(width: 6),
            M3eIconButton(
              icon: LucideIcons.trash2,
              tooltip: '删除提供商',
              size: 30,
              iconSize: 15,
              color: dc.dangerFg,
              hoverBackgroundColor: dc.dangerBg,
              onPressed: () => _confirmDeleteProvider(provider),
            ),
            const SizedBox(width: 6),
            M3eSwitch(
              value: provider.enabled,
              label: '启用 ${provider.name}',
              onChanged: (v) =>
                  widget.notifier.updateProvider(provider.id, enabled: v),
            ),
          ],
        ),
        const SizedBox(height: 24),

        // 可用模型管理区（整块 M3E 卡片，无分隔线）
        M3eSectionHeader(
          title: '可用模型 ($enabledCount / ${provider.models.length} 已启用)',
          trailing: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              M3ePillButton(
                label: isRefreshing ? '获取中' : '获取模型列表',
                variant: M3eButtonVariant.surface,
                compact: true,
                loading: isRefreshing,
                onPressed: isRefreshing
                    ? null
                    : () => _fetchAndPickModels(provider),
              ),
              M3ePillButton(
                label: '新建',
                icon: LucideIcons.plus,
                variant: M3eButtonVariant.tonal,
                compact: true,
                onPressed: () => widget.notifier.addProviderModel(provider.id),
              ),
              M3ePillButton(
                label: '删除所有',
                variant: M3eButtonVariant.danger,
                compact: true,
                onPressed: provider.models.isEmpty
                    ? null
                    : () => _confirmClearAllModels(provider),
              ),
            ],
          ),
        ),
        M3eSettingsGroup(
          itemSpacing: 0,
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    flex: 4,
                    child: Text(
                      'Nick name',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: dc.textMuted,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 5,
                    child: Text(
                      'Model ID',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: dc.textMuted,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 114,
                    child: Text(
                      '操作',
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: dc.textMuted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (provider.models.isEmpty)
              const M3eSettingsItem(
                title: '暂无可用模型',
                subtitle: '点击上方「新建」手动添加，或点击「获取模型列表」自动拉取',
              )
            else
              for (var i = 0; i < provider.models.length; i++)
                _ProviderModelInlineRow(
                  key: ValueKey(
                    provider.models[i].uid.isNotEmpty
                        ? provider.models[i].uid
                        : '${provider.id}_$i',
                  ),
                  model: provider.models[i],
                  onNameChanged: (v) => widget.notifier.updateProviderModelAt(
                    provider.id,
                    i,
                    name: v,
                  ),
                  onIdChanged: (v) => widget.notifier.updateProviderModelAt(
                    provider.id,
                    i,
                    id: v,
                  ),
                  onToggleEnabled: (v) => widget.notifier.updateProviderModelAt(
                    provider.id,
                    i,
                    enabled: v,
                  ),
                  onOpenSettings: () => _showModelSettingsDialog(
                    provider,
                    i,
                    provider.models[i],
                  ),
                  onDelete: () =>
                      widget.notifier.removeProviderModelAt(provider.id, i),
                ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = widget.state.selectedProvider;

    return LayoutBuilder(
      builder: (context, constraints) {
        // 仅在极端窄屏（< 480px）时兜底为上下布局；正常桌面窗口始终保持左中右三列
        final isCompact = constraints.maxWidth < 480;
        if (isCompact) {
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 36),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.state.providers.isNotEmpty) ...[
                  SizedBox(
                    height: 36,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: widget.state.providers.length + 1,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (context, index) {
                        if (index == widget.state.providers.length) {
                          return Builder(
                            builder: (btnCtx) => M3ePillButton(
                              label: '添加',
                              icon: LucideIcons.plus,
                              variant: M3eButtonVariant.tonal,
                              compact: true,
                              onPressed: () =>
                                  _promptFormatAndAddProvider(btnCtx),
                            ),
                          );
                        }
                        final p = widget.state.providers[index];
                        return _ProviderCompactChip(
                          provider: p,
                          selected: p.id == provider?.id,
                          onTap: () => widget.notifier.selectProvider(p.id),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 18),
                ],
                _buildDetailContent(context, provider),
              ],
            ),
          );
        }

        // 标准左中右三列（左：导航栏，中：独立底色通高供应商栏，右：模型详情区）
        final providerWidth = constraints.maxWidth < 720 ? 196.0 : 224.0;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildProviderColumn(context, provider, width: providerWidth),
            Expanded(
              key: const ValueKey('models_detail_column'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: widget.isStandaloneWindow ? 28 : 14,
                    child: WindowDragArea(
                      isStandaloneSettingsWindow: widget.isStandaloneWindow,
                    ),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(28, 4, 28, 40),
                      child: Align(
                        alignment: Alignment.topLeft,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 760),
                          child: _buildDetailContent(context, provider),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ProviderModelInlineRow extends StatefulWidget {
  const _ProviderModelInlineRow({
    super.key,
    required this.model,
    required this.onNameChanged,
    required this.onIdChanged,
    required this.onToggleEnabled,
    required this.onOpenSettings,
    required this.onDelete,
  });

  final ModelInfo model;
  final ValueChanged<String> onNameChanged;
  final ValueChanged<String> onIdChanged;
  final ValueChanged<bool> onToggleEnabled;
  final VoidCallback onOpenSettings;
  final VoidCallback onDelete;

  @override
  State<_ProviderModelInlineRow> createState() =>
      _ProviderModelInlineRowState();
}

class _ProviderModelInlineRowState extends State<_ProviderModelInlineRow> {
  late final TextEditingController _nameController;
  late final TextEditingController _idController;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.model.name);
    _idController = TextEditingController(text: widget.model.id);
  }

  @override
  void didUpdateWidget(covariant _ProviderModelInlineRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.model.name != _nameController.text) {
      _nameController.value = TextEditingValue(
        text: widget.model.name,
        selection: TextSelection.collapsed(offset: widget.model.name.length),
      );
    }
    if (widget.model.id != _idController.text) {
      _idController.value = TextEditingValue(
        text: widget.model.id,
        selection: TextSelection.collapsed(offset: widget.model.id.length),
      );
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _idController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(
        children: [
          Expanded(
            flex: 4,
            child: _M3eFilledField(
              controller: _nameController,
              hintText: 'Nick name',
              onChanged: widget.onNameChanged,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 5,
            child: _M3eFilledField(
              controller: _idController,
              mono: true,
              hintText: 'Model ID',
              onChanged: widget.onIdChanged,
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 114,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                M3eSwitch(
                  value: widget.model.enabled,
                  label: '启用 ${widget.model.name}',
                  onChanged: widget.onToggleEnabled,
                ),
                const SizedBox(width: 4),
                M3eIconButton(
                  icon: LucideIcons.settings2,
                  tooltip: '模型设置',
                  size: 28,
                  iconSize: 15,
                  color: widget.model.supportsThinking
                      ? dc.accentFg
                      : dc.textSecondary,
                  onPressed: widget.onOpenSettings,
                ),
                const SizedBox(width: 2),
                M3eIconButton(
                  icon: LucideIcons.trash2,
                  tooltip: '删除模型',
                  size: 28,
                  iconSize: 15,
                  color: dc.dangerFg,
                  hoverBackgroundColor: dc.dangerBg,
                  onPressed: widget.onDelete,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

enum _ProviderTileMenuAction { editConfig, delete }

/// 中列供应商列表项：使用全不透明表面色平滑过渡（零闪烁），支持右键编辑配置与删除。
class _ProviderListTile extends StatefulWidget {
  const _ProviderListTile({
    required this.provider,
    required this.selected,
    required this.surfaceBg,
    required this.onTap,
    required this.onEditConfig,
    required this.onDelete,
  });

  final ProviderConfig provider;
  final bool selected;
  final Color surfaceBg;
  final VoidCallback onTap;
  final VoidCallback onEditConfig;
  final VoidCallback onDelete;

  @override
  State<_ProviderListTile> createState() => _ProviderListTileState();
}

class _ProviderListTileState extends State<_ProviderListTile> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  Future<void> _showContextMenu(
    BuildContext context,
    Offset globalPosition,
  ) async {
    final dc = context.dc;
    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (overlay == null) return;

    final action = await showMenu<_ProviderTileMenuAction>(
      context: context,
      color: dc.cardBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(DontChatTokens.radiusMd),
      ),
      position: RelativeRect.fromRect(
        Rect.fromLTWH(globalPosition.dx, globalPosition.dy, 1, 1),
        Offset.zero & overlay.size,
      ),
      items: [
        PopupMenuItem<_ProviderTileMenuAction>(
          value: _ProviderTileMenuAction.editConfig,
          height: 36,
          child: Row(
            children: [
              Icon(
                LucideIcons.slidersHorizontal,
                size: 14,
                color: dc.textSecondary,
              ),
              const SizedBox(width: 8),
              Text(
                '编辑配置',
                style: TextStyle(fontSize: 13, color: dc.textPrimary),
              ),
            ],
          ),
        ),
        PopupMenuItem<_ProviderTileMenuAction>(
          value: _ProviderTileMenuAction.delete,
          height: 36,
          child: Row(
            children: [
              Icon(LucideIcons.trash2, size: 14, color: dc.dangerFg),
              const SizedBox(width: 8),
              Text(
                '删除提供商',
                style: TextStyle(fontSize: 13, color: dc.dangerFg),
              ),
            ],
          ),
        ),
      ],
    );

    if (!mounted) return;
    switch (action) {
      case _ProviderTileMenuAction.editConfig:
        widget.onEditConfig();
      case _ProviderTileMenuAction.delete:
        widget.onDelete();
      case null:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    final fastDuration =
        DontChatTokens.duration(context, DontChatTokens.fastDuration);
    final selectedBg = Color.alphaBlend(dc.accentSoft, widget.surfaceBg);
    final hoverBg = Color.lerp(widget.surfaceBg, dc.sidebarHover, 0.72)!;
    final bg = widget.selected
        ? selectedBg
        : (_hovered ? hoverBg : widget.surfaceBg);

    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Semantics(
        button: true,
        selected: widget.selected,
        label: widget.provider.name,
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
            onSecondaryTapDown: (details) =>
                _showContextMenu(context, details.globalPosition),
            child: AnimatedScale(
              scale: _pressed ? 0.97 : 1.0,
              duration: fastDuration,
              curve: DontChatTokens.easeSpring,
              child: AnimatedContainer(
                duration: fastDuration,
                curve: DontChatTokens.effectsCurve,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(
                    _pressed ? DontChatTokens.radiusSm : DontChatTokens.radiusMd,
                  ),
                  border:
                      _focused ? Border.all(color: dc.accent, width: 2) : null,
                ),
                child: Row(
                  children: [
                    AnimatedContainer(
                      duration: fastDuration,
                      curve: DontChatTokens.effectsCurve,
                      width: 26,
                      height: 26,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: widget.selected ? dc.accent : dc.cardBg,
                        borderRadius:
                            BorderRadius.circular(DontChatTokens.radiusXs),
                      ),
                      child: Text(
                        widget.provider.badgeText,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color:
                              widget.selected ? dc.onAccent : dc.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        widget.provider.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: widget.selected
                              ? FontWeight.w600
                              : FontWeight.w500,
                          color:
                              widget.selected ? dc.accentFg : dc.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${widget.provider.models.length}',
                      style: TextStyle(
                        fontSize: 11,
                        color: dc.textMuted,
                        fontFeatures: DontChatTokens.tabularFeatures,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      width: 6.5,
                      height: 6.5,
                      decoration: BoxDecoration(
                        color: widget.provider.enabled
                            ? dc.successDot
                            : dc.divider,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 窄窗口下使用的紧凑横向供应商切换胶囊。
class _ProviderCompactChip extends StatelessWidget {
  const _ProviderCompactChip({
    required this.provider,
    required this.selected,
    required this.onTap,
  });

  final ProviderConfig provider;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration:
              DontChatTokens.duration(context, DontChatTokens.fastDuration),
          curve: DontChatTokens.effectsCurve,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? dc.accent : dc.cardBg,
            borderRadius: BorderRadius.circular(DontChatTokens.radiusPill),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: selected
                      ? dc.onAccent
                      : (provider.enabled ? dc.successDot : dc.divider),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 7),
              Text(
                provider.name,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: selected ? dc.onAccent : dc.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _M3eFilledField extends StatefulWidget {
  const _M3eFilledField({
    required this.controller,
    this.obscureText = false,
    this.mono = false,
    this.hintText,
    this.suffixIcon,
    required this.onChanged,
  });

  final TextEditingController controller;
  final bool obscureText;
  final bool mono;
  final String? hintText;
  final Widget? suffixIcon;
  final ValueChanged<String> onChanged;

  @override
  State<_M3eFilledField> createState() => _M3eFilledFieldState();
}

class _M3eFilledFieldState extends State<_M3eFilledField> {
  final _focusNode = FocusNode();
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(() {
      if (mounted) setState(() => _focused = _focusNode.hasFocus);
    });
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    return SizedBox(
      height: 36,
      child: TextField(
        focusNode: _focusNode,
        controller: widget.controller,
        obscureText: widget.obscureText,
        onChanged: widget.onChanged,
        style: widget.mono
            ? DontChatTokens.monoStyle(fontSize: 13, color: dc.textPrimary)
            : TextStyle(fontSize: 13, color: dc.textPrimary),
        decoration: InputDecoration(
          isDense: true,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          hintText: widget.hintText,
          hintStyle: TextStyle(
            fontSize: 12.5,
            fontFamily: null,
            color: dc.textMuted,
          ),
          filled: true,
          fillColor: _focused ? dc.canvasBg : dc.slotBg,
          suffixIcon: widget.suffixIcon,
          suffixIconConstraints: const BoxConstraints(
            minHeight: 36,
            minWidth: 34,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(DontChatTokens.radiusSm),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(DontChatTokens.radiusSm),
            borderSide: BorderSide(color: dc.accent, width: 1.5),
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// Tab 3: MCP 与 Pi 运行时
// ============================================================================

class _McpTab extends StatelessWidget {
  const _McpTab({required this.state, required this.notifier});

  final AppState state;
  final AppStateNotifier notifier;

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    final (statusLabel, statusBg, statusFg) = switch (state.piStatus) {
      PiRuntimeStatus.ready => ('RPC 运行中', dc.successBg, dc.successFg),
      PiRuntimeStatus.starting => ('启动中...', dc.warningBg, dc.warningFg),
      PiRuntimeStatus.error => ('异常', dc.dangerBg, dc.dangerFg),
      PiRuntimeStatus.stopped => (
          state.piBinaryPath != null ? '已就绪' : '未检测到',
          dc.slotBg,
          dc.textSecondary,
        ),
    };
    final piError = state.piError;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SettingsPageHeader(
          title: 'MCP 与运行时',
          subtitle: '管理内置 Pi Agent 引擎与外部工具服务',
        ),
        const M3eSectionHeader(title: 'Pi 运行时引擎'),
        M3eSettingsGroup(
          children: [
            M3eSettingsItem(
              leading: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: dc.accentSoft,
                  borderRadius: BorderRadius.circular(DontChatTokens.radiusSm),
                ),
                child: Icon(LucideIcons.cpu, size: 18, color: dc.accentFg),
              ),
              title: 'Pi Agent 运行时',
              subtitle: state.piBinaryPath ??
                  '未找到 pi 二进制，请运行 scripts/fetch_pi_binary.sh',
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: statusBg,
                      borderRadius:
                          BorderRadius.circular(DontChatTokens.radiusPill),
                    ),
                    child: Text(
                      statusLabel,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: statusFg,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  M3ePillButton(
                    label: '重启引擎',
                    variant: M3eButtonVariant.tonal,
                    compact: true,
                    onPressed: notifier.ensurePiRunning,
                  ),
                ],
              ),
            ),
            if (piError != null && piError.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: _PiErrorBanner(error: piError),
              ),
          ],
        ),
        const SizedBox(height: 24),
        const M3eSectionHeader(
          title: 'MCP 工具服务',
          subtitle: '为 Agent 扩展本地与外部工具能力',
        ),
        M3eSettingsGroup(
          itemSpacing: 4,
          children: [
            for (final server in state.mcpServers)
              M3eSettingsItem(
                title: server.name,
                subtitle: server.description,
                bottom: server.command.trim().isNotEmpty
                    ? Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: dc.slotBg,
                            borderRadius: BorderRadius.circular(
                              DontChatTokens.radiusBadge,
                            ),
                          ),
                          child: Text(
                            server.command,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: DontChatTokens.monoStyle(
                              fontSize: 11,
                              color: dc.textMuted,
                            ),
                          ),
                        ),
                      )
                    : null,
                trailing: M3eSwitch(
                  value: server.enabled,
                  label: '启用 ${server.name}',
                  onChanged: (_) => notifier.toggleMcpServer(server.id),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _PiErrorBanner extends StatefulWidget {
  const _PiErrorBanner({required this.error});

  final String error;

  @override
  State<_PiErrorBanner> createState() => _PiErrorBannerState();
}

class _PiErrorBannerState extends State<_PiErrorBanner> {
  bool _copied = false;

  Future<void> _copyError() async {
    await Clipboard.setData(ClipboardData(text: widget.error));
    if (!mounted) return;
    setState(() => _copied = true);
    await Future<void>.delayed(const Duration(seconds: 2));
    if (mounted) setState(() => _copied = false);
  }

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: dc.dangerBg,
        borderRadius: BorderRadius.circular(DontChatTokens.radiusMd),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(
              LucideIcons.circleAlert,
              size: 15,
              color: dc.dangerFg,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SelectableText(
              widget.error,
              style: DontChatTokens.monoStyle(
                fontSize: 12,
                color: dc.dangerFg,
                height: 1.45,
              ),
            ),
          ),
          const SizedBox(width: 8),
          M3eIconButton(
            icon: _copied ? LucideIcons.check : LucideIcons.copy,
            tooltip: _copied ? '已复制' : '复制错误信息',
            size: 26,
            iconSize: 14,
            color: dc.dangerFg,
            hoverBackgroundColor: dc.danger.withValues(alpha: 0.14),
            onPressed: _copyError,
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// Tab 4: 外观设置
// ============================================================================

class _AppearanceTab extends StatelessWidget {
  const _AppearanceTab({required this.state, required this.notifier});

  final AppState state;
  final AppStateNotifier notifier;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SettingsPageHeader(
          title: '外观',
          subtitle: '调整浅色与深色主题，主窗口与设置窗口将实时同步',
        ),
        const M3eSectionHeader(title: '界面外观'),
        M3eSettingsGroup(
          children: [
            M3eSettingsItem(
              title: '主题模式',
              subtitle: '选择浅色、深色或跟随 macOS 系统外观',
              bottom: Align(
                alignment: Alignment.centerLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 340),
                  child: BentoPillSegmentBar<ThemeMode>(
                    selected: state.themeMode,
                    onChanged: notifier.setThemeMode,
                    items: const [
                      (ThemeMode.light, '浅色'),
                      (ThemeMode.dark, '深色'),
                      (ThemeMode.system, '跟随系统'),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 22),
        const M3eSectionHeader(
          title: '思考内容',
          subtitle: '控制推理模型思考过程的默认展开与折叠行为',
        ),
        M3eSettingsGroup(
          itemSpacing: 4,
          children: [
            M3eSettingsItem(
              title: '默认折叠思考内容',
              subtitle: '开启后流式思考与历史消息均默认收起，点击可手动展开',
              trailing: M3eSwitch(
                value: state.defaultCollapseThinking,
                label: '默认折叠思考内容',
                onChanged: notifier.setDefaultCollapseThinking,
              ),
            ),
            M3eSettingsItem(
              title: '完成推理后自动折叠思考内容',
              subtitle: '推理过程中展开展示，完成后自动收起（未开启默认折叠时生效）',
              enabled: !state.defaultCollapseThinking,
              trailing: M3eSwitch(
                value: state.autoCollapseThinkingAfterComplete,
                label: '完成推理后自动折叠思考内容',
                enabled: !state.defaultCollapseThinking,
                onChanged: state.defaultCollapseThinking
                    ? null
                    : notifier.setAutoCollapseThinkingAfterComplete,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _AddProviderDialogResult {
  const _AddProviderDialogResult({
    required this.name,
    required this.baseUrl,
    required this.apiKey,
    required this.defaultModelId,
  });

  final String name;
  final String baseUrl;
  final String apiKey;
  final String defaultModelId;
}

/// 添加供应商弹窗：独立管理控制器生命周期，避免关闭退场动画期间提前释放已获焦控制器。
class _AddProviderDialog extends StatefulWidget {
  const _AddProviderDialog({required this.format});

  final ProviderApiFormat format;

  @override
  State<_AddProviderDialog> createState() => _AddProviderDialogState();
}

class _AddProviderDialogState extends State<_AddProviderDialog> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _urlCtrl;
  late final TextEditingController _keyCtrl;
  late final TextEditingController _modelCtrl;
  bool _obscureKey = true;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController();
    _urlCtrl = TextEditingController(text: widget.format.defaultBaseUrl);
    _keyCtrl = TextEditingController();
    _modelCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _urlCtrl.dispose();
    _keyCtrl.dispose();
    _modelCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _nameCtrl.text.trim();
    final url = _urlCtrl.text.trim();
    if (name.isEmpty || url.isEmpty) return;
    Navigator.of(context).pop(
      _AddProviderDialogResult(
        name: name,
        baseUrl: url,
        apiKey: _keyCtrl.text,
        defaultModelId: _modelCtrl.text,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    final format = widget.format;
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '添加 ${format.label} 供应商',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: dc.textPrimary,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: dc.accentSoft,
                      borderRadius: BorderRadius.circular(
                        DontChatTokens.radiusBadge,
                      ),
                    ),
                    child: Text(
                      format.label,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: dc.accentFg,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                format.menuSubtitle,
                style: TextStyle(fontSize: 12.5, color: dc.textSecondary),
              ),
              const SizedBox(height: 16),
              _buildProviderDialogField(
                context,
                '名称',
                _nameCtrl,
                hint: format.nameHint,
              ),
              const SizedBox(height: 10),
              _buildProviderDialogField(
                context,
                'API Base URL',
                _urlCtrl,
                hint: format.defaultBaseUrl,
                mono: true,
              ),
              const SizedBox(height: 10),
              _buildProviderDialogField(
                context,
                'API Key（可选）',
                _keyCtrl,
                hint: format.apiKeyHint,
                obscure: _obscureKey,
                mono: true,
                suffixIcon: _buildApiKeyVisibilityToggle(
                  context,
                  obscure: _obscureKey,
                  onToggle: () => setState(() => _obscureKey = !_obscureKey),
                ),
              ),
              const SizedBox(height: 10),
              _buildProviderDialogField(
                context,
                '默认模型 ID（可选）',
                _modelCtrl,
                hint: format.defaultModelHint,
                mono: true,
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  M3ePillButton(
                    label: '取消',
                    variant: M3eButtonVariant.surface,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: 8),
                  M3ePillButton(
                    label: '添加',
                    variant: M3eButtonVariant.filled,
                    onPressed: _submit,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EditProviderDialogResult {
  const _EditProviderDialogResult({
    required this.name,
    required this.apiFormat,
    required this.apiKey,
    required this.baseUrl,
    this.probedLatencyMs,
  });

  final String name;
  final ProviderApiFormat apiFormat;
  final String apiKey;
  final String baseUrl;
  final int? probedLatencyMs;
}

/// 编辑已有供应商配置弹窗：支持修改名称、切换协议格式、配置凭证及连通性诊断。
class _EditProviderConfigDialog extends StatefulWidget {
  const _EditProviderConfigDialog({
    required this.provider,
    required this.onProbeDraft,
  });

  final ProviderConfig provider;
  final Future<ProviderProbeResult> Function(ProviderConfig draft) onProbeDraft;

  @override
  State<_EditProviderConfigDialog> createState() =>
      _EditProviderConfigDialogState();
}

class _EditProviderConfigDialogState extends State<_EditProviderConfigDialog> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _keyCtrl;
  late final TextEditingController _urlCtrl;
  late ProviderApiFormat _selectedFormat;
  bool _obscureKey = true;
  bool _isProbing = false;
  String? _probeMessage;
  int? _probedLatencyMs;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.provider.name);
    _keyCtrl = TextEditingController(text: widget.provider.apiKey);
    _urlCtrl = TextEditingController(text: widget.provider.baseUrl);
    _selectedFormat = widget.provider.apiFormat;
    if (widget.provider.latencyMs != null) {
      _probeMessage = '上次检测延迟 ${widget.provider.latencyMs}ms';
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _keyCtrl.dispose();
    _urlCtrl.dispose();
    super.dispose();
  }

  Future<void> _runProbe() async {
    if (_isProbing) return;
    setState(() {
      _isProbing = true;
      _probeMessage = '正在检测连通性...';
    });
    final draft = widget.provider.copyWith(
      name: _nameCtrl.text.trim().isNotEmpty
          ? _nameCtrl.text.trim()
          : widget.provider.name,
      apiFormat: _selectedFormat,
      apiKey: _keyCtrl.text,
      baseUrl: _urlCtrl.text.trim(),
    );
    final result = await widget.onProbeDraft(draft);
    if (!mounted) return;
    setState(() {
      _isProbing = false;
      _probeMessage = result.message;
      if (result.ok) {
        _probedLatencyMs = result.latencyMs;
      }
    });
  }

  void _save() {
    final name = _nameCtrl.text.trim();
    final url = _urlCtrl.text.trim();
    if (name.isEmpty || url.isEmpty) return;
    Navigator.of(context).pop(
      _EditProviderDialogResult(
        name: name,
        apiFormat: _selectedFormat,
        apiKey: _keyCtrl.text,
        baseUrl: url,
        probedLatencyMs: _probedLatencyMs,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '编辑「${widget.provider.name}」配置',
                style: context.dcText.titleMedium?.copyWith(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: dc.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '环境变量 ${_selectedFormat.defaultApiKeyEnvVar} · API Key 安全存入系统钥匙串',
                style: TextStyle(
                  fontSize: 12.5,
                  color: dc.textSecondary,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                '接口格式',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: dc.textSecondary,
                ),
              ),
              const SizedBox(height: 6),
              BentoPillSegmentBar<ProviderApiFormat>(
                selected: _selectedFormat,
                items: [
                  for (final f in ProviderApiFormat.values) (f, f.label),
                ],
                onChanged: (nextFormat) {
                  setState(() {
                    final prevDefault = _selectedFormat.defaultBaseUrl;
                    _selectedFormat = nextFormat;
                    final curUrl = _urlCtrl.text.trim();
                    if (curUrl.isEmpty || curUrl == prevDefault) {
                      _urlCtrl.text = nextFormat.defaultBaseUrl;
                    }
                  });
                },
              ),
              const SizedBox(height: 12),
              _buildProviderDialogField(
                context,
                '供应商名称',
                _nameCtrl,
                hint: _selectedFormat.nameHint,
              ),
              const SizedBox(height: 12),
              _buildProviderDialogField(
                context,
                'API Key',
                _keyCtrl,
                hint: _selectedFormat.apiKeyHint,
                obscure: _obscureKey,
                mono: true,
                suffixIcon: _buildApiKeyVisibilityToggle(
                  context,
                  obscure: _obscureKey,
                  onToggle: () => setState(() => _obscureKey = !_obscureKey),
                ),
              ),
              const SizedBox(height: 12),
              _buildProviderDialogField(
                context,
                'API Base URL',
                _urlCtrl,
                hint: _selectedFormat.defaultBaseUrl,
                mono: true,
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: dc.canvasBg,
                  borderRadius: BorderRadius.circular(DontChatTokens.radiusMd),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '连接诊断',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: dc.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _probeMessage ?? '使用当前输入参数检测接口连通性',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: dc.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    M3ePillButton(
                      label: _isProbing ? '检测中' : '检测连通',
                      variant: M3eButtonVariant.surface,
                      compact: true,
                      loading: _isProbing,
                      onPressed: _isProbing ? null : _runProbe,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  M3ePillButton(
                    label: '取消',
                    variant: M3eButtonVariant.surface,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: 8),
                  M3ePillButton(
                    label: '保存',
                    variant: M3eButtonVariant.filled,
                    onPressed: _save,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _buildApiKeyVisibilityToggle(
  BuildContext context, {
  required bool obscure,
  required VoidCallback onToggle,
}) {
  final dc = context.dc;
  return Semantics(
    button: true,
    label: obscure ? '显示 API Key' : '隐藏 API Key',
    child: Tooltip(
      message: obscure ? '显示密钥' : '隐藏密钥',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onToggle,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Icon(
              obscure ? LucideIcons.eye : LucideIcons.eyeOff,
              size: 15,
              color: dc.textSecondary,
            ),
          ),
        ),
      ),
    ),
  );
}

Widget _buildProviderDialogField(
  BuildContext context,
  String label,
  TextEditingController controller, {
  String? hint,
  bool obscure = false,
  bool mono = false,
  Widget? suffixIcon,
}) {
  final dc = context.dc;
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: dc.textSecondary,
        ),
      ),
      const SizedBox(height: 5),
      _M3eFilledField(
        controller: controller,
        obscureText: obscure,
        mono: mono,
        hintText: hint,
        suffixIcon: suffixIcon,
        onChanged: (_) {},
      ),
    ],
  );
}
