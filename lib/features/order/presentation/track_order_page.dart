import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/cafe_design.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/cafe_bottom_nav.dart';
import '../data/order_repository.dart';

/// Lacak Pesanan — sesuai desain Figma "Pemrograman-Mobile"
/// (frame Customer · Lacak pesanan).
///
/// Satu paket, satu ETA (stasiun terlama). Timeline: Masuk → Sedang
/// Dibuat → Siap Diambil → Selesai. Jumlah antrean dihitung dari
/// pesanan lain yang masih masuk/sedang_dibuat dan dipesan lebih dulu.
/// Pembatalan hanya saat status Menunggu Bayar atau Masuk.
///
/// Tanpa kode, halaman menampilkan pesanan aktif terbaru milik user,
/// atau empty state kalau tidak ada.
class TrackOrderPage extends StatefulWidget {
  const TrackOrderPage({
    super.key,
    this.kode,
    required this.orders,
    required this.userId,
  });

  final String? kode;
  final OrderRepository orders;
  final String? userId;

  @override
  State<TrackOrderPage> createState() => _TrackOrderPageState();
}

class _TrackOrderPageState extends State<TrackOrderPage> {
  Timer? _timer;
  bool _loading = true;
  bool _confirmingPickup = false;
  String? _error;
  Map<String, dynamic>? _order;
  int _queueAhead = 0;
  String _userName = '';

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
    try {
      Map<String, dynamic>? order;
      if (widget.kode != null) {
        order = await widget.orders.fetchOrderByKode(widget.kode!);
        if (order == null) {
          throw Exception('Pesanan ${widget.kode} tidak ditemukan');
        }
      } else {
        final uid = widget.userId;
        if (uid == null) throw Exception('Sesi berakhir, silakan masuk lagi');
        final active = await widget.orders.fetchActiveOrder(uid);
        if (active == null) {
          if (!mounted) return;
          setState(() {
            _loading = false;
            _order = null;
          });
          return;
        }
        order = await widget.orders.fetchOrderByKode(
          active['kode'] as String,
        );
      }
      final waktuPesanRaw = order!['waktu_pesan'] as String?;
      final waktuPesan = waktuPesanRaw == null
          ? DateTime.now()
          : DateTime.tryParse(waktuPesanRaw)?.toLocal() ?? DateTime.now();
      final queue = await widget.orders.countQueueAhead(
        orderId: order['id'] as String,
        waktuPesan: waktuPesan,
      );
      var userName = '';
      final orderUserId = order['user_id'] as String?;
      if (orderUserId != null) {
        final profile = await widget.orders.client
            .from('users')
            .select('nama')
            .eq('id', orderUserId)
            .maybeSingle();
        userName = (profile?['nama'] as String?)?.trim() ?? '';
      }
      if (!mounted) return;
      setState(() {
        _loading = false;
        _order = order;
        _queueAhead = queue;
        _userName = userName;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
    }
  }

  Future<void> _confirmPickedUp() async {
    final orderId = _order?['id'] as String?;
    if (orderId == null || _confirmingPickup) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Konfirmasi pesanan diambil?'),
        content: const Text(
          'Pastikan seluruh item pesanan sudah kamu terima dengan benar.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Belum'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: CafeColors.accent,
            ),
            child: const Text('Sudah diambil'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _confirmingPickup = true);
    try {
      await widget.orders.confirmOrderPickedUp(orderId: orderId);
      await _load(silent: true);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pesanan ditandai selesai. Selamat menikmati!'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal mengonfirmasi: $e')),
      );
    } finally {
      if (mounted) setState(() => _confirmingPickup = false);
    }
  }

  static const _steps = [
    ('Masuk', 'pembayaran berhasil'),
    ('Sedang Dibuat', 'bar & dapur mengerjakan'),
    ('Siap Diambil', 'tunggu notifikasi'),
    ('Selesai', 'dikonfirmasi setelah pesanan diambil'),
  ];

  int _statusIndex(String status) {
    return switch (status) {
      'masuk' => 0,
      'sedang_dibuat' => 1,
      'siap_diambil' => 2,
      'selesai' => 3,
      _ => -1,
    };
  }

  String _headline(String status) {
    return switch (status) {
      'masuk' => 'Pesananmu masuk',
      'sedang_dibuat' => 'Sedang Dibuat',
      'siap_diambil' => 'Siap Diambil',
      'selesai' => 'Selesai',
      'dibatalkan' => 'Pesanan dibatalkan',
      _ => orderStatusLabel(status),
    };
  }

  String _subHeadline(String status) {
    return switch (status) {
      'masuk' => 'Bar & dapur bersiap mengerjakan pesananmu.',
      'sedang_dibuat' =>
        'Sedikit lagi${_userName.isEmpty ? '' : ', $_userName'}.',
      'siap_diambil' => 'Silakan ambil di tempat penyimpanan.',
      'selesai' => 'Terima kasih sudah memesan.',
      'dibatalkan' => 'Pesanan ini tidak lagi diproses.',
      _ => 'Satu paket, satu waktu siap.',
    };
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CafeColors.background,
      appBar: AppBar(
        backgroundColor: CafeColors.background,
        elevation: 0,
        leading: widget.kode == null
            ? null
            : IconButton(
                icon: const Icon(Icons.arrow_back, color: CafeColors.ink),
                onPressed: () => context.canPop() ? context.pop() : context.go('/'),
              ),
        title: Text('Lacak pesanan', style: CafeText.pageTitle),
        centerTitle: false,
        actions: [
          IconButton(
            tooltip: 'Riwayat Pesanan',
            icon: const Icon(Icons.history, color: CafeColors.ink),
            onPressed: () => context.push('/history'),
          ),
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
                        Text('Gagal memuat pesanan:\n$_error',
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
              : _order == null
                  ? _emptyState()
                  : _buildContent(),
      bottomNavigationBar: const CafeBottomNav(currentIndex: 3),
    );
  }

  Widget _emptyState() {
    return Center(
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
            Text('Belum ada pesanan aktif', style: CafeText.cardTitle),
            const SizedBox(height: 8),
            Text(
              'Pesanan yang sedang diproses akan muncul di sini.',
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
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () => context.push('/history'),
              icon: const Icon(Icons.history, size: 18),
              label: const Text('Lihat Riwayat Pesanan'),
              style: OutlinedButton.styleFrom(
                foregroundColor: CafeColors.accent,
                side: const BorderSide(color: CafeColors.accent),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContent() {
    final order = _order!;
    final status = order['status'] as String? ?? '';
    final mode = order['mode'] as String? ?? '';
    final tableKode = (order['tables'] is Map)
        ? (order['tables'] as Map)['kode'] as String? ?? ''
        : '';
    final subtitle =
        '${order['kode']} · ${mode == 'dine_in' ? 'Dine-in' : 'Takeaway'}'
        '${tableKode.isNotEmpty ? ' · Meja $tableKode' : ''}';
    final total = (order['total_harga'] as num?)?.toInt() ?? 0;
    final items = List<Map<String, dynamic>>.from(
      (order['order_items'] as List?) ?? [],
    );
    final estimasiRaw = order['estimasi_siap_pada'] as String?;
    final estimasi = estimasiRaw == null
        ? null
        : DateTime.tryParse(estimasiRaw)?.toLocal();

    if (status == 'menunggu_bayar') {
      return _statePage(
        icon: Icons.qr_code_outlined,
        title: 'Menunggu pembayaran',
        desc: 'Selesaikan pembayaran QRIS untuk memasukkan pesanan '
            'ke antrean bar & dapur.',
        buttonLabel: 'Lanjut bayar',
        onButton: () => context.go('/pay/${order['kode']}'),
      );
    }
    if (status == 'dibatalkan') {
      return _statePage(
        icon: Icons.cancel_outlined,
        title: 'Pesanan dibatalkan',
        desc: (order['alasan_batal'] as String?)?.isNotEmpty == true
            ? order['alasan_batal'] as String
            : 'Pesanan ini dibatalkan dan tidak lagi diproses.',
        buttonLabel: 'Kembali ke Beranda',
        onButton: () => context.go('/'),
      );
    }

    final etaText = estimasi == null
        ? 'Estimasi belum tersedia'
        : status == 'siap_diambil'
            ? 'Siap diambil · ${hhmm(estimasi)}'
            : (() {
                final mins = estimasi.difference(DateTime.now()).inMinutes;
                return mins <= 0
                    ? 'Siap diambil · ${hhmm(estimasi)}'
                    : '±$mins menit · ${hhmm(estimasi)}';
              })();

    final paidAtRaw = (order['payments'] is Map)
        ? (order['payments'] as Map)['dibayar_pada'] as String?
        : null;
    final paidAt = paidAtRaw == null
        ? null
        : DateTime.tryParse(paidAtRaw)?.toLocal();
    final waktuPesanRaw = order['waktu_pesan'] as String?;
    final waktuPesan = waktuPesanRaw == null
        ? null
        : DateTime.tryParse(waktuPesanRaw)?.toLocal();

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(subtitle, style: CafeText.cardSub),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: CafeColors.softGreen,
              borderRadius: BorderRadius.circular(100),
            ),
            child: Text(
              orderStatusLabel(status),
              style:
                  CafeText.toggleTitle.copyWith(color: CafeColors.accent),
            ),
          ),
          const SizedBox(height: 12),
          Text(_headline(status), style: CafeText.cardTitle),
          const SizedBox(height: 4),
          Text('Satu paket, satu waktu siap.', style: CafeText.cardSub),
          Text(_subHeadline(status), style: CafeText.cardSub),
          const SizedBox(height: 12),
          Text(etaText, style: CafeText.totalLabel),
          const SizedBox(height: 4),
          Text(
            _queueAhead <= 0
                ? 'Tidak ada pesanan di depanmu'
                : 'Ada $_queueAhead pesanan di depanmu',
            style: CafeText.cardSub,
          ),
          const SizedBox(height: 4),
          Text(
            'Estimasi seluruh paket mengikuti stasiun yang paling lama. '
            'Kami kabari saat semua item siap.',
            style: CafeText.cardSub,
          ),
          const SizedBox(height: 20),
          Text('Perjalanan pesananmu', style: CafeText.sectionTitle),
          const SizedBox(height: 12),
          _buildTimeline(
            status: status,
            paidAt: paidAt ?? waktuPesan,
            estimasi: estimasi,
          ),
          const SizedBox(height: 12),
          for (final item in items) ...[
            _kdsStyleItemCard(
              item: item,
              kode: order['kode'] as String? ?? '-',
              mode: mode,
              tableKode: tableKode,
              waktuPesan: waktuPesan,
            ),
            const SizedBox(height: 12),
          ],
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: CafeColors.border),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Dibayar dengan QRIS', style: CafeText.body),
                Text(rupiah(total), style: CafeText.totalLabel),
              ],
            ),
          ),
          if (status == 'siap_diambil') ...[
            const SizedBox(height: 16),
            SizedBox(
              height: 50,
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _confirmingPickup ? null : _confirmPickedUp,
                style: ElevatedButton.styleFrom(
                  backgroundColor: CafeColors.accent,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: _confirmingPickup
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.check_circle_outline, size: 20),
                label: Text(
                  _confirmingPickup ? 'Menyimpan...' : 'Sudah diambil',
                  style: CafeText.buttonLabel,
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Center(
            child: Text(
              'Refresh otomatis tiap 10 detik.',
              style: CafeText.menuMeta,
            ),
          ),
        ],
      ),
    );
  }

  Widget _kdsStyleItemCard({
    required Map<String, dynamic> item,
    required String kode,
    required String mode,
    required String? tableKode,
    required DateTime? waktuPesan,
  }) {
    final itemStatus = item['status'] as String? ?? 'masuk';
    final qty = (item['jumlah'] as num?)?.toInt() ?? 1;
    final subtotal = (item['subtotal'] as num?)?.toInt() ?? 0;
    final catatan = item['catatan'] as String?;
    final stationName = (item['stations'] is Map)
        ? (item['stations'] as Map)['nama'] as String? ?? ''
        : '';
    final options = _itemOptionsSummary(item);
    final elapsed = waktuPesan == null
        ? ''
        : '${DateTime.now().difference(waktuPesan).inMinutes} mnt lalu';
    final statusColor = _itemStatusColor(itemStatus);

    return Container(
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
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  orderStatusLabel(itemStatus),
                  style: CafeText.menuMeta.copyWith(
                    color: statusColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (stationName.isNotEmpty) ...[
                const SizedBox(width: 6),
                Text('· $stationName', style: CafeText.menuMeta),
              ],
              const Spacer(),
              Text(
                waktuPesan == null ? '' : hhmm(waktuPesan),
                style: CafeText.menuMeta,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${item['nama_snapshot'] ?? '-'} × $qty',
                  style: CafeText.orderTitle.copyWith(fontSize: 16),
                ),
              ),
              Text(rupiah(subtotal), style: CafeText.menuPrice),
            ],
          ),
          if (options.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(options, style: CafeText.cardSub),
          ],
          if (catatan != null && catatan.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text('"$catatan"', style: CafeText.itemNote),
          ],
          const SizedBox(height: 8),
          Text(
            [
              mode == 'dine_in'
                  ? 'Dine-in${tableKode == null ? '' : ' · Meja $tableKode'}'
                  : 'Takeaway',
              if (elapsed.isNotEmpty) elapsed,
            ].join(' · '),
            style: CafeText.menuMeta,
          ),
        ],
      ),
    );
  }

  Color _itemStatusColor(String status) => switch (status) {
        'masuk' => CafeColors.warnText,
        'sedang_dibuat' => const Color(0xFF1E88E5),
        'siap_diambil' => CafeColors.accent,
        'selesai' => const Color(0xFF2E7D32),
        'dibatalkan' => CafeColors.danger,
        _ => CafeColors.muted,
      };

  String _itemOptionsSummary(Map<String, dynamic> item) {
    final opts = List<Map<String, dynamic>>.from(
      (item['order_item_options'] as List?) ?? [],
    );
    return opts.map((o) {
      final v = o['nama_value_snapshot'] as String? ?? '';
      final d = (o['tambahan_harga_snapshot'] as num?)?.toInt() ?? 0;
      return d == 0 ? v : '$v (+${rupiah(d)})';
    }).join(' · ');
  }

  Widget _buildTimeline({
    required String status,
    required DateTime? paidAt,
    required DateTime? estimasi,
  }) {
    final current = _statusIndex(status);
    return Column(
      children: [
        for (var i = 0; i < _steps.length; i++)
          _timelineRow(
            title: _steps[i].$1,
            sub: _timelineSub(i, paidAt: paidAt, estimasi: estimasi),
            done: i <= current,
            isCurrent: i == current,
            isLast: i == _steps.length - 1,
          ),
      ],
    );
  }

  String _timelineSub(
    int index, {
    required DateTime? paidAt,
    required DateTime? estimasi,
  }) {
    return switch (index) {
      0 => paidAt == null
          ? 'pembayaran berhasil'
          : '${hhmm(paidAt)} · pembayaran berhasil',
      1 => 'bar & dapur mengerjakan',
      2 => estimasi == null
          ? 'tunggu notifikasi'
          : 'Estimasi ${hhmm(estimasi)} · tunggu notifikasi',
      _ => 'dikonfirmasi setelah pesanan diambil',
    };
  }

  Widget _timelineRow({
    required String title,
    required String sub,
    required bool done,
    required bool isCurrent,
    required bool isLast,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: done ? CafeColors.accent : Colors.white,
                border: Border.all(
                  color:
                      done ? CafeColors.accent : CafeColors.border,
                ),
                shape: BoxShape.circle,
              ),
              child: done
                  ? const Icon(Icons.check, size: 13, color: Colors.white)
                  : null,
            ),
            if (!isLast)
              Container(
                width: 2,
                height: 28,
                color: done ? CafeColors.accent : CafeColors.border,
              ),
          ],
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: isCurrent
                      ? CafeText.toggleTitle
                      : CafeText.body,
                ),
                const SizedBox(height: 2),
                Text(sub, style: CafeText.menuMeta),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _statePage({
    required IconData icon,
    required String title,
    required String desc,
    required String buttonLabel,
    required VoidCallback onButton,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: CafeColors.muted),
            const SizedBox(height: 16),
            Text(title, style: CafeText.cardTitle),
            const SizedBox(height: 8),
            Text(desc, style: CafeText.cardSub, textAlign: TextAlign.center),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: onButton,
              style: FilledButton.styleFrom(
                backgroundColor: CafeColors.accent,
              ),
              child: Text(buttonLabel),
            ),
          ],
        ),
      ),
    );
  }
}
