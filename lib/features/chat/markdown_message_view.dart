import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';
import 'package:re_highlight/languages/bash.dart';
import 'package:re_highlight/languages/c.dart';
import 'package:re_highlight/languages/cpp.dart';
import 'package:re_highlight/languages/css.dart';
import 'package:re_highlight/languages/dart.dart';
import 'package:re_highlight/languages/diff.dart';
import 'package:re_highlight/languages/go.dart';
import 'package:re_highlight/languages/java.dart';
import 'package:re_highlight/languages/javascript.dart';
import 'package:re_highlight/languages/json.dart';
import 'package:re_highlight/languages/kotlin.dart';
import 'package:re_highlight/languages/markdown.dart';
import 'package:re_highlight/languages/python.dart';
import 'package:re_highlight/languages/rust.dart';
import 'package:re_highlight/languages/shell.dart';
import 'package:re_highlight/languages/sql.dart';
import 'package:re_highlight/languages/swift.dart';
import 'package:re_highlight/languages/typescript.dart';
import 'package:re_highlight/languages/xml.dart';
import 'package:re_highlight/languages/yaml.dart';
import 'package:re_highlight/re_highlight.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/dontchat_colors.dart';
import '../../core/theme/dontchat_theme.dart';

/// Hush-style Markdown renderer with streaming block freezing:
/// - Splits long streaming Markdown into settled top-level blocks (respecting
///   fenced code blocks) so only the active tail block re-parses per frame.
/// - Temporarily closes unclosed ``` fences during streaming to prevent flicker.
/// - Custom inline `code` chip (no border, inner padding + subtle outer margin).
/// - Custom dark code block card matching design/index.html with copy button.
class MarkdownMessageView extends StatelessWidget {
  const MarkdownMessageView({
    super.key,
    required this.data,
    this.isStreaming = false,
  });

  final String data;
  final bool isStreaming;

  @override
  Widget build(BuildContext context) {
    final blocks = _splitMarkdownBlocks(data);
    if (blocks.length <= 1) {
      final chunk = isStreaming ? _closeOpenFenceIfNeeded(data) : data;
      return _MarkdownBlockChunk(data: chunk);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < blocks.length; i++) ...[
          if (i > 0) const SizedBox(height: 12),
          RepaintBoundary(
            child: _MarkdownBlockChunk(
              key: ValueKey('md_block_$i'),
              data: (isStreaming && i == blocks.length - 1)
                  ? _closeOpenFenceIfNeeded(blocks[i])
                  : blocks[i],
            ),
          ),
        ],
      ],
    );
  }

  /// Splits Markdown on blank lines outside of fenced code blocks (``` / ~~~),
  /// while keeping loose lists (e.g. `1. ... \n\n 2. ...`) and consecutive
  /// blockquotes together so list numbering never resets to `1.`.
  static List<String> _splitMarkdownBlocks(String source) {
    final lines = source.split('\n');
    final blocks = <String>[];
    final current = StringBuffer();
    String? activeFence;
    var currentHasList = false;
    var currentIsBlockquote = false;

    final orderedListRe = RegExp(r'^\s*\d+[.)]\s+');
    final unorderedListRe = RegExp(r'^\s*[-*+]\s+');
    final blockquoteRe = RegExp(r'^\s*>');
    final indentedContRe = RegExp(r'^(?:\s{2,}|\t)\S');

    String? peekNextNonEmpty(int from) {
      for (var j = from; j < lines.length; j++) {
        if (lines[j].trim().isNotEmpty) return lines[j];
      }
      return null;
    }

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final trimmed = line.trimLeft();
      if (activeFence == null) {
        if (trimmed.startsWith('```')) {
          activeFence = '```';
        } else if (trimmed.startsWith('~~~')) {
          activeFence = '~~~';
        }
      } else if (trimmed.startsWith(activeFence)) {
        activeFence = null;
      }

      if (activeFence == null && line.trim().isEmpty) {
        final next = peekNextNonEmpty(i + 1);
        final keepListTogether = currentHasList &&
            next != null &&
            (orderedListRe.hasMatch(next) ||
                unorderedListRe.hasMatch(next) ||
                indentedContRe.hasMatch(next));
        final keepQuoteTogether =
            currentIsBlockquote && next != null && blockquoteRe.hasMatch(next);

        if (keepListTogether || keepQuoteTogether) {
          if (current.isNotEmpty) current.writeln();
          continue;
        }

        final chunk = current.toString().trimRight();
        if (chunk.isNotEmpty) {
          blocks.add(chunk);
          current.clear();
          currentHasList = false;
          currentIsBlockquote = false;
        }
      } else {
        if (activeFence == null) {
          if (orderedListRe.hasMatch(line) || unorderedListRe.hasMatch(line)) {
            currentHasList = true;
          }
          if (current.isEmpty && blockquoteRe.hasMatch(line)) {
            currentIsBlockquote = true;
          }
        }
        if (current.isNotEmpty) current.writeln();
        current.write(line);
      }
    }

    final tail = current.toString().trimRight();
    if (tail.isNotEmpty) blocks.add(tail);
    return blocks;
  }

  static String _closeOpenFenceIfNeeded(String text) {
    String? activeFence;
    for (final line in text.split('\n')) {
      final trimmed = line.trimLeft();
      if (activeFence == null) {
        if (trimmed.startsWith('```')) {
          activeFence = '```';
        } else if (trimmed.startsWith('~~~')) {
          activeFence = '~~~';
        }
      } else if (trimmed.startsWith(activeFence)) {
        activeFence = null;
      }
    }
    return activeFence != null ? '$text\n$activeFence' : text;
  }
}

