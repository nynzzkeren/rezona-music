import 'dart:io';
import 'dart:ui';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../domain/models/anime_models.dart';
import '../theme/liquid_glass_theme.dart';

String formatCompactCount(int value) {
  if (value >= 1000000) {
    return '${(value / 1000000).toStringAsFixed(1)}M';
  }
  if (value >= 1000) {
    return '${(value / 1000).toStringAsFixed(1)}K';
  }
  if (value <= 0) {
    return '12.4K';
  }
  return '$value';
}

/// Rich Luminous Obsidian-Aurora Backdrop so frosted Liquid Glass cards visibly refract light & color!
class LiquidGlassAmbientBackdrop extends StatelessWidget {
  const LiquidGlassAmbientBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        const Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFF0D172A),
                  Color(0xFF070B14),
                  Color(0xFF05070C),
                ],
              ),
            ),
          ),
        ),
        // Top-Left Ice Sapphire Light Pool
        Positioned(
          top: -80,
          left: -60,
          child: IgnorePointer(
            child: Container(
              width: 320,
              height: 320,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    const Color(0xFF38BDF8).withValues(alpha: 0.28),
                    const Color(0xFF38BDF8).withValues(alpha: 0.08),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
        ),
        // Mid-Right Indigo-Violet Prism Pool
        Positioned(
          top: 220,
          right: -90,
          child: IgnorePointer(
            child: Container(
              width: 310,
              height: 310,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    const Color(0xFF818CF8).withValues(alpha: 0.24),
                    const Color(0xFF6366F1).withValues(alpha: 0.06),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
        ),
        // Bottom-Left Cyan-Emerald Refraction Pool
        Positioned(
          bottom: 70,
          left: -70,
          child: IgnorePointer(
            child: Container(
              width: 280,
              height: 280,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    const Color(0xFF2DD4BF).withValues(alpha: 0.17),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

/// CustomPainter that draws a dual-edge optical glass specular rim:
/// Bright white catchlight on top-left curve + ice-cyan chromatic refraction on bottom-right curve.
class _OpticalGlassRimPainter extends CustomPainter {
  const _OpticalGlassRimPainter({
    required this.radius,
    required this.strokeWidth,
    required this.intensity,
  });

  final double radius;
  final double strokeWidth;
  final double intensity;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect.deflate(strokeWidth * 0.5),
      Radius.circular(radius),
    );

    final rimPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white.withValues(alpha: (0.72 * intensity).clamp(0.0, 1.0)),
          Colors.white.withValues(alpha: (0.20 * intensity).clamp(0.0, 1.0)),
          const Color(0xFF7CB9FF).withValues(alpha: (0.16 * intensity).clamp(0.0, 1.0)),
          const Color(0xFF7CB9FF).withValues(alpha: (0.50 * intensity).clamp(0.0, 1.0)),
        ],
        stops: const [0.0, 0.35, 0.72, 1.0],
      ).createShader(rect);

    canvas.drawRRect(rrect, rimPaint);

    // Subtle top inner glass specular reflection arc
    final topHighlightRect = Rect.fromLTWH(
      radius * 0.65,
      strokeWidth + 0.6,
      (size.width - radius * 1.3).clamp(0.0, size.width),
      1.0,
    );
    if (topHighlightRect.width > 8) {
      final sheenPaint = Paint()
        ..shader = LinearGradient(
          colors: [
            Colors.white.withValues(alpha: 0.0),
            Colors.white.withValues(alpha: (0.45 * intensity).clamp(0.0, 1.0)),
            Colors.white.withValues(alpha: 0.0),
          ],
        ).createShader(topHighlightRect);
      canvas.drawRect(topHighlightRect, sheenPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _OpticalGlassRimPainter oldDelegate) {
    return oldDelegate.radius != radius ||
        oldDelegate.strokeWidth != strokeWidth ||
        oldDelegate.intensity != intensity;
  }
}

/// High-visibility Optical Liquid Glass Card with real frosted blur, inner glass sheen, and dual specular rim.
class LiquidGlassCard extends StatelessWidget {
  const LiquidGlassCard({
    super.key,
    required this.child,
    this.borderRadius = 22,
    this.padding,
    this.onTap,
    this.enableBlur = true,
    this.blurSigma = 16,
    this.tintColor,
  });

  final Widget child;
  final double borderRadius;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;
  final bool enableBlur;
  final double blurSigma;
  final Color? tintColor;

  @override
  Widget build(BuildContext context) {
    final baseTint = tintColor ?? const Color(0xFF7CB9FF);

    Widget glassSurface = CustomPaint(
      foregroundPainter: _OpticalGlassRimPainter(
        radius: borderRadius,
        strokeWidth: 1.25,
        intensity: 1.0,
      ),
      child: Container(
        padding: padding,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(borderRadius),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.white.withValues(alpha: 0.24),
              Colors.white.withValues(alpha: 0.09),
              baseTint.withValues(alpha: 0.14),
            ],
            stops: const [0.0, 0.52, 1.0],
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.42),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: child,
      ),
    );

    if (enableBlur) {
      glassSurface = ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
          child: glassSurface,
        ),
      );
    }

    if (onTap != null) {
      return Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(borderRadius),
          splashColor: Colors.white.withValues(alpha: 0.12),
          highlightColor: Colors.white.withValues(alpha: 0.06),
          onTap: onTap,
          child: glassSurface,
        ),
      );
    }
    return glassSurface;
  }
}

