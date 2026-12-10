import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/dontchat_colors.dart';
import '../../core/theme/dontchat_theme.dart';
import '../../core/widgets/m3e_widgets.dart';
import '../../models/chat_models.dart';

/// 弹出供应商远端模型选择弹窗，由用户决定把哪些模型加入或移出软件。
///
/// - 未加入的模型默认全部关闭（不加入）
/// - 已在本地列表中的模型默认开启，关闭后会在保存时移除
/// - 返回 `null` 表示用户取消，不做任何更改
Future<Set<String>?> showProviderModelPickerDialog({
  required BuildContext context,
  required ProviderConfig provider,
  required List<ModelInfo> fetchedModels,
}) {
  return showDialog<Set<String>>(
    context: context,
    barrierColor: context.dc.scrim,
    builder: (_) => _ProviderModelPickerDialog(
      provider: provider,
      fetchedModels: fetchedModels,
    ),
  );
}

class _ProviderModelPickerDialog extends StatefulWidget {
  const _ProviderModelPickerDialog({
    required this.provider,
    required this.fetchedModels,
  });

  final ProviderConfig provider;
  final List<ModelInfo> fetchedModels;

  @override
  State<_ProviderModelPickerDialog> createState() =>
      _ProviderModelPickerDialogState();
}

class _ProviderModelPickerDialogState
    extends State<_ProviderModelPickerDialog> {
  final TextEditingController _searchController = TextEditingController();
  late final Set<String> _initialIds;
  late final Set<String> _selectedIds;
  String _query = '';

  @override
  void initState() {
    super.initState();
    final remoteIds = {
      for (final m in widget.fetchedModels)
        if (m.id.trim().isNotEmpty) m.id.trim(),
    };
    // 仅将已存在于本地且出现在本次远端列表中的模型设为默认开启，其余全部默认关闭
    _initialIds = {
      for (final m in widget.provider.models)
        if (m.id.trim().isNotEmpty && remoteIds.contains(m.id.trim()))
          m.id.trim(),
    };
    _selectedIds = Set<String>.from(_initialIds);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<ModelInfo> _filteredModels() {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return widget.fetchedModels;
    return [
      for (final m in widget.fetchedModels)
        if (m.id.toLowerCase().contains(q) || m.name.toLowerCase().contains(q))
          m,
    ];
  }

  void _toggleModel(String modelId) {
    final cleanId = modelId.trim();
    if (cleanId.isEmpty) return;
    setState(() {
      if (_selectedIds.contains(cleanId)) {
        _selectedIds.remove(cleanId);
      } else {
        _selectedIds.add(cleanId);
      }
    });
  }

  void _selectAllVisible(List<ModelInfo> visible) {
    setState(() {
      for (final m in visible) {
        final cleanId = m.id.trim();
        if (cleanId.isNotEmpty) {
          _selectedIds.add(cleanId);
        }
      }
    });
  }

  void _clearAllVisible(List<ModelInfo> visible) {
    setState(() {
      for (final m in visible) {
        _selectedIds.remove(m.id.trim());
      }
    });
  }

  String _buildChangeSummary() {
    final toAdd = _selectedIds.difference(_initialIds).length;
    final toRemove = _initialIds.difference(_selectedIds).length;
    if (toAdd == 0 && toRemove == 0) {
      return '未做更改';
    }
    final parts = <String>[
      if (toAdd > 0) '新增 $toAdd 个',
      if (toRemove > 0) '移除 $toRemove 个',
    ];
    return '将${parts.join('，')}';
  }

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    final visibleModels = _filteredModels();
    final totalCount = widget.fetchedModels.length;
    final visibleSelectedCount = visibleModels
        .where((m) => _selectedIds.contains(m.id.trim()))
        .length;
    final canSelectAllVisible =
        visibleModels.isNotEmpty && visibleSelectedCount < visibleModels.length;
    final canClearVisible = visibleSelectedCount > 0;

    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540, maxHeight: 600),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 顶部标题与数量概览
              Text(
                '选择要加入的模型',
                style: context.dcText.titleMedium?.copyWith(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: dc.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${widget.provider.name} · 共 $totalCount 个远端模型，开启开关即可加入软件',
                style: TextStyle(fontSize: 12.5, color: dc.textSecondary),
              ),
              const SizedBox(height: 14),

              // 搜索输入框
              _buildSearchField(dc),
              const SizedBox(height: 10),

              // 已选统计与批量操作栏
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _query.trim().isEmpty
                          ? '已选 ${_selectedIds.length} / $totalCount'
                          : '已选 ${_selectedIds.length} / $totalCount（匹配 ${visibleModels.length} 个）',
                      style: TextStyle(
                        fontSize: 12,
                        color: dc.textSecondary,
                        fontFeatures: DontChatTokens.tabularFeatures,
                      ),
                    ),
                  ),
                  M3ePillButton(
                    label: '全选当前',
                    variant: M3eButtonVariant.surface,
                    compact: true,
                    onPressed: canSelectAllVisible
                        ? () => _selectAllVisible(visibleModels)
                        : null,
                  ),
                  const SizedBox(width: 6),
                  M3ePillButton(
                    label: '清空当前',
                    variant: M3eButtonVariant.surface,
                    compact: true,
                    onPressed: canClearVisible
                        ? () => _clearAllVisible(visibleModels)
                        : null,
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // 远端模型滚动列表
              Expanded(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: dc.canvasBg,
                    borderRadius:
                        BorderRadius.circular(DontChatTokens.radiusMd),
                  ),
                  child: ClipRRect(
                    borderRadius:
                        BorderRadius.circular(DontChatTokens.radiusMd),
                    child: visibleModels.isEmpty
                        ? Center(
                            child: Text(
                              '未找到匹配的模型',
                              style: TextStyle(
                                fontSize: 13,
                                color: dc.textMuted,
                              ),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.all(6),
                            itemCount: visibleModels.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 2.5),
                            itemBuilder: (ctx, index) {
                              final model = visibleModels[index];
                              final cleanId = model.id.trim();
                              final selected = _selectedIds.contains(cleanId);
                              final existedLocally =
                                  _initialIds.contains(cleanId);
                              return _RemoteModelItemTile(
                                model: model,
                                selected: selected,
                                existedLocally: existedLocally,
                                onToggle: () => _toggleModel(cleanId),
                              );
                            },
                          ),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // 底部变更摘要与确认按钮
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _buildChangeSummary(),
                      style: TextStyle(
                        fontSize: 12.5,
                        color: dc.textSecondary,
                        fontFeatures: DontChatTokens.tabularFeatures,
                      ),
                    ),
                  ),
                  M3ePillButton(
                    label: '取消',
                    variant: M3eButtonVariant.surface,
                    onPressed: () => Navigator.of(context).pop(null),
                  ),
                  const SizedBox(width: 8),
                  M3ePillButton(
                    label: '保存',
                    variant: M3eButtonVariant.filled,
                    onPressed: () => Navigator.of(context).pop(
                      Set<String>.from(_selectedIds),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSearchField(DontChatColors dc) {
    return Container(
      decoration: BoxDecoration(
        color: dc.slotBg,
        borderRadius: BorderRadius.circular(DontChatTokens.radiusSm),
      ),
      child: Row(
        children: [
          const SizedBox(width: 11),
          Icon(LucideIcons.search, size: 15, color: dc.textMuted),
          Expanded(
            child: TextField(
              controller: _searchController,
              onChanged: (v) => setState(() => _query = v),
              style: TextStyle(fontSize: 13, color: dc.textPrimary),
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 9,
                ),
                hintText: '搜索模型名称或 Model ID...',
                hintStyle: TextStyle(fontSize: 12.5, color: dc.textMuted),
              ),
            ),
          ),
          if (_query.isNotEmpty)
            M3eIconButton(
              icon: LucideIcons.x,
              tooltip: '清空搜索',
              size: 26,
              iconSize: 13,
              onPressed: () {
                _searchController.clear();
                setState(() => _query = '');
              },
            ),
          const SizedBox(width: 4),
        ],
      ),
    );
  }
}

