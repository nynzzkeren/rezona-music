import 'dart:ui';

import 'package:flutter/material.dart';

import '../../../../data/repositories/key_vault_repository.dart';
import '../../../../data/services/rewarded_ad_service.dart';
import '../../../core/theme/liquid_glass_theme.dart';
import '../../../core/widgets/liquid_glass_widgets.dart';

/// Opens the Key Vault as a Liquid Glass modal bottom sheet when a user tries to watch
/// a locked episode without enough Keys.
Future<void> showKeyVaultBottomSheet({
  required BuildContext context,
  required KeyVaultRepository keyVault,
  String? reasonMessage,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      return ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
          child: Container(
            decoration: BoxDecoration(
              color: const Color(0xEB0B0F1A),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
              border: Border.all(color: LiquidGlassColors.borderSpecular, width: 1),
            ),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (reasonMessage != null) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: LiquidGlassColors.amberKey.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: LiquidGlassColors.amberKey.withValues(alpha: 0.45)),
                      ),
                      child: Text(
                        reasonMessage,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: LiquidGlassColors.amberKey,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                  KeyVaultContent(keyVault: keyVault),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

class KeyVaultScreen extends StatelessWidget {
  const KeyVaultScreen({super.key, required this.keyVault});

  final KeyVaultRepository keyVault;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 110),
        children: [
          const Text(
            'Key Vault',
            style: TextStyle(
              color: LiquidGlassColors.pureWhite,
              fontSize: 28,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Kumpulkan Key dari iklan, pakai 1 Key langsung dapat Bonus 3 Episode Gratis!',
            style: TextStyle(color: LiquidGlassColors.softSilver, fontSize: 13),
          ),
          const SizedBox(height: 18),
          KeyVaultContent(keyVault: keyVault),
        ],
      ),
    );
  }
}

class KeyVaultContent extends StatelessWidget {
  const KeyVaultContent({super.key, required this.keyVault});

  final KeyVaultRepository keyVault;

  Future<void> _watchAdAndClaim(
    BuildContext context, {
    required int adCount,
    required int rewardKeys,
  }) async {
    final ok = await RewardedAdService.showRewardedAds(
      context: context,
      adCount: adCount,
      rewardKeys: rewardKeys,
    );
    if (!ok || !context.mounted) return;

    if (adCount == 1) {
      await keyVault.claimSingleAdReward();
    } else {
      await keyVault.claimDoubleAdReward();
    }

    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: LiquidGlassColors.slateSurface,
        content: Text(
          'Berhasil! +$rewardKeys Key masuk ke Vault kamu 🔑',
          style: const TextStyle(color: LiquidGlassColors.pureWhite, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: keyVault,
      builder: (context, _) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Balance & Bonus 3-Episode Tracker Card
            LiquidGlassCard(
              padding: const EdgeInsets.all(20),
              borderRadius: 26,
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _VaultStatBox(
                          icon: Icons.vpn_key_rounded,
                          iconColor: LiquidGlassColors.amberKey,
                          label: 'Key Kamu',
                          value: '${keyVault.keys}',
                        ),
                      ),
                      Container(
                        width: 1,
                        height: 46,
                        color: Colors.white.withValues(alpha: 0.14),
                      ),
                      Expanded(
                        child: _VaultStatBox(
                          icon: Icons.card_giftcard_rounded,
                          iconColor: LiquidGlassColors.emeraldBonus,
                          label: 'Bonus Aktif',
                          value: '${keyVault.totalBonusEpisodes} Ep',
                        ),
                      ),
                      Container(
                        width: 1,
                        height: 46,
                        color: Colors.white.withValues(alpha: 0.14),
                      ),
                      Expanded(
                        child: _VaultStatBox(
                          icon: Icons.lock_open_rounded,
                          iconColor: LiquidGlassColors.cyanPrism,
                          label: 'Terbuka',
                          value: '${keyVault.unlockedCount} Ep',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: LiquidGlassColors.emeraldBonus.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: LiquidGlassColors.emeraldBonus.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.auto_awesome_rounded,
                          color: LiquidGlassColors.emeraldBonus,
                          size: 18,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            keyVault.totalBonusEpisodes > 0
                                ? 'Kamu punya ${keyVault.totalBonusEpisodes} Bonus Episode aktif di ${keyVault.activeBonusSeriesCount} anime. Bonus berlaku khusus di anime tempat Key dipakai.'
                                : 'Aturan Spesial: Setiap pakai 1 Key di sebuah anime, kamu dapat +3 Bonus Episode Gratis khusus untuk anime tersebut!',
                            style: const TextStyle(
                              color: LiquidGlassColors.pearlWhite,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 18),
            const Text(
              'DAPATKAN KEY DARI IKLAN',
              style: TextStyle(
                color: LiquidGlassColors.smokySilver,
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.1,
              ),
            ),
            const SizedBox(height: 10),

            // Package 1: 1 Iklan = 5 Key
            _AdRewardOptionCard(
              badge: 'CEPAT · 1 IKLAN',
              title: 'Nonton 1 Iklan → +5 Key',
              subtitle: '5 Key × (1 + 3 Bonus) = cukup untuk nonton hingga 20 Episode!',
              accentColor: LiquidGlassColors.cyanPrism,
              buttonLabel: 'Tonton 1 Iklan',
              onTap: () => _watchAdAndClaim(
                context,
                adCount: 1,
                rewardKeys: KeyVaultRepository.rewardOneAdKeys,
              ),
            ),

            const SizedBox(height: 12),

            // Package 2: 2 Iklan = 7 Key
            _AdRewardOptionCard(
              badge: 'COMBO HEMAT · 2 IKLAN',
              title: 'Nonton 2 Iklan → +7 Key',
              subtitle: '7 Key × (1 + 3 Bonus) = cukup untuk maraton hingga 28 Episode!',
              accentColor: LiquidGlassColors.amberKey,
              buttonLabel: 'Tonton 2 Iklan',
              onTap: () => _watchAdAndClaim(
                context,
                adCount: 2,
                rewardKeys: KeyVaultRepository.rewardTwoAdsKeys,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _VaultStatBox extends StatelessWidget {
  const _VaultStatBox({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(icon, color: iconColor, size: 22),
        const SizedBox(height: 4),
        Text(
          value,
          style: const TextStyle(
            color: LiquidGlassColors.pureWhite,
            fontSize: 19,
            fontWeight: FontWeight.w800,
          ),
        ),
        Text(
          label,
          style: const TextStyle(
            color: LiquidGlassColors.smokySilver,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _AdRewardOptionCard extends StatelessWidget {
  const _AdRewardOptionCard({
    required this.badge,
    required this.title,
    required this.subtitle,
    required this.accentColor,
    required this.buttonLabel,
    required this.onTap,
  });

  final String badge;
  final String title;
  final String subtitle;
  final Color accentColor;
  final String buttonLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return LiquidGlassCard(
      padding: const EdgeInsets.all(16),
      borderRadius: 22,
      onTap: onTap,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  badge,
                  style: TextStyle(
                    color: accentColor,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.9,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  title,
                  style: const TextStyle(
                    color: LiquidGlassColors.pureWhite,
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: const TextStyle(
                    color: LiquidGlassColors.softSilver,
                    fontSize: 12,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: LiquidGlassColors.pureWhite,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              buttonLabel,
              style: const TextStyle(
                color: LiquidGlassColors.obsidianBlack,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