class _MarkdownBlockChunk extends StatelessWidget {
  const _MarkdownBlockChunk({super.key, required this.data});

  final String data;

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final inlineCodeBg = isDark
        ? Colors.white.withValues(alpha: 0.12)
        : Colors.black.withValues(alpha: 0.065);

    return MarkdownBody(
      data: data,
      selectable: false, // Parent ChatSurface wraps SelectionArea globally.
      softLineBreak: true,
      onTapLink: (text, href, title) async {
        if (href == null || href.isEmpty) return;
        final uri = Uri.tryParse(href.trim());
        if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
          return;
        }
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      },
      builders: {
        'code': _InlineCodeElementBuilder(
          backgroundColor: inlineCodeBg,
          fallbackColor: dc.textPrimary,
        ),
        'pre': _CodeBlockElementBuilder(dc: dc),
      },
      styleSheet: MarkdownStyleSheet(
        blockSpacing: 4,
        pPadding: EdgeInsets.zero,
        listIndent: 20,
        listBulletPadding: const EdgeInsets.only(right: 6),
        p: TextStyle(
          fontSize: 14,
          color: dc.textPrimary,
          height: 1.65,
          leadingDistribution: TextLeadingDistribution.even,
        ),
        strong: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: dc.textPrimary,
          height: 1.65,
          leadingDistribution: TextLeadingDistribution.even,
        ),
        a: TextStyle(
          color: dc.accentFg,
          decoration: TextDecoration.underline,
          decorationColor: dc.accentFg.withValues(alpha: 0.55),
        ),
        h1: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: dc.textPrimary,
          height: 1.35,
        ),
        h1Padding: const EdgeInsets.only(top: 6, bottom: 2),
        h2: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: dc.textPrimary,
          height: 1.35,
        ),
        h2Padding: const EdgeInsets.only(top: 4, bottom: 2),
        h3: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: dc.textPrimary,
          height: 1.4,
        ),
        h3Padding: const EdgeInsets.only(top: 3, bottom: 1),
        h4: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: dc.textPrimary,
          height: 1.42,
        ),
        h5: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: dc.textPrimary.withValues(alpha: 0.86),
          height: 1.42,
        ),
        h6: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: dc.textSecondary,
          height: 1.42,
        ),
        listBullet: TextStyle(
          fontSize: 14,
          color: dc.textPrimary,
          height: 1.65,
          leadingDistribution: TextLeadingDistribution.even,
        ),
        blockquote: TextStyle(
          fontSize: 13.5,
          color: dc.textSecondary,
          height: 1.6,
        ),
        blockquotePadding: const EdgeInsets.fromLTRB(14, 8, 12, 8),
        blockquoteDecoration: BoxDecoration(
          color: dc.slotBg,
          border: Border(
            left: BorderSide(color: dc.accent, width: 3),
          ),
        ),
        tableHead: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: dc.textPrimary,
        ),
        tableHeadAlign: TextAlign.left,
        tableHeadCellsDecoration: BoxDecoration(color: dc.slotBg),
        tableBody: TextStyle(fontSize: 13, color: dc.textPrimary, height: 1.5),
        tableBorder: TableBorder.all(
          color: dc.dividerSoft,
          borderRadius: BorderRadius.circular(DontChatTokens.radiusXs),
        ),
        tableColumnWidth: const IntrinsicColumnWidth(),
        tableCellsPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 8,
        ),
        code: DontChatTokens.monoStyle(
          fontSize: 12.5,
          color: dc.textPrimary,
        ),
        codeblockPadding: EdgeInsets.zero,
        codeblockDecoration: const BoxDecoration(),
        horizontalRuleDecoration: BoxDecoration(
          border: Border(top: BorderSide(width: 1, color: dc.dividerSoft)),
        ),
      ),
    );
  }
}

