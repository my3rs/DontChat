import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

import '../../core/theme/dontchat_colors.dart';
import '../../core/theme/dontchat_theme.dart';
import '../../state/app_state.dart';
import '../artifact/artifact_panel.dart';
import '../chat/chat_surface.dart';
import '../command_palette/command_palette_dialog.dart';
import '../settings/settings_view.dart';
import '../sidebar/sidebar_view.dart';

class DesktopShell extends ConsumerStatefulWidget {
  const DesktopShell({super.key});

  @override
  ConsumerState<DesktopShell> createState() => _DesktopShellState();
}

class _DesktopShellState extends ConsumerState<DesktopShell> {
  ListenerId? _windowListenerId;
  double _sidebarWidth = DontChatTokens.sidebarExpandedWidth;
  double? _customArtifactWidth;
  bool _draggingSidebar = false;
  bool _draggingArtifact = false;

  @override
  void initState() {
    super.initState();
    if (Platform.isMacOS || Platform.isWindows || Platform.isLinux) {
      try {
        final window = WindowManager.instance.getCurrent();
        _windowListenerId = window?.addListener((event) {
          if (event is WindowCloseRequestedEvent ||
              event is WindowClosedEvent) {
            ref.read(piRuntimeServiceProvider).stop();
          }
        });
      } catch (_) {
        // Ignore in widget tests without native window_manager bindings.
      }
    }
  }

