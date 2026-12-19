import 'dart:ui';

import 'package:flutter/material.dart';

/// Fullscreen ambient iOS Liquid Glass canvas with adaptive light/dark
/// gradient and soft glowing radial ambient orbs.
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
            Color(0xFF060A17),
            Color(0xFF0D152B),
            Color(0xFF070C1A),
          ]
        : const [
            Color(0xFFEAF2FF),
            Color(0xFFF7FAFF),
            Color(0xFFE6EFFC),
          ];

    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: backgroundColors,
                ),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Positioned(
                    top: -90,
                    left: -70,
                    child: _AmbientOrb(
                      size: 290,
                      color: const Color(0xFF38BDF8),
                      alpha: isDark ? 0.22 : 0.20,
                    ),
                  ),
                  Positioned(
                    top: 140,
                    right: -95,
                    child: _AmbientOrb(
                      size: 320,
                      color: const Color(0xFF6366F1),
                      alpha: isDark ? 0.20 : 0.16,
                    ),
                  ),
                  Positioned(
                    bottom: -110,
                    left: 30,
                    child: _AmbientOrb(
                      size: 300,
                      color: const Color(0xFFA855F7),
                      alpha: isDark ? 0.16 : 0.13,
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

class _AmbientOrb extends StatelessWidget {
  const _AmbientOrb({
    required this.size,
    required this.color,
    required this.alpha,
  });

  final double size;
  final Color color;
  final double alpha;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [
              color.withValues(alpha: alpha),
              color.withValues(alpha: alpha * 0.35),
              color.withValues(alpha: 0.0),
            ],
            stops: const [0.0, 0.45, 1.0],
          ),
        ),
      ),
    );
  }
}

/// Frosted Liquid Glass surface container with optional backdrop blur,
/// vertical translucent gradient, specular border, and soft depth shadow.
///
/// Set [enableBlur] to `false` inside scrolling list items (e.g. `TaskCard`)
/// to maintain 60fps scrolling performance while preserving the layered glass
/// aesthetic. Blur sigma is capped at `18.0`.
class GlassContainer extends StatelessWidget {
  const GlassContainer({
    super.key,
    this.child,
    this.borderRadius = 22,
    this.blurSigma = 16,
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
        blurSigma.isFinite ? blurSigma.clamp(0.0, 18.0) : 0.0;
    final shouldBlur = enableBlur && !lightweight && effectiveSigma > 0;
    final tint = tintColor;

    final topColor = tint != null
        ? Color.alphaBlend(
            tint.withValues(alpha: isDark ? 0.22 : 0.16),
            isDark
                ? Colors.white.withValues(alpha: 0.12)
                : Colors.white.withValues(alpha: 0.78),
          )
        : (isDark
              ? Colors.white.withValues(alpha: 0.14)
              : Colors.white.withValues(alpha: 0.80));

    final bottomColor = tint != null
        ? Color.alphaBlend(
            tint.withValues(alpha: isDark ? 0.14 : 0.08),
            isDark
                ? Colors.white.withValues(alpha: 0.05)
                : Colors.white.withValues(alpha: 0.56),
          )
        : (isDark
              ? Colors.white.withValues(alpha: 0.06)
              : Colors.white.withValues(alpha: 0.58));

    final borderColor = tint != null
        ? Color.alphaBlend(
            tint.withValues(alpha: isDark ? 0.35 : 0.28),
            Colors.white.withValues(alpha: isDark ? 0.20 : 0.85),
          )
        : Colors.white.withValues(alpha: isDark ? 0.20 : 0.85);

    Widget surface = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [topColor, bottomColor],
        ),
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

    final shadowBlur = lightweight ? 8.0 : 22.0;
    final shadowOffset = lightweight
        ? const Offset(0, 3)
        : const Offset(0, 10);

    return Container(
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: (isDark ? Colors.black : const Color(0xFF0F172A))
                .withValues(alpha: isDark ? 0.34 : 0.08),
            blurRadius: shadowBlur,
            offset: shadowOffset,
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

/// Interactive capsule pill with smooth selection transitions and glow.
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
            accent.withValues(alpha: isDark ? 0.34 : 0.16),
            isDark
                ? const Color(0xFF0F172A).withValues(alpha: 0.88)
                : Colors.white.withValues(alpha: 0.94),
          )
        : (isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.white.withValues(alpha: 0.78));

    final borderColor = isSelected
        ? accent.withValues(alpha: isDark ? 0.70 : 0.55)
        : Colors.white.withValues(alpha: isDark ? 0.18 : 0.85);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: pillRadius,
        border: Border.all(color: borderColor, width: 1),
        boxShadow: isSelected
            ? [
                BoxShadow(
                  color: accent.withValues(alpha: isDark ? 0.32 : 0.22),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ]
            : null,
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

/// Luminous Liquid Glass primary action capsule button with specular top rim
/// and tactile press-scale feedback.
class GlassButton extends StatefulWidget {
  const GlassButton({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.isLoading = false,
    this.height = 52,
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
    final capsuleRadius = BorderRadius.circular(999);

    final content = widget.isLoading
        ? const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2.2,
              color: Colors.white,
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
                  color: Colors.white,
                ),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context)
                      .textTheme
                      .labelLarge
                      ?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.1,
                      ),
                ),
              ),
            ],
          );

    return AnimatedScale(
      scale: _isPressed && isInteractive ? 0.97 : 1.0,
      duration: const Duration(milliseconds: 110),
      curve: Curves.easeOutCubic,
      child: AnimatedOpacity(
        opacity: isInteractive || widget.isLoading ? 1.0 : 0.55,
        duration: const Duration(milliseconds: 160),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: capsuleRadius,
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFF3B82F6),
                Color(0xFF2563EB),
                Color(0xFF06B6D4),
              ],
            ),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.38),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF2563EB).withValues(alpha: 0.34),
                blurRadius: 18,
                offset: const Offset(0, 8),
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