/// Hush-style inline `code` builder with clean inner padding and subtle outer margin.
class _InlineCodeElementBuilder extends MarkdownElementBuilder {
  _InlineCodeElementBuilder({
    required this.backgroundColor,
    required this.fallbackColor,
  });

  final Color backgroundColor;
  final Color fallbackColor;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final text = element.textContent;
    if (text.isEmpty ||
        text.contains('\n') ||
        element.attributes.containsKey('class')) {
      return null;
    }

    final baseStyle = (parentStyle ?? const TextStyle()).merge(preferredStyle);
    final parentFontSize = parentStyle?.fontSize ?? 14.0;
    final parentHeight = parentStyle?.height ?? 1.55;
    final resolvedFontSize = (parentFontSize * 0.90).clamp(11.5, 16.0);
    final effectiveStyle = baseStyle.copyWith(
      fontFamily: DontChatTokens.monoFontFallback.first,
      fontFamilyFallback: DontChatTokens.monoFontFallback,
      fontSize: resolvedFontSize,
      fontWeight: parentStyle?.fontWeight ?? baseStyle.fontWeight,
      color: parentStyle?.color ?? fallbackColor,
      background: Paint()..color = backgroundColor,
      height: parentHeight,
      leadingDistribution: TextLeadingDistribution.even,
    );

    // Stay in pure TextSpan without injected Unicode whitespace so SelectionArea
    // keeps continuous selection and copied code has zero invisible characters.
    return Text.rich(
      TextSpan(
        text: text,
        style: effectiveStyle,
      ),
    );
  }
}

/// Fenced code block card matching `.code-block` in design/index.html.
class _CodeBlockElementBuilder extends MarkdownElementBuilder {
  _CodeBlockElementBuilder({required this.dc});

  final DontChatColors dc;

  @override
  bool isBlockElement() => true;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    var language = '';
    var codeText = element.textContent;
    final children = element.children;
    if (children != null && children.isNotEmpty) {
      final first = children.first;
      if (first is md.Element && first.tag == 'code') {
        codeText = first.textContent;
        final cls = first.attributes['class'] ?? '';
        if (cls.startsWith('language-')) {
          language = cls.substring('language-'.length).trim();
        }
      }
    }
    if (codeText.endsWith('\n')) {
      codeText = codeText.substring(0, codeText.length - 1);
    }

    return _CodeBlockCard(code: codeText, language: language, dc: dc);
  }
}

class _CodeBlockCard extends StatefulWidget {
  const _CodeBlockCard({
    required this.code,
    required this.language,
    required this.dc,
  });

  final String code;
  final String language;
  final DontChatColors dc;

  @override
  State<_CodeBlockCard> createState() => _CodeBlockCardState();
}

class _CodeBlockCardState extends State<_CodeBlockCard> {
  bool _copied = false;
  Timer? _resetTimer;

  @override
  void dispose() {
    _resetTimer?.cancel();
    super.dispose();
  }