  @override
  void dispose() {
    if (_windowListenerId != null) {
      try {
        WindowManager.instance
            .getCurrent()
            ?.removeListener(_windowListenerId!);
      } catch (_) {}
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    final state = ref.watch(appStateProvider);
    final notifier = ref.read(appStateProvider.notifier);

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.keyK, meta: true): () {
          showCommandPalette(context);
        },
        const SingleActivator(LogicalKeyboardKey.keyN, meta: true): () {
          notifier.createNewThread();
        },
        const SingleActivator(LogicalKeyboardKey.comma, meta: true): () {
          notifier.openSettings();
        },
        const SingleActivator(LogicalKeyboardKey.backslash, meta: true): () {
          notifier.toggleSidebar();
        },
        const SingleActivator(LogicalKeyboardKey.keyB, meta: true): () {
          notifier.toggleSidebar();
        },
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (state.mainViewMode == MainViewMode.settings) {
            notifier.backToChat();
          }
        },
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: dc.canvasBg,
          body: LayoutBuilder(
            builder: (context, constraints) {
              final maxWidth = constraints.maxWidth;
              final isChatMode = state.mainViewMode == MainViewMode.chat;
              final forceCollapseSidebar =
                  isChatMode && state.artifactPanelOpen && maxWidth < 960;
              final sidebarEffectiveCollapsed =
                  forceCollapseSidebar || state.sidebarCollapsed;
              final artifactAsDrawer =
                  state.artifactPanelOpen && maxWidth < 860;

              final responsiveArtifactWidth =
                  (maxWidth * 0.30).clamp(340.0, 430.0);
              final currentSidebarWidth = sidebarEffectiveCollapsed
                  ? DontChatTokens.sidebarCollapsedWidth
                  : _sidebarWidth;
              final maxAllowedArtifact =
                  (maxWidth - currentSidebarWidth - 340.0).clamp(320.0, 560.0);
              final artifactWidth = artifactAsDrawer
                  ? responsiveArtifactWidth
                  : (_customArtifactWidth ?? responsiveArtifactWidth)
                      .clamp(320.0, maxAllowedArtifact);

              return Row(
                children: [
                  Stack(
                    children: [
                      SidebarView(
                        forceCollapsed: forceCollapseSidebar,
                        expandedWidth: _sidebarWidth,
                        animateWidth: !_draggingSidebar,
                      ),
                      if (!sidebarEffectiveCollapsed)
                        Positioned(
                          top: 0,
                          bottom: 0,
                          right: 0,
                          width: 4,
                          child: _SplitResizeHandle(
                            dragging: _draggingSidebar,
                            onDragStart: () =>
                                setState(() => _draggingSidebar = true),
                            onDragEnd: () =>
                                setState(() => _draggingSidebar = false),
                            onDragDelta: (dx) {
                              setState(() {
                                _sidebarWidth =
                                    (_sidebarWidth + dx).clamp(220.0, 360.0);
                              });
                            },
                            onDoubleTap: () {
                              setState(() {
                                _sidebarWidth =
                                    DontChatTokens.sidebarExpandedWidth;
                              });
                            },
                          ),
                        ),
                    ],
                  ),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: DontChatTokens.duration(
                        context,
                        DontChatTokens.effectsDefaultDuration,
                      ),
                      switchInCurve: DontChatTokens.effectsCurve,
                      switchOutCurve: DontChatTokens.effectsCurve,
                      transitionBuilder: (child, animation) {
                        if (MediaQuery.disableAnimationsOf(context)) {
                          return child;
                        }
                        return FadeTransition(
                          opacity: animation,
                          child: SlideTransition(
                            position: Tween<Offset>(
                              begin: const Offset(0, 0.012),
                              end: Offset.zero,
                            ).animate(animation),
                            child: child,
                          ),
                        );
                      },
                      child: state.mainViewMode == MainViewMode.settings
                          ? const SettingsView(key: ValueKey('settings_view'))
                          : Stack(
                              key: const ValueKey('chat_workspace'),
                              children: [
                                Row(
                                  children: [
                                    const Expanded(child: ChatSurface()),
                                    AnimatedSwitcher(
                                      duration: DontChatTokens.duration(
                                        context,
                                        DontChatTokens.spatialDefaultDuration,
                                      ),
                                      switchInCurve:
                                          DontChatTokens.spatialDefaultCurve,
                                      switchOutCurve:
                                          DontChatTokens.effectsCurve,
                                      layoutBuilder:
                                          (currentChild, previousChildren) {
                                        return Stack(
                                          alignment: Alignment.centerRight,
                                          children: [
                                            ...previousChildren,
                                            ?currentChild,
                                          ],
                                        );
                                      },
                                      transitionBuilder: (child, animation) {
                                        if (MediaQuery.disableAnimationsOf(
                                          context,
                                        )) {
                                          return child;
                                        }
                                        return SizeTransition(
                                          axis: Axis.horizontal,
                                          alignment: Alignment.centerLeft,
                                          sizeFactor: animation,
                                          child: FadeTransition(
                                            opacity: animation,
                                            child: child,
                                          ),
                                        );
                                      },
                                      child: (state.artifactPanelOpen &&
                                              !artifactAsDrawer)
                                          ? Stack(
                                              key: const ValueKey(
                                                'artifact_docked_open',
                                              ),
                                              children: [
                                                ArtifactPanel(
                                                  width: artifactWidth,
                                                ),
                                                Positioned(
                                                  top: 0,
                                                  bottom: 0,
                                                  left: 0,
                                                  width: 4,
                                                  child: _SplitResizeHandle(
                                                    dragging: _draggingArtifact,
                                                    onDragStart: () => setState(
                                                      () => _draggingArtifact =
                                                          true,
                                                    ),
                                                    onDragEnd: () => setState(
                                                      () => _draggingArtifact =
                                                          false,
                                                    ),
                                                    onDragDelta: (dx) {
                                                      setState(() {
                                                        final next =
                                                            artifactWidth - dx;
                                                        _customArtifactWidth =
                                                            next.clamp(
                                                          320.0,
                                                          maxAllowedArtifact,
                                                        );
                                                      });
                                                    },
                                                    onDoubleTap: () {
                                                      setState(
                                                        () =>
                                                            _customArtifactWidth =
                                                                null,
                                                      );
                                                    },
                                                  ),
                                                ),
                                              ],
                                            )
                                          : const SizedBox.shrink(
                                              key: ValueKey(
                                                'artifact_docked_closed',
                                              ),
                                            ),
                                    ),
                                  ],
                                ),
                                Positioned(
                                  top: 0,
                                  left: 220,
                                  right: state.artifactPanelOpen &&
                                          !artifactAsDrawer
                                      ? artifactWidth + 16
                                      : 60,
                                  height: 54,
                                  child: const _WindowDragArea(),
                                ),
                                Positioned.fill(
                                  child: IgnorePointer(
                                    ignoring: !artifactAsDrawer,
                                    child: AnimatedSwitcher(
                                      duration: DontChatTokens.duration(
                                        context,
                                        DontChatTokens.effectsDefaultDuration,
                                      ),
                                      switchInCurve:
                                          DontChatTokens.effectsCurve,
                                      switchOutCurve:
                                          DontChatTokens.effectsCurve,
                                      child: artifactAsDrawer
                                          ? Stack(
                                              key: const ValueKey(
                                                'artifact_drawer_open',
                                              ),
                                              children: [
                                                Positioned.fill(
                                                  child: GestureDetector(
                                                    onTap: notifier
                                                        .closeArtifactPanel,
                                                    child: ColoredBox(
                                                      color: dc.scrim,
                                                    ),
                                                  ),
                                                ),
                                                Positioned(
                                                  top: 0,
                                                  bottom: 0,
                                                  right: 0,
                                                  child: DecoratedBox(
                                                    decoration: BoxDecoration(
                                                      boxShadow: [
                                                        BoxShadow(
                                                          color: dc
                                                              .popoverShadowColor,
                                                          blurRadius: 24,
                                                          offset: const Offset(
                                                            -4,
                                                            0,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                    child: ArtifactPanel(
                                                      width: artifactWidth,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            )
                                          : const SizedBox.shrink(
                                              key: ValueKey(
                                                'artifact_drawer_closed',
                                              ),
                                            ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _SplitResizeHandle extends StatefulWidget {
  const _SplitResizeHandle({
    required this.dragging,
    required this.onDragStart,
    required this.onDragEnd,
    required this.onDragDelta,
    required this.onDoubleTap,
  });

  final bool dragging;
  final VoidCallback onDragStart;
  final VoidCallback onDragEnd;
  final ValueChanged<double> onDragDelta;
  final VoidCallback onDoubleTap;

  @override
  State<_SplitResizeHandle> createState() => _SplitResizeHandleState();
}

class _SplitResizeHandleState extends State<_SplitResizeHandle> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    final active = _hovered || widget.dragging;
    return MouseRegion(
      cursor: SystemMouseCursors.resizeColumn,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragStart: (_) => widget.onDragStart(),
        onHorizontalDragUpdate: (details) =>
            widget.onDragDelta(details.delta.dx),
        onHorizontalDragEnd: (_) => widget.onDragEnd(),
        onHorizontalDragCancel: widget.onDragEnd,
        onDoubleTap: widget.onDoubleTap,
        child: Center(
          child: AnimatedContainer(
            duration:
                DontChatTokens.duration(context, DontChatTokens.fastDuration),
            width: active ? 2 : 0,
            color: active ? dc.accent : dc.accent.withValues(alpha: 0),
          ),
        ),
      ),
    );
  }
}

class _WindowDragArea extends StatelessWidget {
  const _WindowDragArea();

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
