import 'dart:convert';

import 'package:flutter/foundation.dart';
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

/// Manages user authentication (Email + Password & Google Sign-In) with persistent local session.
class AuthRepository extends ChangeNotifier {
  static const String _kCurrentUserKey = 'aether_current_user_v1';
  static const String _kRegisteredEmailsKey = 'aether_registered_accounts_v1';

  AetherUser? _user;
  bool _initialized = false;

  AetherUser? get user => _user;
  bool get isSignedIn => _user != null;
  bool get isInitialized => _initialized;

  Future<void> init() async {
    if (_initialized) return;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kCurrentUserKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        _user = AetherUser.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      } catch (_) {}
    }
    _initialized = true;
    notifyListeners();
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

  /// Sign in with Google account (picks/confirms Google email & profile name).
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
    final cur = _user;
    if (cur == null || nextName.trim().isEmpty) return;
    await _setActiveUser(
      AetherUser(
        uid: cur.uid,
        email: cur.email,
        displayName: nextName.trim(),
        provider: cur.provider,
        joinedAtMs: cur.joinedAtMs,
      ),
    );
  }

  Future<void> signOut() async {
    _user = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kCurrentUserKey);
    notifyListeners();
  }

  Future<void> _setActiveUser(AetherUser nextUser) async {
    _user = nextUser;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kCurrentUserKey, jsonEncode(nextUser.toJson()));
    notifyListeners();
  }
}
