import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:aether_ani/data/repositories/key_vault_repository.dart';
import 'package:aether_ani/data/services/animelovers_crypto.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('KeyVaultRepository (1 Ad = 5 Key, 2 Ads = 7 Key + Bonus 3 Episodes)', () {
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

    test('spending 1 key grants 3 bonus free episodes for the next 3 episodes', () async {
      SharedPreferences.setMockInitialValues({});
      final vault = KeyVaultRepository();
      await vault.init();

      // Blocked when 0 keys
      final blocked = await vault.unlockEpisode(100, '1');
      expect(blocked.status, UnlockEpisodeStatus.insufficientKeys);

      // Watch 1 ad -> +5 keys
      await vault.claimSingleAdReward();
      expect(vault.keys, 5);

      // Episode 1 uses 1 Key -> leaves 4 Keys + grants +3 Bonus Episodes
      final ep1 = await vault.unlockEpisode(100, '1');
      expect(ep1.status, UnlockEpisodeStatus.unlockedWithKeyPlusBonus);
      expect(vault.keys, 4);
      expect(vault.bonusEpisodes, 3);

      // Re-watching Episode 1 is free (already unlocked)
      final ep1Again = await vault.unlockEpisode(100, '1');
      expect(ep1Again.status, UnlockEpisodeStatus.alreadyUnlocked);
      expect(vault.bonusEpisodes, 3);

      // Episodes 2, 3, 4 use Bonus Episodes (0 Keys spent!)
      final ep2 = await vault.unlockEpisode(100, '2');
      final ep3 = await vault.unlockEpisode(100, '3');
      final ep4 = await vault.unlockEpisode(100, '4');
      expect(ep2.status, UnlockEpisodeStatus.unlockedWithBonus);
      expect(ep3.status, UnlockEpisodeStatus.unlockedWithBonus);
      expect(ep4.status, UnlockEpisodeStatus.unlockedWithBonus);
      expect(vault.keys, 4);
      expect(vault.bonusEpisodes, 0);

      // Episode 5 spends 1 more Key and grants another +3 Bonus Episodes
      final ep5 = await vault.unlockEpisode(100, '5');
      expect(ep5.status, UnlockEpisodeStatus.unlockedWithKeyPlusBonus);
      expect(vault.keys, 3);
      expect(vault.bonusEpisodes, 3);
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
