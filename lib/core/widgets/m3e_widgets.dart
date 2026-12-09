import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/dontchat_colors.dart';
import '../theme/dontchat_theme.dart';

/// Carries the position-aware M3E segmented corner radius from
/// [M3eSettingsGroup] down to its child items.
class _M3eGroupItemScope extends InheritedWidget {
  const _M3eGroupItemScope({
    required this.borderRadius,
    required super.child,
  });

  final BorderRadius borderRadius;

  static BorderRadius? maybeRadiusOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<_M3eGroupItemScope>()
        ?.borderRadius;
  }

  @override
  bool updateShouldNotify(_M3eGroupItemScope oldWidget) =>
      borderRadius != oldWidget.borderRadius;
}

/// Material 3 Expressive (M3E) Segmented List Group.
///
/// Uses tonal surface elevation (`dc.cardBg` over `dc.canvasBg`) without heavy
/// borders or drop shadows. Items are separated by a narrow [gap] (default
/// `2.5px`) and automatically receive position-aware corners:
/// - Single item: all corners [outerRadius] (`18px`)
/// - First item: top [outerRadius], bottom [innerRadius] (`4px`)
/// - Middle items: all corners [innerRadius] (`4px`)
/// - Last item: top [innerRadius], bottom [outerRadius]
class M3eSettingsGroup extends StatelessWidget {
  const M3eSettingsGroup({
    super.key,
    required this.children,
    this.gap = 2.5,
    this.outerRadius = DontChatTokens.radiusLg,
    this.innerRadius = DontChatTokens.radius2xs,
    this.backgroundColor,
  });

  final List<Widget> children;
  final double gap;
  final double outerRadius;
  final double innerRadius;
  final Color? backgroundColor;

  BorderRadius _radiusForIndex(int index, int total) {
    if (total <= 1) {
      return BorderRadius.circular(outerRadius);
    }
    final isFirst = index == 0;
    final isLast = index == total - 1;
    final top = Radius.circular(isFirst ? outerRadius : innerRadius);
    final bottom = Radius.circular(isLast ? outerRadius : innerRadius);
    return BorderRadius.vertical(top: top, bottom: bottom);
  }

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();

    final dc = context.dc;
    final surfaceColor = backgroundColor ?? dc.cardBg;
    final count = children.length;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < count; i++) ...[
          if (i > 0) SizedBox(height: gap),
          Builder(
            builder: (context) {
              final radius = _radiusForIndex(i, count);
              return _M3eGroupItemScope(
                borderRadius: radius,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: surfaceColor,
                    borderRadius: radius,
                  ),
                  child: ClipRRect(
                    borderRadius: radius,
                    child: children[i],
                  ),
                ),
              );
            },
          ),
        ],
      ],
    );
  }
}

/// Clean cardless section header aligned with [M3eSettingsGroup] content.
class M3eSectionHeader extends StatelessWidget {
  const M3eSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    this.padding = const EdgeInsets.only(left: 4, right: 4, bottom: 8),
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;

    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.dcText.labelLarge?.copyWith(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.2,
                    color: dc.textSecondary,
                  ),
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.dcText.labelSmall?.copyWith(
                      fontSize: 11.5,
                      height: 1.35,
                      fontWeight: FontWeight.w400,
                      color: dc.textMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 12),
            trailing!,
          ],
        ],
      ),
    );
  }
}

