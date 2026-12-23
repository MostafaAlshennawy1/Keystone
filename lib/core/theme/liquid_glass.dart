import 'dart:ui';

import 'package:flutter/material.dart';

/// Fullscreen Keystone ambient canvas with a very subtle static carbon
/// gradient (dark) or warm paper gradient (light).
///
/// Painted once inside a [RepaintBoundary] so scrolling content stays locked
/// at 60/120 FPS with zero per-frame blur or saveLayer cost.
class LiquidGlassBackground extends StatelessWidget {
  const LiquidGlassBackground({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final backgroundColors = isDark
        ? const [
            Color(0xFF0D0D0E),
            Color(0xFF111011),
            Color(0xFF141211),
          ]
        : const [
            Color(0xFFF6F3EE),
            Color(0xFFF2EEE6),
            Color(0xFFECE7DE),
          ];

    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: backgroundColors,
                ),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Subtle warm top-edge glow (single static radial shader).
                  Positioned(
                    top: -140,
                    left: -80,
                    right: -80,
                    height: 420,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: const Alignment(0, -0.2),
                          radius: 0.9,
                          colors: [
                            (isDark
                                    ? const Color(0xFF2B1C16)
                                    : const Color(0xFFEBD9CC))
                                .withValues(alpha: isDark ? 0.42 : 0.45),
                            (isDark
                                    ? const Color(0xFF181413)
                                    : const Color(0xFFF2EEE6))
                                .withValues(alpha: isDark ? 0.14 : 0.15),
                            Colors.transparent,
                          ],
                          stops: const [0.0, 0.5, 1.0],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

/// Calm, smooth Keystone surface container with subtle rounded corners and
/// hairline border (replacing heavy boxed glass frames).
///
/// Backwards-compatible with the previous `GlassContainer` signature.
/// Set [enableBlur] to `false` inside scrolling list items (e.g. `TaskCard`)
/// to sustain 60/120 FPS scrolling.
class GlassContainer extends StatelessWidget {
  const GlassContainer({
    super.key,
    this.child,
    this.borderRadius = 20,
    this.blurSigma = 12,
    this.enableBlur = true,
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
    final effectiveSigma =
        blurSigma.isFinite ? blurSigma.clamp(0.0, 14.0) : 0.0;
    final shouldBlur = enableBlur && !lightweight && effectiveSigma > 0;
    final tint = tintColor;

    final baseSurface = isDark
        ? (lightweight ? const Color(0xFF141416) : const Color(0xD9161618))
        : (lightweight ? const Color(0xFFFFFFFF) : const Color(0xF2FFFFFF));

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
        : (isDark ? const Color(0xFF222225) : const Color(0xFFE5E0D6));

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

    if (shouldBlur) {
      surface = BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: effectiveSigma,
          sigmaY: effectiveSigma,
          tileMode: TileMode.clamp,
        ),
        child: surface,
      );
    }

    return Container(
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: lightweight
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.22 : 0.04),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
      ),
      child: shouldBlur
          ? ClipRRect(
              borderRadius: radius,
              clipBehavior: Clip.antiAlias,
              child: surface,
            )
          : surface,
    );
  }
}

/// Smooth capsule pill using warm Carbon/Bone/Ember tokens.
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
            accent.withValues(alpha: isDark ? 0.20 : 0.12),
            isDark ? const Color(0xFF1A1A1D) : const Color(0xFFFFFFFF),
          )
        : (isDark ? const Color(0xFF18181B) : const Color(0xFFFFFFFF));

    final borderColor = isSelected
        ? accent.withValues(alpha: isDark ? 0.60 : 0.45)
        : (isDark ? const Color(0xFF26262A) : const Color(0xFFE2DDD3));

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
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

/// Primary saturated Ember action button with high-contrast carbon ink
/// (`#0D0D0E` on `#E05A2B`) and subtle tactile press feedback.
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
    final capsuleRadius = BorderRadius.circular(16);
    const bgColor = Color(0xFFE05A2B);
    const fgColor = Color(0xFF0D0D0E);

    final content = widget.isLoading
        ? const SizedBox(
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
            children: [
              if (widget.icon != null) ...[
                Icon(
                  widget.icon,
                  size: 19,
                  color: fgColor,
                ),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: fgColor,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.1,
                      ),
                ),
              ),
            ],
          );

    return AnimatedScale(
      scale: _isPressed && isInteractive ? 0.98 : 1.0,
      duration: const Duration(milliseconds: 110),
      curve: Curves.easeOutCubic,
      child: AnimatedOpacity(
        opacity: isInteractive || widget.isLoading ? 1.0 : 0.55,
        duration: const Duration(milliseconds: 160),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: capsuleRadius,
            color: bgColor,
            boxShadow: [
              BoxShadow(
                color: bgColor.withValues(alpha: 0.24),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: capsuleRadius,
              onTap: isInteractive ? widget.onPressed : null,
              onHighlightChanged: (highlighted) {
                if (_isPressed != highlighted) {
                  setState(() {
                    _isPressed = highlighted;
                  });
                }
              },
              child: SizedBox(
                height: widget.height,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 22),
                  child: widget.expand ? Center(child: content) : content,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
