import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../data/repositories/auth_repository.dart';
import '../../../../data/services/watch_party_service.dart';
import '../../../core/theme/liquid_glass_theme.dart';
import '../../../core/widgets/liquid_glass_widgets.dart';

Future<void> showWatchPartyBottomSheet({
  required BuildContext context,
  required WatchPartyService watchPartyService,
  AuthRepository? authRepo,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => WatchPartyModalSheet(
      watchPartyService: watchPartyService,
      defaultNickname: authRepo?.user?.displayName ?? 'Nakama',
    ),
  );
}

class WatchPartyModalSheet extends StatefulWidget {
  const WatchPartyModalSheet({
    super.key,
    required this.watchPartyService,
    required this.defaultNickname,
  });

  final WatchPartyService watchPartyService;
  final String defaultNickname;

  @override
  State<WatchPartyModalSheet> createState() => _WatchPartyModalSheetState();
}

class _WatchPartyModalSheetState extends State<WatchPartyModalSheet> {
  late final TextEditingController _nameCtrl;
  final TextEditingController _codeCtrl = TextEditingController();
  final TextEditingController _chatCtrl = TextEditingController();
  bool _joinTabSelected = false;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(
      text: widget.watchPartyService.isInRoom
          ? widget.watchPartyService.nickname
          : widget.defaultNickname,
    );
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _codeCtrl.dispose();
    _chatCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleCreateRoom() async {
    final code = await widget.watchPartyService.createRoom(
      nickname: _nameCtrl.text,
    );
    if (!mounted) return;
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: LiquidGlassColors.slateSurface,
        content: Text(
          'Room $code aktif! Kode otomatis disalin ke clipboard.',
          style: const TextStyle(color: LiquidGlassColors.emeraldBonus, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }

  Future<void> _handleJoinRoom() async {
    final ok = await widget.watchPartyService.joinRoom(
      code: _codeCtrl.text,
      nickname: _nameCtrl.text,
    );
    if (!mounted || !ok) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: LiquidGlassColors.slateSurface,
        content: Text(
          'Berhasil masuk ke Room ${widget.watchPartyService.roomCode}!',
          style: const TextStyle(color: LiquidGlassColors.cyanPrism, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 26, sigmaY: 26),
        child: Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.84,
          ),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xF0121B2E),
                Color(0xF20A0E18),
              ],
            ),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
            border: Border.all(color: Colors.white.withValues(alpha: 0.34), width: 1.2),
          ),
          padding: EdgeInsets.fromLTRB(20, 12, 20, bottomInset + 22),
          child: ListenableBuilder(
            listenable: widget.watchPartyService,
            builder: (context, _) {
              final wp = widget.watchPartyService;

              return SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 42,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: LiquidGlassColors.cyanPrism.withValues(alpha: 0.20),
                            border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
                          ),
                          child: const Icon(
                            Icons.groups_rounded,
                            color: LiquidGlassColors.cyanPrism,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Nonton Bareng (Watch Party)',
                                style: TextStyle(
                                  color: LiquidGlassColors.pureWhite,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                wp.isInRoom
                                    ? 'Video, Play/Pause & Chat tersinkron real-time'
                                    : 'Buat ruangan atau masukkan kode teman untuk nobar',
                                style: const TextStyle(
                                  color: LiquidGlassColors.softSilver,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    if (!wp.isInRoom) ...[
                      // Mode Switcher: Buat Room vs Masuk Kode
                      Row(
                        children: [
                          Expanded(
                            child: LiquidGlassPill(
                              isActive: !_joinTabSelected,
                              padding: const EdgeInsets.symmetric(vertical: 11),
                              onTap: () => setState(() => _joinTabSelected = false),
                              child: const Center(
                                child: Text(
                                  'Buat Room',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: LiquidGlassPill(
                              isActive: _joinTabSelected,
                              padding: const EdgeInsets.symmetric(vertical: 11),
                              onTap: () => setState(() => _joinTabSelected = true),
                              child: const Center(
                                child: Text(
                                  'Masuk Kode',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // Nickname Input
                      TextField(
                        controller: _nameCtrl,
                        style: const TextStyle(color: Colors.white, fontSize: 14),
                        decoration: InputDecoration(
                          labelText: 'Nama Panggilan di Room',
                          labelStyle: const TextStyle(color: LiquidGlassColors.softSilver, fontSize: 12.5),
                          prefixIcon: const Icon(Icons.person_outline_rounded, color: LiquidGlassColors.softSilver),
                          filled: true,
                          fillColor: Colors.white.withValues(alpha: 0.08),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.24)),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.18)),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),

                      if (_joinTabSelected) ...[
                        TextField(
                          controller: _codeCtrl,
                          textCapitalization: TextCapitalization.characters,
                          maxLength: 8,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 3,
                          ),
                          decoration: InputDecoration(
                            counterText: '',
                            hintText: 'Contoh: AE7K9M',
                            hintStyle: const TextStyle(
                              color: LiquidGlassColors.smokySilver,
                              fontSize: 14,
                              letterSpacing: 1.2,
                            ),
                            labelText: 'Kode Ruangan Teman',
                            labelStyle: const TextStyle(color: LiquidGlassColors.cyanPrism, fontSize: 12.5),
                            prefixIcon: const Icon(Icons.key_rounded, color: LiquidGlassColors.cyanPrism),
                            filled: true,
                            fillColor: Colors.white.withValues(alpha: 0.08),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.24)),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.20)),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],

                      if (wp.error != null) ...[
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Text(
                            wp.error!,
                            style: const TextStyle(color: LiquidGlassColors.roseAlert, fontSize: 12.5),
                          ),
                        ),
                      ],

                      SizedBox(
                        height: 50,
                        child: ElevatedButton.icon(
                          onPressed: wp.isConnecting
                              ? null
                              : (_joinTabSelected ? _handleJoinRoom : _handleCreateRoom),
                          icon: wp.isConnecting
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.black),
                                )
                              : Icon(_joinTabSelected ? Icons.login_rounded : Icons.add_circle_outline_rounded),
                          label: Text(
                            wp.isConnecting
                                ? 'Menghubungkan...'
                                : (_joinTabSelected ? 'Gabung ke Room Teman' : 'Buat Room & Salin Kode'),
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: LiquidGlassColors.pureWhite,
                            foregroundColor: LiquidGlassColors.obsidianBlack,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                          ),
                        ),
                      ),
                    ] else ...[
                      // Active Room Glass Ticket
                      LiquidGlassCard(
                        borderRadius: 22,
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: LiquidGlassColors.emeraldBonus.withValues(alpha: 0.22),
                                    borderRadius: BorderRadius.circular(99),
                                    border: Border.all(color: LiquidGlassColors.emeraldBonus.withValues(alpha: 0.6)),
                                  ),
                                  child: Text(
                                    wp.isHost ? 'HOST ROOM' : 'MEMBER ROOM',
                                    style: const TextStyle(
                                      color: LiquidGlassColors.emeraldBonus,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '${wp.memberCount} Penonton',
                                  style: const TextStyle(
                                    color: LiquidGlassColors.softSilver,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const Spacer(),
                                TextButton.icon(
                                  onPressed: () => wp.leaveRoom(),
                                  icon: const Icon(Icons.logout_rounded, size: 15, color: LiquidGlassColors.roseAlert),
                                  label: const Text(
                                    'Keluar',
                                    style: TextStyle(
                                      color: LiquidGlassColors.roseAlert,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'KODE RUANGAN',
                                      style: TextStyle(
                                        color: LiquidGlassColors.smokySilver,
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 1.1,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      wp.roomCode ?? '',
                                      style: const TextStyle(
                                        color: LiquidGlassColors.pureWhite,
                                        fontSize: 28,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 3.5,
                                      ),
                                    ),
                                  ],
                                ),
                                LiquidGlassPill(
                                  isActive: true,
                                  onTap: () async {
                                    await Clipboard.setData(ClipboardData(text: wp.roomCode ?? ''));
                                    if (!context.mounted) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        backgroundColor: LiquidGlassColors.slateSurface,
                                        content: Text(
                                          'Kode ruangan disalin! Kirim ke temanmu.',
                                          style: TextStyle(color: Colors.white),
                                        ),
                                      ),
                                    );
                                  },
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.copy_rounded, size: 15, color: Colors.white),
                                      SizedBox(width: 6),
                                      Text(
                                        'Salin Kode',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Quick Emoji Reactions Strip
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: ['🔥', '😭', '🤣', '🤯', '❤️'].map((emoji) {
                          return LiquidGlassPill(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            onTap: () => wp.sendReaction(emoji),
                            child: Text(emoji, style: const TextStyle(fontSize: 18)),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 12),

                      // Live Chat Feed
                      Container(
                        height: 170,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.34),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
                        ),
                        child: wp.messages.isEmpty
                            ? const Center(
                                child: Text(
                                  'Belum ada chat. Sapa teman nobarmu!',
                                  style: TextStyle(color: LiquidGlassColors.smokySilver, fontSize: 12),
                                ),
                              )
                            : ListView.builder(
                                itemCount: wp.messages.length,
                                itemBuilder: (context, index) {
                                  final msg = wp.messages[index];
                                  if (msg.isSystem) {
                                    return Padding(
                                      padding: const EdgeInsets.symmetric(vertical: 3),
                                      child: Text(
                                        msg.text,
                                        style: const TextStyle(
                                          color: LiquidGlassColors.cyanPrism,
                                          fontSize: 11.5,
                                          fontStyle: FontStyle.italic,
                                        ),
                                      ),
                                    );
                                  }
                                  return Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 3),
                                    child: RichText(
                                      text: TextSpan(
                                        children: [
                                          TextSpan(
                                            text: '${msg.senderName}: ',
                                            style: const TextStyle(
                                              color: LiquidGlassColors.amberKey,
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                          TextSpan(
                                            text: msg.text,
                                            style: const TextStyle(
                                              color: LiquidGlassColors.pearlWhite,
                                              fontSize: 12.5,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                      ),
                      const SizedBox(height: 10),

                      // Chat Input Row
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _chatCtrl,
                              style: const TextStyle(color: Colors.white, fontSize: 13.5),
                              onSubmitted: (val) {
                                wp.sendChat(val);
                                _chatCtrl.clear();
                              },
                              decoration: InputDecoration(
                                hintText: 'Kirim chat ke room...',
                                hintStyle: const TextStyle(color: LiquidGlassColors.smokySilver, fontSize: 13),
                                filled: true,
                                fillColor: Colors.white.withValues(alpha: 0.08),
                                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(18),
                                  borderSide: BorderSide.none,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: () {
                              wp.sendChat(_chatCtrl.text);
                              _chatCtrl.clear();
                            },
                            child: Container(
                              width: 44,
                              height: 44,
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                color: LiquidGlassColors.pureWhite,
                              ),
                              child: const Icon(Icons.send_rounded, color: LiquidGlassColors.obsidianBlack, size: 19),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
