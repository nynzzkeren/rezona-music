import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum UnlockEpisodeStatus {
  alreadyUnlocked,
  unlockedWithBonus,
  unlockedWithKeyPlusBonus,
  insufficientKeys,
}

class UnlockEpisodeOutcome {
  const UnlockEpisodeOutcome({
    required this.status,
    required this.remainingKeys,
    required this.remainingBonusForSeries,
  });

  final UnlockEpisodeStatus status;
  final int remainingKeys;
  final int remainingBonusForSeries;

  bool get canWatch => status != UnlockEpisodeStatus.insufficientKeys;
}

/// Manages the Anime Key & Per-Series Bonus Episode Economy:
/// - Watch 1 Ad  -> +5 Keys
/// - Watch 2 Ads -> +7 Keys (Combo)
/// - Spending 1 Key on an anime unlocks that episode AND grants **+3 Bonus Free Episodes
///   exclusively for THAT same anime (`seriesId`)** — other anime do NOT share that bonus!
class KeyVaultRepository extends ChangeNotifier {
  static const String _kKeysCount = 'vault_keys_count_v1';
  static const String _kBonusBySeries = 'vault_bonus_by_series_v2';
  static const String _kUnlockedEpisodes = 'vault_unlocked_episodes_v1';
  static const String _kAdsWatchedTotal = 'vault_ads_watched_total_v1';

  static const int rewardOneAdKeys = 5;
  static const int rewardTwoAdsKeys = 7;
  static const int bonusEpisodesPerKey = 3;

  int _keys = 0;
  int _adsWatchedTotal = 0;
  Map<int, int> _bonusBySeries = <int, int>{};
  Set<String> _unlockedEpisodes = <String>{};
  bool _initialized = false;

  int get keys => _keys;
  int get adsWatchedTotal => _adsWatchedTotal;
  int get unlockedCount => _unlockedEpisodes.length;
  bool get isInitialized => _initialized;

  /// Total active bonus episodes summed across individual anime series (for global badge overview).
  int get totalBonusEpisodes =>
      _bonusBySeries.values.fold<int>(0, (sum, count) => sum + (count > 0 ? count : 0));

  /// Number of distinct anime series that currently hold active bonus episodes.
  int get activeBonusSeriesCount =>
      _bonusBySeries.values.where((count) => count > 0).length;

  /// Returns how many free bonus episodes remain specifically for [seriesId].
  int bonusForSeries(int seriesId) => _bonusBySeries[seriesId] ?? 0;

  Future<void> init() async {
    if (_initialized) return;
    final prefs = await SharedPreferences.getInstance();
    _keys = prefs.getInt(_kKeysCount) ?? 0;
    _adsWatchedTotal = prefs.getInt(_kAdsWatchedTotal) ?? 0;
    _unlockedEpisodes = (prefs.getStringList(_kUnlockedEpisodes) ?? const []).toSet();

    final rawBonusMap = prefs.getString(_kBonusBySeries);
    if (rawBonusMap != null && rawBonusMap.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawBonusMap) as Map<String, dynamic>;
        final parsed = <int, int>{};
        decoded.forEach((k, v) {
          final id = int.tryParse(k);
          final count = (v as num?)?.toInt() ?? 0;
          if (id != null && count > 0) {
            parsed[id] = count;
          }
        });
        _bonusBySeries = parsed;
      } catch (_) {
        _bonusBySeries = <int, int>{};
      }
    }

    _initialized = true;
    notifyListeners();
  }

  /// One-time starter keys for the Tester account.
  Future<void> grantTesterKeys({int amount = 20}) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('vault_tester_granted_v1') ?? false) return;
    _keys += amount;
    await prefs.setBool('vault_tester_granted_v1', true);
    await _persist();
    notifyListeners();
  }

  bool isEpisodeUnlocked(int seriesId, String episodeNumber) {
    return _unlockedEpisodes.contains('$seriesId:$episodeNumber');
  }

  /// Claim reward for watching 1 Ad -> +5 Keys.
  Future<int> claimSingleAdReward() async {
    _keys += rewardOneAdKeys;
    _adsWatchedTotal += 1;
    await _persist();
    notifyListeners();
    return rewardOneAdKeys;
  }

  /// Claim reward for watching 2 Ads (Combo) -> +7 Keys.
  Future<int> claimDoubleAdReward() async {
    _keys += rewardTwoAdsKeys;
    _adsWatchedTotal += 2;
    await _persist();
    notifyListeners();
    return rewardTwoAdsKeys;
  }

  /// Unlocks an episode following the per-anime bonus rule:
  /// 1. Already unlocked -> free.
  /// 2. Bonus episodes for THIS [seriesId] > 0 -> consumes 1 Bonus Episode for [seriesId] (0 Key spent).
  /// 3. Keys >= 1 -> consumes 1 Key and awards +3 Bonus Episodes ONLY for [seriesId]!
  /// 4. Otherwise -> insufficientKeys.
  Future<UnlockEpisodeOutcome> unlockEpisode(int seriesId, String episodeNumber) async {
    final epKey = '$seriesId:$episodeNumber';
    final currentSeriesBonus = bonusForSeries(seriesId);

    if (_unlockedEpisodes.contains(epKey)) {
      return UnlockEpisodeOutcome(
        status: UnlockEpisodeStatus.alreadyUnlocked,
        remainingKeys: _keys,
        remainingBonusForSeries: currentSeriesBonus,
      );
    }

    if (currentSeriesBonus > 0) {
      final nextBonus = currentSeriesBonus - 1;
      if (nextBonus <= 0) {
        _bonusBySeries.remove(seriesId);
      } else {
        _bonusBySeries[seriesId] = nextBonus;
      }
      _unlockedEpisodes.add(epKey);
      await _persist();
      notifyListeners();
      return UnlockEpisodeOutcome(
        status: UnlockEpisodeStatus.unlockedWithBonus,
        remainingKeys: _keys,
        remainingBonusForSeries: nextBonus,
      );
    }

    if (_keys >= 1) {
      _keys -= 1;
      final nextBonus = currentSeriesBonus + bonusEpisodesPerKey;
      _bonusBySeries[seriesId] = nextBonus;
      _unlockedEpisodes.add(epKey);
      await _persist();
      notifyListeners();
      return UnlockEpisodeOutcome(
        status: UnlockEpisodeStatus.unlockedWithKeyPlusBonus,
        remainingKeys: _keys,
        remainingBonusForSeries: nextBonus,
      );
    }

    return UnlockEpisodeOutcome(
      status: UnlockEpisodeStatus.insufficientKeys,
      remainingKeys: _keys,
      remainingBonusForSeries: 0,
    );
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kKeysCount, _keys);
    await prefs.setInt(_kAdsWatchedTotal, _adsWatchedTotal);
    await prefs.setStringList(_kUnlockedEpisodes, _unlockedEpisodes.toList());
    final stringKeyed = <String, int>{
      for (final entry in _bonusBySeries.entries)
        if (entry.value > 0) entry.key.toString(): entry.value,
    };
    await prefs.setString(_kBonusBySeries, jsonEncode(stringKeyed));
  }
}
