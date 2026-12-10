import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/dontchat_colors.dart';
import '../theme/dontchat_theme.dart';

class _SelectPreviousSegmentIntent extends Intent {
  const _SelectPreviousSegmentIntent();
}

class _SelectNextSegmentIntent extends Intent {
  const _SelectNextSegmentIntent();
}

/// M3E Expressive Connected Button Group (BentoPillSegmentBar)
/// matching `.bento-segment` in design/index.html:
/// - Outer corners 16px, inner corners 7px, 4px gap
/// - Shared sliding blue pill indicator (#246BFD) with glow shadow that glides
///   across segments (340ms spring curve) while the selected item expands
///   (flex weight 1.24 vs 1.0)
/// - Tactile press micro-scale (0.96), Reduce Motion support, full keyboard
///   navigation (Tab / Left / Right / Enter / Space), visible 2px accent focus
///   ring, and VoiceOver semantics.
class BentoPillSegmentBar<T> extends StatefulWidget {
  const BentoPillSegmentBar({
    super.key,
    required this.items,
    required this.selected,
    required this.onChanged,
    this.inSidebar = false,
  });

  final List<(T value, String label)> items;
  final T selected;
  final ValueChanged<T> onChanged;
  final bool inSidebar;

  @override
  State<BentoPillSegmentBar<T>> createState() => _BentoPillSegmentBarState<T>();
}

class _BentoPillSegmentBarState<T> extends State<BentoPillSegmentBar<T>> {
  static const double _barHeight = 32;
  static const double _gap = 4;
  static const double _selectedWeight = 1.24;

  late List<FocusNode> _focusNodes;
  int? _hoveredIndex;
  int? _pressedIndex;
  int? _focusedIndex;

  @override
  void initState() {
    super.initState();
    _focusNodes = _buildFocusNodes(widget.items.length);
  }