/// Standard row inside an [M3eSettingsGroup] (also usable standalone).
///
/// Supports optional [leading], [trailing], embedded [bottom] content (such as
/// segmented bars, inputs, or status banners), subtle hover/pressed feedback
/// when [onTap] is provided, and graceful disabled state when [enabled] is
/// `false`.
class M3eSettingsItem extends StatefulWidget {
  const M3eSettingsItem({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.bottom,
    this.onTap,
    this.padding,
    this.enabled = true,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final Widget? bottom;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry? padding;
  final bool enabled;

  @override
  State<M3eSettingsItem> createState() => _M3eSettingsItemState();
}

class _M3eSettingsItemState extends State<M3eSettingsItem> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    final groupRadius = _M3eGroupItemScope.maybeRadiusOf(context);
    final radius =
        groupRadius ?? BorderRadius.circular(DontChatTokens.radiusLg);
    final isStandalone = groupRadius == null;
    final isInteractive = widget.enabled && widget.onTap != null;
    final fastDuration =
        DontChatTokens.duration(context, DontChatTokens.fastDuration);

    final Color overlayColor;
    if (!isInteractive) {
      overlayColor = isStandalone ? dc.cardBg : Colors.transparent;
    } else if (_pressed) {
      overlayColor = dc.slotHover.withValues(alpha: 0.72);
    } else if (_hovered) {
      overlayColor = dc.slotHover.withValues(alpha: 0.42);
    } else {
      overlayColor = isStandalone ? dc.cardBg : Colors.transparent;
    }

    Widget content = AnimatedContainer(
      duration: fastDuration,
      curve: DontChatTokens.easeOut,
      padding: widget.padding ??
          const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      decoration: BoxDecoration(
        color: overlayColor,
        borderRadius: radius,
        border: _focused && isInteractive
            ? Border.all(color: dc.accent, width: 2)
            : null,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (widget.leading != null) ...[
                widget.leading!,
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.dcText.titleSmall?.copyWith(
                        color: dc.textPrimary,
                      ),
                    ),
                    if (widget.subtitle != null &&
                        widget.subtitle!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        widget.subtitle!,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: context.dcText.labelMedium?.copyWith(
                          height: 1.4,
                          fontWeight: FontWeight.w400,
                          color: dc.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (widget.trailing != null) ...[
                const SizedBox(width: 12),
                widget.trailing!,
              ],
            ],
          ),
          if (widget.bottom != null) ...[
            const SizedBox(height: 10),
            widget.bottom!,
          ],
        ],
      ),
    );

    if (isInteractive) {
      content = Semantics(
        button: true,
        enabled: true,
        label: widget.title,
        onTap: widget.onTap,
        child: FocusableActionDetector(
          mouseCursor: SystemMouseCursors.click,
          onShowHoverHighlight: (hovered) => setState(() => _hovered = hovered),
          onFocusChange: (focused) => setState(() => _focused = focused),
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
            onTapDown: (_) => setState(() => _pressed = true),
            onTapUp: (_) => setState(() => _pressed = false),
            onTapCancel: () => setState(() => _pressed = false),
            onTap: widget.onTap,
            child: content,
          ),
        ),
      );
    } else {
      content = Semantics(
        container: true,
        enabled: widget.enabled,
        child: content,
      );
    }

    if (!widget.enabled) {
      return IgnorePointer(
        ignoring: true,
        child: AnimatedOpacity(
          opacity: 0.48,
          duration: fastDuration,
          child: content,
        ),
      );
    }

    return content;
  }
}

/// Compact macOS-friendly Material 3 Expressive switch (`42 × 24px`).
///
/// Features expressive thumb growth + subtle checkmark when enabled, tactile
/// press stretch, Reduce Motion support via [DontChatTokens.duration],
/// VoiceOver semantics, and keyboard focus ring (`Enter` / `Space`).
class M3eSwitch extends StatefulWidget {
  const M3eSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.label,
    this.enabled = true,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? label;
  final bool enabled;

  @override
  State<M3eSwitch> createState() => _M3eSwitchState();
}

class _M3eSwitchState extends State<M3eSwitch> {
  static const double _trackWidth = 42;
  static const double _trackHeight = 24;

  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  bool get _isInteractive => widget.enabled && widget.onChanged != null;

  void _toggle() {
    if (!_isInteractive) return;
    widget.onChanged!(!widget.value);
  }

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    final motionDuration =
        DontChatTokens.duration(context, DontChatTokens.normalDuration);
    final fastDuration =
        DontChatTokens.duration(context, DontChatTokens.fastDuration);

    final trackColor = widget.value
        ? (_hovered ? dc.accent.withValues(alpha: 0.9) : dc.accent)
        : (_hovered ? dc.slotHover : dc.slotBg);
    final thumbHeight = widget.value ? 18.0 : 14.0;
    final thumbWidth = _pressed ? thumbHeight + 3.0 : thumbHeight;

