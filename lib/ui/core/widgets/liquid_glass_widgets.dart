import 'dart:ui';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../domain/models/anime_models.dart';
import '../theme/liquid_glass_theme.dart';

/// Full-screen Obsidian-Sapphire Liquid Glass Ambient Backdrop (Zero per-item blur overhead).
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
                  Color(0xFF0E1626),
                  Color(0xFF080B12),
                  Color(0xFF05070B),
                ],
              ),
            ),
          ),
        ),
        Positioned(
          top: -90,
          left: -70,
          child: Container(
            width: 280,
            height: 280,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  LiquidGlassColors.cyanPrism.withValues(alpha: 0.16),
                  Colors.transparent,
                ],
              ),
            ),
          ),
        ),
        Positioned(
          bottom: 40,
          right: -90,
          child: Container(
            width: 300,
            height: 300,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  LiquidGlassColors.violetGlow.withValues(alpha: 0.14),
                  Colors.transparent,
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

/// Lightweight specular Liquid Glass Card optimized for 60/120fps scrolling lists.
class LiquidGlassCard extends StatelessWidget {
  const LiquidGlassCard({
    super.key,
    required this.child,
    this.borderRadius = 22,
    this.padding,
    this.onTap,
    this.enableBlur = false,
  });

  final Widget child;
  final double borderRadius;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;
  final bool enableBlur;

  @override
  Widget build(BuildContext context) {
    Widget content = Container(
      padding: padding,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0x30FFFFFF),
            Color(0x12FFFFFF),
            Color(0x1C70D6FF),
          ],
        ),
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: LiquidGlassColors.borderSubtle, width: 1.0),
      ),
      child: child,
    );

    if (enableBlur) {
      content = ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: content,
        ),
      );
    }

    if (onTap != null) {
      return Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(borderRadius),
          onTap: onTap,
          child: content,
        ),
      );
    }
    return content;
  }
}

/// Frosted Liquid Glass Pill Chip.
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
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: padding,
          decoration: BoxDecoration(
            color: isActive ? Colors.white.withValues(alpha: 0.22) : Colors.white.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: isActive ? LiquidGlassColors.borderSpecular : LiquidGlassColors.borderSubtle,
              width: isActive ? 1.1 : 0.8,
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Compact Key & Bonus 3-Episode Status Pill for App Headers.
class KeyVaultStatusPill extends StatelessWidget {
  const KeyVaultStatusPill({
    super.key,
    required this.keys,
    required this.bonusEpisodes,
    required this.onTap,
  });

  final int keys;
  final int bonusEpisodes;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return LiquidGlassPill(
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
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: LiquidGlassColors.emeraldBonus.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(99),
                border: Border.all(color: LiquidGlassColors.emeraldBonus.withValues(alpha: 0.6)),
              ),
              child: Text(
                '+$bonusEpisodes Bonus',
                style: const TextStyle(
                  color: LiquidGlassColors.emeraldBonus,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Anime Poster Card for horizontal carousels & search grids.
class AnimePosterCard extends StatelessWidget {
  const AnimePosterCard({
    super.key,
    required this.anime,
    required this.onTap,
    this.width = 132,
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
                    // Subtle bottom gradient
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.transparent, Colors.transparent, Color(0xCC06080E)],
                        ),
                      ),
                    ),
                    // Score badge
                    if (anime.score.isNotEmpty && anime.score != '-')
                      Positioned(
                        top: 7,
                        left: 7,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.65),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.star_rounded, size: 12, color: LiquidGlassColors.amberKey),
                              const SizedBox(width: 2),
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
                    // Type / Ep pill bottom
                    Positioned(
                      bottom: 7,
                      left: 7,
                      right: 7,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: LiquidGlassColors.cyanPrism.withValues(alpha: 0.22),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              anime.type,
                              style: const TextStyle(
                                color: LiquidGlassColors.cyanPrism,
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
                                fontSize: 10,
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
  const LiquidGlassNavItem({required this.label, required this.icon});

  final String label;
  final IconData icon;
}

/// Floating Liquid Glass Bottom Navbar with Smooth Interactive Sliding Glass Lens Effect!
/// Drag horizontally across the dock to glide the refractive glass lens between tabs with haptic ticks.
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
          filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
          child: Container(
            height: 66,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
            decoration: BoxDecoration(
              color: LiquidGlassColors.glassDock,
              borderRadius: BorderRadius.circular(34),
              border: Border.all(color: LiquidGlassColors.borderSpecular, width: 1.15),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.55),
                  blurRadius: 28,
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
                    duration: _isDragging ? const Duration(milliseconds: 35) : const Duration(milliseconds: 240),
                    curve: Curves.easeOutCubic,
                    builder: (context, animIndex, _) {
                      return Stack(
                        children: [
                          // Sliding Refractive Glass Lens Pill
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
                                    center: Alignment(0, -0.5),
                                    radius: 1.15,
                                    colors: [
                                      Color(0x52FFFFFF),
                                      Color(0x2870D6FF),
                                      Color(0x16FFFFFF),
                                    ],
                                  ),
                                  borderRadius: BorderRadius.circular(28),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.62),
                                    width: 1.2,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          // Tab Buttons with Proximity Lens Magnification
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
                                        Icon(
                                          item.icon,
                                          size: 21,
                                          color: active
                                              ? LiquidGlassColors.pureWhite
                                              : LiquidGlassColors.softSilver.withValues(alpha: 0.78),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          item.label,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: active ? FontWeight.w800 : FontWeight.w500,
                                            color: active
                                                ? LiquidGlassColors.pureWhite
                                                : LiquidGlassColors.softSilver.withValues(alpha: 0.78),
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
    );
  }
}