  @override
  void didUpdateWidget(covariant BentoPillSegmentBar<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.items.length != widget.items.length) {
      for (final node in _focusNodes) {
        node.dispose();
      }
      _focusNodes = _buildFocusNodes(widget.items.length);
      _hoveredIndex = null;
      _pressedIndex = null;
      _focusedIndex = null;
    }
  }

  @override
  void dispose() {
    for (final node in _focusNodes) {
      node.dispose();
    }
    super.dispose();
  }

  List<FocusNode> _buildFocusNodes(int count) {
    return List.generate(
      count,
      (i) => FocusNode(debugLabel: 'BentoPillSegment[$i]'),
    );
  }

  void _moveSelection(int currentIndex, int delta) {
    if (widget.items.isEmpty) return;
    final nextIndex =
        (currentIndex + delta + widget.items.length) % widget.items.length;
    _focusNodes[nextIndex].requestFocus();
    widget.onChanged(widget.items[nextIndex].$1);
  }

  BorderRadius _segmentRadius({
    required bool selected,
    required bool pressed,
    required bool isFirst,
    required bool isLast,
  }) {
    if (selected) {
      return BorderRadius.circular(16);
    }
    if (pressed) {
      return BorderRadius.circular(11);
    }
    return BorderRadius.only(
      topLeft: Radius.circular(isFirst ? 16 : 7),
      bottomLeft: Radius.circular(isFirst ? 16 : 7),
      topRight: Radius.circular(isLast ? 16 : 7),
      bottomRight: Radius.circular(isLast ? 16 : 7),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) {
      return const SizedBox(height: _barHeight);
    }

    final dc = context.dc;
    final unselectedBg = widget.inSidebar ? dc.sidebarSegmentBg : dc.slotBg;
    final activeIdx =
        widget.items.indexWhere((item) => item.$1 == widget.selected);
    final slideDuration =
        DontChatTokens.duration(context, DontChatTokens.segmentDuration);
    final fastDuration =
        DontChatTokens.duration(context, DontChatTokens.fastDuration);

    return Semantics(
      container: true,
      child: FocusTraversalGroup(
        child: SizedBox(
          height: _barHeight,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final count = widget.items.length;
              final totalWidth = constraints.hasBoundedWidth
                  ? constraints.maxWidth
                  : count * 76.0 + _gap * (count - 1);
              final available =
                  (totalWidth - _gap * (count - 1)).clamp(0.0, double.infinity);
              final totalWeight = activeIdx >= 0
                  ? (count - 1) * 1.0 + _selectedWeight
                  : count * 1.0;
              final unselectedWidth = available * (1.0 / totalWeight);
              final selectedWidth = available * (_selectedWeight / totalWeight);

              double leftFor(int index) {
                if (activeIdx < 0 || index <= activeIdx) {
                  return index * (unselectedWidth + _gap);
                }
                return (index - 1) * (unselectedWidth + _gap) +
                    selectedWidth +
                    _gap;
              }

              double widthFor(int index) =>
                  index == activeIdx ? selectedWidth : unselectedWidth;

              return Stack(
                clipBehavior: Clip.none,
                children: [
                  // Layer 1: Unselected slot backgrounds
                  for (var i = 0; i < count; i++)
                    AnimatedPositioned(
                      duration: slideDuration,
                      curve: DontChatTokens.segmentCurve,
                      left: leftFor(i),
                      top: 0,
                      bottom: 0,
                      width: widthFor(i),
                      child: IgnorePointer(
                        child: AnimatedScale(
                          scale: _pressedIndex == i && i != activeIdx
                              ? 0.96
                              : 1.0,
                          duration: fastDuration,
                          curve: DontChatTokens.easeSpring,
                          child: AnimatedContainer(
                            duration: fastDuration,
                            curve: DontChatTokens.easeOut,
                            decoration: BoxDecoration(
                              color: i == activeIdx
                                  ? unselectedBg.withValues(alpha: 0)
                                  : (_hoveredIndex == i
                                      ? dc.slotHover
                                      : unselectedBg),
                              borderRadius: _segmentRadius(
                                selected: i == activeIdx,
                                pressed: _pressedIndex == i,
                                isFirst: i == 0,
                                isLast: i == count - 1,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),

                  // Layer 2: Shared M3E sliding pill indicator
                  if (activeIdx >= 0)
                    AnimatedPositioned(
                      duration: slideDuration,
                      curve: DontChatTokens.segmentCurve,
                      left: leftFor(activeIdx),
                      top: 0,
                      bottom: 0,
                      width: selectedWidth,
                      child: IgnorePointer(
                        child: AnimatedScale(
                          scale: _pressedIndex == activeIdx ? 0.96 : 1.0,
                          duration: fastDuration,
                          curve: DontChatTokens.easeSpring,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: dc.accent,
                              borderRadius: BorderRadius.circular(16),
                              boxShadow: [
                                BoxShadow(
                                  color: dc.accentGlow,
                                  blurRadius: 10,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),

                  // Layer 3: Interactive buttons, keyboard focus ring & labels
                  for (var i = 0; i < count; i++)
                    AnimatedPositioned(
                      duration: slideDuration,
                      curve: DontChatTokens.segmentCurve,
                      left: leftFor(i),
                      top: 0,
                      bottom: 0,
                      width: widthFor(i),
                      child: _SegmentInteractiveLayer(
                        focusNode: _focusNodes[i],
                        label: widget.items[i].$2,
                        selected: i == activeIdx,
                        focused: _focusedIndex == i,
                        pressed: _pressedIndex == i,
                        radius: _segmentRadius(
                          selected: i == activeIdx,
                          pressed: _pressedIndex == i,
                          isFirst: i == 0,
                          isLast: i == count - 1,
                        ),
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
                        onTap: () => widget.onChanged(widget.items[i].$1),
                        onSelectPrevious: () => _moveSelection(i, -1),
                        onSelectNext: () => _moveSelection(i, 1),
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

class _SegmentInteractiveLayer extends StatelessWidget {
  const _SegmentInteractiveLayer({
    required this.focusNode,
    required this.label,
    required this.selected,
    required this.focused,
    required this.pressed,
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
  final bool selected;
  final bool focused;
  final bool pressed;
  final BorderRadius radius;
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
          SingleActivator(LogicalKeyboardKey.arrowLeft):
              _SelectPreviousSegmentIntent(),
          SingleActivator(LogicalKeyboardKey.arrowRight):
              _SelectNextSegmentIntent(),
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
          _SelectPreviousSegmentIntent:
              CallbackAction<_SelectPreviousSegmentIntent>(
            onInvoke: (_) {
              onSelectPrevious();
              return null;
            },
          ),
          _SelectNextSegmentIntent: CallbackAction<_SelectNextSegmentIntent>(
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
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: radius,
                border: focused
                    ? Border.all(
                        color: selected ? dc.cardBg : dc.accent,
                        width: 2,
                      )
                    : null,
                boxShadow: focused && selected
                    ? [
                        BoxShadow(
                          color: dc.accent,
                          spreadRadius: 2,
                        ),
                      ]
                    : null,
              ),
              child: Container(
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: AnimatedDefaultTextStyle(
                  duration: fastDuration,
                  curve: DontChatTokens.easeOut,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.25,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: selected ? dc.onAccent : dc.textPrimary,
                  ),
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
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