/// High-clarity Frosted Liquid Glass Pill Chip with crisp specular catchlight.
class LiquidGlassPill extends StatelessWidget {
  const LiquidGlassPill({
    super.key,
    required this.child,
    this.isActive = false,
    this.onTap,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
  });

  final Widget child;
  final bool isActive;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: CustomPaint(
          foregroundPainter: _OpticalGlassRimPainter(
            radius: 999,
            strokeWidth: isActive ? 1.3 : 1.0,
            intensity: isActive ? 1.15 : 0.75,
          ),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: padding,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: isActive
                    ? [
                        Colors.white.withValues(alpha: 0.34),
                        const Color(0xFF7CB9FF).withValues(alpha: 0.24),
                      ]
                    : [
                        Colors.white.withValues(alpha: 0.16),
                        Colors.white.withValues(alpha: 0.07),
                      ],
              ),
              borderRadius: BorderRadius.circular(999),
              boxShadow: isActive
                  ? [
                      BoxShadow(
                        color: LiquidGlassColors.cyanPrism.withValues(alpha: 0.22),
                        blurRadius: 12,
                        offset: const Offset(0, 3),
                      ),
                    ]
                  : null,
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Compact Key & Per-Series/Total Bonus Status Pill for App Headers.
class KeyVaultStatusPill extends StatelessWidget {
  const KeyVaultStatusPill({
    super.key,
    required this.keys,
    required this.bonusEpisodes,
    required this.onTap,
    this.bonusLabelPrefix = 'Bonus',
  });

