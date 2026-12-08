import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aether_ani/data/repositories/key_vault_repository.dart';
import 'package:aether_ani/data/services/animelovers_crypto.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('KeyVaultRepository (1 Ad = 5 Key, 2 Ads = 7 Key + Per-Anime Bonus 3 Episodes)', () {
    test('awards 5 keys for 1 ad and 7 keys for 2 ads', () async {
      SharedPreferences.setMockInitialValues({});
      final vault = KeyVaultRepository();
      await vault.init();

      expect(vault.keys, 0);
      await vault.claimSingleAdReward();
      expect(vault.keys, 5);

      await vault.claimDoubleAdReward();
      expect(vault.keys, 12);
    });

    test('spending 1 key grants 3 bonus episodes ONLY for that specific anime series', () async {
      SharedPreferences.setMockInitialValues({});
      final vault = KeyVaultRepository();
      await vault.init();

      const onePieceId = 100;
      const narutoId = 200;

      // Blocked when 0 keys
      final blocked = await vault.unlockEpisode(onePieceId, '1');
      expect(blocked.status, UnlockEpisodeStatus.insufficientKeys);

      // Watch 1 ad -> +5 keys
      await vault.claimSingleAdReward();
      expect(vault.keys, 5);

      // Unlocking One Piece Ep 1 uses 1 Key -> leaves 4 Keys + grants +3 Bonus ONLY for One Piece
      final ep1 = await vault.unlockEpisode(onePieceId, '1');
      expect(ep1.status, UnlockEpisodeStatus.unlockedWithKeyPlusBonus);
      expect(vault.keys, 4);
      expect(vault.bonusForSeries(onePieceId), 3);
      expect(vault.bonusForSeries(narutoId), 0);

      // Unlocking Naruto Ep 1 MUST NOT use One Piece's bonus -> spends 1 Key and gets its own +3 bonus
      final narutoEp1 = await vault.unlockEpisode(narutoId, '1');
      expect(narutoEp1.status, UnlockEpisodeStatus.unlockedWithKeyPlusBonus);
      expect(vault.keys, 3);
      expect(vault.bonusForSeries(onePieceId), 3);
      expect(vault.bonusForSeries(narutoId), 3);

      // Re-watching One Piece Ep 1 is free (already unlocked)
      final ep1Again = await vault.unlockEpisode(onePieceId, '1');
      expect(ep1Again.status, UnlockEpisodeStatus.alreadyUnlocked);
      expect(vault.bonusForSeries(onePieceId), 3);

      // One Piece Episodes 2, 3, 4 consume One Piece's 3 Bonus Episodes (0 Keys spent!)
      final ep2 = await vault.unlockEpisode(onePieceId, '2');
      final ep3 = await vault.unlockEpisode(onePieceId, '3');
      final ep4 = await vault.unlockEpisode(onePieceId, '4');
      expect(ep2.status, UnlockEpisodeStatus.unlockedWithBonus);
      expect(ep3.status, UnlockEpisodeStatus.unlockedWithBonus);
      expect(ep4.status, UnlockEpisodeStatus.unlockedWithBonus);
      expect(vault.keys, 3);
      expect(vault.bonusForSeries(onePieceId), 0);
      // Naruto still keeps its 3 bonus untouched!
      expect(vault.bonusForSeries(narutoId), 3);

      // One Piece Episode 5 spends 1 more Key and grants another +3 Bonus for One Piece
      final ep5 = await vault.unlockEpisode(onePieceId, '5');
      expect(ep5.status, UnlockEpisodeStatus.unlockedWithKeyPlusBonus);
      expect(vault.keys, 2);
      expect(vault.bonusForSeries(onePieceId), 3);
    });
  });

  group('AnimeloversCrypto OpenSSL AES-256-CBC round-trip', () {
    test('encrypts and decrypts payload with Salted__ prefix', () {
      const secret = '{"client_public_key":"abc123"}';
      final enc = AnimeloversCrypto.encrypt(AnimeloversCrypto.v2Passphrase, secret);
      final dec = AnimeloversCrypto.decrypt(AnimeloversCrypto.v2Passphrase, enc);
      expect(dec, secret);
    });
  });
}
