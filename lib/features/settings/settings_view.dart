import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

import '../../core/pi/pi_runtime_service.dart';
import '../../core/theme/dontchat_colors.dart';
import '../../core/theme/dontchat_theme.dart';
import '../../core/widgets/bento_pill_segment_bar.dart';
import '../../core/widgets/m3e_widgets.dart';
import '../../models/chat_models.dart';
import '../../state/app_state.dart';

class SettingsView extends ConsumerWidget {
  const SettingsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dc = context.dc;
    final state = ref.watch(appStateProvider);
    final notifier = ref.read(appStateProvider.notifier);

    return Container(
      color: dc.canvasBg,
      child: Column(
        children: [
          _buildTopBar(context, state, notifier),
          Expanded(
            child: switch (state.settingsTab) {
              SettingsTab.models =>
                _ModelsTab(state: state, notifier: notifier),
              SettingsTab.general => _CenteredSettingsScroll(
                  child: _GeneralTab(state: state, notifier: notifier),
                ),
              SettingsTab.mcp => _CenteredSettingsScroll(
                  child: _McpTab(state: state, notifier: notifier),
                ),
              SettingsTab.appearance => _CenteredSettingsScroll(
                  child: _AppearanceTab(state: state, notifier: notifier),
                ),
            },
          ),
        ],
      ),
    );
  }

  Widget _buildTopBar(
    BuildContext context,
    AppState state,
    AppStateNotifier notifier,
  ) {
    final dc = context.dc;
    return Container(
      height: DontChatTokens.topBarHeight,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: dc.canvasBg,
        border: Border(bottom: BorderSide(color: dc.dividerSoft)),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 980),
          child: Row(
            children: [
              M3eIconButton(
                icon: LucideIcons.chevronLeft,
                tooltip: '返回对话 (Esc)',
                size: 32,
                iconSize: 18,
                onPressed: notifier.backToChat,
              ),
              const SizedBox(width: 10),
              Text(
                '设置',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                  color: dc.textPrimary,
                ),
              ),
              const Expanded(
                child: SizedBox(
                  height: DontChatTokens.topBarHeight,
                  child: _SettingsWindowDragArea(),
                ),
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: BentoPillSegmentBar<SettingsTab>(
                  selected: state.settingsTab,
                  onChanged: notifier.setSettingsTab,
                  items: const [
                    (SettingsTab.general, '通用'),
                    (SettingsTab.models, '模型'),
                    (SettingsTab.mcp, 'MCP'),
                    (SettingsTab.appearance, '外观'),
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

class _CenteredSettingsScroll extends StatelessWidget {
  const _CenteredSettingsScroll({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 40),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 740),
          child: child,
        ),
      ),
    );
  }
}

class _SettingsWindowDragArea extends StatelessWidget {
  const _SettingsWindowDragArea();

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

// ============================================================================
// Tab 1: General (M3E Segmented List Group)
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
        const M3eSectionHeader(
          title: '对话标题',
          subtitle: '在后台自动为会话提炼简短标题',
        ),
        M3eSettingsGroup(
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
      ],
    );
  }
}

// ============================================================================
// Tab 2: Models (M3E Flat Master-Detail Workspace)
// ============================================================================

class _ModelsTab extends StatefulWidget {
  const _ModelsTab({required this.state, required this.notifier});

  final AppState state;
  final AppStateNotifier notifier;

  @override
  State<_ModelsTab> createState() => _ModelsTabState();
}

class _ModelsTabState extends State<_ModelsTab> {
  late TextEditingController _apiKeyController;
  late TextEditingController _baseUrlController;
  String? _boundProviderId;
  bool _obscureApiKey = true;

  @override
  void initState() {
    super.initState();
    _apiKeyController = TextEditingController();
    _baseUrlController = TextEditingController();
    _syncControllers(widget.state.selectedProvider);
  }

