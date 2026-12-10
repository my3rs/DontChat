import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../core/theme/dontchat_colors.dart';
import '../../core/theme/dontchat_theme.dart';
import '../../core/widgets/m3e_widgets.dart';
import '../../core/workspace/default_workspace.dart';
import '../../models/chat_models.dart';
import '../../state/app_state.dart';
import 'message_turn_widget.dart';

class ChatSurface extends ConsumerStatefulWidget {
  const ChatSurface({super.key});

  @override
  ConsumerState<ChatSurface> createState() => _ChatSurfaceState();
}

class _ChatSurfaceState extends ConsumerState<ChatSurface>
    with SingleTickerProviderStateMixin {
  final _scrollController = ScrollController();
  final _composerController = TextEditingController();
  final _composerFocusNode = FocusNode();
  final _modelSearchController = TextEditingController();
  final _modelMenuLayerLink = LayerLink();
  final _modelMenuOverlayController = OverlayPortalController();
  late final AnimationController _modelMenuController;
  final Map<String, GlobalKey> _turnKeys = {};

  bool _composerFocused = false;
  bool _isDraggingFiles = false;
  bool _modelMenuOpen = false;
  String _modelSearch = '';
  bool _webSearchOn = true;
  int _activeTurnIndex = 0;

  bool _isAtBottom = true;
  bool _showScrollToBottom = false;
  String? _lastThreadId;
  int _lastStreamSignature = 0;
  List<String> _currentUserTurnIds = const [];

  @override
  void initState() {
    super.initState();
    _modelMenuController = AnimationController(
      vsync: this,
      duration: DontChatTokens.normalDuration,
      reverseDuration: DontChatTokens.fastDuration,
    )..addStatusListener((status) {
        if (status == AnimationStatus.dismissed &&
            !_modelMenuOpen &&
            _modelMenuOverlayController.isShowing) {
          _modelMenuOverlayController.hide();
        }
      });
    _scrollController.addListener(_handleScroll);
    _composerFocusNode.addListener(() {
      if (mounted) setState(() => _composerFocused = _composerFocusNode.hasFocus);
    });
  }

  @override
  void dispose() {
    _modelMenuController.dispose();
    _scrollController.removeListener(_handleScroll);
    _scrollController.dispose();
    _composerController.dispose();
    _composerFocusNode.dispose();
    _modelSearchController.dispose();
    super.dispose();
  }

  Future<void> _pickAttachments() async {
    final files = await openFiles(
      confirmButtonText: '添加到对话',
    );
    if (files.isEmpty) return;
    await _attachFilePaths(files.map((f) => f.path).toList());
  }

  Future<void> _attachFilePaths(List<String> paths) async {
    final items = <ChatAttachment>[];
    const imageExts = {'.png', '.jpg', '.jpeg', '.webp', '.gif', '.bmp', '.heic'};
    for (final path in paths) {
      final file = File(path);
      if (!await file.exists()) continue;
      final size = await file.length();
      final ext = p.extension(path).toLowerCase();
      items.add(
        ChatAttachment(
          path: path,
          name: p.basename(path),
          sizeBytes: size,
          isImage: imageExts.contains(ext),
        ),
      );
    }
    if (items.isNotEmpty) {
      ref.read(appStateProvider.notifier).addAttachments(items);
    }
  }

  void _handleScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    final distanceFromBottom = (pos.maxScrollExtent - pos.pixels).clamp(0.0, double.infinity);
    final nextAtBottom = distanceFromBottom < 80;
    final nextShowBtn = distanceFromBottom > 120;

    var nextActive = _activeTurnIndex;
    if (_currentUserTurnIds.isNotEmpty) {
      int? lastAboveAnchor;
      int? firstVisible;
      for (var i = 0; i < _currentUserTurnIds.length; i++) {
        final ctx = _turnKeys[_currentUserTurnIds[i]]?.currentContext;
        if (ctx == null) continue;
        final box = ctx.findRenderObject() as RenderBox?;
        if (box == null || !box.hasSize) continue;
        final dy = box.localToGlobal(Offset.zero).dy;
        firstVisible ??= i;
        if (dy <= 180) {
          lastAboveAnchor = i;
        }
      }
      if (lastAboveAnchor != null) {
        nextActive = lastAboveAnchor;
      } else if (firstVisible != null) {
        nextActive = firstVisible;
      }
    }

    if (nextAtBottom != _isAtBottom ||
        nextShowBtn != _showScrollToBottom ||
        nextActive != _activeTurnIndex) {
      setState(() {
        _isAtBottom = nextAtBottom;
        _showScrollToBottom = nextShowBtn;
        _activeTurnIndex = nextActive;
      });
    }
  }

  void _scrollToBottom({bool animate = true}) {
    if (!_scrollController.hasClients) return;
    final target = _scrollController.position.maxScrollExtent;
    if (animate && !MediaQuery.disableAnimationsOf(context)) {
      _scrollController.animateTo(
        target,
        duration: DontChatTokens.normalDuration,
        curve: DontChatTokens.easeOut,
      );
    } else {
      _scrollController.jumpTo(target);
    }
    if (!_isAtBottom || _showScrollToBottom) {
      setState(() {
        _isAtBottom = true;
        _showScrollToBottom = false;
      });
    }
  }

  void _closeModelMenu() {
    if (!_modelMenuOpen && _modelSearch.isEmpty) return;
    _modelSearchController.clear();
    setState(() {
      _modelMenuOpen = false;
      _modelSearch = '';
    });
    if (MediaQuery.disableAnimationsOf(context) ||
        _modelMenuController.isDismissed) {
      _modelMenuController.value = 0.0;
      if (_modelMenuOverlayController.isShowing) {
        _modelMenuOverlayController.hide();
      }
    } else {
      _modelMenuController.reverse();
    }
  }

  void _toggleModelMenu() {
    if (_modelMenuOpen) {
      _closeModelMenu();
    } else {
      _modelSearchController.clear();
      if (!_modelMenuOverlayController.isShowing) {
        _modelMenuOverlayController.show();
      }
      setState(() {
        _modelSearch = '';
        _modelMenuOpen = true;
      });
      if (MediaQuery.disableAnimationsOf(context)) {
        _modelMenuController.value = 1.0;
      } else {
        _modelMenuController.forward();
      }
    }
  }

  Future<void> _pickWorkspaceDirectory() async {
    final selected = await getDirectoryPath(
      confirmButtonText: '绑定为当前工作区',
    );
    if (selected != null && selected.isNotEmpty) {
      ref
          .read(appStateProvider.notifier)
          .setActiveThreadWorkingDirectory(selected);
    }
  }

  Future<void> _revealWorkspaceInFileManager() async {
    final dir = ref.read(appStateProvider).activeThread.workingDirectory;
    await openWorkspaceInFileManager(dir);
  }

  void _resetWorkspaceToDefault() {
    ref.read(appStateProvider.notifier).setActiveThreadWorkingDirectory(null);
  }

  void _handleSend() {
    if (ref.read(appStateProvider).isGenerating) return;
    final text = _composerController.text.trim();
    if (text.isEmpty) return;
    _composerController.clear();
    _isAtBottom = true;
    _showScrollToBottom = false;
    ref.read(appStateProvider.notifier).sendMessage(text);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      if (MediaQuery.disableAnimationsOf(context)) {
        _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
      } else {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent + 220,
          duration: DontChatTokens.normalDuration,
          curve: DontChatTokens.easeOut,
        );
      }
    });
  }

  void _scrollToMessage(String id, int index) {
    setState(() => _activeTurnIndex = index);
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

    // Fallback for lazy-loaded items in long threads: estimate offset first,
    // then refine with Scrollable.ensureVisible once built.
    if (!_scrollController.hasClients) return;
    final total = _currentUserTurnIds.length;
    final ratio = total <= 1 ? 0.0 : (index / (total - 1)).clamp(0.0, 1.0);
    final maxExtent = _scrollController.position.maxScrollExtent;
    final estimated = (maxExtent * ratio).clamp(0.0, maxExtent);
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
    final state = ref.watch(appStateProvider);
    final notifier = ref.read(appStateProvider.notifier);
    final thread = state.activeThread;

    final userMessages =
        thread.messages.where((m) => m.role == MessageRole.user).toList();
    _currentUserTurnIds = [for (final m in userMessages) m.id];
    final lastAssistantIndex =
        thread.messages.lastIndexWhere((m) => m.role == MessageRole.assistant);

    // Reset navigation & scroll tracking when switching threads.
    if (_lastThreadId != thread.id) {
      _lastThreadId = thread.id;
      _turnKeys.clear();
      _activeTurnIndex = 0;
      _isAtBottom = true;
      _showScrollToBottom = false;
      _lastStreamSignature = 0;
    }

    // Auto-follow bottom during streaming when user is within bottom threshold.
    final lastMsg = thread.messages.isEmpty ? null : thread.messages.last;
    final streamSignature = thread.messages.length * 1000003 +
        (lastMsg?.content.length ?? 0) +
        (lastMsg?.thinking.length ?? 0) +
        (lastMsg?.errorMessage?.length ?? 0);
    if (state.isGenerating &&
        _isAtBottom &&
        streamSignature != _lastStreamSignature) {
      _lastStreamSignature = streamSignature;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _isAtBottom && _scrollController.hasClients) {
          _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
        }
      });
    } else {
      _lastStreamSignature = streamSignature;
    }

    // Flush edge-to-edge chat surface matching `.chat-surface` in design/index.html
    return DropTarget(
      onDragEntered: (_) => setState(() => _isDraggingFiles = true),
      onDragExited: (_) => setState(() => _isDraggingFiles = false),
      onDragDone: (detail) {
        setState(() => _isDraggingFiles = false);
        _attachFilePaths(detail.files.map((f) => f.path).toList());
      },
      child: ColoredBox(
        color: dc.cardBg,
        child: Stack(
          children: [
          Column(
            children: [
              _buildHeader(context, state, notifier),
              Expanded(
                child: Stack(
                  children: [
                    if (thread.messages.isEmpty)
                      _EmptyChatWelcome(
                        modelName: state.activeModel?.displayName ?? '未选择模型',
                        onSelectPrompt: (prompt) {
                          _composerController.value = TextEditingValue(
                            text: prompt,
                            selection: TextSelection.collapsed(
                              offset: prompt.length,
                            ),
                          );
                          _composerFocusNode.requestFocus();
                        },
                      )
                    else
                      SelectionArea(
                        child: ListView.separated(
                          controller: _scrollController,
                          padding: const EdgeInsets.fromLTRB(36, 24, 36, 176),
                          itemCount: thread.messages.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 24),
                          itemBuilder: (context, index) {
                            final msg = thread.messages[index];
                            final key = _turnKeys.putIfAbsent(
                              msg.id,
                              () => GlobalKey(),
                            );
                            return Center(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 740),
                                child: Container(
                                  key: key,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      MessageTurnWidget(
                                        message: msg,
                                        modelName:
                                            state.activeModel?.displayName ??
                                                'Assistant',
                                        isLatest: index == lastAssistantIndex,
                                        activeArtifactId:
                                            state.artifactPanelOpen
                                                ? state.activeArtifact?.id
                                                : null,
                                        onOpenArtifact:
                                            notifier.toggleArtifactPanel,
                                        onOpenSettings: () => notifier
                                            .openSettings(SettingsTab.models),
                                        onRegenerate: state.isGenerating
                                            ? null
                                            : () => notifier
                                                .regenerateFromMessage(msg.id),
                                        onBranch: state.isGenerating
                                            ? null
                                            : () {
                                                final branched = notifier
                                                    .branchFromMessage(msg.id);
                                                if (branched != null) {
                                                  _composerFocusNode
                                                      .requestFocus();
                                                  WidgetsBinding.instance
                                                      .addPostFrameCallback(
                                                    (_) => _scrollToBottom(
                                                      animate: false,
                                                    ),
                                                  );
                                                }
                                              },
                                      ),
                                      if (thread.isBranch &&
                                          thread.branchMessageCount != null &&
                                          index ==
                                              thread.branchMessageCount! - 1)
                                        const _BranchSplitDivider(),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    if (userMessages.isNotEmpty)
                      Positioned(
                        right: 14,
                        top: 0,
                        bottom: 120,
                        child: _TurnNavigationRail(
                          turns: userMessages,
                          activeIndex: _activeTurnIndex,
                          onJump: _scrollToMessage,
                        ),
                      ),
                    if (thread.messages.isNotEmpty)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 138,
                        child: IgnorePointer(
                          ignoring: !_showScrollToBottom,
                          child: AnimatedOpacity(
                            opacity: _showScrollToBottom ? 1.0 : 0.0,
                            duration: DontChatTokens.duration(
                              context,
                              DontChatTokens.fastDuration,
                            ),
                            curve: DontChatTokens.easeOut,
                            child: AnimatedScale(
                              scale: _showScrollToBottom ? 1.0 : 0.85,
                              duration: DontChatTokens.duration(
                                context,
                                DontChatTokens.fastDuration,
                              ),
                              curve: DontChatTokens.easeOut,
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
                                  onPressed: () =>
                                      _scrollToBottom(animate: true),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: _buildFloatingComposerDock(context, state, notifier),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (_isDraggingFiles)
            Positioned.fill(
              child: IgnorePointer(
                child: Container(
                  margin: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Color.alphaBlend(
                      dc.accentSoft,
                      dc.cardBg.withValues(alpha: 0.92),
                    ),
                    borderRadius: BorderRadius.circular(DontChatTokens.radiusLg),
                    border: Border.all(color: dc.accent, width: 2),
                  ),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(LucideIcons.upload, size: 34, color: dc.accentFg),
                        const SizedBox(height: 10),
                        Text(
                          '松开即可添加文件 / 图片到当前对话',
                          style: TextStyle(
                            fontSize: 15,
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
        ],
      ),
    ),
    );
  }

  Widget _buildHeader(
    BuildContext context,
    AppState state,
    AppStateNotifier notifier,
  ) {
    final dc = context.dc;
    final totalChars = state.activeThread.messages.fold<int>(
      0,
      (sum, m) => sum + m.content.length + m.thinking.length,
    );
    final estTokens = (totalChars / 3.5).round();
    const maxTokens = 200000;
    final usageFactor = (estTokens / maxTokens).clamp(0.02, 1.0);
    final formattedEst = estTokens >= 1000
        ? '${(estTokens / 1000).toStringAsFixed(1)}k'
        : '$estTokens';

    return LayoutBuilder(
      builder: (context, constraints) {
        final showContextMeter = constraints.maxWidth >= 540;
        return Container(
          height: 54,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: dc.cardBg,
            border: Border(bottom: BorderSide(color: dc.dividerSoft)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: OverlayPortal(
                    controller: _modelMenuOverlayController,
                    overlayChildBuilder: (overlayContext) {
                      return AnimatedBuilder(
                        animation: _modelMenuController,
                        builder: (context, child) {
                          if (!_modelMenuOpen &&
                              _modelMenuController.isDismissed) {
                            return const SizedBox.shrink();
                          }
                          final t = _modelMenuController.value;
                          final motionT = _modelMenuOpen
                              ? DontChatTokens.easeOut.transform(t)
                              : Curves.easeInCubic.transform(t);
                          final fadeT =
                              Curves.easeOut.transform(t).clamp(0.0, 1.0);
                          return Stack(
                            children: [
                              if (_modelMenuOpen)
                                Positioned.fill(
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.translucent,
                                    onTap: _closeModelMenu,
                                  ),
                                ),
                              CompositedTransformFollower(
                                link: _modelMenuLayerLink,
                                showWhenUnlinked: false,
                                targetAnchor: Alignment.bottomLeft,
                                followerAnchor: Alignment.topLeft,
                                offset: const Offset(-2, 7),
                                child: IgnorePointer(
                                  ignoring: !_modelMenuOpen,
                                  child: Opacity(
                                    opacity: fadeT,
                                    child: Transform.translate(
                                      offset: Offset(0, -8 * (1 - motionT)),
                                      child: Transform.scale(
                                        scale: 0.96 + 0.04 * motionT,
                                        alignment: Alignment.topLeft,
                                        child: child,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                        child: _M3EModelPopover(
                          state: state,
                          search: _modelSearch,
                          searchController: _modelSearchController,
                          autofocus: _modelMenuOpen,
                          onSearchChanged: (v) =>
                              setState(() => _modelSearch = v),
                          onClose: _closeModelMenu,
                          onSelectModel: (m) {
                            notifier.selectModel(m);
                            _closeModelMenu();
                          },
                        ),
                      );
                    },
                    child: CompositedTransformTarget(
                      link: _modelMenuLayerLink,
                      child: _HeaderModelTrigger(
                        modelName: state.activeModel?.displayName ?? '未选择模型',
                        providerName:
                            state.activeModel?.providerName ?? '请在设置中配置',
                        isOpen: _modelMenuOpen,
                        onTap: _toggleModelMenu,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              if (showContextMeter)
                Tooltip(
                  message: '当前会话估算上下文：$estTokens / 200,000 tokens',
                  child: Container(
                    height: 28,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    margin: const EdgeInsets.only(right: 6),
                    decoration: BoxDecoration(
                      color: dc.slotBg,
                      borderRadius:
                          BorderRadius.circular(DontChatTokens.radiusPill),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 34,
                          height: 4,
                          decoration: BoxDecoration(
                            color: dc.divider,
                            borderRadius: BorderRadius.circular(
                              DontChatTokens.radiusPill,
                            ),
                          ),
                          alignment: Alignment.centerLeft,
                          child: AnimatedFractionallySizedBox(
                            duration: DontChatTokens.duration(
                              context,
                              DontChatTokens.spatialDefaultDuration,
                            ),
                            curve: DontChatTokens.spatialDefaultCurve,
                            alignment: Alignment.centerLeft,
                            widthFactor: usageFactor,
                            child: Container(
                              decoration: BoxDecoration(
                                color: dc.accent,
                                borderRadius: BorderRadius.circular(
                                  DontChatTokens.radiusPill,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '$formattedEst / 200k',
                          style: TextStyle(
                            fontSize: 12,
                            color: dc.textSecondary,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildFloatingComposerDock(
    BuildContext context,
    AppState state,
    AppStateNotifier notifier,
  ) {
    final dc = context.dc;
    final isGenerating = state.isGenerating;
    final agentEnabled = state.activeThread.agentEnabled;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          stops: const [0.0, 0.72, 1.0],
          colors: [
            dc.cardBg,
            dc.cardBg,
            dc.cardBg.withValues(alpha: 0),
          ],
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
              if (state.pendingApproval != null) ...[
                _ToolApprovalCard(
                  request: state.pendingApproval!,
                  onDeny: () => notifier.respondApproval(approved: false),
                  onAllowOnce: () => notifier.respondApproval(approved: true),
                  onAlwaysAllow: () => notifier.respondApproval(
                    approved: true,
                    alwaysAllow: true,
                  ),
                ),
                const SizedBox(height: 10),
              ],
              AnimatedContainer(
            duration:
                DontChatTokens.duration(context, DontChatTokens.fastDuration),
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 10),
            decoration: BoxDecoration(
              color: _composerFocused ? dc.cardBg : dc.slotBg,
              borderRadius: BorderRadius.circular(DontChatTokens.radiusLg),
              border: Border.all(
                color: _composerFocused
                    ? dc.accent
                    : dc.accent.withValues(alpha: 0),
                width: 1.5,
              ),
              boxShadow: _composerFocused
                  ? [
                      BoxShadow(
                        color: dc.cardShadowColor,
                        blurRadius: 24,
                        offset: const Offset(0, 6),
                      ),
                      BoxShadow(
                        color: dc.accentSoft,
                        spreadRadius: 3,
                      ),
                    ]
                  : null,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (state.pendingAttachments.isNotEmpty) ...[
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final att in state.pendingAttachments)
                        Container(
                          padding: const EdgeInsets.fromLTRB(9, 4, 6, 4),
                          decoration: BoxDecoration(
                            color: dc.cardBg,
                            borderRadius:
                                BorderRadius.circular(DontChatTokens.radiusXs),
                            border: Border.all(color: dc.dividerSoft),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                att.isImage
                                    ? LucideIcons.image
                                    : LucideIcons.fileText,
                                size: 13,
                                color: dc.accentFg,
                              ),
                              const SizedBox(width: 5),
                              ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 160),
                                child: Text(
                                  att.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: dc.textPrimary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                att.formattedSize,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: dc.textMuted,
                                ),
                              ),
                              const SizedBox(width: 4),
                              GestureDetector(
                                onTap: () => notifier.removeAttachment(att.path),
                                child: Icon(
                                  LucideIcons.x,
                                  size: 13,
                                  color: dc.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                ],
                Focus(
                  onKeyEvent: (node, event) {
                    if (event is KeyDownEvent &&
                        event.logicalKey == LogicalKeyboardKey.enter &&
                        !HardwareKeyboard.instance.isShiftPressed &&
                        !_composerController.value.composing.isValid) {
                      _handleSend();
                      return KeyEventResult.handled;
                    }
                    return KeyEventResult.ignored;
                  },
                  child: TextField(
                    controller: _composerController,
                    focusNode: _composerFocusNode,
                    minLines: 2,
                    maxLines: 6,
                    style: TextStyle(fontSize: 14, height: 1.55, color: dc.textPrimary),
                    decoration: InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      hintText: '输入消息，Enter 发送，Shift + Enter 换行',
                      hintStyle: TextStyle(fontSize: 14, color: dc.textMuted),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _ComposerPillToggle(
                            key: const ValueKey('composer_attach_button'),
                            icon: LucideIcons.paperclip,
                            label: state.pendingAttachments.isEmpty
                                ? ''
                                : '${state.pendingAttachments.length}',
                            active: state.pendingAttachments.isNotEmpty,
                            tooltip: state.pendingAttachments.isEmpty
                                ? '添加附件（图片、PDF 或代码文件，也可直接拖入窗口）'
                                : '已添加 ${state.pendingAttachments.length} 个附件（点击继续添加）',
                            onTap: _pickAttachments,
                          ),
                          SizedBox(
                            height: 30,
                            child: Center(
                              child: Container(
                                width: 1,
                                height: 16,
                                margin: const EdgeInsets.symmetric(horizontal: 6),
                                color: dc.dividerSoft,
                              ),
                            ),
                          ),
                          Expanded(
                            child: _ComposerStandardButtonGroup(
                              key: const ValueKey(
                                'composer_capability_button_group',
                              ),
                              children: [
                                _ComposerPillToggle(
                                  key: const ValueKey('web_search_toggle_pill'),
                                  icon: LucideIcons.globe,
                                  label: '联网搜索',
                                  active: _webSearchOn,
                                  onTap: () => setState(
                                    () => _webSearchOn = !_webSearchOn,
                                  ),
                                ),
                                _ThinkingComposerPill(
                                  level: state.thinkingLevel,
                                  onSelectLevel: notifier.setThinkingLevel,
                                ),
                                _ComposerPillToggle(
                                  key: const ValueKey('agent_mode_toggle_pill'),
                                  icon: LucideIcons.terminal,
                                  label: agentEnabled ? '本地工具' : '仅对话',
                                  active: agentEnabled,
                                  tooltip: agentEnabled
                                      ? '已授予本地文件与终端操作权限（点击切回仅对话，将隐藏并暂存当前工作区）'
                                      : '当前为纯对话模式（点击开启本地工具，默认使用 $kDefaultWorkspaceDisplayPath）',
                                  onTap: notifier.toggleActiveThreadAgentMode,
                                ),
                                if (agentEnabled)
                                  _WorkspaceComposerPill(
                                    workingDirectory:
                                        state.activeThread.workingDirectory,
                                    onPickDirectory: _pickWorkspaceDirectory,
                                    onRevealInFileManager:
                                        _revealWorkspaceInFileManager,
                                    onResetToDefault: _resetWorkspaceToDefault,
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    ValueListenableBuilder<TextEditingValue>(
                      valueListenable: _composerController,
                      builder: (context, value, _) {
                        final canSend = value.text.trim().isNotEmpty ||
                            state.pendingAttachments.isNotEmpty;
                        return _ComposerSendStopButton(
                          isGenerating: isGenerating,
                          canSend: canSend,
                          onSend: _handleSend,
                          onStop: notifier.abortGeneration,
                        );
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ToolApprovalCard extends StatelessWidget {
  const _ToolApprovalCard({
    required this.request,
    required this.onDeny,
    required this.onAllowOnce,
    required this.onAlwaysAllow,
  });

  final PendingApprovalRequest request;
  final VoidCallback onDeny;
  final VoidCallback onAllowOnce;
  final VoidCallback onAlwaysAllow;

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: dc.cardBg,
        borderRadius: BorderRadius.circular(DontChatTokens.radiusMd),
        border: Border.all(color: dc.warningDot.withValues(alpha: 0.65)),
        boxShadow: [
          BoxShadow(
            color: dc.cardShadowColor,
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(LucideIcons.shieldAlert, size: 16, color: dc.warningDot),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  request.title,
                  style: context.dcText.titleSmall?.copyWith(
                    color: dc.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          if (request.message.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              request.message,
              style: DontChatTokens.monoStyle(
                fontSize: 12.5,
                color: dc.textSecondary,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              M3ePillButton(
                label: '拒绝',
                variant: M3eButtonVariant.danger,
                compact: true,
                onPressed: onDeny,
              ),
              const SizedBox(width: 8),
              M3ePillButton(
                label: '本次会话自动允许',
                variant: M3eButtonVariant.outlined,
                compact: true,
                onPressed: onAlwaysAllow,
              ),
              const SizedBox(width: 8),
              M3ePillButton(
                label: '允许执行',
                variant: M3eButtonVariant.filled,
                compact: true,
                onPressed: onAllowOnce,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ComposerSendStopButton extends StatefulWidget {
  const _ComposerSendStopButton({
    required this.isGenerating,
    required this.canSend,
    required this.onSend,
    required this.onStop,
  });

  final bool isGenerating;
  final bool canSend;
  final VoidCallback onSend;
  final VoidCallback onStop;

  @override
  State<_ComposerSendStopButton> createState() =>
      _ComposerSendStopButtonState();
}

class _ComposerSendStopButtonState extends State<_ComposerSendStopButton> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    final fastDuration =
        DontChatTokens.duration(context, DontChatTokens.fastDuration);
    final normalDuration =
        DontChatTokens.duration(context, DontChatTokens.normalDuration);
    final isGenerating = widget.isGenerating;
    final canTap = isGenerating || widget.canSend;

    final Color bgColor;
    if (isGenerating) {
      bgColor = _hovered ? dc.danger.withValues(alpha: 0.9) : dc.danger;
    } else if (widget.canSend) {
      bgColor = _hovered ? dc.accent.withValues(alpha: 0.92) : dc.accent;
    } else {
      bgColor = dc.divider;
    }

    final double targetRadius;
    if (isGenerating) {
      targetRadius = _pressed ? 8.0 : 10.0;
    } else {
      targetRadius = _pressed ? 10.0 : 17.0;
    }

    final tooltip = isGenerating
        ? '停止生成'
        : (widget.canSend ? '发送消息 (Enter)' : '输入消息后发送');

    void trigger() {
      if (isGenerating) {
        widget.onStop();
      } else if (widget.canSend) {
        widget.onSend();
      }
    }

    return Semantics(
      button: true,
      enabled: canTap,
      label: tooltip,
      onTap: canTap ? trigger : null,
      child: Tooltip(
        message: tooltip,
        child: FocusableActionDetector(
          enabled: canTap,
          mouseCursor:
              canTap ? SystemMouseCursors.click : SystemMouseCursors.basic,
          onShowHoverHighlight: (v) => setState(() => _hovered = v),
          onFocusChange: (v) => setState(() => _focused = v),
          shortcuts: const <ShortcutActivator, Intent>{
            SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
            SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
          },
          actions: <Type, Action<Intent>>{
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                trigger();
                return null;
              },
            ),
            ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
              onInvoke: (_) {
                trigger();
                return null;
              },
            ),
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: canTap ? (_) => setState(() => _pressed = true) : null,
            onTapUp: canTap ? (_) => setState(() => _pressed = false) : null,
            onTapCancel: canTap ? () => setState(() => _pressed = false) : null,
            onTap: canTap ? trigger : null,
            child: AnimatedScale(
              scale: _pressed ? 0.94 : 1.0,
              duration: fastDuration,
              curve: DontChatTokens.easeSpring,
              child: AnimatedContainer(
                duration: normalDuration,
                // 背景、圆角与阴影过渡采用无过冲曲线，避免超调导致阴影或圆角异常
                curve: DontChatTokens.effectsCurve,
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: bgColor,
                  borderRadius: BorderRadius.circular(targetRadius),
                  border: _focused
                      ? Border.all(color: dc.cardBg, width: 2)
                      : null,
                  boxShadow: [
                    if (!isGenerating && widget.canSend)
                      BoxShadow(
                        color: dc.accentGlow,
                        blurRadius: 14,
                        offset: const Offset(0, 5),
                      ),
                    if (_focused)
                      BoxShadow(
                        color: isGenerating ? dc.danger : dc.accent,
                        spreadRadius: 2,
                      ),
                  ],
                ),
                child: AnimatedSwitcher(
                  duration: fastDuration,
                  switchInCurve: DontChatTokens.easeOut,
                  switchOutCurve: DontChatTokens.easeOut,
                  child: isGenerating
                      ? Icon(
                          LucideIcons.square,
                          key: const ValueKey('composer_stop_icon'),
                          size: 13,
                          color: dc.onAccent,
                        )
                      : Icon(
                          LucideIcons.arrowUp,
                          key: const ValueKey('composer_send_icon'),
                          size: 16,
                          color: widget.canSend
                              ? dc.onAccent
                              : dc.textSecondary.withValues(alpha: 0.6),
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// M3E Standard Button Group 单个子项的上下文信息，用于驱动按压时的邻居宽度挤压联动。
class _ComposerButtonGroupItemScope extends InheritedWidget {
  const _ComposerButtonGroupItemScope({
    required this.index,
    required this.itemCount,
    required this.pressedIndex,
    required this.onPressedChanged,
    required super.child,
  });

  final int index;
  final int itemCount;
  final int? pressedIndex;
  final void Function(int index, bool pressed) onPressedChanged;

  static _ComposerButtonGroupItemScope? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<_ComposerButtonGroupItemScope>();
  }

  /// 计算 M3E Standard Button Group 的水平内边距增量：
  /// 按住项横向弹性扩张，紧邻兄弟按钮同步轻微缩窄让位，其余项不变。
  double horizontalPaddingDelta() {
    final p = pressedIndex;
    if (p == null) return 0.0;
    if (p == index) return 6.0;
    if ((index - p).abs() == 1) {
      final isEdgePress = p == 0 || p == itemCount - 1;
      return isEdgePress ? -3.0 : -2.5;
    }
    return 0.0;
  }

  @override
  bool updateShouldNotify(_ComposerButtonGroupItemScope oldWidget) {
    return index != oldWidget.index ||
        itemCount != oldWidget.itemCount ||
        pressedIndex != oldWidget.pressedIndex;
  }
}

/// M3E Standard Button Group 容器：
/// 统一紧凑间距排布能力按钮，并在任意项被按住时协调相邻项的弹性挤压与回弹。
class _ComposerStandardButtonGroup extends StatefulWidget {
  const _ComposerStandardButtonGroup({
    super.key,
    required this.children,
  });

  final List<Widget> children;

  @override
  State<_ComposerStandardButtonGroup> createState() =>
      _ComposerStandardButtonGroupState();
}

class _ComposerStandardButtonGroupState
    extends State<_ComposerStandardButtonGroup> {
  int? _pressedIndex;

  @override
  void didUpdateWidget(covariant _ComposerStandardButtonGroup oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_pressedIndex != null && _pressedIndex! >= widget.children.length) {
      _pressedIndex = null;
    }
  }

  void _handlePressedChanged(int index, bool pressed) {
    if (!mounted) return;
    if (pressed) {
      if (_pressedIndex != index) {
        setState(() => _pressedIndex = index);
      }
    } else if (_pressedIndex == index) {
      setState(() => _pressedIndex = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.children.length;
    return Wrap(
      spacing: 5,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (var i = 0; i < count; i++)
          _ComposerButtonGroupItemScope(
            index: i,
            itemCount: count,
            pressedIndex: _pressedIndex,
            onPressedChanged: _handlePressedChanged,
            child: widget.children[i],
          ),
      ],
    );
  }
}

class _ComposerPillToggle extends StatefulWidget {
  const _ComposerPillToggle({
    super.key,
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
    this.tooltip,
    this.trailingIcon,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback? onTap;
  final String? tooltip;
  final IconData? trailingIcon;

  @override
  State<_ComposerPillToggle> createState() => _ComposerPillToggleState();
}

class _ComposerPillToggleState extends State<_ComposerPillToggle> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  void _setPressed(bool pressed, _ComposerButtonGroupItemScope? groupScope) {
    if (_pressed != pressed) {
      setState(() => _pressed = pressed);
    }
    if (groupScope != null) {
      groupScope.onPressedChanged(groupScope.index, pressed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    final groupScope = _ComposerButtonGroupItemScope.maybeOf(context);
    final inGroup = groupScope != null;
    final enabled = widget.onTap != null;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final fastDuration =
        DontChatTokens.duration(context, DontChatTokens.fastDuration);
    final springDuration =
        DontChatTokens.duration(context, DontChatTokens.normalDuration);
    final fgColor = !enabled
        ? dc.textMuted.withValues(alpha: 0.6)
        : (widget.active
            ? dc.accentFg
            : (_hovered ? dc.textPrimary : dc.textSecondary));

    final hasLabel = widget.label.isNotEmpty;
    final baseHorizontalPadding = hasLabel ? 11.0 : 0.0;
    final horizontalPadding = inGroup && !reduceMotion
        ? baseHorizontalPadding + groupScope.horizontalPaddingDelta()
        : baseHorizontalPadding;

    // M3E Shape Morphing：
    // - 高度 30px 的按钮静止未选中用半高 15px 呈完整胶囊，避免 999 -> 10 插值突跳
    // - 选中态形变为圆角矩形（8px），通过轮廓差异一眼区分已开启的能力
    final double targetRadius;
    if (widget.active) {
      targetRadius = _pressed ? DontChatTokens.radiusBadge : DontChatTokens.radiusXs;
    } else {
      targetRadius = _pressed ? DontChatTokens.radiusSm : 15.0;
    }
    final radius = BorderRadius.circular(targetRadius);

    final contentRow = AnimatedPadding(
      duration: springDuration,
      curve: DontChatTokens.easeSpring,
      padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(
            widget.icon,
            size: 13.5,
            color: fgColor,
          ),
          if (hasLabel) ...[
            const SizedBox(width: 5),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 168),
              child: Text(
                widget.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: widget.active && enabled
                      ? FontWeight.w600
                      : FontWeight.w500,
                  color: fgColor,
                ),
              ),
            ),
          ],
          if (widget.trailingIcon != null) ...[
            const SizedBox(width: 3),
            Icon(
              widget.trailingIcon,
              size: 12.5,
              color: fgColor,
            ),
          ],
        ],
      ),
    );

    // 注意：此处切勿设置 alignment，否则 Container 内部 Align 会在 Wrap 的有界宽度下横向撑满整行
    final surface = AnimatedContainer(
      duration: fastDuration,
      // 圆角与边框过渡采用无过冲平滑曲线，避免弹簧超调算出负圆角闪出直角方框
      curve: DontChatTokens.effectsCurve,
      width: hasLabel ? null : 30,
      height: 30,
      decoration: BoxDecoration(
        color: !enabled
            ? dc.cardBg.withValues(alpha: 0.6)
            : (widget.active
                ? (_hovered
                    ? dc.accent.withValues(alpha: 0.18)
                    : dc.accentSoft)
                : (_hovered ? dc.slotBg : dc.cardBg)),
        borderRadius: radius,
        border: _focused
            ? Border.all(color: dc.accent, width: 2)
            : Border.all(
                color: widget.active && enabled
                    ? dc.accent.withValues(alpha: 0.24)
                    : (enabled && _hovered ? dc.divider : dc.dividerSoft),
              ),
      ),
      child: contentRow,
    );

    final pill = Semantics(
      button: true,
      enabled: enabled,
      toggled: widget.active,
      label: widget.tooltip ?? widget.label,
      onTap: widget.onTap,
      child: FocusableActionDetector(
        enabled: enabled,
        mouseCursor:
            enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onShowHoverHighlight: enabled
            ? (v) => setState(() => _hovered = v)
            : null,
        onFocusChange: enabled
            ? (v) => setState(() => _focused = v)
            : null,
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onTap?.call();
              return null;
            },
          ),
          ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
            onInvoke: (_) {
              widget.onTap?.call();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: enabled ? (_) => _setPressed(true, groupScope) : null,
          onTapUp: enabled ? (_) => _setPressed(false, groupScope) : null,
          onTapCancel: enabled ? () => _setPressed(false, groupScope) : null,
          onTap: widget.onTap,
          // 组内按钮已由 M3E 宽度扩张与邻居挤压承载按压触感，不再叠加缩放削弱位移效果
          child: inGroup
              ? surface
              : AnimatedScale(
                  scale: _pressed ? 0.96 : 1.0,
                  duration: fastDuration,
                  curve: DontChatTokens.easeSpring,
                  child: surface,
                ),
        ),
      ),
    );

    if (widget.tooltip != null) {
      return Tooltip(message: widget.tooltip!, child: pill);
    }
    return pill;
  }
}

/// 工作区胶囊及轻量菜单：仅在开启「本地工具」时展示。
class _WorkspaceComposerPill extends StatefulWidget {
  const _WorkspaceComposerPill({
    required this.workingDirectory,
    required this.onPickDirectory,
    required this.onRevealInFileManager,
    required this.onResetToDefault,
  });

  final String? workingDirectory;
  final Future<void> Function() onPickDirectory;
  final Future<void> Function() onRevealInFileManager;
  final VoidCallback onResetToDefault;

  @override
  State<_WorkspaceComposerPill> createState() => _WorkspaceComposerPillState();
}

class _WorkspaceComposerPillState extends State<_WorkspaceComposerPill>
    with SingleTickerProviderStateMixin {
  final _layerLink = LayerLink();
  final _overlayController = OverlayPortalController();
  late final AnimationController _menuController;
  bool _menuOpen = false;

  @override
  void initState() {
    super.initState();
    _menuController = AnimationController(
      vsync: this,
      duration: DontChatTokens.normalDuration,
      reverseDuration: DontChatTokens.fastDuration,
    )..addStatusListener((status) {
        if (status == AnimationStatus.dismissed &&
            !_menuOpen &&
            _overlayController.isShowing) {
          _overlayController.hide();
        }
      });
  }

  @override
  void dispose() {
    _menuController.dispose();
    super.dispose();
  }

  void _toggleMenu() {
    if (_menuOpen) {
      _closeMenu();
    } else {
      if (!_overlayController.isShowing) {
        _overlayController.show();
      }
      setState(() => _menuOpen = true);
      if (MediaQuery.disableAnimationsOf(context)) {
        _menuController.value = 1.0;
      } else {
        _menuController.forward();
      }
    }
  }

  void _closeMenu() {
    if (!_menuOpen && !_overlayController.isShowing) return;
    setState(() => _menuOpen = false);
    if (MediaQuery.disableAnimationsOf(context) ||
        _menuController.isDismissed) {
      _menuController.value = 0.0;
      if (_overlayController.isShowing) {
        _overlayController.hide();
      }
    } else {
      _menuController.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    final customDir = widget.workingDirectory;
    final hasCustomWorkspace = customDir != null && customDir.trim().isNotEmpty;
    final label = hasCustomWorkspace ? p.basename(customDir) : '默认工作区';
    final displayPath = formatWorkspaceDisplayPath(customDir);

    return OverlayPortal(
      controller: _overlayController,
      overlayChildBuilder: (overlayContext) {
        return AnimatedBuilder(
          animation: _menuController,
          builder: (context, child) {
            if (!_menuOpen && _menuController.isDismissed) {
              return const SizedBox.shrink();
            }
            final t = _menuController.value;
            final motionT = _menuOpen
                ? DontChatTokens.easeSpring.transform(t)
                : Curves.easeInCubic.transform(t);
            final fadeT = Curves.easeOut.transform(t).clamp(0.0, 1.0);
            return Stack(
              children: [
                if (_menuOpen)
                  Positioned.fill(
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTap: _closeMenu,
                    ),
                  ),
                CompositedTransformFollower(
                  link: _layerLink,
                  showWhenUnlinked: false,
                  targetAnchor: Alignment.topLeft,
                  followerAnchor: Alignment.bottomLeft,
                  offset: const Offset(0, -4),
                  child: IgnorePointer(
                    ignoring: !_menuOpen,
                    child: Opacity(
                      opacity: fadeT,
                      child: Transform.translate(
                        offset: Offset(0, 8 * (1 - motionT)),
                        child: Transform.scale(
                          scale: 0.96 + 0.04 * motionT,
                          alignment: Alignment.bottomLeft,
                          child: child,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
          child: _WorkspaceMenuPopover(
            hasCustomWorkspace: hasCustomWorkspace,
            displayPath: displayPath,
            onClose: _closeMenu,
            onPickDirectory: () {
              _closeMenu();
              widget.onPickDirectory();
            },
            onRevealInFileManager: () {
              _closeMenu();
              widget.onRevealInFileManager();
            },
            onResetToDefault: () {
              _closeMenu();
              widget.onResetToDefault();
            },
          ),
        );
      },
      child: CompositedTransformTarget(
        link: _layerLink,
        child: _ComposerPillToggle(
          key: const ValueKey('workspace_selector_pill'),
          icon: LucideIcons.folderOpen,
          label: label,
          trailingIcon:
              _menuOpen ? LucideIcons.chevronUp : LucideIcons.chevronDown,
          active: hasCustomWorkspace,
          tooltip: hasCustomWorkspace
              ? '当前工作区：$displayPath（点击切换目录或恢复默认）'
              : '默认工作区：$displayPath（点击切换目录或打开）',
          onTap: _toggleMenu,
        ),
      ),
    );
  }
}

class _WorkspaceMenuPopover extends StatelessWidget {
  const _WorkspaceMenuPopover({
    required this.hasCustomWorkspace,
    required this.displayPath,
    required this.onClose,
    required this.onPickDirectory,
    required this.onRevealInFileManager,
    required this.onResetToDefault,
  });

  final bool hasCustomWorkspace;
  final String displayPath;
  final VoidCallback onClose;
  final VoidCallback onPickDirectory;
  final VoidCallback onRevealInFileManager;
  final VoidCallback onResetToDefault;

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    final brightness = Theme.of(context).brightness;

    return Focus(
      autofocus: true,
      child: CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          const SingleActivator(LogicalKeyboardKey.escape): onClose,
        },
        child: Material(
          color: Colors.transparent,
          child: Container(
            width: 268,
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: dc.cardBg,
              borderRadius: BorderRadius.circular(DontChatTokens.radiusLg),
              border: Border.all(color: dc.dividerSoft),
              boxShadow: DontChatTokens.popoverShadow(brightness),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            LucideIcons.folderOpen,
                            size: 13.5,
                            color: dc.textMuted,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            hasCustomWorkspace ? '已绑定工作区' : '默认工作区',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: dc.textSecondary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        displayPath,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          height: 1.35,
                          color: dc.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  height: 1,
                  margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  color: dc.dividerSoft,
                ),
                _WorkspaceActionTile(
                  key: const ValueKey('workspace_pick_directory_option'),
                  icon: LucideIcons.folderPlus,
                  label: hasCustomWorkspace ? '切换工作区目录…' : '选择自定义目录…',
                  onTap: onPickDirectory,
                ),
                _WorkspaceActionTile(
                  key: const ValueKey('workspace_open_finder_option'),
                  icon: LucideIcons.externalLink,
                  label: Platform.isMacOS ? '在访达中打开' : '在文件管理器中打开',
                  onTap: onRevealInFileManager,
                ),
                if (hasCustomWorkspace)
                  _WorkspaceActionTile(
                    key: const ValueKey('workspace_reset_default_option'),
                    icon: LucideIcons.rotateCcw,
                    label: '恢复默认工作区',
                    subtitle: kDefaultWorkspaceDisplayPath,
                    onTap: onResetToDefault,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WorkspaceActionTile extends StatefulWidget {
  const _WorkspaceActionTile({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.subtitle,
  });

  final IconData icon;
  final String label;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  State<_WorkspaceActionTile> createState() => _WorkspaceActionTileState();
}

class _WorkspaceActionTileState extends State<_WorkspaceActionTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration:
              DontChatTokens.duration(context, DontChatTokens.fastDuration),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: _hovered ? dc.slotBg : dc.slotBg.withValues(alpha: 0),
            borderRadius: BorderRadius.circular(DontChatTokens.radiusSm),
          ),
          child: Row(
            children: [
              Icon(widget.icon, size: 14, color: dc.textSecondary),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      widget.label,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: dc.textPrimary,
                      ),
                    ),
                    if (widget.subtitle != null) ...[
                      const SizedBox(height: 1),
                      Text(
                        widget.subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: dc.textMuted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 深度思考强度选择胶囊及弹出菜单。
class _ThinkingComposerPill extends StatefulWidget {
  const _ThinkingComposerPill({
    required this.level,
    required this.onSelectLevel,
  });

  final ThinkingLevel level;
  final ValueChanged<ThinkingLevel> onSelectLevel;

  @override
  State<_ThinkingComposerPill> createState() => _ThinkingComposerPillState();
}

class _ThinkingComposerPillState extends State<_ThinkingComposerPill>
    with SingleTickerProviderStateMixin {
  final _layerLink = LayerLink();
  final _overlayController = OverlayPortalController();
  late final AnimationController _menuController;
  bool _menuOpen = false;

  @override
  void initState() {
    super.initState();
    _menuController = AnimationController(
      vsync: this,
      duration: DontChatTokens.normalDuration,
      reverseDuration: DontChatTokens.fastDuration,
    )..addStatusListener((status) {
        if (status == AnimationStatus.dismissed &&
            !_menuOpen &&
            _overlayController.isShowing) {
          _overlayController.hide();
        }
      });
  }

  @override
  void dispose() {
    _menuController.dispose();
    super.dispose();
  }

  void _openMenu() {
    if (!_overlayController.isShowing) {
      _overlayController.show();
    }
    setState(() => _menuOpen = true);
    if (MediaQuery.disableAnimationsOf(context)) {
      _menuController.value = 1.0;
    } else {
      _menuController.forward();
    }
  }

  void _toggleMenu() {
    if (_menuOpen) {
      _closeMenu();
    } else {
      _openMenu();
    }
  }

  void _closeMenu() {
    if (!_menuOpen && !_overlayController.isShowing) return;
    setState(() => _menuOpen = false);
    if (MediaQuery.disableAnimationsOf(context) ||
        _menuController.isDismissed) {
      _menuController.value = 0.0;
      if (_overlayController.isShowing) {
        _overlayController.hide();
      }
    } else {
      _menuController.reverse();
    }
  }

  void _selectLevel(ThinkingLevel level) {
    widget.onSelectLevel(level);
    _closeMenu();
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.level.isEnabled;

    return OverlayPortal(
      controller: _overlayController,
      overlayChildBuilder: (overlayContext) {
        return AnimatedBuilder(
          animation: _menuController,
          builder: (context, child) {
            if (!_menuOpen && _menuController.isDismissed) {
              return const SizedBox.shrink();
            }
            final t = _menuController.value;
            final motionT = _menuOpen
                ? DontChatTokens.easeSpring.transform(t)
                : Curves.easeInCubic.transform(t);
            final fadeT = Curves.easeOut.transform(t).clamp(0.0, 1.0);
            return Stack(
              children: [
                if (_menuOpen)
                  Positioned.fill(
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTap: _closeMenu,
                    ),
                  ),
                CompositedTransformFollower(
                  link: _layerLink,
                  showWhenUnlinked: false,
                  targetAnchor: Alignment.topLeft,
                  followerAnchor: Alignment.bottomLeft,
                  offset: const Offset(0, -4),
                  child: IgnorePointer(
                    ignoring: !_menuOpen,
                    child: Opacity(
                      opacity: fadeT,
                      child: Transform.translate(
                        offset: Offset(0, 8 * (1 - motionT)),
                        child: Transform.scale(
                          scale: 0.96 + 0.04 * motionT,
                          alignment: Alignment.bottomLeft,
                          child: child,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
          child: _ThinkingLevelPopover(
            currentLevel: widget.level,
            onClose: _closeMenu,
            onSelectLevel: _selectLevel,
          ),
        );
      },
      child: CompositedTransformTarget(
        link: _layerLink,
        child: _ComposerPillToggle(
          key: const ValueKey('thinking_level_button'),
          icon: LucideIcons.brain,
          label: active ? '深度思考 · ${widget.level.shortLabel}' : '深度思考',
          trailingIcon:
              _menuOpen ? LucideIcons.chevronUp : LucideIcons.chevronDown,
          active: active,
          tooltip: active
              ? '深度思考：${widget.level.label}（点击切换强度或关闭）'
              : '深度思考：已关闭（点击开启并选择强度）',
          onTap: _toggleMenu,
        ),
      ),
    );
  }
}

class _ThinkingLevelPopover extends StatelessWidget {
  const _ThinkingLevelPopover({
    required this.currentLevel,
    required this.onClose,
    required this.onSelectLevel,
  });

  final ThinkingLevel currentLevel;
  final VoidCallback onClose;
  final ValueChanged<ThinkingLevel> onSelectLevel;

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    final brightness = Theme.of(context).brightness;
    const activeLevels = [
      ThinkingLevel.low,
      ThinkingLevel.medium,
      ThinkingLevel.high,
      ThinkingLevel.max,
    ];

    return Focus(
      autofocus: true,
      child: CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          const SingleActivator(LogicalKeyboardKey.escape): onClose,
        },
        child: Material(
          color: Colors.transparent,
          child: Container(
            width: 248,
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: dc.cardBg,
              borderRadius: BorderRadius.circular(DontChatTokens.radiusLg),
              border: Border.all(color: dc.dividerSoft),
              boxShadow: DontChatTokens.popoverShadow(brightness),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
                  child: Row(
                    children: [
                      Icon(LucideIcons.brain, size: 13.5, color: dc.textMuted),
                      const SizedBox(width: 6),
                      Text(
                        '深度思考强度',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: dc.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                _ThinkingLevelOptionTile(
                  level: ThinkingLevel.off,
                  selected: currentLevel == ThinkingLevel.off,
                  onTap: () => onSelectLevel(ThinkingLevel.off),
                ),
                Container(
                  height: 1,
                  margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  color: dc.dividerSoft,
                ),
                for (final level in activeLevels)
                  _ThinkingLevelOptionTile(
                    level: level,
                    selected: currentLevel == level,
                    onTap: () => onSelectLevel(level),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ThinkingLevelOptionTile extends StatefulWidget {
  const _ThinkingLevelOptionTile({
    required this.level,
    required this.selected,
    required this.onTap,
  });

  final ThinkingLevel level;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_ThinkingLevelOptionTile> createState() =>
      _ThinkingLevelOptionTileState();
}

class _ThinkingLevelOptionTileState extends State<_ThinkingLevelOptionTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        key: ValueKey('thinking_option_${widget.level.name}'),
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration:
              DontChatTokens.duration(context, DontChatTokens.fastDuration),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: widget.selected
                ? dc.accentSoft
                : (_hovered ? dc.slotBg : dc.slotBg.withValues(alpha: 0)),
            borderRadius: BorderRadius.circular(DontChatTokens.radiusSm),
          ),
          child: Row(
            children: [
              _ThinkingStrengthBars(
                bars: widget.level.levelBars,
                selected: widget.selected,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      widget.level.label,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight:
                            widget.selected ? FontWeight.w600 : FontWeight.w500,
                        color: widget.selected ? dc.accentFg : dc.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      widget.level.description,
                      style: TextStyle(
                        fontSize: 11,
                        color: dc.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              if (widget.selected) ...[
                const SizedBox(width: 6),
                Icon(LucideIcons.check, size: 14, color: dc.accentFg),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ThinkingStrengthBars extends StatelessWidget {
  const _ThinkingStrengthBars({
    required this.bars,
    required this.selected,
  });

  final int bars;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    const heights = [4.5, 7.0, 9.5, 12.0];
    final activeColor = selected ? dc.accentFg : dc.textSecondary;
    final inactiveColor = dc.divider;

    return SizedBox(
      width: 18,
      height: 14,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < heights.length; i++)
            Container(
              width: 3,
              height: heights[i],
              decoration: BoxDecoration(
                color: i < bars ? activeColor : inactiveColor,
                borderRadius: BorderRadius.circular(1.5),
              ),
            ),
        ],
      ),
    );
  }
}

class _HeaderModelTrigger extends StatefulWidget {
  const _HeaderModelTrigger({
    required this.modelName,
    required this.providerName,
    required this.isOpen,
    required this.onTap,
  });

  final String modelName;
  final String providerName;
  final bool isOpen;
  final VoidCallback onTap;

  @override
  State<_HeaderModelTrigger> createState() => _HeaderModelTriggerState();
}

class _HeaderModelTriggerState extends State<_HeaderModelTrigger> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  void didUpdateWidget(covariant _HeaderModelTrigger oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isOpen != widget.isOpen) {
      _pressed = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    final isOpen = widget.isOpen;
    final normalDuration =
        DontChatTokens.duration(context, DontChatTokens.normalDuration);
    final fastDuration =
        DontChatTokens.duration(context, DontChatTokens.fastDuration);

    final bgColor = isOpen
        ? dc.accentSoft
        : (_pressed
            ? dc.slotHover
            : (_hovered ? dc.slotBg : dc.slotBg.withValues(alpha: 0)));
    final targetRadius = _pressed
        ? DontChatTokens.radiusXs
        : (isOpen ? DontChatTokens.radiusSm : 16.0);
    final nameColor = isOpen ? dc.accentFg : dc.textPrimary;
    final providerColor = isOpen
        ? dc.accentFg.withValues(alpha: 0.78)
        : (_hovered ? dc.textSecondary : dc.textMuted);
    final chevronColor =
        isOpen ? dc.accentFg : (_hovered ? dc.textPrimary : dc.textMuted);

    return Semantics(
      button: true,
      expanded: isOpen,
      label: '选择模型：${widget.modelName}',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() {
          _hovered = false;
          _pressed = false;
        }),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          onTap: widget.onTap,
          child: AnimatedScale(
            scale: _pressed ? 0.98 : 1.0,
            duration: fastDuration,
            curve: DontChatTokens.easeOut,
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(end: targetRadius),
              duration: normalDuration,
              curve: DontChatTokens.easeSpring,
              builder: (context, radius, child) {
                return TweenAnimationBuilder<Color?>(
                  tween: ColorTween(end: bgColor),
                  duration: fastDuration,
                  curve: DontChatTokens.easeOut,
                  builder: (context, color, _) {
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: color ?? bgColor,
                        borderRadius: BorderRadius.circular(
                          radius.clamp(0.0, 16.0),
                        ),
                      ),
                      child: child,
                    );
                  },
                );
              },
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Flexible(
                    // 模型名称与供应商名称上下排布，左侧对齐
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AnimatedDefaultTextStyle(
                          duration: fastDuration,
                          curve: DontChatTokens.easeOut,
                          style: TextStyle(
                            fontSize: 13.5,
                            height: 1.2,
                            fontWeight: FontWeight.w600,
                            color: nameColor,
                          ),
                          child: Text(
                            widget.modelName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(height: 1),
                        AnimatedDefaultTextStyle(
                          duration: fastDuration,
                          curve: DontChatTokens.easeOut,
                          style: TextStyle(
                            fontSize: 11.5,
                            height: 1.15,
                            fontWeight: FontWeight.w500,
                            color: providerColor,
                          ),
                          child: Text(
                            widget.providerName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  AnimatedRotation(
                    turns: isOpen ? 0.5 : 0.0,
                    duration: normalDuration,
                    curve: DontChatTokens.easeSpring,
                    child: TweenAnimationBuilder<Color?>(
                      tween: ColorTween(end: chevronColor),
                      duration: fastDuration,
                      curve: DontChatTokens.easeOut,
                      builder: (context, color, _) => Icon(
                        LucideIcons.chevronDown,
                        size: 14,
                        color: color ?? chevronColor,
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

class _M3EModelPopover extends StatelessWidget {
  const _M3EModelPopover({
    required this.state,
    required this.search,
    required this.searchController,
    required this.autofocus,
    required this.onSearchChanged,
    required this.onClose,
    required this.onSelectModel,
  });

  final AppState state;
  final String search;
  final TextEditingController searchController;
  final bool autofocus;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onClose;
  final ValueChanged<ModelInfo> onSelectModel;

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    final q = search.trim().toLowerCase();
    final models = state.allEnabledModels.where((m) {
      if (q.isEmpty) return true;
      return m.displayName.toLowerCase().contains(q) ||
          m.name.toLowerCase().contains(q) ||
          m.providerName.toLowerCase().contains(q);
    }).toList();

    final grouped = <String, List<ModelInfo>>{};
    for (final model in models) {
      grouped.putIfAbsent(model.providerName, () => []).add(model);
    }
    final groups = grouped.entries.toList();

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.escape): onClose,
      },
      child: Material(
        color: Colors.transparent,
        child: SizedBox(
          width: 308,
          child: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: dc.cardBg,
              borderRadius: BorderRadius.circular(DontChatTokens.radiusLg),
              border: Border.all(color: dc.dividerSoft),
              boxShadow: [
                BoxShadow(
                  color: dc.popoverShadowColor,
                  blurRadius: 32,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  height: 32,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  margin: const EdgeInsets.fromLTRB(2, 2, 2, 4),
                  decoration: BoxDecoration(
                    color: dc.slotBg,
                    borderRadius:
                        BorderRadius.circular(DontChatTokens.radiusPill),
                  ),
                  child: Row(
                    children: [
                      Icon(LucideIcons.search, size: 13.5, color: dc.textMuted),
                      const SizedBox(width: 7),
                      Expanded(
                        child: TextField(
                          controller: searchController,
                          autofocus: autofocus,
                          onChanged: onSearchChanged,
                          style: TextStyle(fontSize: 12.5, color: dc.textPrimary),
                          decoration: InputDecoration(
                            isDense: true,
                            border: InputBorder.none,
                            hintText: '搜索模型或供应商...',
                            hintStyle: TextStyle(
                              fontSize: 12.5,
                              color: dc.textMuted,
                            ),
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 380),
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (groups.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 16,
                            ),
                            child: Center(
                              child: Text(
                                '未找到匹配的模型',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: dc.textMuted,
                                ),
                              ),
                            ),
                          )
                        else
                          for (var i = 0; i < groups.length; i++) ...[
                            Padding(
                              padding: EdgeInsets.fromLTRB(
                                10,
                                i == 0 ? 4 : 8,
                                10,
                                3,
                              ),
                              child: Row(
                                children: [
                                  Text(
                                    groups[i].key,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: dc.textMuted,
                                      letterSpacing: 0.2,
                                    ),
                                  ),
                                  if (groups[i].value.first.isLocal) ...[
                                    const SizedBox(width: 5),
                                    Text(
                                      '本地',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w500,
                                        color: dc.textMuted.withValues(alpha: 0.72),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            for (final m in groups[i].value)
                              _M3EModelOptionTile(
                                model: m,
                                selected: m.piModelSpec ==
                                    state.activeModel?.piModelSpec,
                                onTap: () => onSelectModel(m),
                              ),
                          ],
                      ],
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

class _M3EModelOptionTile extends StatefulWidget {
  const _M3EModelOptionTile({
    required this.model,
    required this.selected,
    required this.onTap,
  });

  final ModelInfo model;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_M3EModelOptionTile> createState() => _M3EModelOptionTileState();
}

class _M3EModelOptionTileState extends State<_M3EModelOptionTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    final selected = widget.selected;
    final duration = DontChatTokens.duration(context, DontChatTokens.fastDuration);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: duration,
          curve: DontChatTokens.easeOut,
          margin: const EdgeInsets.only(bottom: 2),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: selected
                ? dc.accentSoft
                : (_hovered ? dc.slotBg : dc.slotBg.withValues(alpha: 0)),
            borderRadius: BorderRadius.circular(DontChatTokens.radiusSm),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  widget.model.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: selected ? dc.accentFg : dc.textPrimary,
                  ),
                ),
              ),
              if (widget.model.supportsThinking) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: selected
                        ? dc.accent.withValues(alpha: 0.14)
                        : dc.slotBg,
                    borderRadius:
                        BorderRadius.circular(DontChatTokens.radiusPill),
                  ),
                  child: Text(
                    '推理',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w500,
                      color: selected ? dc.accentFg : dc.textSecondary,
                    ),
                  ),
                ),
              ],
              if (selected) ...[
                const SizedBox(width: 8),
                Icon(
                  LucideIcons.check,
                  size: 14,
                  color: dc.accentFg,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// ChatWise signature Turn Navigation Rail: floating horizontal ticks (12x4 -> 18x4 active).
class _TurnNavigationRail extends StatelessWidget {
  const _TurnNavigationRail({
    required this.turns,
    required this.activeIndex,
    required this.onJump,
  });

  final List<ChatMessage> turns;
  final int activeIndex;
  final void Function(String id, int index) onJump;

  static String _truncateLabel(int index, String raw) {
    final singleLine = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    final clipped =
        singleLine.length > 28 ? '${singleLine.substring(0, 28)}…' : singleLine;
    return '${index + 1}. $clipped';
  }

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
                label: _truncateLabel(i, turns[i].content),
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

class _EmptyChatWelcome extends StatelessWidget {
  const _EmptyChatWelcome({
    required this.modelName,
    required this.onSelectPrompt,
  });

  final String modelName;
  final ValueChanged<String> onSelectPrompt;

  static const List<String> _samplePrompts = [
    '帮我梳理系统架构与权衡方案',
    '把这段代码重构得更简洁易维护',
    '用清晰结构总结一份技术调研',
  ];

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(32, 24, 32, 140),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '有什么我可以帮你的？',
                textAlign: TextAlign.center,
                style: context.dcText.headlineMedium?.copyWith(
                  color: dc.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '当前模型：$modelName · 输入问题或选择下方示例开始',
                textAlign: TextAlign.center,
                style: context.dcText.bodySmall?.copyWith(
                  color: dc.textSecondary,
                ),
              ),
              const SizedBox(height: 20),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final prompt in _samplePrompts)
                    M3ePillButton(
                      label: prompt,
                      icon: LucideIcons.sparkles,
                      variant: M3eButtonVariant.tonal,
                      compact: true,
                      onPressed: () => onSelectPrompt(prompt),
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

class _BranchSplitDivider extends StatelessWidget {
  const _BranchSplitDivider();

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 4),
      child: Row(
        children: [
          Expanded(child: Container(height: 1, color: dc.dividerSoft)),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 12),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: dc.slotBg,
              borderRadius: BorderRadius.circular(DontChatTokens.radiusPill),
              border: Border.all(color: dc.dividerSoft),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(LucideIcons.gitBranch, size: 11.5, color: dc.accentFg),
                const SizedBox(width: 5),
                Text(
                  '分支起点 · 以上继承自原对话',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: dc.textMuted,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          Expanded(child: Container(height: 1, color: dc.dividerSoft)),
        ],
      ),
    );
  }
}