    Widget switchBody = AnimatedContainer(
      duration: motionDuration,
      curve: DontChatTokens.easeOut,
      width: _trackWidth,
      height: _trackHeight,
      padding: EdgeInsets.symmetric(horizontal: widget.value ? 3 : 4.5),
      decoration: BoxDecoration(
        color: trackColor,
        borderRadius: BorderRadius.circular(DontChatTokens.radiusPill),
        border: widget.value
            ? null
            : Border.all(
                color: dc.textMuted.withValues(alpha: 0.55),
                width: 1.5,
              ),
        boxShadow: _focused
            ? [
                BoxShadow(
                  color: dc.cardBg,
                  spreadRadius: 1,
                ),
                BoxShadow(
                  color: dc.accent,
                  spreadRadius: 3,
                ),
              ]
            : null,
      ),
      child: AnimatedAlign(
        duration: motionDuration,
        curve: DontChatTokens.easeSpring,
        alignment: widget.value ? Alignment.centerRight : Alignment.centerLeft,
        child: AnimatedContainer(
          duration: fastDuration,
          curve: DontChatTokens.easeSpring,
          width: thumbWidth,
          height: thumbHeight,
          decoration: BoxDecoration(
            color: widget.value ? dc.onAccent : dc.textSecondary,
            borderRadius: BorderRadius.circular(DontChatTokens.radiusPill),
            boxShadow: widget.value
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.14),
                      blurRadius: 3,
                      offset: const Offset(0, 1),
                    ),
                  ]
                : null,
          ),
          child: widget.value
              ? Center(
                  child: Icon(
                    Icons.check_rounded,
                    size: 11,
                    color: dc.accent,
                  ),
                )
              : null,
        ),
      ),
    );

    if (!_isInteractive) {
      switchBody = Opacity(opacity: 0.45, child: switchBody);
    }

    return Semantics(
      toggled: widget.value,
      enabled: _isInteractive,
      label: widget.label,
      onTap: _isInteractive ? _toggle : null,
      child: FocusableActionDetector(
        enabled: _isInteractive,
        mouseCursor: _isInteractive
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onShowHoverHighlight: (hovered) => setState(() => _hovered = hovered),
        onFocusChange: (focused) => setState(() => _focused = focused),
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              _toggle();
              return null;
            },
          ),
          ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
            onInvoke: (_) {
              _toggle();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: _isInteractive
              ? (_) => setState(() => _pressed = true)
              : null,
          onTapUp: _isInteractive
              ? (_) => setState(() => _pressed = false)
              : null,
          onTapCancel: _isInteractive
              ? () => setState(() => _pressed = false)
              : null,
          onTap: _isInteractive ? _toggle : null,
          child: switchBody,
        ),
      ),
    );
  }
}

/// Visual variants for [M3ePillButton].
enum M3eButtonVariant {
  tonal,
  filled,
  outlined,
  danger,
}

/// Material 3 Expressive Pill Button with tactile Shape Morphing.
///
/// Renders as a full pill (`999px` radius) at rest and smoothly morphs its
/// corners to `10px` with a `0.96` micro-scale when pressed.
class M3ePillButton extends StatefulWidget {
  const M3ePillButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.variant = M3eButtonVariant.tonal,
    this.loading = false,
    this.compact = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final M3eButtonVariant variant;
  final bool loading;
  final bool compact;

  @override
  State<M3ePillButton> createState() => _M3ePillButtonState();
}

