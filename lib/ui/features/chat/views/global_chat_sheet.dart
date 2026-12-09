import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';

import '../../../../data/repositories/anime_repository.dart';
import '../../../../data/repositories/auth_repository.dart';
import '../../../../data/repositories/key_vault_repository.dart';
import '../../../../data/services/global_chat_service.dart';
import '../../../core/theme/liquid_glass_theme.dart';
import '../../../core/widgets/liquid_glass_widgets.dart';

Future<void> showGlobalChatBottomSheet({
  required BuildContext context,
  required GlobalChatService globalChatService,
  required AuthRepository authRepo,
  required AnimeRepository animeRepo,
  required KeyVaultRepository keyVault,
}) async {
  globalChatService.setSheetOpen(true);
  try {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _GlobalChatSheet(
        globalChatService: globalChatService,
        authRepo: authRepo,
        animeRepo: animeRepo,
        keyVault: keyVault,
      ),
    );
  } finally {
    globalChatService.setSheetOpen(false);
  }
}

class _GlobalChatSheet extends StatefulWidget {
  const _GlobalChatSheet({
    required this.globalChatService,
    required this.authRepo,
    required this.animeRepo,
    required this.keyVault,
  });

  final GlobalChatService globalChatService;
  final AuthRepository authRepo;
  final AnimeRepository animeRepo;
  final KeyVaultRepository keyVault;

  @override
  State<_GlobalChatSheet> createState() => _GlobalChatSheetState();
}

class _GlobalChatSheetState extends State<_GlobalChatSheet> {
  final TextEditingController _inputCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();

  @override
  void dispose() {
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _send() {
    final txt = _inputCtrl.text.trim();
    if (txt.isEmpty) return;
    final stats = widget.authRepo.computeLevelStats(
      watchedCount: widget.animeRepo.history.length,
      unlockedCount: widget.keyVault.unlockedCount,
    );
    widget.globalChatService.sendGlobalMessage(
      senderName: widget.authRepo.effectiveDisplayName,
      level: stats.level,
      text: txt,
    );
    _inputCtrl.clear();
    Future<void>.delayed(const Duration(milliseconds: 120), () {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final screenH = MediaQuery.sizeOf(context).height;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
        child: Container(
          height: screenH * 0.78,
          padding: EdgeInsets.fromLTRB(18, 12, 18, bottomInset + 16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xF0111A2E),
                Color(0xF5080B14),
              ],
            ),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
            border: Border.all(color: Colors.white.withValues(alpha: 0.34), width: 1.2),
          ),
          child: Column(
            children: [
              Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: LiquidGlassColors.cyanPrism.withValues(alpha: 0.22),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.38)),
                    ),
                    child: const Icon(Icons.forum_rounded, color: LiquidGlassColors.cyanPrism, size: 20),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Global Chat Komunitas',
                          style: TextStyle(
                            color: LiquidGlassColors.pureWhite,
                            fontSize: 17.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          'Ngobrol bareng semua penonton & bagikan kode Nobar',
                          style: TextStyle(color: LiquidGlassColors.softSilver, fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: LiquidGlassColors.softSilver),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              Expanded(
                child: ListenableBuilder(
                  listenable: widget.globalChatService,
                  builder: (context, _) {
                    final msgs = widget.globalChatService.globalMessages;
                    return ListView.separated(
                      controller: _scrollCtrl,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      itemCount: msgs.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final m = msgs[index];
                        final isMe = m.senderId == widget.globalChatService.clientId;
                        final myAvatar = widget.authRepo.avatarPath;

                        return LiquidGlassCard(
                          enableBlur: false,
                          borderRadius: 18,
                          padding: const EdgeInsets.all(12),
                          tintColor: isMe ? const Color(0xFF38BDF8) : null,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Colors.white.withValues(alpha: 0.14),
                                  border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
                                ),
                                child: ClipOval(
                                  child: (isMe && myAvatar != null)
                                      ? Image.file(
                                          File(myAvatar),
                                          fit: BoxFit.cover,
                                          gaplessPlayback: true,
                                        )
                                      : Center(
                                          child: Text(
                                            m.senderName.isNotEmpty
                                                ? m.senderName[0].toUpperCase()
                                                : 'N',
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            m.senderName,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: LiquidGlassColors.pureWhite,
                                              fontSize: 13,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: LiquidGlassColors.amberKey.withValues(alpha: 0.2),
                                            borderRadius: BorderRadius.circular(99),
                                            border: Border.all(
                                              color: LiquidGlassColors.amberKey.withValues(alpha: 0.5),
                                            ),
                                          ),
                                          child: Text(
                                            'Lvl. ${m.level}',
                                            style: const TextStyle(
                                              color: LiquidGlassColors.amberKey,
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                        const Spacer(),
                                        Text(
                                          m.relativeTimeLabel,
                                          style: const TextStyle(
                                            color: LiquidGlassColors.smokySilver,
                                            fontSize: 10.5,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 5),
                                    Text(
                                      m.text,
                                      style: const TextStyle(
                                        color: LiquidGlassColors.pearlWhite,
                                        fontSize: 13,
                                        height: 1.4,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
              const SizedBox(height: 10),

              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _inputCtrl,
                      onSubmitted: (_) => _send(),
                      style: const TextStyle(color: Colors.white, fontSize: 13.5),
                      decoration: InputDecoration(
                        hintText: 'Ketik pesan ke Global Chat...',
                        hintStyle: const TextStyle(color: LiquidGlassColors.smokySilver, fontSize: 13),
                        filled: true,
                        fillColor: Colors.white.withValues(alpha: 0.10),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(22),
                          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.25)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(22),
                          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.20)),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: _send,
                    child: Container(
                      width: 46,
                      height: 46,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: LiquidGlassColors.pureWhite,
                      ),
                      child: const Icon(Icons.send_rounded, color: LiquidGlassColors.obsidianBlack, size: 20),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