  @override
  void didUpdateWidget(covariant _ModelsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_boundProviderId != widget.state.selectedProvider?.id) {
      _obscureApiKey = true;
      _syncControllers(widget.state.selectedProvider);
    }
  }

  void _syncControllers(ProviderConfig? provider) {
    if (provider == null) {
      _boundProviderId = null;
      _apiKeyController.clear();
      _baseUrlController.clear();
      return;
    }
    _boundProviderId = provider.id;
    _apiKeyController.text = provider.apiKey;
    _baseUrlController.text = provider.baseUrl;
  }

  @override
  void dispose() {
    _apiKeyController.dispose();
    _baseUrlController.dispose();
    super.dispose();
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
                        variant: M3eButtonVariant.outlined,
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
                            variant: M3eButtonVariant.outlined,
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
                        variant: M3eButtonVariant.outlined,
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

  Future<void> _showAddCustomProviderDialog() async {
    final nameCtrl = TextEditingController();
    final urlCtrl = TextEditingController(text: 'https://api.deepseek.com/v1');
    final keyCtrl = TextEditingController();
    final modelCtrl = TextEditingController(text: 'deepseek-chat');

    final confirmed = await showDialog<bool>(
      context: context,
      barrierColor: context.dc.scrim,
      builder: (ctx) {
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
                    '添加自定义模型提供商',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: dc.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '支持 DeepSeek、OpenRouter、硅基流动等 OpenAI 兼容接口',
                    style: TextStyle(fontSize: 12.5, color: dc.textSecondary),
                  ),
                  const SizedBox(height: 16),
                  _dialogField(ctx, '名称', nameCtrl, hint: '例如：DeepSeek'),
                  const SizedBox(height: 10),
                  _dialogField(
                    ctx,
                    'API Base URL',
                    urlCtrl,
                    hint: 'https://api.deepseek.com/v1',
                    mono: true,
                  ),
                  const SizedBox(height: 10),
                  _dialogField(
                    ctx,
                    'API Key（可选）',
                    keyCtrl,
                    hint: 'sk-...',
                    obscure: true,
                    mono: true,
                  ),
                  const SizedBox(height: 10),
                  _dialogField(
                    ctx,
                    '默认模型 ID',
                    modelCtrl,
                    hint: '例如：deepseek-chat',
                    mono: true,
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      M3ePillButton(
                        label: '取消',
                        variant: M3eButtonVariant.outlined,
                        onPressed: () => Navigator.of(ctx).pop(false),
                      ),
                      const SizedBox(width: 8),
                      M3ePillButton(
                        label: '添加',
                        variant: M3eButtonVariant.filled,
                        onPressed: () {
                          if (nameCtrl.text.trim().isEmpty ||
                              urlCtrl.text.trim().isEmpty) {
                            return;
                          }
                          Navigator.of(ctx).pop(true);
                        },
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
      widget.notifier.addCustomProvider(
        name: nameCtrl.text,
        baseUrl: urlCtrl.text,
        apiKey: keyCtrl.text,
        defaultModelId: modelCtrl.text,
      );
    }

    nameCtrl.dispose();
    urlCtrl.dispose();
    keyCtrl.dispose();
    modelCtrl.dispose();
  }

  Widget _dialogField(
    BuildContext context,
    String label,
    TextEditingController controller, {
    String? hint,
    bool obscure = false,
    bool mono = false,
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
          onChanged: (_) {},
        ),
      ],
    );
  }

  Widget _buildDetailContent(BuildContext context, ProviderConfig? provider) {
    final dc = context.dc;
    if (provider == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 64),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: dc.cardBg,
                  borderRadius: BorderRadius.circular(DontChatTokens.radiusMd),
                ),
                child: Icon(LucideIcons.server, size: 22, color: dc.textMuted),
              ),
              const SizedBox(height: 14),
              Text(
                '暂无模型提供商',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: dc.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '添加一个 OpenAI 兼容或自定义模型接口以开始对话',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12.5, color: dc.textSecondary),
              ),
              const SizedBox(height: 18),
              M3ePillButton(
                label: '添加自定义提供商',
                icon: LucideIcons.plus,
                variant: M3eButtonVariant.filled,
                onPressed: _showAddCustomProviderDialog,
              ),
            ],
          ),
        ),
      );
    }

    final enabledCount = provider.models.where((m) => m.enabled).length;
    final isProbing = widget.state.probingProviderId == provider.id;
    final isRefreshing = widget.state.refreshingModelsProviderId == provider.id;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Cardless Hero Header directly on canvasBg
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: dc.accent,
                borderRadius: BorderRadius.circular(DontChatTokens.radiusMd),
              ),
              child: Text(
                provider.badgeText,
                style: TextStyle(
                  fontSize: 14,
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
                    style: context.dcText.headlineMedium?.copyWith(
                      fontSize: 20,
                      height: 1.25,
                      color: dc.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    provider.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: dc.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            M3eIconButton(
              icon: LucideIcons.trash2,
              tooltip: '删除提供商',
              size: 32,
              iconSize: 16,
              color: dc.dangerFg,
              hoverBackgroundColor: dc.dangerBg,
              onPressed: () => _confirmDeleteProvider(provider),
            ),
            const SizedBox(width: 4),
            M3eSwitch(
              value: provider.enabled,
              label: '启用 ${provider.name}',
              onChanged: (v) =>
                  widget.notifier.updateProvider(provider.id, enabled: v),
            ),
          ],
        ),
        const SizedBox(height: 22),

        // Group 1: Connection Configuration
        M3eSectionHeader(
          title: '连接配置',
          trailing: provider.latencyMs != null
              ? Text(
                  '延迟 ${provider.latencyMs}ms',
                  style: TextStyle(
                    fontSize: 12,
                    color: dc.textMuted,
                    fontFeatures: DontChatTokens.tabularFeatures,
                  ),
                )
              : null,
        ),
        M3eSettingsGroup(
          children: [
            M3eSettingsItem(
              title: 'API Key',
              subtitle: '环境变量 ${provider.apiKeyEnvVar} · 安全存入系统钥匙串',
              bottom: _M3eFilledField(
                controller: _apiKeyController,
                obscureText: _obscureApiKey,
                mono: true,
                hintText: '输入 API Key（注入内置 Pi 环境变量）',
                onChanged: (v) =>
                    widget.notifier.updateProvider(provider.id, apiKey: v),
                suffixIcon: Semantics(
                  button: true,
                  label: _obscureApiKey ? '显示 API Key' : '隐藏 API Key',
                  child: Tooltip(
                    message: _obscureApiKey ? '显示密钥' : '隐藏密钥',
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        onTap: () =>
                            setState(() => _obscureApiKey = !_obscureApiKey),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Icon(
                            _obscureApiKey
                                ? LucideIcons.eye
                                : LucideIcons.eyeOff,
                            size: 15,
                            color: dc.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            M3eSettingsItem(
              title: 'API Base URL',
              bottom: _M3eFilledField(
                controller: _baseUrlController,
                mono: true,
                hintText: 'https://api.example.com/v1',
                onChanged: (v) =>
                    widget.notifier.updateProvider(provider.id, baseUrl: v),
              ),
            ),
            M3eSettingsItem(
              title: '连接诊断与模型同步',
              subtitle: widget.state.probeStatusMessage ??
                  '检测当前接口连通性或从远端同步可用模型列表',
              trailing: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  M3ePillButton(
                    label: isProbing ? '检测中' : '检测连通',
                    variant: M3eButtonVariant.outlined,
                    compact: true,
                    loading: isProbing,
                    onPressed: isProbing
                        ? null
                        : () => widget.notifier
                            .testProviderConnection(provider.id),
                  ),
                  M3ePillButton(
                    label: isRefreshing ? '刷新中' : '刷新列表',
                    variant: M3eButtonVariant.tonal,
                    compact: true,
                    loading: isRefreshing,
                    onPressed: isRefreshing
                        ? null
                        : () =>
                            widget.notifier.refreshProviderModels(provider.id),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 22),

        // Group 2: Available Models (M3E Segmented Inline Table)
        M3eSectionHeader(
          title: '可用模型 ($enabledCount / ${provider.models.length} 已启用)',
          trailing: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              M3ePillButton(
                label: isRefreshing ? '获取中' : '获取模型列表',
                variant: M3eButtonVariant.outlined,
                compact: true,
                loading: isRefreshing,
                onPressed: isRefreshing
                    ? null
                    : () => widget.notifier.refreshProviderModels(provider.id),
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
          children: [
            // Compact column header row
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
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
    final dc = context.dc;
    final provider = widget.state.selectedProvider;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 680;
        if (isNarrow) {
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 36),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 36,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (final p in widget.state.providers) ...[
                        _ProviderCompactChip(
                          provider: p,
                          selected: p.id == provider?.id,
                          onTap: () => widget.notifier.selectProvider(p.id),
                          onDelete: () => _confirmDeleteProvider(p),
                        ),
                        const SizedBox(width: 8),
                      ],
                      M3ePillButton(
                        label: '自定义',
                        icon: LucideIcons.plus,
                        variant: M3eButtonVariant.tonal,
                        compact: true,
                        onPressed: _showAddCustomProviderDialog,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                _buildDetailContent(context, provider),
              ],
            ),
          );
        }

        // Wide Flat Master-Detail
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 224,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const M3eSectionHeader(
                    title: '模型提供商',
                    padding: EdgeInsets.fromLTRB(16, 18, 14, 8),
                  ),
                  Expanded(
                    child: widget.state.providers.isEmpty
                        ? Center(
                            child: Text(
                              '暂无提供商',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: dc.textMuted,
                              ),
                            ),
                          )
                        : ListView(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 2,
                            ),
                            children: [
                              for (final p in widget.state.providers)
                                _ProviderRailTile(
                                  provider: p,
                                  selected: p.id == provider?.id,
                                  onTap: () =>
                                      widget.notifier.selectProvider(p.id),
                                  onDelete: () => _confirmDeleteProvider(p),
                                ),
                            ],
                          ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
                    child: M3ePillButton(
                      label: '添加自定义',
                      icon: LucideIcons.plus,
                      variant: M3eButtonVariant.tonal,
                      compact: true,
                      onPressed: _showAddCustomProviderDialog,
                    ),
                  ),
                ],
              ),
            ),
            VerticalDivider(width: 1, thickness: 1, color: dc.divider),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(28, 22, 28, 40),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 680),
                    child: _buildDetailContent(context, provider),
                  ),
                ),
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
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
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

class _ProviderRailTile extends StatefulWidget {
  const _ProviderRailTile({
    required this.provider,
    required this.selected,
    required this.onTap,
    required this.onDelete,
  });

  final ProviderConfig provider;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  State<_ProviderRailTile> createState() => _ProviderRailTileState();
}

class _ProviderRailTileState extends State<_ProviderRailTile> {
  bool _hovered = false;
  bool _focused = false;

  Future<void> _showContextMenu(
    BuildContext context,
    Offset globalPosition,
  ) async {
    final dc = context.dc;
    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (overlay == null) return;

    final deleteSelected = await showMenu<bool>(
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
        PopupMenuItem<bool>(
          value: true,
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

    if (deleteSelected == true && mounted) {
      widget.onDelete();
    }
  }

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    final bg = widget.selected
        ? dc.accentSoft
        : (_hovered ? dc.slotBg : Colors.transparent);

    return Semantics(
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
          onTap: widget.onTap,
          onSecondaryTapDown: (details) =>
              _showContextMenu(context, details.globalPosition),
          child: AnimatedContainer(
            duration:
                DontChatTokens.duration(context, DontChatTokens.fastDuration),
            margin: const EdgeInsets.only(bottom: 3),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(DontChatTokens.radiusMd),
              border: _focused ? Border.all(color: dc.accent, width: 2) : null,
            ),
            child: Row(
              children: [
                Container(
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
                    color: widget.selected ? dc.onAccent : dc.textPrimary,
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
                    fontWeight:
                        widget.selected ? FontWeight.w600 : FontWeight.w500,
                    color: widget.selected ? dc.accentFg : dc.textPrimary,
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
                  color: widget.provider.enabled ? dc.successDot : dc.divider,
                  shape: BoxShape.circle,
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

class _ProviderCompactChip extends StatelessWidget {
  const _ProviderCompactChip({
    required this.provider,
    required this.selected,
    required this.onTap,
    required this.onDelete,
  });

  final ProviderConfig provider;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        onSecondaryTap: onDelete,
        child: AnimatedContainer(
          duration:
              DontChatTokens.duration(context, DontChatTokens.fastDuration),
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
// Tab 3: MCP & Pi Runtime (M3E Segmented List Groups)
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
              _PiErrorRow(error: piError),
          ],
        ),
        const SizedBox(height: 24),
        const M3eSectionHeader(
          title: 'MCP 工具服务',
          subtitle: '为 Agent 扩展本地与外部工具能力',
        ),
        M3eSettingsGroup(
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

class _PiErrorRow extends StatefulWidget {
  const _PiErrorRow({required this.error});

  final String error;

  @override
  State<_PiErrorRow> createState() => _PiErrorRowState();
}

class _PiErrorRowState extends State<_PiErrorRow> {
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
      color: dc.dangerBg,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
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
// Tab 4: Appearance (M3E Segmented List Group)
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
      ],
    );
  }
}
