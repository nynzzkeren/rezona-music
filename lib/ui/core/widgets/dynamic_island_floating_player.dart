import 'dart:ui';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../../data/services/active_playback_manager.dart';
import '../theme/liquid_glass_theme.dart';

/// Top-center Dynamic Island capsule shown whenever a video is playing in the background.
/// Tapping the capsule toggles the Draggable Floating Video Window!
class DynamicIslandVideoCapsule extends StatelessWidget {
  const DynamicIslandVideoCapsule({
    super.key,
    required this.playbackManager,
  });

  final ActivePlaybackManager playbackManager;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: playbackManager,
      builder: (context, _) {
        if (!playbackManager.hasActiveVideo || playbackManager.isFullWatchOpen) {
          return const SizedBox.shrink();
        }

        final series = playbackManager.series!;
        final ep = playbackManager.currentEpisode!;
        final playing = playbackManager.isPlaying;
        final floatingOpen = playbackManager.isFloatingWindowVisible;

        return SafeArea(
          bottom: false,
          child: Align(
            alignment: Alignment.topCenter,
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: GestureDetector(
                onTap: playbackManager.toggleFloatingWindowFromIsland,
                onLongPress: playbackManager.expandToFullWatch,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 260),
                      curve: Curves.easeOutCubic,
                      height: 42,
                      constraints: const BoxConstraints(maxWidth: 276, minWidth: 210),
                      padding: const EdgeInsets.fromLTRB(6, 5, 8, 5),
                      decoration: BoxDecoration(
                        color: const Color(0xE6080A10),
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(
                          color: floatingOpen
                              ? LiquidGlassColors.cyanPrism.withValues(alpha: 0.7)
                              : Colors.white.withValues(alpha: 0.22),
                          width: 1,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.55),
                            blurRadius: 18,
                            offset: const Offset(0, 6),
                          ),
                          if (playing)
                            BoxShadow(
                              color: LiquidGlassColors.cyanPrism.withValues(alpha: 0.16),
                              blurRadius: 14,
                              spreadRadius: 1,
                            ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Cover Thumbnail + Live dot
                          Stack(
                            children: [
                              ClipOval(
                                child: CachedNetworkImage(
                                  imageUrl: series.cover,
                                  width: 30,
                                  height: 30,
                                  fit: BoxFit.cover,
                                  errorWidget: (_, __, ___) => Container(
                                    width: 30,
                                    height: 30,
                                    color: LiquidGlassColors.slateSurface,
                                    child: const Icon(Icons.play_arrow_rounded, size: 16, color: Colors.white),
                                  ),
                                ),
                              ),
                              Positioned(
                                right: 0,
                                bottom: 0,
                                child: Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: playing
                                        ? LiquidGlassColors.emeraldBonus
                                        : LiquidGlassColors.amberKey,
                                    border: Border.all(color: Colors.black, width: 1.2),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(width: 9),

                          // Title + Episode + Hint
                          Flexible(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  series.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: LiquidGlassColors.pureWhite,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    height: 1.1,
                                  ),
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  'Ep ${ep.episode} · ${floatingOpen ? "Layar melayang aktif" : "Tap buka video"}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: floatingOpen
                                        ? LiquidGlassColors.cyanPrism
                                        : LiquidGlassColors.softSilver,
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),

                          // Quick Play/Pause
                          GestureDetector(
                            onTap: playbackManager.togglePlayPause,
                            child: Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.white.withValues(alpha: 0.12),
                              ),
                              child: Icon(
                                playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                color: Colors.white,
                                size: 17,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),

                          // Floating Window Status Indicator
                          Icon(
                            floatingOpen
                                ? Icons.picture_in_picture_alt_rounded
                                : Icons.open_in_new_rounded,
                            color: floatingOpen
                                ? LiquidGlassColors.cyanPrism
                                : LiquidGlassColors.softSilver,
                            size: 16,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Draggable 16:9 Floating Mini-Video Window that keeps playing when returning to Home
/// or when toggled from the Dynamic Island!
class DraggableFloatingVideoWindow extends StatefulWidget {
  const DraggableFloatingVideoWindow({
    super.key,
    required this.playbackManager,
  });

  final ActivePlaybackManager playbackManager;

  @override
  State<DraggableFloatingVideoWindow> createState() => _DraggableFloatingVideoWindowState();
}

class _DraggableFloatingVideoWindowState extends State<DraggableFloatingVideoWindow> {
  static const double _windowWidth = 232;
  static const double _windowHeight = 132;

  Offset? _position;
  bool _showOverlayControls = true;

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final safeTop = MediaQuery.paddingOf(context).top + 56;
    final safeBottom = MediaQuery.paddingOf(context).bottom + 94;

    final maxX = (screen.width - _windowWidth - 10).clamp(10.0, screen.width);
    final maxY = (screen.height - _windowHeight - safeBottom).clamp(safeTop, screen.height);

    final pos = _position ?? Offset(maxX, maxY);
    final clampedX = pos.dx.clamp(10.0, maxX);
    final clampedY = pos.dy.clamp(safeTop, maxY);

    return ListenableBuilder(
      listenable: widget.playbackManager,
      builder: (context, _) {
        final pm = widget.playbackManager;
        if (!pm.hasActiveVideo || pm.isFullWatchOpen || !pm.isFloatingWindowVisible) {
          return const SizedBox.shrink();
        }

        final ctrl = pm.controller;
        final initialized = ctrl != null && ctrl.value.isInitialized;
        final durMs = initialized ? ctrl.value.duration.inMilliseconds : 0;
        final posMs = initialized ? ctrl.value.position.inMilliseconds : 0;
        final progress = durMs > 0 ? (posMs / durMs).clamp(0.0, 1.0) : 0.0;

        return Positioned(
          left: clampedX,
          top: clampedY,
          child: GestureDetector(
            onPanUpdate: (details) {
              setState(() {
                final current = _position ?? Offset(clampedX, clampedY);
                _position = Offset(
                  (current.dx + details.delta.dx).clamp(10.0, maxX),
                  (current.dy + details.delta.dy).clamp(safeTop, maxY),
                );
              });
            },
            onTap: () => setState(() => _showOverlayControls = !_showOverlayControls),
            onDoubleTap: pm.expandToFullWatch,
            child: Material(
              color: Colors.transparent,
              child: Container(
                width: _windowWidth,
                height: _windowHeight,
                decoration: BoxDecoration(
                  color: Colors.black,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.28),
                    width: 1.1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.72),
                      blurRadius: 24,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(17),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      // Live Video Frame
                      if (initialized)
                        FittedBox(
                          fit: BoxFit.cover,
                          child: SizedBox(
                            width: ctrl.value.size.width,
                            height: ctrl.value.size.height,
                            child: VideoPlayer(ctrl),
                          ),
                        )
                      else
                        const Center(
                          child: SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: LiquidGlassColors.cyanPrism,
                            ),
                          ),
                        ),

                      // Minimal Interactive Overlay Controls
                      if (_showOverlayControls)
                        Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.black.withValues(alpha: 0.65),
                                Colors.black.withValues(alpha: 0.15),
                                Colors.black.withValues(alpha: 0.68),
                              ],
                            ),
                          ),
                          child: Stack(
                            children: [
                              // Top Row: Ep pill + Expand + Close
                              Positioned(
                                top: 6,
                                left: 8,
                                right: 6,
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: Colors.black.withValues(alpha: 0.55),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        'Ep ${pm.currentEpisode?.episode ?? ""}',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 10,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                    const Spacer(),
                                    _MiniIconBtn(
                                      icon: Icons.open_in_full_rounded,
                                      onTap: pm.expandToFullWatch,
                                    ),
                                    const SizedBox(width: 4),
                                    _MiniIconBtn(
                                      icon: Icons.close_rounded,
                                      onTap: pm.stopAndClose,
                                    ),
                                  ],
                                ),
                              ),

                              // Center Play/Pause
                              Center(
                                child: GestureDetector(
                                  onTap: pm.togglePlayPause,
                                  child: Container(
                                    width: 38,
                                    height: 38,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: Colors.black.withValues(alpha: 0.58),
                                      border: Border.all(color: Colors.white.withValues(alpha: 0.55)),
                                    ),
                                    child: Icon(
                                      pm.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                      color: Colors.white,
                                      size: 22,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                      // Live Progress Bar at bottom edge
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 3,
                          backgroundColor: Colors.white24,
                          valueColor: const AlwaysStoppedAnimation<Color>(LiquidGlassColors.cyanPrism),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _MiniIconBtn extends StatelessWidget {
  const _MiniIconBtn({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 26,
        height: 26,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.black.withValues(alpha: 0.58),
        ),
        child: Icon(icon, color: Colors.white, size: 15),
      ),
    );
  }
}