class _M3ePillButtonState extends State<M3ePillButton> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  bool get _isInteractive => widget.onPressed != null && !widget.loading;

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    final fastDuration =
        DontChatTokens.duration(context, DontChatTokens.fastDuration);
    final height = widget.compact ? 30.0 : 34.0;
    final horizontalPadding = widget.compact ? 12.0 : 16.0;
    final fontSize = widget.compact ? 12.0 : 12.5;
    final iconSize = widget.compact ? 13.5 : 14.5;

    final (Color bg, Color fg, Border? border) = switch (widget.variant) {
      M3eButtonVariant.tonal => (
          _hovered ? dc.accent.withValues(alpha: 0.18) : dc.accentSoft,
          dc.accentFg,
          null,
        ),
      M3eButtonVariant.filled => (
          _hovered ? dc.accent.withValues(alpha: 0.9) : dc.accent,
          dc.onAccent,
          null,
        ),
      M3eButtonVariant.outlined => (
          _hovered ? dc.slotBg : Colors.transparent,
          dc.textPrimary,
          Border.all(color: dc.divider, width: 1),
        ),
      M3eButtonVariant.danger => (
          _hovered ? dc.danger.withValues(alpha: 0.2) : dc.dangerBg,
          dc.dangerFg,
          null,
        ),
    };

    final radius = BorderRadius.circular(
      _pressed ? DontChatTokens.radiusSm : DontChatTokens.radiusPill,
    );

    Widget buttonBody = AnimatedScale(
      scale: _pressed ? 0.96 : 1.0,
      duration: fastDuration,
      curve: DontChatTokens.easeSpring,
      child: AnimatedContainer(
        duration: fastDuration,
        curve: DontChatTokens.easeSpring,
        height: height,
        padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: radius,
          border: _focused
              ? Border.all(
                  color: widget.variant == M3eButtonVariant.filled
                      ? dc.cardBg
                      : dc.accent,
                  width: 2,
                )
              : border,
          boxShadow: _focused && widget.variant == M3eButtonVariant.filled
              ? [
                  BoxShadow(
                    color: dc.accent,
                    spreadRadius: 2,
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (widget.loading) ...[
              SizedBox(
                width: iconSize,
                height: iconSize,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: fg,
                ),
              ),
              const SizedBox(width: 6),
            ] else if (widget.icon != null) ...[
              Icon(widget.icon, size: iconSize, color: fg),
              const SizedBox(width: 6),
            ],
            Text(
              widget.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: fontSize,
                height: 1.25,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );

    if (!_isInteractive && !widget.loading) {
      buttonBody = Opacity(opacity: 0.45, child: buttonBody);
    }

    return Semantics(
      button: true,
      enabled: _isInteractive,
      label: widget.label,
      onTap: _isInteractive ? widget.onPressed : null,
      child: FocusableActionDetector(
        enabled: _isInteractive,
        mouseCursor: _isInteractive
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        onShowHoverHighlight: (hovered) => setState(() => _hovered = hovered),
        onFocusChange: (focused) => setState(() => _focused = focused),
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onPressed?.call();
              return null;
            },
          ),
          ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
            onInvoke: (_) {
              widget.onPressed?.call();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: _isInteractive
              ? (_) => setState(() => _pressed = true)
              : null,
          onTapUp: _isInteractive
              ? (_) => setState(() => _pressed = false)
              : null,
          onTapCancel: _isInteractive
              ? () => setState(() => _pressed = false)
              : null,
          onTap: _isInteractive ? widget.onPressed : null,
          child: buttonBody,
        ),
      ),
    );
  }
}

/// Visual variants for [M3eIconButton].
enum M3eIconButtonVariant {
  standard,
  tonal,
  filled,
  outlined,
}

/// Material 3 Expressive Icon Button with Shape Morphing, focus ring,
/// VoiceOver semantics, and Reduce Motion support.
class M3eIconButton extends StatefulWidget {
  const M3eIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.variant = M3eIconButtonVariant.standard,
    this.selected = false,
    this.size = 30,
    this.iconSize = 15,
    this.color,
    this.backgroundColor,
    this.hoverBackgroundColor,
    this.borderColor,
    this.restRadius = DontChatTokens.radiusPill,
    this.pressedRadius = DontChatTokens.radiusXs,
    this.boxShadow,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final M3eIconButtonVariant variant;
  final bool selected;
  final double size;
  final double iconSize;
  final Color? color;
  final Color? backgroundColor;
  final Color? hoverBackgroundColor;
  final Color? borderColor;
  final double restRadius;
  final double pressedRadius;
  final List<BoxShadow>? boxShadow;

  @override
  State<M3eIconButton> createState() => _M3eIconButtonState();
}

