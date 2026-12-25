import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../providers/theme_provider.dart';
import '../../theme/theme.dart';

/// Frosted glass container that blurs content behind it when enabled.
class GlassSurface extends ConsumerWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.borderRadius,
    this.border,
    this.opacity,
    this.blurSigma = 18,
  });

  final Widget child;
  final BorderRadius? borderRadius;
  final BoxBorder? border;
  final double? opacity;
  final double blurSigma;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final glassEnabled = ref.watch(glassEffectProvider);
    final colors = context.colors;
    final radius = borderRadius ?? BorderRadius.zero;
    final baseColor = colors.surfaceCard;

    if (!glassEnabled) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: baseColor,
          borderRadius: radius,
          border: border,
        ),
        child: child,
      );
    }

    final fillOpacity = opacity ?? (colors.isDark ? 0.72 : 0.76);
    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: baseColor.withValues(alpha: fillOpacity),
            borderRadius: radius,
            border: border ?? Border.all(color: colors.surfaceBorder),
          ),
          child: child,
        ),
      ),
    );
  }
}
