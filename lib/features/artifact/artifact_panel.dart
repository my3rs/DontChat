import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/dontchat_colors.dart';
import '../../core/theme/dontchat_theme.dart';
import '../../core/widgets/bento_pill_segment_bar.dart';
import '../../core/widgets/m3e_widgets.dart';
import '../../core/widgets/window_drag_area.dart';
import '../../models/chat_models.dart';
import '../../state/app_state.dart';

enum _ArtifactMode { preview, code }

class ArtifactPanel extends ConsumerStatefulWidget {
  const ArtifactPanel({super.key, this.width});

  final double? width;

  @override
  ConsumerState<ArtifactPanel> createState() => _ArtifactPanelState();
}

class _ArtifactPanelState extends ConsumerState<ArtifactPanel> {
  _ArtifactMode _mode = _ArtifactMode.preview;
  bool _copied = false;

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    final state = ref.watch(appStateProvider);
    final artifact = state.activeArtifact;

    return Container(
      width: widget.width ?? DontChatTokens.artifactPanelWidth,
      decoration: BoxDecoration(
        color: dc.cardBg,
        border: Border(left: BorderSide(color: dc.divider)),
      ),
      child: Column(
        children: [
          Container(
            height: 54,
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: dc.dividerSoft)),
            ),
            child: Stack(
              children: [
                // 底层铺满预览栏头部以支持窗口拖拽，纯展示标题文本透传指针事件
                const Positioned.fill(
                  child: WindowDragArea(),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Row(
                    children: [
                      Expanded(
                        child: IgnorePointer(
                          child: Text(
                            artifact?.title ?? 'Artifact 预览',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: dc.textPrimary,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 128,
                        child: BentoPillSegmentBar<_ArtifactMode>(
                          selected: _mode,
                          onChanged: (m) => setState(() => _mode = m),
                          items: const [
                            (_ArtifactMode.preview, '预览'),
                            (_ArtifactMode.code, '代码'),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      M3eIconButton(
                        icon: LucideIcons.x,
                        tooltip: '关闭预览',
                        size: 30,
                        iconSize: 15,
                        onPressed: ref
                            .read(appStateProvider.notifier)
                            .closeArtifactPanel,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Container(
              color: dc.canvasBg,
              padding: const EdgeInsets.all(14),
              child: artifact == null
                  ? Center(
                      child: Text(
                        '暂无可预览的 Artifact',
                        style: TextStyle(color: dc.textMuted, fontSize: 13),
                      ),
                    )
                  : _mode == _ArtifactMode.preview
                      ? _LiveArtifactPreview(artifact: artifact)
                      : _CodeStage(
                          language: artifact.language,
                          code: artifact.code,
                          copied: _copied,
                          onCopy: () async {
                            await Clipboard.setData(
                              ClipboardData(text: artifact.code),
                            );
                            if (!mounted) return;
                            setState(() => _copied = true);
                            await Future<void>.delayed(
                              const Duration(seconds: 1),
                            );
                            if (mounted) setState(() => _copied = false);
                          },
                        ),
            ),
          ),
        ],
      ),
    );
  }
}

String _colorToHex(Color color) {
  final r = (color.r * 255).round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
  final g = (color.g * 255).round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
  final b = (color.b * 255).round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
  return '#$r$g$b'.toUpperCase();
}

@visibleForTesting
String buildArtifactHtmlDocument(
  ArtifactItem artifact, {
  required Brightness brightness,
  required DontChatColors dc,
}) {
  final isDark = brightness == Brightness.dark;
  final colorScheme = isDark ? 'dark' : 'light';
  final cardBgHex = _colorToHex(dc.cardBg);
  final canvasBgHex = _colorToHex(dc.canvasBg);
  final textPrimaryHex = _colorToHex(dc.textPrimary);
  final lang = artifact.language.toLowerCase();

  if (lang == 'html') {
    final trimmed = artifact.code.trim();
    if (trimmed.toLowerCase().contains('<html')) return trimmed;
    return '''<!DOCTYPE html>
<html lang="zh-CN">
<head>
<meta charset="UTF-8" />
<meta name="viewport" content="width=device-width, initial-scale=1.0" />
<style>:root{color-scheme:$colorScheme;}body{margin:0;padding:16px;background:$cardBgHex;color:$textPrimaryHex;font-family:-apple-system,"PingFang SC",sans-serif;}</style>
</head>
<body>$trimmed</body>
</html>''';
  }

  if (lang == 'svg') {
    return '''<!DOCTYPE html>
<html>
<head><meta charset="UTF-8" /><style>
:root{color-scheme:$colorScheme;}
html,body{margin:0;height:100%;display:grid;place-items:center;background:$canvasBgHex;color:$textPrimaryHex;}
svg{max-width:100%;max-height:100%;}
</style></head>
<body>${artifact.code}</body>
</html>''';
  }

  // Mermaid live diagram preview
  final escaped = artifact.code
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');
  final mermaidTheme = isDark ? 'dark' : 'default';
  return '''<!DOCTYPE html>
<html>
<head>
<meta charset="UTF-8" />
<script src="https://cdn.jsdelivr.net/npm/mermaid@11/dist/mermaid.min.js"></script>
<style>
:root{color-scheme:$colorScheme;}
body{margin:0;padding:20px;background:$cardBgHex;color:$textPrimaryHex;display:flex;justify-content:center;font-family:-apple-system,sans-serif;}
</style>
</head>
<body>
<div class="mermaid">$escaped</div>
<script>mermaid.initialize({startOnLoad:true,theme:'$mermaidTheme'});</script>
</body>
</html>''';
}

class _LiveArtifactPreview extends StatelessWidget {
  const _LiveArtifactPreview({required this.artifact});

  final ArtifactItem artifact;

  bool get _supportsWebView {
    if (Platform.environment.containsKey('FLUTTER_TEST')) return false;
    final lang = artifact.language.toLowerCase();
    return lang == 'html' || lang == 'svg' || lang == 'mermaid';
  }

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    final brightness = Theme.of(context).brightness;
    if (_supportsWebView) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(DontChatTokens.radiusMd),
        child: Container(
          decoration: BoxDecoration(
            color: dc.cardBg,
            borderRadius: BorderRadius.circular(DontChatTokens.radiusMd),
            border: Border.all(color: dc.dividerSoft),
          ),
          child: InAppWebView(
            key: ValueKey(
              'artifact_wv_${artifact.id}_${artifact.code.hashCode}_${brightness.name}',
            ),
            initialData: InAppWebViewInitialData(
              data: buildArtifactHtmlDocument(
                artifact,
                brightness: brightness,
                dc: dc,
              ),
            ),
            initialSettings: InAppWebViewSettings(
              transparentBackground: false,
              javaScriptEnabled: true,
              supportZoom: false,
            ),
          ),
        ),
      );
    }

    return SingleChildScrollView(
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: dc.cardBg,
          borderRadius: BorderRadius.circular(DontChatTokens.radiusMd),
          boxShadow: [
            BoxShadow(
              color: dc.cardShadowColor,
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              artifact.title,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: dc.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              artifact.subtitle ?? '支持 HTML / SVG / Mermaid 实时 WebView 预览',
              style: TextStyle(fontSize: 12.5, color: dc.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

class _CodeStage extends StatefulWidget {
  const _CodeStage({
    required this.language,
    required this.code,
    required this.copied,
    required this.onCopy,
  });

  final String language;
  final String code;
  final bool copied;
  final VoidCallback onCopy;

  @override
  State<_CodeStage> createState() => _CodeStageState();
}

class _CodeStageState extends State<_CodeStage> {
  bool _copyHovered = false;

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    return Container(
      decoration: BoxDecoration(
        color: dc.codeBg,
        borderRadius: BorderRadius.circular(DontChatTokens.radiusMd),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
            color: dc.codeHeader,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  widget.language.isEmpty ? 'code' : widget.language,
                  style: TextStyle(fontSize: 12, color: dc.codeTextMuted),
                ),
                MouseRegion(
                  cursor: SystemMouseCursors.click,
                  onEnter: (_) => setState(() => _copyHovered = true),
                  onExit: (_) => setState(() => _copyHovered = false),
                  child: GestureDetector(
                    onTap: widget.onCopy,
                    child: AnimatedContainer(
                      duration: DontChatTokens.duration(
                        context,
                        DontChatTokens.fastDuration,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(
                          alpha: _copyHovered ? 0.14 : 0.08,
                        ),
                        borderRadius: BorderRadius.circular(
                          DontChatTokens.radiusBadge,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            widget.copied
                                ? LucideIcons.check
                                : LucideIcons.copy,
                            size: 12,
                            color: widget.copied ? dc.successDot : dc.codeFg,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            widget.copied ? '已复制' : '复制',
                            style: TextStyle(
                              fontSize: 12,
                              color: _copyHovered ? Colors.white : dc.codeFg,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.all(14),
                child: SelectableText(
                  widget.code,
                  style: DontChatTokens.monoStyle(
                    fontSize: 12.5,
                    height: 1.6,
                    color: dc.codeFg,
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
