import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/theme/cafe_design.dart';
import '../../../core/widgets/menu_photo.dart';
import '../data/menu_assistant_repository.dart';

Future<void> showMenuAssistantSheet(
  BuildContext context, {
  required String cafeName,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _MenuAssistantSheet(cafeName: cafeName),
  );
}

class _MenuAssistantSheet extends StatefulWidget {
  const _MenuAssistantSheet({required this.cafeName});

  final String cafeName;

  @override
  State<_MenuAssistantSheet> createState() => _MenuAssistantSheetState();
}

class _MenuAssistantSheetState extends State<_MenuAssistantSheet> {
  static const _quickPrompts = [
    'Rekomendasi kopi favorit',
    'Minuman manis & segar',
    'Camilan pendamping kopi',
    'Menu di bawah Rp20.000',
  ];

  final _repo = MenuAssistantRepository();
  final _inputCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();

  late final List<AssistantMessage> _messages;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    final name = widget.cafeName.isEmpty ? 'kafe kami' : widget.cafeName;
    _messages = [
      AssistantMessage(
        isUser: false,
        text:
            'Halo! Saya Asisten Menu AI $name. Tanya apa saja—saya hanya merekomendasikan menu yang benar-benar tersedia hari ini.',
      ),
    ];
  }

  @override
  void dispose() {
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _send([String? preset]) async {
    final text = (preset ?? _inputCtrl.text).trim();
    if (text.isEmpty || _sending) return;

    if (preset == null) _inputCtrl.clear();

    final historyBefore = List<AssistantMessage>.from(_messages);
    setState(() {
      _messages.add(AssistantMessage(isUser: true, text: text));
      _sending = true;
    });
    _scrollToBottom();

    try {
      final result = await _repo.ask(
        message: text,
        history: historyBefore.skip(1).toList(),
      );
      if (!mounted) return;
      setState(() {
        _messages.add(
          AssistantMessage(
            isUser: false,
            text: result.reply,
            recommendedMenus: result.recommendedMenus,
          ),
        );
        _sending = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _messages.add(
          AssistantMessage(
            isUser: false,
            isError: true,
            text:
                'Maaf, Asisten AI belum bisa terhubung saat ini.\n(${e.toString().replaceFirst('Exception: ', '')})',
          ),
        );
        _sending = false;
      });
    }
    _scrollToBottom();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollCtrl.hasClients) return;
      _scrollCtrl.animateTo(
        _scrollCtrl.position.maxScrollExtent + 120,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  String _formatRupiah(int amount) {
    final s = amount.toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      final fromRight = s.length - i;
      buf.write(s[i]);
      if (fromRight > 1 && fromRight % 3 == 1) buf.write('.');
    }
    return 'Rp$buf';
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final sheetHeight = MediaQuery.of(context).size.height * 0.78;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        height: sheetHeight,
        decoration: const BoxDecoration(
          color: CafeColors.background,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: CafeColors.border,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 12),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: const BoxDecoration(
                      color: CafeColors.accent,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.auto_awesome,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Asisten Menu AI', style: CafeText.cardTitle),
                        Text(
                          'Berdasarkan menu tersedia saat ini',
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            color: CafeColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: CafeColors.ink),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: CafeColors.border),
            Expanded(
              child: ListView.builder(
                controller: _scrollCtrl,
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                itemCount: _messages.length + (_sending ? 1 : 0),
                itemBuilder: (context, index) {
                  if (_sending && index == _messages.length) {
                    return _buildTypingBubble();
                  }
                  final msg = _messages[index];
                  return _buildMessageBubble(msg);
                },
              ),
            ),
            if (_messages.length == 1 && !_sending)
              SizedBox(
                height: 40,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: _quickPrompts.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, i) {
                    final prompt = _quickPrompts[i];
                    return ActionChip(
                      backgroundColor: Colors.white,
                      side: const BorderSide(color: CafeColors.border),
                      label: Text(
                        prompt,
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          color: CafeColors.ink,
                        ),
                      ),
                      onPressed: () => _send(prompt),
                    );
                  },
                ),
              ),
            const SizedBox(height: 8),
            SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 8, 12, 12),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(top: BorderSide(color: CafeColors.border)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _inputCtrl,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _send(),
                        decoration: InputDecoration(
                          hintText: 'Tanya rekomendasi menu...',
                          hintStyle: GoogleFonts.inter(
                            fontSize: 13,
                            color: CafeColors.muted,
                          ),
                          filled: true,
                          fillColor: CafeColors.background,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(22),
                            borderSide:
                                const BorderSide(color: CafeColors.border),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(22),
                            borderSide:
                                const BorderSide(color: CafeColors.border),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(22),
                            borderSide:
                                const BorderSide(color: CafeColors.accent),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Material(
                      color: _sending ? CafeColors.border : CafeColors.accent,
                      shape: const CircleBorder(),
                      child: InkWell(
                        onTap: _sending ? null : _send,
                        customBorder: const CircleBorder(),
                        child: const Padding(
                          padding: EdgeInsets.all(11),
                          child: Icon(
                            Icons.send_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessageBubble(AssistantMessage msg) {
    final align =
        msg.isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start;
    final bubbleColor = msg.isUser
        ? CafeColors.accent
        : (msg.isError ? CafeColors.warnBg : Colors.white);
    final textColor = msg.isUser
        ? Colors.white
        : (msg.isError ? CafeColors.warnText : CafeColors.ink);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: align,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.of(context).size.width * 0.8,
            ),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: bubbleColor,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(16),
                  topRight: const Radius.circular(16),
                  bottomLeft: Radius.circular(msg.isUser ? 16 : 4),
                  bottomRight: Radius.circular(msg.isUser ? 4 : 16),
                ),
                border: msg.isUser
                    ? null
                    : Border.all(
                        color: msg.isError
                            ? CafeColors.warnText.withValues(alpha: 0.3)
                            : CafeColors.border,
                      ),
              ),
              child: Text(
                msg.text,
                style: GoogleFonts.inter(
                  fontSize: 13.5,
                  height: 1.45,
                  color: textColor,
                ),
              ),
            ),
          ),
          if (msg.recommendedMenus.isNotEmpty) ...[
            const SizedBox(height: 8),
            ...msg.recommendedMenus.map(_buildRecommendedCard),
          ],
        ],
      ),
    );
  }

  Widget _buildRecommendedCard(RecommendedMenu menu) {
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      constraints: BoxConstraints(
        maxWidth: MediaQuery.of(context).size.width * 0.8,
      ),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () {
            final router = GoRouter.of(context);
            Navigator.of(context).pop();
            router.push('/menu/${menu.id}');
          },
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: CafeColors.border),
            ),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(
                    width: 48,
                    height: 48,
                    child: MenuPhoto(
                      fotoUrl: menu.fotoUrl,
                      kategori: menu.kategori,
                      available: true,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        menu.nama,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: CafeColors.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${menu.kategori.isEmpty ? 'Menu' : menu.kategori} · ${_formatRupiah(menu.harga)}',
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          color: CafeColors.accent,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: CafeColors.muted,
                  size: 20,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTypingBubble() {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: CafeColors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: CafeColors.accent,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              'Mencarikan menu terbaik...',
              style: GoogleFonts.inter(fontSize: 13, color: CafeColors.muted),
            ),
          ],
        ),
      ),
    );
  }
}