class _M3eIconButtonState extends State<M3eIconButton> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  bool get _isInteractive => widget.onPressed != null;

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    final fastDuration =
        DontChatTokens.duration(context, DontChatTokens.fastDuration);
    final effectiveRestRadius = widget.restRadius;

    final (Color bg, Color fg, Border? border) = switch (widget.variant) {
      M3eIconButtonVariant.standard => (
          widget.selected
              ? dc.accentSoft
              : (_hovered
                  ? (widget.hoverBackgroundColor ?? dc.slotBg)
                  : (widget.backgroundColor ?? Colors.transparent)),
          widget.color ??
              (widget.selected
                  ? dc.accentFg
                  : (_hovered ? dc.textPrimary : dc.textSecondary)),
          null,
        ),
      M3eIconButtonVariant.tonal => (
          _hovered ? dc.accent.withValues(alpha: 0.18) : dc.accentSoft,
          widget.color ?? dc.accentFg,
          null,
        ),
      M3eIconButtonVariant.filled => (
          _hovered
              ? (widget.hoverBackgroundColor ??
                  (widget.backgroundColor ?? dc.accent).withValues(alpha: 0.9))
              : (widget.backgroundColor ?? dc.accent),
          widget.color ?? dc.onAccent,
          null,
        ),
      M3eIconButtonVariant.outlined => (
          _hovered
              ? (widget.hoverBackgroundColor ?? dc.slotBg)
              : (widget.backgroundColor ?? Colors.transparent),
          widget.color ?? (_hovered ? dc.accentFg : dc.textPrimary),
          Border.all(color: widget.borderColor ?? dc.divider, width: 1),
        ),
    };

    final radius = BorderRadius.circular(
      _pressed ? widget.pressedRadius : effectiveRestRadius,
    );

    Widget body = AnimatedScale(
      scale: _pressed ? 0.94 : 1.0,
      duration: fastDuration,
      curve: DontChatTokens.easeSpring,
      child: AnimatedContainer(
        duration: fastDuration,
        curve: DontChatTokens.easeSpring,
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: radius,
          border: _focused
              ? Border.all(
                  color: widget.variant == M3eIconButtonVariant.filled
                      ? dc.cardBg
                      : dc.accent,
                  width: 2,
                )
              : border,
          boxShadow: [
            if (widget.boxShadow != null) ...widget.boxShadow!,
            if (_focused && widget.variant == M3eIconButtonVariant.filled)
              BoxShadow(
                color: dc.accent,
                spreadRadius: 2,
              ),
          ],
        ),
        child: Icon(
          widget.icon,
          size: widget.iconSize,
          color: _isInteractive ? fg : dc.textMuted.withValues(alpha: 0.45),
        ),
      ),
    );

    if (!_isInteractive) {
      body = Opacity(opacity: 0.65, child: body);
    }

    return Semantics(
      button: true,
      enabled: _isInteractive,
      selected: widget.selected,
      label: widget.tooltip,
      onTap: _isInteractive ? widget.onPressed : null,
      child: Tooltip(
        message: widget.tooltip,
        child: FocusableActionDetector(
          enabled: _isInteractive,
          mouseCursor: _isInteractive
              ? SystemMouseCursors.click
              : SystemMouseCursors.basic,
          onShowHoverHighlight: (v) => setState(() => _hovered = v),
          onFocusChange: (v) => setState(() => _focused = v),
          shortcuts: const <ShortcutActivator, Intent>{
            SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
            SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
          },
          actions: <Type, Action<Intent>>{
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                widget.onPressed?.call();
                return null;
              },
            ),
            ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
              onInvoke: (_) {
                widget.onPressed?.call();
                return null;
              },
            ),
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: _isInteractive
                ? (_) => setState(() => _pressed = true)
                : null,
            onTapUp: _isInteractive
                ? (_) => setState(() => _pressed = false)
                : null,
            onTapCancel: _isInteractive
                ? () => setState(() => _pressed = false)
                : null,
            onTap: _isInteractive ? widget.onPressed : null,
            child: body,
          ),
        ),
      ),
    );
  }
}

/// Material 3 Expressive Split Button with two distinct segments separated by
/// a `2px` gap:
/// - Leading button: full-pill outer corner (`999px`), `4px` inner corner
///   morphing to `8px` when pressed, and smooth width animation via
///   [AnimatedSize] when [leadingLabel] updates.
/// - Trailing icon button: D-shaped (`4px` inner / `999px` outer, `32×30`)
///   at rest, morphing to `8px` inner corner on press and into a full circle
///   (`30×30`, `999px` all around) with `180°` icon rotation when [menuOpen].
class M3eSplitButton extends StatefulWidget {
  const M3eSplitButton({
    super.key,
    required this.leadingIcon,
    required this.leadingLabel,
    required this.onLeadingPressed,
    required this.onTrailingPressed,
    this.trailingIcon = LucideIcons.chevronDown,
    this.leadingTooltip,
    this.trailingTooltip,
    this.leadingKey,
    this.trailingKey,
    this.active = false,
    this.menuOpen = false,
    this.height = 30,
  });

  final IconData leadingIcon;
  final String leadingLabel;
  final String? leadingTooltip;
  final Key? leadingKey;
  final VoidCallback onLeadingPressed;

  final IconData trailingIcon;
  final String? trailingTooltip;
  final Key? trailingKey;
  final VoidCallback onTrailingPressed;

  final bool active;
  final bool menuOpen;
  final double height;

  @override
  State<M3eSplitButton> createState() => _M3eSplitButtonState();
}

