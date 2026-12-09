import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AetherUser {
  const AetherUser({
    required this.uid,
    required this.email,
    required this.displayName,
    required this.provider, // 'email' | 'google'
    required this.joinedAtMs,
  });

  final String uid;
  final String email;
  final String displayName;
  final String provider;
  final int joinedAtMs;

  String get initials {
    final parts = displayName.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return 'R';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  factory AetherUser.fromJson(Map<String, dynamic> json) {
    return AetherUser(
      uid: (json['uid'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      displayName: (json['displayName'] ?? 'Anime Watcher').toString(),
      provider: (json['provider'] ?? 'email').toString(),
      joinedAtMs: (json['joinedAtMs'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'uid': uid,
        'email': email,
        'displayName': displayName,
        'provider': provider,
        'joinedAtMs': joinedAtMs,
      };
}

/// Manages user authentication (Email + Google) AND Gallery Avatar + Animated GIF Banner
/// with automatic dominant color extraction so the GIF banner blends seamlessly into the UI!
class AuthRepository extends ChangeNotifier {
  static const String _kCurrentUserKey = 'aether_current_user_v1';
  static const String _kRegisteredEmailsKey = 'aether_registered_accounts_v1';
  static const String _kGuestNameKey = 'aether_guest_display_name_v1';
  static const String _kGatePassedKey = 'aether_entry_gate_passed_v1';
  static const String _kAvatarPathKey = 'aether_profile_avatar_path_v1';
  static const String _kBannerPathKey = 'aether_profile_banner_path_v1';
  static const String _kBannerColor1Key = 'aether_profile_banner_c1_v1';
  static const String _kBannerColor2Key = 'aether_profile_banner_c2_v1';

  static const MethodChannel _nativeChannel =
      MethodChannel('com.aetherani/system_pip_island');

  AetherUser? _user;
  String _guestName = 'Nakama';
  String? _avatarPath;
  String? _bannerPath;
  Color _bannerPrimaryColor = const Color(0xFF1D4ED8);
  Color _bannerSecondaryColor = const Color(0xFF4C1D95);
  bool _initialized = false;
  bool _gatePassed = false;

  bool get gatePassed => _gatePassed;
  bool get isTester => _user?.provider == 'tester';
  AetherUser? get user => _user;
  bool get isSignedIn => _user != null;
  bool get isInitialized => _initialized;

  String get effectiveDisplayName => _user?.displayName ?? _guestName;
  String get effectiveInitials {
    if (_user != null) return _user!.initials;
    return _guestName.isNotEmpty ? _guestName[0].toUpperCase() : 'N';
  }

  String? get avatarPath =>
      (_avatarPath != null && File(_avatarPath!).existsSync()) ? _avatarPath : null;
  String? get bannerPath =>
      (_bannerPath != null && File(_bannerPath!).existsSync()) ? _bannerPath : null;

  bool get hasCustomBanner => bannerPath != null;
  bool get isBannerGif => (bannerPath ?? '').toLowerCase().endsWith('.gif');
  Color get bannerPrimaryColor => _bannerPrimaryColor;
  Color get bannerSecondaryColor => _bannerSecondaryColor;

  /// Calculates user Level & EXP from watched episodes + unlocked episodes.
  ({int level, int currentExp, int maxExp}) computeLevelStats({
    required int watchedCount,
    required int unlockedCount,
  }) {
    final totalExp = (watchedCount * 145) + (unlockedCount * 90) + 120;
    final level = (totalExp ~/ 500) + 1;
    final currentExp = totalExp % 500;
    return (level: level, currentExp: currentExp, maxExp: 500);
  }

  Future<void> init() async {
    if (_initialized) return;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kCurrentUserKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        _user = AetherUser.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      } catch (_) {}
    }
    _guestName = prefs.getString(_kGuestNameKey) ?? 'Nakama';
    _gatePassed = prefs.getBool(_kGatePassedKey) ?? (_user != null);

    final savedAvatar = prefs.getString(_kAvatarPathKey);
    if (savedAvatar != null && File(savedAvatar).existsSync()) {
      _avatarPath = savedAvatar;
    }

    final savedBanner = prefs.getString(_kBannerPathKey);
    if (savedBanner != null && File(savedBanner).existsSync()) {
      _bannerPath = savedBanner;
    }

    final c1 = prefs.getInt(_kBannerColor1Key);
    final c2 = prefs.getInt(_kBannerColor2Key);
    if (c1 != null) _bannerPrimaryColor = Color(c1);
    if (c2 != null) _bannerSecondaryColor = Color(c2);

    _initialized = true;
    notifyListeners();
  }

  /// Picks a custom Profile Avatar from Gallery via Native Android SAF (supports JPG, PNG, WebP, and animated GIF!).
  Future<bool> pickAvatarFromGallery() async {
    try {
      final savedPath = await _nativeChannel.invokeMethod<String>(
        'pickGalleryMedia',
        {'prefix': 'avatar'},
      );
      if (savedPath == null || savedPath.isEmpty || !File(savedPath).existsSync()) {
        return false;
      }

      _avatarPath = savedPath;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kAvatarPathKey, savedPath);
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Picks a custom Profile Banner from Gallery (supports animated GIF + extracts dominant UI colors!).
  Future<bool> pickBannerFromGallery() async {
    try {
      final savedPath = await _nativeChannel.invokeMethod<String>(
        'pickGalleryMedia',
        {'prefix': 'banner'},
      );
      if (savedPath == null || savedPath.isEmpty || !File(savedPath).existsSync()) {
        return false;
      }

      final bytes = await File(savedPath).readAsBytes();
      final palette = await _extractDominantColors(bytes);

      _bannerPath = savedPath;
      _bannerPrimaryColor = palette.primary;
      _bannerSecondaryColor = palette.secondary;

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kBannerPathKey, savedPath);
      // ignore: deprecated_member_use
      await prefs.setInt(_kBannerColor1Key, _bannerPrimaryColor.value);
      // ignore: deprecated_member_use
      await prefs.setInt(_kBannerColor2Key, _bannerSecondaryColor.value);
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> clearBanner() async {
    _bannerPath = null;
    _bannerPrimaryColor = const Color(0xFF1D4ED8);
    _bannerSecondaryColor = const Color(0xFF4C1D95);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kBannerPathKey);
    notifyListeners();
  }

  Future<({Color primary, Color secondary})> _extractDominantColors(Uint8List bytes) async {
    try {
      final codec = await ui.instantiateImageCodec(bytes, targetWidth: 24, targetHeight: 24);
      final frame = await codec.getNextFrame();
      final rgba = await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (rgba == null) {
        return (primary: const Color(0xFF1D4ED8), secondary: const Color(0xFF4C1D95));
      }

      int rTop = 0, gTop = 0, bTop = 0, countTop = 0;
      int rBot = 0, gBot = 0, bBot = 0, countBot = 0;
      final totalPixels = rgba.lengthInBytes ~/ 4;
      final half = totalPixels ~/ 2;

      for (int i = 0; i < totalPixels; i++) {
        final offset = i * 4;
        final r = rgba.getUint8(offset);
        final g = rgba.getUint8(offset + 1);
        final b = rgba.getUint8(offset + 2);
        final a = rgba.getUint8(offset + 3);
        if (a < 40) continue;

        final lum = (r + g + b) ~/ 3;
        final weight = (lum > 18 && lum < 242) ? 2 : 1;
        if (i < half) {
          rTop += r * weight;
          gTop += g * weight;
          bTop += b * weight;
          countTop += weight;
        } else {
          rBot += r * weight;
          gBot += g * weight;
          bBot += b * weight;
          countBot += weight;
        }
      }

      Color boostColor(int rSum, int gSum, int bSum, int cnt, Color fallback) {
        if (cnt <= 0) return fallback;
        final raw = Color.fromARGB(
          255,
          (rSum ~/ cnt).clamp(0, 255),
          (gSum ~/ cnt).clamp(0, 255),
          (bSum ~/ cnt).clamp(0, 255),
        );
        final hsl = HSLColor.fromColor(raw);
        return hsl
            .withSaturation((hsl.saturation * 1.35).clamp(0.32, 0.88))
            .withLightness(hsl.lightness.clamp(0.24, 0.54))
            .toColor();
      }

      return (
        primary: boostColor(rBot, gBot, bBot, countBot, const Color(0xFF1D4ED8)),
        secondary: boostColor(rTop, gTop, bTop, countTop, const Color(0xFF4C1D95)),
      );
    } catch (_) {
      return (primary: const Color(0xFF1D4ED8), secondary: const Color(0xFF4C1D95));
    }
  }

  /// Sign in or register using Email & Password.
  Future<String?> signInWithEmail({
    required String email,
    required String password,
    String? displayName,
    required bool isRegister,
  }) async {
    final cleanEmail = email.trim().toLowerCase();
    if (!cleanEmail.contains('@') || !cleanEmail.contains('.')) {
      return 'Format email tidak valid.';
    }
    if (password.length < 6) {
      return 'Password minimal 6 karakter.';
    }

    final prefs = await SharedPreferences.getInstance();
    final rawAccounts = prefs.getString(_kRegisteredEmailsKey);
    final accounts = rawAccounts != null
        ? Map<String, dynamic>.from(jsonDecode(rawAccounts) as Map)
        : <String, dynamic>{};

    if (isRegister) {
      if (accounts.containsKey(cleanEmail)) {
        return 'Email sudah terdaftar. Silakan masuk (Login).';
      }
      final name = (displayName?.trim().isNotEmpty ?? false)
          ? displayName!.trim()
          : cleanEmail.split('@').first;
      accounts[cleanEmail] = {
        'password': password,
        'displayName': name,
        'joinedAtMs': DateTime.now().millisecondsSinceEpoch,
      };
      await prefs.setString(_kRegisteredEmailsKey, jsonEncode(accounts));
      await _setActiveUser(
        AetherUser(
          uid: 'em_${cleanEmail.hashCode.abs()}',
          email: cleanEmail,
          displayName: name,
          provider: 'email',
          joinedAtMs: DateTime.now().millisecondsSinceEpoch,
        ),
      );
      return null;
    } else {
      final existing = accounts[cleanEmail] as Map<String, dynamic>?;
      if (existing != null && existing['password'] != password) {
        return 'Password salah untuk email ini.';
      }
      final name = existing?['displayName']?.toString() ?? cleanEmail.split('@').first;
      await _setActiveUser(
        AetherUser(
          uid: 'em_${cleanEmail.hashCode.abs()}',
          email: cleanEmail,
          displayName: name,
          provider: 'email',
          joinedAtMs: (existing?['joinedAtMs'] as num?)?.toInt() ??
              DateTime.now().millisecondsSinceEpoch,
        ),
      );
      return null;
    }
  }

  Future<void> signInWithGoogle({
    required String googleEmail,
    required String googleName,
  }) async {
    final cleanEmail = googleEmail.trim().toLowerCase();
    final cleanName = googleName.trim().isNotEmpty ? googleName.trim() : cleanEmail.split('@').first;
    await _setActiveUser(
      AetherUser(
        uid: 'gg_${cleanEmail.hashCode.abs()}',
        email: cleanEmail,
        displayName: cleanName,
        provider: 'google',
        joinedAtMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }

  Future<void> updateDisplayName(String nextName) async {
    final trimmed = nextName.trim();
    if (trimmed.isEmpty) return;
    final cur = _user;
    if (cur == null) {
      _guestName = trimmed;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kGuestNameKey, trimmed);
      notifyListeners();
      return;
    }
    await _setActiveUser(
      AetherUser(
        uid: cur.uid,
        email: cur.email,
        displayName: trimmed,
        provider: cur.provider,
        joinedAtMs: cur.joinedAtMs,
      ),
    );
  }

  /// Enter the app as a Guest (no account, local data only).
  Future<void> continueAsGuest() async {
    _gatePassed = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kGatePassedKey, true);
    notifyListeners();
  }

  /// Enter the app with a local Tester account (for demo/testing).
  Future<void> continueAsTester() async {
    await _setActiveUser(
      AetherUser(
        uid: 'tester_local',
        email: 'tester@aetherani.app',
        displayName: 'Tester',
        provider: 'tester',
        joinedAtMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }

  Future<void> signOut() async {
    _user = null;
    _gatePassed = false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kCurrentUserKey);
    await prefs.setBool(_kGatePassedKey, false);
    notifyListeners();
  }

  Future<void> _setActiveUser(AetherUser nextUser) async {
    _user = nextUser;
    _gatePassed = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kGatePassedKey, true);
    await prefs.setString(_kCurrentUserKey, jsonEncode(nextUser.toJson()));
    notifyListeners();
  }
}