  Future<void> _copyCode() async {
    await Clipboard.setData(ClipboardData(text: widget.code));
    if (!mounted) return;
    setState(() => _copied = true);
    _resetTimer?.cancel();
    _resetTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final dc = widget.dc;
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
                  child: GestureDetector(
                    onTap: _copyCode,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                        borderRadius:
                            BorderRadius.circular(DontChatTokens.radiusBadge),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _copied ? LucideIcons.check : LucideIcons.copy,
                            size: 12,
                            color: _copied ? dc.successDot : dc.codeFg,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            _copied ? '已复制' : '复制',
                            style: TextStyle(
                              fontSize: 12,
                              color: dc.codeFg,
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
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: _CodeSyntaxView(
              code: widget.code,
              language: widget.language,
              baseStyle: DontChatTokens.monoStyle(
                fontSize: 12.5,
                height: 1.6,
                color: dc.codeFg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Design-system 5-color dark syntax highlighter powered by `re_highlight`.
class _CodeSyntaxView extends StatelessWidget {
  const _CodeSyntaxView({
    required this.code,
    required this.language,
    required this.baseStyle,
  });

  final String code;
  final String language;
  final TextStyle baseStyle;

  static final Highlight _highlight = _createHighlight();

  static Highlight _createHighlight() {
    final h = Highlight();
    h.registerLanguages({
      'dart': langDart,
      'python': langPython,
      'javascript': langJavascript,
      'typescript': langTypescript,
      'json': langJson,
      'bash': langBash,
      'shell': langShell,
      'sql': langSql,
      'xml': langXml,
      'css': langCss,
      'yaml': langYaml,
      'rust': langRust,
      'go': langGo,
      'java': langJava,
      'kotlin': langKotlin,
      'swift': langSwift,
      'c': langC,
      'cpp': langCpp,
      'markdown': langMarkdown,
      'diff': langDiff,
    });
    return h;
  }

  static const Map<String, String> _aliases = {
    'js': 'javascript',
    'jsx': 'javascript',
    'ts': 'typescript',
    'tsx': 'typescript',
    'py': 'python',
    'sh': 'bash',
    'zsh': 'bash',
    'html': 'xml',
    'svg': 'xml',
    'yml': 'yaml',
    'rs': 'rust',
    'kt': 'kotlin',
    'c++': 'cpp',
    'h': 'c',
    'md': 'markdown',
  };

  /// Matches `.tok-kw`, `.tok-fn`, `.tok-str`, `.tok-num`, `.tok-com` in design/index.html.
  static const Map<String, TextStyle> _theme = {
    // Keywords & types (#93C5FD)
    'keyword': TextStyle(color: Color(0xFF93C5FD)),
    'built_in': TextStyle(color: Color(0xFF93C5FD)),
    'type': TextStyle(color: Color(0xFF93C5FD)),
    'selector-tag': TextStyle(color: Color(0xFF93C5FD)),
    'tag': TextStyle(color: Color(0xFF93C5FD)),
    'name': TextStyle(color: Color(0xFF93C5FD)),
    'meta': TextStyle(color: Color(0xFF93C5FD)),
    'doctag': TextStyle(color: Color(0xFF93C5FD)),
    // Functions, classes, attributes (#C4B5FD)
    'title': TextStyle(color: Color(0xFFC4B5FD)),
    'title.function': TextStyle(color: Color(0xFFC4B5FD)),
    'title.class': TextStyle(color: Color(0xFFC4B5FD)),
    'section': TextStyle(color: Color(0xFFC4B5FD)),
    'attr': TextStyle(color: Color(0xFFC4B5FD)),
    'attribute': TextStyle(color: Color(0xFFC4B5FD)),
    'property': TextStyle(color: Color(0xFFC4B5FD)),
    'symbol': TextStyle(color: Color(0xFFC4B5FD)),
    'variable': TextStyle(color: Color(0xFFC4B5FD)),
    // Strings & additions (#86EFAC)
    'string': TextStyle(color: Color(0xFF86EFAC)),
    'regexp': TextStyle(color: Color(0xFF86EFAC)),
    'addition': TextStyle(color: Color(0xFF86EFAC)),
    'template-tag': TextStyle(color: Color(0xFF86EFAC)),
    // Numbers & literals (#FCD34D)
    'number': TextStyle(color: Color(0xFFFCD34D)),
    'literal': TextStyle(color: Color(0xFFFCD34D)),
    'bullet': TextStyle(color: Color(0xFFFCD34D)),
    'link': TextStyle(color: Color(0xFFFCD34D)),
    // Comments & deletions (#6B7280)
    'comment': TextStyle(color: Color(0xFF6B7280)),
    'quote': TextStyle(color: Color(0xFF6B7280)),
    'deletion': TextStyle(color: Color(0xFF6B7280)),
  };

  @override
  Widget build(BuildContext context) {
    final raw = language.trim().toLowerCase();
    final lang = _aliases[raw] ?? raw;
    if (lang.isEmpty || _highlight.getLanguage(lang) == null) {
      return Text(code, style: baseStyle);
    }
    try {
      final result = _highlight.highlight(code: code, language: lang);
      final renderer = TextSpanRenderer(baseStyle, _theme);
      result.render(renderer);
      final span = renderer.span;
      if (span != null) {
        return Text.rich(span);
      }
    } catch (_) {
      // Gracefully fall back to plain monospace text on unexpected parser edge cases.
    }
    return Text(code, style: baseStyle);
  }
}
