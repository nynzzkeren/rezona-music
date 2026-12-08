import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../../data/services/active_playback_manager.dart';
import '../theme/liquid_glass_theme.dart';

/// In-App Draggable 16:9 Floating Mini-Video Window when user returns to Home/Explore inside the APK.
/// (Outside-APK Dynamic Island + Floating Video is handled natively by Android's `DynamicIslandOverlayService`!)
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
    final safeTop = MediaQuery.paddingOf(context).top + 16;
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
                    color: Colors.white.withValues(alpha: 0.42),
                    width: 1.25,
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
                              Center(
                                child: GestureDetector(
                                  onTap: pm.togglePlayPause,
                                  child: Container(
                                    width: 38,
                                    height: 38,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: Colors.black.withValues(alpha: 0.58),
                                      border: Border.all(color: Colors.white.withValues(alpha: 0.6)),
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
