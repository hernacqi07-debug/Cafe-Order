import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/cafe_design.dart';
import '../../../core/utils/format.dart';
import '../../auth/data/auth_repository.dart';
import '../../order/data/order_repository.dart';

/// Riwayat Transaksi — mengikuti token desain Figma "Pemrograman-Mobile"
/// (frame Customer · Riwayat transaksi).
///
/// Daftar semua pesanan milik user, terbaru dulu. Tap baris untuk
/// membuka Lacak Pesanan.
class HistoryPage extends StatefulWidget {
  const HistoryPage({
    super.key,
    required this.auth,
    required this.orders,
  });

  final AuthRepository auth;
  final OrderRepository orders;

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  Timer? _timer;
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _orders = [];

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(
      const Duration(seconds: 10),
      (_) => _load(silent: true),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    final uid = widget.auth.currentUser?.id;
    if (uid == null) {
      setState(() {
        _loading = false;
        _error = 'Sesi berakhir, silakan masuk lagi.';
      });
      return;
    }
    try {
      final orders = await widget.orders.fetchOrdersByUser(uid);
      if (!mounted) return;
      setState(() {
        _loading = false;
        _orders = orders;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
    }
  }

  String _dateText(String? raw) {
    final dt = raw == null ? null : DateTime.tryParse(raw)?.toLocal();
    if (dt == null) return '';
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
      'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
    ];
    return '${dt.day} ${months[dt.month - 1]} ${dt.year} · ${hhmm(dt)}';
  }

  Color _statusColor(String status) {
    return switch (status) {
      'masuk' => CafeColors.warnText,
      'sedang_dibuat' => const Color(0xFF1E88E5),
      'siap_diambil' => CafeColors.accent,
      'selesai' => const Color(0xFF2E7D32),
      'dibatalkan' => CafeColors.danger,
      _ => CafeColors.muted,
    };
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CafeColors.background,
      appBar: AppBar(
        backgroundColor: CafeColors.background,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: CafeColors.ink),
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/'),
        ),
        title: Text('Riwayat transaksi', style: CafeText.pageTitle),
        centerTitle: false,
        actions: [
          IconButton(
            tooltip: 'Perbarui',
            icon: const Icon(Icons.refresh, color: CafeColors.ink),
            onPressed: _load,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('Gagal memuat riwayat:\n$_error',
                            textAlign: TextAlign.center),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: _load,
                          child: const Text('Coba lagi'),
                        ),
                      ],
                    ),
                  ),
                )
              : _orders.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.receipt_long_outlined,
                              size: 48,
                              color: CafeColors.muted,
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'Belum ada transaksi',
                              style: CafeText.cardTitle,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Pesananmu akan tercatat di sini.',
                              style: CafeText.cardSub,
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 20),
                            FilledButton(
                              onPressed: () => context.go('/'),
                              style: FilledButton.styleFrom(
                                backgroundColor: CafeColors.accent,
                              ),
                              child: const Text('Lihat menu'),
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                      itemCount: _orders.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (context, i) {
                        final order = _orders[i];
                        final kode = order['kode'] as String? ?? '-';
                        final status = order['status'] as String? ?? '';
                        final mode = order['mode'] as String? ?? '';
                        final tableKode = (order['tables'] is Map)
                            ? (order['tables'] as Map)['kode'] as String? ?? ''
                            : '';
                        final total =
                            (order['total_harga'] as num?)?.toInt() ?? 0;
                        final items = List<Map<String, dynamic>>.from(
                          (order['order_items'] as List?) ?? [],
                        );
                        final statusColor = _statusColor(status);
                        return InkWell(
                          onTap: () => context.push('/tracking/$kode'),
                          borderRadius: BorderRadius.circular(16),
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              border: Border.all(color: CafeColors.border),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(kode, style: CafeText.toggleTitle),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color:
                                            statusColor.withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: Text(
                                        orderStatusLabel(status),
                                        style: CafeText.menuMeta.copyWith(
                                          color: statusColor,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    const Spacer(),
                                    Text(
                                      rupiah(total),
                                      style: CafeText.menuPrice,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                for (final it in items) ...[
                                  Text(
                                    '${it['nama_snapshot'] ?? '-'} × ${it['jumlah'] ?? 1}',
                                    style: CafeText.orderTitle
                                        .copyWith(fontSize: 15),
                                  ),
                                  if ((it['order_item_options'] as List?)
                                          ?.isNotEmpty ==
                                      true) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      (it['order_item_options'] as List)
                                          .map((o) =>
                                              '${o['nama_opsi_snapshot']}: '
                                              '${o['nama_value_snapshot']}')
                                          .join(' · '),
                                      style: CafeText.cardSub,
                                    ),
                                  ],
                                  if ((it['catatan'] as String?)?.isNotEmpty ==
                                      true) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      '"${it['catatan']}"',
                                      style: CafeText.itemNote,
                                    ),
                                  ],
                                  const SizedBox(height: 4),
                                ],
                                const SizedBox(height: 4),
                                Text(
                                  [
                                    mode == 'dine_in'
                                        ? 'Dine-in${tableKode.isNotEmpty ? ' · Meja $tableKode' : ''}'
                                        : 'Takeaway',
                                    _dateText(order['dibuat_pada'] as String?),
                                  ].where((s) => s.isNotEmpty).join(' · '),
                                  style: CafeText.menuMeta,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
    );
  }
}