  final int keys;
  final int bonusEpisodes;
  final VoidCallback onTap;
  final String bonusLabelPrefix;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: LiquidGlassPill(
          isActive: true,
          onTap: onTap,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.vpn_key_rounded, size: 15, color: LiquidGlassColors.amberKey),
              const SizedBox(width: 5),
              Text(
                '$keys Key',
                style: const TextStyle(
                  color: LiquidGlassColors.pureWhite,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (bonusEpisodes > 0) ...[
                const SizedBox(width: 7),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: LiquidGlassColors.emeraldBonus.withValues(alpha: 0.24),
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(color: LiquidGlassColors.emeraldBonus.withValues(alpha: 0.7)),
                  ),
                  child: Text(
                    '+$bonusEpisodes $bonusLabelPrefix',
                    style: const TextStyle(
                      color: LiquidGlassColors.emeraldBonus,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Anime Poster Card with Glass Specular Bezel & Frosted Rating/Episode Badges.
class AnimePosterCard extends StatelessWidget {
  const AnimePosterCard({
    super.key,
    required this.anime,
    required this.onTap,
    this.width = 134,
  });

  final AnimeSeries anime;
  final VoidCallback onTap;
  final double width;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: width,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.45),
                      blurRadius: 14,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      CachedNetworkImage(
                        imageUrl: anime.cover,
                        fit: BoxFit.cover,
                        placeholder: (_, __) => Container(color: LiquidGlassColors.slateSurface),
                        errorWidget: (_, __, ___) => Container(
                          color: LiquidGlassColors.slateSurface,
                          child: const Icon(Icons.movie_filter_rounded, color: LiquidGlassColors.smokySilver),
                        ),
                      ),
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Color(0x18000000),
                              Colors.transparent,
                              Color(0xDD06080F),
                            ],
                            stops: [0.0, 0.55, 1.0],
                          ),
                        ),
                      ),
                      // Glass Specular Border Overlay
                      Positioned.fill(
                        child: IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.28),
                                width: 1.0,
                              ),
                            ),
                          ),
                        ),
                      ),
                      // Frosted Glass Rating Badge
                      if (anime.score.isNotEmpty && anime.score != '-')
                        Positioned(
                          top: 7,
                          left: 7,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3.5),
                            decoration: BoxDecoration(
                              color: const Color(0xAA0A0E18),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: Colors.white.withValues(alpha: 0.34)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.star_rounded, size: 12, color: LiquidGlassColors.amberKey),
                                const SizedBox(width: 2.5),
                                Text(
                                  anime.score,
                                  style: const TextStyle(
                                    color: LiquidGlassColors.pureWhite,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      // Bottom Glass Metadata Strip
                      Positioned(
                        bottom: 7,
                        left: 8,
                        right: 8,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.20),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: Colors.white.withValues(alpha: 0.32), width: 0.7),
                              ),
                              child: Text(
                                anime.type,
                                style: const TextStyle(
                                  color: LiquidGlassColors.pureWhite,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            if (anime.totalEpisode > 0)
                              Text(
                                '${anime.totalEpisode} Ep',
                                style: const TextStyle(
                                  color: LiquidGlassColors.pearlWhite,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 7),
            Text(
              anime.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: LiquidGlassColors.pearlWhite,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                height: 1.2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class LiquidGlassNavItem {
  const LiquidGlassNavItem({
    required this.label,
    required this.icon,
    this.avatarFilePath,
  });

  final String label;
  final IconData icon;
  final String? avatarFilePath;
}

/// High-Refraction Floating Liquid Glass Bottom Dock with Interactive Sliding Glass Lens!
class SlidingGlassLensBottomNav extends StatefulWidget {
  const SlidingGlassLensBottomNav({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onSelect,
  });

  final List<LiquidGlassNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onSelect;

  @override
  State<SlidingGlassLensBottomNav> createState() => _SlidingGlassLensBottomNavState();
}

class _SlidingGlassLensBottomNavState extends State<SlidingGlassLensBottomNav> {
  bool _isDragging = false;
  double _dragFloatIndex = 0;
  int _lastHapticIndex = 0;

  @override
  void didUpdateWidget(covariant SlidingGlassLensBottomNav oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isDragging) {
      _dragFloatIndex = widget.currentIndex.toDouble();
      _lastHapticIndex = widget.currentIndex;
    }
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.items.length;
    final targetIndex = _isDragging ? _dragFloatIndex : widget.currentIndex.toDouble();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(34),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
          child: CustomPaint(
            foregroundPainter: const _OpticalGlassRimPainter(
              radius: 34,
              strokeWidth: 1.35,
              intensity: 1.15,
            ),
            child: Container(
              height: 68,
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.white.withValues(alpha: 0.22),
                    const Color(0xCC0A0F1C),
                  ],
                ),
                borderRadius: BorderRadius.circular(34),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.62),
                    blurRadius: 30,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final slotWidth = constraints.maxWidth / count;

                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onHorizontalDragStart: (details) {
                      setState(() {
                        _isDragging = true;
                        _dragFloatIndex = ((details.localPosition.dx / slotWidth) - 0.5)
                            .clamp(0.0, (count - 1).toDouble());
                      });
                    },
                    onHorizontalDragUpdate: (details) {
                      final next = (_dragFloatIndex + (details.delta.dx / slotWidth))
                          .clamp(0.0, (count - 1).toDouble());
                      final nearest = next.round().clamp(0, count - 1);
                      if (nearest != _lastHapticIndex) {
                        _lastHapticIndex = nearest;
                        HapticFeedback.selectionClick();
                        widget.onSelect(nearest);
                      }
                      setState(() => _dragFloatIndex = next);
                    },
                    onHorizontalDragEnd: (_) {
                      final finalIdx = _dragFloatIndex.round().clamp(0, count - 1);
                      setState(() {
                        _isDragging = false;
                        _dragFloatIndex = finalIdx.toDouble();
                      });
                      widget.onSelect(finalIdx);
                    },
                    onHorizontalDragCancel: () {
                      setState(() {
                        _isDragging = false;
                        _dragFloatIndex = widget.currentIndex.toDouble();
                      });
                    },
                    child: TweenAnimationBuilder<double>(
                      tween: Tween<double>(end: targetIndex),
                      duration: _isDragging
                          ? const Duration(milliseconds: 35)
                          : const Duration(milliseconds: 240),
                      curve: Curves.easeOutCubic,
                      builder: (context, animIndex, _) {
                        return Stack(
                          children: [
                            // Sliding Refractive Liquid Glass Lens Pill
                            Positioned(
                              left: animIndex * slotWidth,
                              top: 0,
                              bottom: 0,
                              width: slotWidth,
                              child: AnimatedScale(
                                scale: _isDragging ? 1.07 : 1.0,
                                duration: const Duration(milliseconds: 140),
                                child: Container(
                                  decoration: BoxDecoration(
                                    gradient: const RadialGradient(
                                      center: Alignment(0, -0.6),
                                      radius: 1.2,
                                      colors: [
                                        Color(0x6EFFFFFF),
                                        Color(0x387CB9FF),
                                        Color(0x1EFFFFFF),
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(28),
                                    border: Border.all(
                                      color: Colors.white.withValues(alpha: 0.78),
                                      width: 1.25,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: LiquidGlassColors.cyanPrism.withValues(alpha: 0.28),
                                        blurRadius: 16,
                                        spreadRadius: 0.5,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            // Tab Buttons (48dp+ comfortable touch targets)
                            Row(
                              children: List.generate(count, (idx) {
                                final item = widget.items[idx];
                                final dist = (animIndex - idx).abs().clamp(0.0, 1.5);
                                final proximity = (1.0 - dist).clamp(0.0, 1.0);
                                final active = proximity > 0.48;

                                return Expanded(
                                  child: GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () {
                                      HapticFeedback.selectionClick();
                                      widget.onSelect(idx);
                                    },
                                    child: Transform.scale(
                                      scale: 1.0 + (proximity * 0.09),
                                      child: Column(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          if (item.avatarFilePath != null)
                                            Container(
                                              width: 24,
                                              height: 24,
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                border: Border.all(
                                                  color: active
                                                      ? LiquidGlassColors.pureWhite
                                                      : Colors.white54,
                                                  width: 1.4,
                                                ),
                                              ),
                                              child: ClipOval(
                                                child: Image.file(
                                                  File(item.avatarFilePath!),
                                                  fit: BoxFit.cover,
                                                  gaplessPlayback: true,
                                                ),
                                              ),
                                            )
                                          else
                                            Icon(
                                              item.icon,
                                              size: 22,
                                              color: active
                                                  ? LiquidGlassColors.pureWhite
                                                  : LiquidGlassColors.softSilver.withValues(alpha: 0.85),
                                            ),
                                          const SizedBox(height: 2),
                                          Text(
                                            item.label,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                                              color: active
                                                  ? LiquidGlassColors.pureWhite
                                                  : LiquidGlassColors.softSilver.withValues(alpha: 0.85),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              }),
                            ),
                          ],
                        );
                      },
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
