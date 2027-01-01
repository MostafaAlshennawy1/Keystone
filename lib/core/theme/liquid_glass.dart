import 'package:flutter/material.dart';

/// Fullscreen flat Keystone canvas (`#0D0D0E` dark / `#F6F3EE` light).
///
/// Zero gradients, zero BackdropFilter blurs — instant rendering and locked
/// 60/120 FPS on both Android and Flutter Web.
class LiquidGlassBackground extends StatelessWidget {
  const LiquidGlassBackground({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ColoredBox(
      color: isDark ? const Color(0xFF0D0D0E) : const Color(0xFFF6F3EE),
      child: child,
    );
  }
}

/// Smooth, flat Keystone surface container with subtle rounded corners and an
/// optional hairline border. Zero `BackdropFilter` blur for maximum
/// performance on both mobile and web.
class GlassContainer extends StatelessWidget {
  const GlassContainer({
    super.key,
    this.child,
    this.borderRadius = 18,
    this.blurSigma = 0,
    this.enableBlur = false,
    this.lightweight = false,
    this.padding,
    this.margin,
    this.tintColor,
  });

  final Widget? child;
  final double borderRadius;
  final double blurSigma;
  final bool enableBlur;
  final bool lightweight;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final Color? tintColor;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final radius = BorderRadius.circular(borderRadius);
    final tint = tintColor;

    final baseSurface =
        isDark ? const Color(0xFF141416) : const Color(0xFFFFFFFF);
    final surfaceColor = tint != null
        ? Color.alphaBlend(
            tint.withValues(alpha: isDark ? 0.14 : 0.08),
            baseSurface,
          )
        : baseSurface;

    final borderColor = tint != null
        ? Color.alphaBlend(
            tint.withValues(alpha: isDark ? 0.30 : 0.24),
            isDark ? const Color(0xFF232326) : const Color(0xFFE2DDD3),
          )
        : (isDark ? const Color(0xFF1F1F22) : const Color(0xFFE5E0D6));

    Widget surface = DecoratedBox(
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: radius,
        border: Border.all(
          color: borderColor,
          width: 1,
        ),
      ),
      child: padding != null && child != null
          ? Padding(padding: padding!, child: child)
          : (padding != null ? Padding(padding: padding!) : child),
    );

    if (margin != null) {
      surface = Padding(padding: margin!, child: surface);
    }

    return surface;
  }
}

/// Flat smooth capsule pill matching the Keystone design system.
class GlassPill extends StatelessWidget {
  const GlassPill({
    super.key,
    required this.child,
    this.isSelected = false,
    this.accentColor,
    this.onTap,
    this.padding,
  });

  final Widget child;
  final bool isSelected;
  final Color? accentColor;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = accentColor ?? theme.colorScheme.primary;
    final pillRadius = BorderRadius.circular(999);

    final backgroundColor = isSelected
        ? Color.alphaBlend(
            accent.withValues(alpha: isDark ? 0.18 : 0.12),
            isDark ? const Color(0xFF1A1A1D) : const Color(0xFFFFFFFF),
          )
        : (isDark ? const Color(0xFF1A1A1D) : const Color(0xFFFFFFFF));

    final borderColor = isSelected
        ? accent.withValues(alpha: isDark ? 0.65 : 0.5)
        : (isDark ? const Color(0xFF232326) : const Color(0xFFE2DDD3));

    return DecoratedBox(
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: pillRadius,
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: pillRadius,
          onTap: onTap,
          child: Padding(
            padding:
                padding ??
                const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Center(widthFactor: 1, child: child),
          ),
        ),
      ),
    );
  }
}

/// Primary flat saturated Ember action button (`#F2EFE9` fill, `#0D0D0E` ink).
class GlassButton extends StatefulWidget {
  const GlassButton({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.isLoading = false,
    this.height = 50,
    this.expand = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool isLoading;
  final double height;
  final bool expand;

  @override
  State<GlassButton> createState() => _GlassButtonState();
}

class _GlassButtonState extends State<GlassButton> {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final isInteractive = widget.onPressed != null && !widget.isLoading;
    final buttonRadius = BorderRadius.circular(16);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? const Color(0xFFF2EFE9) : const Color(0xFF171614);
    final fgColor = isDark ? const Color(0xFF0D0D0E) : const Color(0xFFF6F3EE);

    final content = widget.isLoading
        ? SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2.2,
              color: fgColor,
            ),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (widget.icon != null) ...[
                Icon(widget.icon, size: 19, color: fgColor),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  textHeightBehavior: const TextHeightBehavior(
                    applyHeightToFirstAscent: false,
                    applyHeightToLastDescent: false,
                  ),
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: fgColor,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.1,
                        height: 1.15,
                        leadingDistribution: TextLeadingDistribution.even,
                      ),
                ),
              ),
            ],
          );

    return AnimatedScale(
      scale: _isPressed && isInteractive ? 0.98 : 1.0,
      duration: const Duration(milliseconds: 100),
      curve: Curves.easeOutCubic,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: buttonRadius,
          color: isInteractive || widget.isLoading
              ? bgColor
              : bgColor.withValues(alpha: 0.45),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: buttonRadius,
            onTap: isInteractive ? widget.onPressed : null,
            onHighlightChanged: (highlighted) {
              if (_isPressed != highlighted) {
                setState(() => _isPressed = highlighted);
              }
            },
            child: SizedBox(
              width: widget.expand ? double.infinity : null,
              height: widget.height,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 22),
                child: Center(
                  widthFactor: widget.expand ? null : 1,
                  child: content,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
