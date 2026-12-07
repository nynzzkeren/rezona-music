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
    required this.remainingBonusEpisodes,
  });

  final UnlockEpisodeStatus status;
  final int remainingKeys;
  final int remainingBonusEpisodes;

  bool get canWatch => status != UnlockEpisodeStatus.insufficientKeys;
}

/// Manages the unique Anime Key & Bonus Episode Economy:
/// - Watch 1 Ad  -> +5 Keys
/// - Watch 2 Ads -> +7 Keys (Combo)
/// - Spending 1 Key to unlock an episode automatically grants **+3 Bonus Free Episodes**!
class KeyVaultRepository extends ChangeNotifier {
  static const String _kKeysCount = 'vault_keys_count_v1';
  static const String _kBonusEpisodes = 'vault_bonus_episodes_v1';
  static const String _kUnlockedEpisodes = 'vault_unlocked_episodes_v1';
  static const String _kAdsWatchedTotal = 'vault_ads_watched_total_v1';

  static const int rewardOneAdKeys = 5;
  static const int rewardTwoAdsKeys = 7;
  static const int bonusEpisodesPerKey = 3;

  int _keys = 0;
  int _bonusEpisodes = 0;
  int _adsWatchedTotal = 0;
  Set<String> _unlockedEpisodes = <String>{};
  bool _initialized = false;

  int get keys => _keys;
  int get bonusEpisodes => _bonusEpisodes;
  int get adsWatchedTotal => _adsWatchedTotal;
  int get unlockedCount => _unlockedEpisodes.length;
  bool get isInitialized => _initialized;

  Future<void> init() async {
    if (_initialized) return;
    final prefs = await SharedPreferences.getInstance();
    _keys = prefs.getInt(_kKeysCount) ?? 0;
    _bonusEpisodes = prefs.getInt(_kBonusEpisodes) ?? 0;
    _adsWatchedTotal = prefs.getInt(_kAdsWatchedTotal) ?? 0;
    _unlockedEpisodes = (prefs.getStringList(_kUnlockedEpisodes) ?? const []).toSet();
    _initialized = true;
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

  /// Unlocks an episode following the exact rule:
  /// 1. Already unlocked -> free.
  /// 2. Bonus episodes > 0 -> consumes 1 Bonus Episode (0 Key spent).
  /// 3. Keys >= 1 -> consumes 1 Key and awards +3 Bonus Episodes for the next 3 episodes!
  /// 4. Otherwise -> insufficientKeys (prompts Key Vault to watch 1 or 2 ads).
  Future<UnlockEpisodeOutcome> unlockEpisode(int seriesId, String episodeNumber) async {
    final epKey = '$seriesId:$episodeNumber';
    if (_unlockedEpisodes.contains(epKey)) {
      return UnlockEpisodeOutcome(
        status: UnlockEpisodeStatus.alreadyUnlocked,
        remainingKeys: _keys,
        remainingBonusEpisodes: _bonusEpisodes,
      );
    }

    if (_bonusEpisodes > 0) {
      _bonusEpisodes -= 1;
      _unlockedEpisodes.add(epKey);
      await _persist();
      notifyListeners();
      return UnlockEpisodeOutcome(
        status: UnlockEpisodeStatus.unlockedWithBonus,
        remainingKeys: _keys,
        remainingBonusEpisodes: _bonusEpisodes,
      );
    }

    if (_keys >= 1) {
      _keys -= 1;
      _bonusEpisodes += bonusEpisodesPerKey;
      _unlockedEpisodes.add(epKey);
      await _persist();
      notifyListeners();
      return UnlockEpisodeOutcome(
        status: UnlockEpisodeStatus.unlockedWithKeyPlusBonus,
        remainingKeys: _keys,
        remainingBonusEpisodes: _bonusEpisodes,
      );
    }

    return UnlockEpisodeOutcome(
      status: UnlockEpisodeStatus.insufficientKeys,
      remainingKeys: _keys,
      remainingBonusEpisodes: _bonusEpisodes,
    );
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kKeysCount, _keys);
    await prefs.setInt(_kBonusEpisodes, _bonusEpisodes);
    await prefs.setInt(_kAdsWatchedTotal, _adsWatchedTotal);
    await prefs.setStringList(_kUnlockedEpisodes, _unlockedEpisodes.toList());
  }
}
