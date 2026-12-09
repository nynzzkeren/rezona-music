import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class NativeIslandEpisodeItem {
  const NativeIslandEpisodeItem({
    required this.episode,
    required this.streamUrl,
    required this.offlinePath,
  });

  final String episode;
  final String streamUrl;
  final String offlinePath;

  Map<String, dynamic> toJson() => {
        'episode': episode,
        'streamUrl': streamUrl,
        'offlinePath': offlinePath,
      };
}

/// Bridges Flutter playback state to Native Android Kotlin (`MainActivity` + `DynamicIslandOverlayService`).
class SystemPipIslandService extends ChangeNotifier {
  static const MethodChannel _channel = MethodChannel('com.aetherani/system_pip_island');

  bool _hasOverlayPermission = false;
  bool _isInSystemPip = false;

  bool get hasOverlayPermission => _hasOverlayPermission;
  bool get isInSystemPip => _isInSystemPip;

  void Function(String episodeNumber, int positionMs, bool isPlaying, bool wasClosed)?
      onOverlayReturnedToApp;

  Future<void> init() async {
    if (kIsWeb || !Platform.isAndroid) return;
    _channel.setMethodCallHandler(_handleNativeCall);
    await refreshOverlayPermission();
  }

  Future<dynamic> _handleNativeCall(MethodCall call) async {
    if (call.method == 'onPipModeChanged') {
      final inPip = (call.arguments as bool?) ?? false;
      if (_isInSystemPip != inPip) {
        _isInSystemPip = inPip;
        notifyListeners();
      }
    } else if (call.method == 'onOverlayReturned') {
      final map = call.arguments as Map<dynamic, dynamic>?;
      if (map != null) {
        final ep = (map['episode'] ?? '').toString();
        final posMs = (map['positionMs'] as num?)?.toInt() ?? 0;
        final playing = (map['isPlaying'] as bool?) ?? true;
        final closed = (map['closed'] as bool?) ?? false;
        onOverlayReturnedToApp?.call(ep, posMs, playing, closed);
      }
    } else if (call.method == 'onOverlayPermissionUpdated') {
      await refreshOverlayPermission();
    }
  }

  Future<bool> refreshOverlayPermission() async {
    if (kIsWeb || !Platform.isAndroid) return false;
    try {
      final granted = await _channel.invokeMethod<bool>('hasOverlayPermission') ?? false;
      if (_hasOverlayPermission != granted) {
        _hasOverlayPermission = granted;
        notifyListeners();
      }
      return granted;
    } catch (_) {
      return false;
    }
  }

  Future<void> requestOverlayPermission() async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('requestOverlayPermission');
    } catch (_) {}
  }

  Future<void> updateActiveStreamForExit({
    required bool hasActiveVideo,
    String title = '',
    String studio = '',
    String coverUrl = '',
    String episode = '',
    String streamUrl = '',
    String offlineFilePath = '',
    int positionMs = 0,
    bool isPlaying = false,
    List<NativeIslandEpisodeItem> playlist = const [],
  }) async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('updatePlaybackState', {
        'hasActiveVideo': hasActiveVideo,
        'title': title,
        'studio': studio,
        'coverUrl': coverUrl,
        'episode': episode,
        'streamUrl': streamUrl,
        'offlineFilePath': offlineFilePath,
        'positionMs': positionMs,
        'isPlaying': isPlaying,
        'playlistJson': jsonEncode(playlist.map((e) => e.toJson()).toList()),
      });
    } catch (_) {}
  }

  Future<void> clearActiveStream() async {
    await updateActiveStreamForExit(hasActiveVideo: false);
  }
}