class _M3eSplitButtonState extends State<M3eSplitButton> {
  bool _leadingHovered = false;
  bool _leadingPressed = false;
  bool _leadingFocused = false;
  bool _trailingHovered = false;
  bool _trailingPressed = false;
  bool _trailingFocused = false;

  @override
  Widget build(BuildContext context) {
    final dc = context.dc;
    final fastDuration =
        DontChatTokens.duration(context, DontChatTokens.fastDuration);
    final normalDuration =
        DontChatTokens.duration(context, DontChatTokens.normalDuration);

    // Leading colors (strictly independent of trailing state)
    final Color leadingBg;
    final Color leadingFg;
    final Border? leadingBorder;
    if (widget.active) {
      leadingBg = _leadingPressed
          ? dc.accent.withValues(alpha: 0.24)
          : (_leadingHovered
              ? dc.accent.withValues(alpha: 0.18)
              : dc.accentSoft);
      leadingFg = dc.accentFg;
      leadingBorder =
          _leadingFocused ? Border.all(color: dc.accent, width: 2) : null;
    } else {
      leadingBg = _leadingPressed
          ? dc.slotHover
          : (_leadingHovered ? dc.slotBg : dc.cardBg);
      leadingFg = _leadingHovered ? dc.textPrimary : dc.textSecondary;
      leadingBorder = _leadingFocused
          ? Border.all(color: dc.accent, width: 2)
          : Border.all(color: _leadingHovered ? dc.divider : dc.dividerSoft);
    }

    // Trailing colors (D-shaped rest vs circular expanded)
    final Color trailingBg;
    final Color trailingFg;
    final Border? trailingBorder;
    final List<BoxShadow>? trailingShadow;
    if (widget.active) {
      if (widget.menuOpen) {
        trailingBg =
            _trailingHovered ? dc.accent.withValues(alpha: 0.9) : dc.accent;
        trailingFg = dc.onAccent;
        trailingBorder = _trailingFocused
            ? Border.all(color: dc.cardBg, width: 2)
            : null;
        trailingShadow = _trailingFocused
            ? [BoxShadow(color: dc.accent, spreadRadius: 2)]
            : null;
      } else {
        trailingBg = _trailingPressed
            ? dc.accent.withValues(alpha: 0.24)
            : (_trailingHovered
                ? dc.accent.withValues(alpha: 0.18)
                : dc.accentSoft);
        trailingFg = dc.accentFg;
        trailingBorder =
            _trailingFocused ? Border.all(color: dc.accent, width: 2) : null;
        trailingShadow = null;
      }
    } else {
      if (widget.menuOpen) {
        trailingBg = _trailingHovered
            ? dc.accent.withValues(alpha: 0.18)
            : dc.accentSoft;
        trailingFg = dc.accentFg;
        trailingBorder =
            _trailingFocused ? Border.all(color: dc.accent, width: 2) : null;
        trailingShadow = null;
      } else {
        trailingBg = _trailingPressed
            ? dc.slotHover
            : (_trailingHovered ? dc.slotBg : dc.cardBg);
        trailingFg = _trailingHovered ? dc.textPrimary : dc.textSecondary;
        trailingBorder = _trailingFocused
            ? Border.all(color: dc.accent, width: 2)
            : Border.all(color: _trailingHovered ? dc.divider : dc.dividerSoft);
        trailingShadow = null;
      }
    }

    final leadingInnerCorner =
        _leadingPressed ? DontChatTokens.radiusXs : DontChatTokens.radius2xs;
    final leadingRadius = BorderRadius.only(
      topLeft: const Radius.circular(DontChatTokens.radiusPill),
      bottomLeft: const Radius.circular(DontChatTokens.radiusPill),
      topRight: Radius.circular(leadingInnerCorner),
      bottomRight: Radius.circular(leadingInnerCorner),
    );

    final BorderRadius trailingRadius;
    if (widget.menuOpen) {
      trailingRadius = BorderRadius.circular(DontChatTokens.radiusPill);
    } else {
      final trailingInnerCorner = _trailingPressed
          ? DontChatTokens.radiusXs
          : DontChatTokens.radius2xs;
      trailingRadius = BorderRadius.only(
        topLeft: Radius.circular(trailingInnerCorner),
        bottomLeft: Radius.circular(trailingInnerCorner),
        topRight: const Radius.circular(DontChatTokens.radiusPill),
        bottomRight: const Radius.circular(DontChatTokens.radiusPill),
      );
    }

    Widget leadingSegment = Semantics(
      button: true,
      toggled: widget.active,
      label: widget.leadingTooltip ?? widget.leadingLabel,
      onTap: widget.onLeadingPressed,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowHoverHighlight: (v) => setState(() => _leadingHovered = v),
        onFocusChange: (v) => setState(() => _leadingFocused = v),
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onLeadingPressed();
              return null;
            },
          ),
          ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
            onInvoke: (_) {
              widget.onLeadingPressed();
              return null;
            },
          ),
        },
        child: GestureDetector(
          key: widget.leadingKey,
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _leadingPressed = true),
          onTapUp: (_) => setState(() => _leadingPressed = false),
          onTapCancel: () => setState(() => _leadingPressed = false),
          onTap: widget.onLeadingPressed,
          child: AnimatedScale(
            scale: _leadingPressed ? 0.96 : 1.0,
            duration: fastDuration,
            curve: DontChatTokens.spatialFastCurve,
            child: AnimatedContainer(
              duration: fastDuration,
              curve: DontChatTokens.spatialFastCurve,
              height: widget.height,
              padding: const EdgeInsets.fromLTRB(12, 0, 10, 0),
              decoration: BoxDecoration(
                color: leadingBg,
                borderRadius: leadingRadius,
                border: leadingBorder,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(widget.leadingIcon, size: 13.5, color: leadingFg),
                  const SizedBox(width: 5),
                  Builder(
                    builder: (context) {
                      final labelWidget = Text(
                        widget.leadingLabel,
                        maxLines: 1,
                        softWrap: false,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight:
                              widget.active ? FontWeight.w600 : FontWeight.w500,
                          color: leadingFg,
                        ),
                      );
                      if (fastDuration == Duration.zero) {
                        return labelWidget;
                      }
                      return AnimatedSize(
                        duration: fastDuration,
                        curve: DontChatTokens.spatialFastCurve,
                        alignment: Alignment.centerLeft,
                        child: labelWidget,
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (widget.leadingTooltip != null) {
      leadingSegment = Tooltip(
        message: widget.leadingTooltip!,
        child: leadingSegment,
      );
    }

    Widget trailingSegment = Semantics(
      button: true,
      expanded: widget.menuOpen,
      label: widget.trailingTooltip ?? '更多选项',
      onTap: widget.onTrailingPressed,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowHoverHighlight: (v) => setState(() => _trailingHovered = v),
        onFocusChange: (v) => setState(() => _trailingFocused = v),
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onTrailingPressed();
              return null;
            },
          ),
          ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
            onInvoke: (_) {
              widget.onTrailingPressed();
              return null;
            },
          ),
        },
        child: GestureDetector(
          key: widget.trailingKey,
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _trailingPressed = true),
          onTapUp: (_) => setState(() => _trailingPressed = false),
          onTapCancel: () => setState(() => _trailingPressed = false),
          onTap: widget.onTrailingPressed,
          child: AnimatedScale(
            scale: _trailingPressed ? 0.96 : 1.0,
            duration: fastDuration,
            curve: DontChatTokens.spatialFastCurve,
            child: AnimatedContainer(
              duration: widget.menuOpen ? normalDuration : fastDuration,
              curve: DontChatTokens.spatialFastCurve,
              width: widget.menuOpen ? widget.height : widget.height + 2,
              height: widget.height,
              decoration: BoxDecoration(
                color: trailingBg,
                borderRadius: trailingRadius,
                border: trailingBorder,
                boxShadow: trailingShadow,
              ),
              child: Center(
                child: AnimatedPadding(
                  padding: EdgeInsets.only(right: widget.menuOpen ? 0 : 2),
                  duration: normalDuration,
                  curve: DontChatTokens.spatialFastCurve,
                  child: AnimatedRotation(
                    turns: widget.menuOpen ? 0.5 : 0.0,
                    duration: normalDuration,
                    curve: DontChatTokens.spatialFastCurve,
                    child: Icon(
                      widget.trailingIcon,
                      size: 14,
                      color: trailingFg,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (widget.trailingTooltip != null) {
      trailingSegment = Tooltip(
        message: widget.trailingTooltip!,
        child: trailingSegment,
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        leadingSegment,
        const SizedBox(width: 2),
        trailingSegment,
      ],
    );
  }
}