class _RemoteModelItemTile extends StatefulWidget {
  const _RemoteModelItemTile({
    required this.model,
    required this.selected,
    required this.existedLocally,
    required this.onToggle,
  });

  final ModelInfo model;
  final bool selected;
  final bool existedLocally;
  final VoidCallback onToggle;

  @override
  State<_RemoteModelItemTile> createState() => _RemoteModelItemTileState();
}

class _RemoteModelItemTileState extends State<_RemoteModelItemTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    final cleanId = widget.model.id.trim();
    final displayName = widget.model.displayName;
    final showSubtitleId = displayName != cleanId;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onToggle,
        child: AnimatedContainer(
          duration:
              DontChatTokens.duration(context, DontChatTokens.fastDuration),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: _hovered ? dc.slotBg : dc.cardBg,
            borderRadius: BorderRadius.circular(DontChatTokens.radiusSm),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: showSubtitleId
                                ? TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: dc.textPrimary,
                                  )
                                : DontChatTokens.monoStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w500,
                                    color: dc.textPrimary,
                                  ),
                          ),
                        ),
                        if (widget.existedLocally) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: dc.accentSoft,
                              borderRadius: BorderRadius.circular(
                                DontChatTokens.radiusBadge,
                              ),
                            ),
                            child: Text(
                              '已加入',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: dc.accentFg,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (showSubtitleId) ...[
                      const SizedBox(height: 2),
                      Text(
                        cleanId,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: DontChatTokens.monoStyle(
                          fontSize: 11.5,
                          color: dc.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              M3eSwitch(
                value: widget.selected,
                label: '选择 $cleanId',
                onChanged: (_) => widget.onToggle(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
