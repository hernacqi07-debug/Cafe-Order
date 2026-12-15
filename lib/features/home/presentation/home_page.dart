import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../config/app_config.dart';
import '../../../core/theme/cafe_design.dart';
import '../../../core/widgets/cafe_bottom_nav.dart';
import '../../../core/widgets/cart_snackbar.dart';
import '../../../core/widgets/menu_photo.dart';
import '../../assistant/presentation/menu_assistant_sheet.dart';
import '../../auth/data/auth_repository.dart';
import '../../cart/cart_controller.dart';
import '../../order/data/table_repository.dart';
import '../../order/data/table_session.dart';

/// Beranda customer sesuai desain Figma "Pemrograman-Mobile"
/// (frame Customer · Beranda).
///
/// Data live dari Supabase: nama cafe + nama user, jumlah meja kosong,
/// daftar menu (termasuk yang habis), pesanan aktif, dan status langganan
/// notifikasi meja. Keranjang disimpan di [CartController].
class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.config,
    required this.auth,
    required this.cart,
    required this.tables,
  });

  final AppConfig config;
  final AuthRepository auth;
  final CartController cart;

  /// Meja yang sedang terhubung (dipulihkan dari DB saat aplikasi dibuka).
  final TableSession tables;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  static const _filters = ['Semua', 'Kopi', 'Non-kopi', 'Makanan'];

  final _scrollController = ScrollController();
  final _menuSectionKey = GlobalKey();
  final _searchController = TextEditingController();
  Timer? _orderRefreshTimer;

  bool _loading = true;
  String? _menusError;
  String _cafeName = '';
  String _userName = '';
  String _userPhotoUrl = '';
  List<Map<String, dynamic>> _menus = [];
  int? _freeTables;
  Map<String, dynamic>? _activeOrder;
  bool _notifyMe = false;

  String _query = '';
  String _filter = 'Semua';

  @override
  void initState() {
    super.initState();
    _cafeName = widget.config.cafeName;
    _load();
    _orderRefreshTimer = Timer.periodic(
      const Duration(seconds: 15),
      (_) => _refreshActiveOrder(),
    );
  }

  @override
  void dispose() {
    _orderRefreshTimer?.cancel();
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _refreshActiveOrder() async {
    final uid = widget.auth.currentUser?.id;
    if (uid == null || !mounted) return;
    final order = await _guard(
      Supabase.instance.client
          .from('orders')
          .select(
            'kode, mode, status, waktu_pesan, estimasi_siap_pada, '
            'tables(kode), order_items(nama_snapshot, jumlah, status, catatan, '
            'order_item_options(nama_opsi_snapshot, nama_value_snapshot))',
          )
          .eq('user_id', uid)
          .inFilter('status', const [
            'masuk',
            'sedang_dibuat',
            'siap_diambil',
          ])
          .order('dibuat_pada', ascending: false)
          .limit(1)
          .maybeSingle(),
    );
    if (!mounted) return;
    setState(() => _activeOrder = order);
  }

  Future<T?> _guard<T>(Future<T> future) async {
    try {
      return await future;
    } catch (_) {
      return null;
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _menusError = null;
    });
    final client = Supabase.instance.client;
    final uid = widget.auth.currentUser?.id;

    List<Map<String, dynamic>> menus = [];
    String? menusError;
    try {
      final res = await client
          .from('menus')
          .select(
            'id, nama, deskripsi, kategori, harga, foto_url, '
            'waktu_produksi_menit, is_available, station_id, stations(nama), '
            'menu_options(id, nama, tipe, wajib, urutan, '
            'menu_option_values(id, nama, tambahan_harga, tambahan_waktu_menit))',
          )
          .order('kategori')
          .order('nama');
      menus = List<Map<String, dynamic>>.from(res);
    } catch (e) {
      menusError = '$e';
    }

    final results = await Future.wait([
      _guard(
        client.from('cafes').select('nama').limit(1).maybeSingle(),
      ),
      uid == null
          ? Future<Map<String, dynamic>?>.value()
          : _guard(
              client
                  .from('users')
                  .select('nama, foto_url')
                  .eq('id', uid)
                  .maybeSingle(),
            ),
      _guard(client.from('tables').select('status')),
      uid == null
          ? Future<Map<String, dynamic>?>.value()
          : _guard(
              client
                  .from('orders')
                  .select(
                    'kode, mode, status, waktu_pesan, estimasi_siap_pada, '
                    'tables(kode), order_items(nama_snapshot, jumlah, status, catatan, '
                    'order_item_options(nama_opsi_snapshot, nama_value_snapshot))',
                  )
                  .eq('user_id', uid)
                  .inFilter('status', const [
                    'masuk',
                    'sedang_dibuat',
                    'siap_diambil',
                  ])
                  .order('dibuat_pada', ascending: false)
                  .limit(1)
                  .maybeSingle(),
            ),
      uid == null
          ? Future<Map<String, dynamic>?>.value()
          : _guard(
              client
                  .from('table_notifications')
                  .select('id')
                  .eq('user_id', uid)
                  .eq('aktif', true)
                  .maybeSingle(),
            ),
      // Pulihkan sesi meja: kalau user masih menempati meja di DB,
      // hubungkan lagi sesi in-memory-nya.
      uid == null || widget.tables.hasTable
          ? Future<Map<String, dynamic>?>.value()
          : _guard(TableRepository().fetchOccupiedByUser(uid)),
    ]);

    if (!mounted) return;
    final cafeRow = results[0] as Map<String, dynamic>?;
    final profileRow = results[1] as Map<String, dynamic>?;
    final tables = results[2] as List?;
    final order = results[3] as Map<String, dynamic>?;
    final notifyRow = results[4] as Map<String, dynamic>?;
    final occupiedTable = results[5] as Map<String, dynamic>?;

    // Pulihkan sesi meja yang masih ditempati user ini.
    if (occupiedTable != null && !widget.tables.hasTable) {
      widget.tables.link(
        tableId: occupiedTable['id'] as String,
        tableKode: occupiedTable['kode'] as String? ?? '',
      );
    }

    final email = widget.auth.currentUser?.email ?? '';
    var displayName = (profileRow?['nama'] as String?)?.trim() ?? '';
    if (displayName.isEmpty && email.contains('@')) {
      final prefix = email.split('@').first;
      displayName =
          prefix.isEmpty ? '' : prefix[0].toUpperCase() + prefix.substring(1);
    }

    setState(() {
      _loading = false;
      _menus = menus;
      _menusError = menusError;
      if ((cafeRow?['nama'] as String?)?.isNotEmpty == true) {
        _cafeName = cafeRow!['nama'] as String;
      }
      _userName = displayName;
      _userPhotoUrl = (profileRow?['foto_url'] as String?)?.trim() ?? '';
      _freeTables = tables
          ?.where((t) => (t as Map)['status'] == 'kosong')
          .length;
      _activeOrder = order;
      _notifyMe = notifyRow != null;
    });
  }

  String _greetingWord() {
    final hour = DateTime.now().hour;
    if (hour < 11) return 'SELAMAT PAGI';
    if (hour < 15) return 'SELAMAT SIANG';
    if (hour < 19) return 'SELAMAT SORE';
    return 'SELAMAT MALAM';
  }

  String _hhmm(DateTime dt) =>
      '${dt.hour.toString().padLeft(2, '0')}:'
      '${dt.minute.toString().padLeft(2, '0')}';

  String _rupiah(int value) {
    final s = value.toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      final rev = s.length - 1 - i;
      buf.write(s[rev]);
      if (i % 3 == 2 && i != s.length - 1) buf.write('.');
    }
    return 'Rp${buf.toString().split('').reversed.join()}';
  }

  String _orderStatusLabel(String status) {
    return switch (status) {
      'menunggu_bayar' => 'Menunggu Bayar',
      'masuk' => 'Masuk',
      'sedang_dibuat' => 'Sedang Dibuat',
      'siap_diambil' => 'Siap Diambil',
      'selesai' => 'Selesai',
      'dibatalkan' => 'Dibatalkan',
      _ => status,
    };
  }

  bool _matchesFilter(Map<String, dynamic> menu) {
    final kategori = menu['kategori'] as String?;
    return switch (_filter) {
      'Kopi' => kategori == 'Kopi',
      'Non-kopi' =>
        kategori != null &&
            kategori != 'Kopi' &&
            !{'Makanan', 'Roti', 'Snack'}.contains(kategori),
      'Makanan' => {'Makanan', 'Roti', 'Snack'}.contains(kategori),
      _ => true,
    };
  }

  List<Map<String, dynamic>> get _visibleMenus {
    final q = _query.trim().toLowerCase();
    return _menus.where((m) {
      if (!_matchesFilter(m)) return false;
      if (q.isEmpty) return true;
      return (m['nama'] as String? ?? '').toLowerCase().contains(q);
    }).toList();
  }

  Future<void> _onNotifyChanged(bool value) async {
    final previous = _notifyMe;
    setState(() => _notifyMe = value);
    final uid = widget.auth.currentUser?.id;
    if (uid == null) return;
    final client = Supabase.instance.client;
    try {
      if (value) {
        final existing = await client
            .from('table_notifications')
            .select('id')
            .eq('user_id', uid)
            .order('diminta_pada', ascending: false)
            .limit(1)
            .maybeSingle();
        if (existing == null) {
          await client.from('table_notifications').insert({'user_id': uid});
        } else {
          await client
              .from('table_notifications')
              .update({'aktif': true})
              .eq('id', existing['id']);
        }
      } else {
        await client
            .from('table_notifications')
            .update({'aktif': false})
            .eq('user_id', uid)
            .eq('aktif', true);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _notifyMe = previous);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal menyimpan preferensi: $e')),
      );
    }
  }

  Future<void> _onPlusMenuTap(Map<String, dynamic> menu) async {
    final rawOptions = List<Map<String, dynamic>>.from(
      (menu['menu_options'] as List?) ?? [],
    );
    rawOptions.sort((a, b) =>
        ((a['urutan'] as num?)?.toInt() ?? 0)
            .compareTo((b['urutan'] as num?)?.toInt() ?? 0));

    if (rawOptions.isEmpty) {
      widget.cart.add(
        menuId: menu['id'] as String,
        nama: menu['nama'] as String? ?? '-',
        harga: (menu['harga'] as num?)?.toInt() ?? 0,
        stationId: menu['station_id'] as String? ?? '',
        stationName: (menu['stations'] is Map)
            ? (menu['stations'] as Map)['nama'] as String? ?? ''
            : '',
        kategori: menu['kategori'] as String? ?? '',
        waktuProduksiMenit:
            (menu['waktu_produksi_menit'] as num?)?.toInt() ?? 5,
      );
      if (!mounted) return;
      showCartAddedSnackBar(context, menu['nama'] as String? ?? 'Menu');
      return;
    }

    final single = <String, String>{};
    final multi = <String, Set<String>>{};
    for (final opt in rawOptions) {
      final optId = opt['id'] as String;
      final tipe = opt['tipe'] as String? ?? 'single';
      final wajib = opt['wajib'] as bool? ?? false;
      final vals = List<Map<String, dynamic>>.from(
        (opt['menu_option_values'] as List?) ?? [],
      );
      if (tipe == 'single' && wajib && vals.isNotEmpty) {
        single[optId] = vals.first['id'] as String;
      }
      if (tipe != 'single') {
        multi[optId] = <String>{};
      }
    }

    final noteCtrl = TextEditingController();
    int qty = 1;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: CafeColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) {
          final basePrice = (menu['harga'] as num?)?.toInt() ?? 0;
          var extraPrice = 0;
          final chosenOptions = <CartOption>[];

          for (final opt in rawOptions) {
            final optId = opt['id'] as String;
            final optName = opt['nama'] as String? ?? '';
            final tipe = opt['tipe'] as String? ?? 'single';
            final vals = List<Map<String, dynamic>>.from(
              (opt['menu_option_values'] as List?) ?? [],
            );
            if (tipe == 'single') {
              final valId = single[optId];
              if (valId != null) {
                final v = vals.firstWhere(
                  (e) => e['id'] == valId,
                  orElse: () => <String, dynamic>{},
                );
                if (v.isNotEmpty) {
                  final add = (v['tambahan_harga'] as num?)?.toInt() ?? 0;
                  extraPrice += add;
                  chosenOptions.add(CartOption(
                    optionId: optId,
                    optionName: optName,
                    valueId: valId,
                    valueName: v['nama'] as String? ?? '',
                    tambahanHarga: add,
                  ));
                }
              }
            } else {
              final picked = multi[optId] ?? <String>{};
              for (final v in vals) {
                if (picked.contains(v['id'])) {
                  final add = (v['tambahan_harga'] as num?)?.toInt() ?? 0;
                  extraPrice += add;
                  chosenOptions.add(CartOption(
                    optionId: optId,
                    optionName: optName,
                    valueId: v['id'] as String,
                    valueName: v['nama'] as String? ?? '',
                    tambahanHarga: add,
                  ));
                }
              }
            }
          }

          final unitPrice = basePrice + extraPrice;
          return SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                16,
                20,
                MediaQuery.of(sheetCtx).viewInsets.bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: CafeColors.border,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Custom ${menu['nama'] ?? 'Menu'}',
                      style: CafeText.cardTitle.copyWith(fontSize: 20),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Pilih varian & tambahan sesuai selera.',
                      style: CafeText.cardSub,
                    ),
                    const SizedBox(height: 16),
                    for (final opt in rawOptions) ...[
                      Row(
                        children: [
                          Text(
                            opt['nama'] as String? ?? '',
                            style: CafeText.toggleTitle,
                          ),
                          const SizedBox(width: 6),
                          if (opt['wajib'] as bool? ?? false)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: CafeColors.softGreen,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                'Wajib',
                                style: CafeText.menuMeta.copyWith(
                                  color: CafeColors.accent,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final v in List<Map<String, dynamic>>.from(
                            (opt['menu_option_values'] as List?) ?? [],
                          ))
                            Builder(builder: (_) {
                              final optId = opt['id'] as String;
                              final valId = v['id'] as String;
                              final tipe = opt['tipe'] as String? ?? 'single';
                              final add =
                                  (v['tambahan_harga'] as num?)?.toInt() ?? 0;
                              final selected = tipe == 'single'
                                  ? single[optId] == valId
                                  : (multi[optId]?.contains(valId) ?? false);
                              final label = add == 0
                                  ? (v['nama'] as String? ?? '')
                                  : '${v['nama']} (+${_rupiah(add)})';
                              return ChoiceChip(
                                label: Text(label),
                                selected: selected,
                                selectedColor: CafeColors.accent,
                                backgroundColor: Colors.white,
                                side: BorderSide(
                                  color: selected
                                      ? CafeColors.accent
                                      : CafeColors.border,
                                ),
                                labelStyle: TextStyle(
                                  fontSize: 12,
                                  color:
                                      selected ? Colors.white : CafeColors.ink,
                                ),
                                onSelected: (_) {
                                  setSheetState(() {
                                    if (tipe == 'single') {
                                      single[optId] = valId;
                                    } else {
                                      final set =
                                          multi.putIfAbsent(optId, () => {});
                                      if (!set.remove(valId)) set.add(valId);
                                    }
                                  });
                                },
                              );
                            }),
                        ],
                      ),
                      const SizedBox(height: 14),
                    ],
                    TextField(
                      controller: noteCtrl,
                      decoration: InputDecoration(
                        hintText: 'Catatan tambahan (opsional)',
                        hintStyle: CafeText.cardSub,
                        filled: true,
                        fillColor: Colors.white,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide:
                              const BorderSide(color: CafeColors.border),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide:
                              const BorderSide(color: CafeColors.border),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        IconButton(
                          onPressed: qty > 1
                              ? () => setSheetState(() => qty--)
                              : null,
                          icon: const Icon(Icons.remove_circle_outline),
                        ),
                        Text('$qty', style: CafeText.toggleTitle),
                        IconButton(
                          onPressed: () => setSheetState(() => qty++),
                          icon: const Icon(Icons.add_circle_outline),
                        ),
                        const Spacer(),
                        ElevatedButton(
                          onPressed: () {
                            widget.cart.addLine(
                              menuId: menu['id'] as String,
                              nama: menu['nama'] as String? ?? '-',
                              hargaSatuan: unitPrice,
                              stationId: menu['station_id'] as String? ?? '',
                              stationName: (menu['stations'] is Map)
                                  ? (menu['stations'] as Map)['nama']
                                          as String? ??
                                      ''
                                  : '',
                              kategori: menu['kategori'] as String? ?? '',
                              waktuProduksiMenit:
                                  (menu['waktu_produksi_menit'] as num?)
                                          ?.toInt() ??
                                      5,
                              qty: qty,
                              catatan: noteCtrl.text.trim(),
                              options: chosenOptions,
                            );
                            Navigator.of(sheetCtx).pop();
                            if (!mounted) return;
                            showCartAddedSnackBar(
                              context,
                              menu['nama'] as String? ?? 'Menu',
                            );
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: CafeColors.accent,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 12,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: Text(
                            'Tambah · ${_rupiah(unitPrice * qty)}',
                            style: CafeText.buttonLabel,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    noteCtrl.dispose();
  }

  void _showProfileSheet() {
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.person_outline),
              title: const Text('Profil saya'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                context.push('/profile');
              },
            ),
            ListTile(
              leading: const Icon(Icons.receipt_long_outlined),
              title: const Text('Riwayat transaksi'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                context.push('/history');
              },
            ),
            ListTile(
              leading: const Icon(Icons.logout, color: Colors.red),
              title: const Text(
                'Keluar',
                style: TextStyle(color: Colors.red),
              ),
              onTap: () {
                Navigator.of(sheetContext).pop();
                widget.auth.signOut();
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _menuPhoto(Map<String, dynamic> menu) {
    return MenuPhoto(
      fotoUrl: menu['foto_url'] as String?,
      kategori: menu['kategori'] as String?,
      available: menu['is_available'] as bool? ?? true,
      height: 126,
    );
  }

  Widget _menuCard(Map<String, dynamic> menu) {
    final available = menu['is_available'] as bool? ?? true;
    final station = (menu['stations'] is Map)
        ? (menu['stations'] as Map)['nama'] as String? ?? ''
        : '';
    final minutes = (menu['waktu_produksi_menit'] as num?)?.toInt() ?? 5;
    final options = List<Map<String, dynamic>>.from(
      (menu['menu_options'] as List?) ?? [],
    );
    final customSummary = options
        .map((o) => o['nama'] as String? ?? '')
        .where((n) => n.isNotEmpty)
        .join(', ');
    return Opacity(
      opacity: available ? 1 : 0.6,
      child: InkWell(
        onTap: available
            ? () => context.push('/menu/${menu['id']}')
            : null,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: CafeColors.border),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: _menuPhoto(menu),
              ),
              const SizedBox(height: 9),
              Text(
                menu['nama'] as String? ?? '-',
                style: CafeText.menuName,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Text(
                '$station · ±$minutes menit',
                style: CafeText.menuMeta,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (customSummary.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  'Custom: $customSummary',
                  style: CafeText.menuMeta.copyWith(
                    color: CafeColors.accent,
                    fontSize: 10,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              const SizedBox(height: 9),
              Row(
                children: [
                  Text(
                    _rupiah((menu['harga'] as num?)?.toInt() ?? 0),
                    style: CafeText.menuPrice,
                  ),
                  const Spacer(),
                  if (available)
                    InkWell(
                      onTap: () => _onPlusMenuTap(menu),
                      borderRadius: BorderRadius.circular(13),
                      child: const Icon(
                        Icons.add_circle_outline,
                        size: 25,
                        color: CafeColors.ink,
                      ),
                    )
                  else
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: CafeColors.background,
                        borderRadius: BorderRadius.circular(100),
                      ),
                      child: Text(
                        'Habis',
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: CafeColors.muted,
                        ),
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CafeColors.background,
      body: SafeArea(
        top: true,
        bottom: false,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _menusError != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Gagal memuat menu:\n$_menusError',
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 16),
                          FilledButton(
                            onPressed: _load,
                            child: const Text('Coba lagi'),
                          ),
                        ],
                      ),
                    ),
                  )
                : SingleChildScrollView(
                    controller: _scrollController,
                    padding:
                        const EdgeInsets.fromLTRB(24, 24, 24, 88),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildGreeting(),
                        const SizedBox(height: 20),
                        _buildPromo(),
                        const SizedBox(height: 10),
                        _buildPromoDots(),
                        const SizedBox(height: 20),
                        _buildTableCard(),
                        const SizedBox(height: 20),
                        _buildMenuSection(),
                      ],
                    ),
                  ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => showMenuAssistantSheet(
          context,
          cafeName: _cafeName,
        ),
        tooltip: 'Asisten Menu AI',
        backgroundColor: CafeColors.accent,
        foregroundColor: Colors.white,
        shape: const CircleBorder(),
        elevation: 4,
        child: const Icon(Icons.auto_awesome),
      ),
      bottomNavigationBar: const CafeBottomNav(currentIndex: 0),
    );
  }

  Widget _buildGreeting() {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${_cafeName.toUpperCase()} · ${_greetingWord()}',
                style: CafeText.eyebrow(),
              ),
              const SizedBox(height: 3),
              Text('Halo, ${_userName.isEmpty ? 'Kamu' : _userName}.',
                  style: CafeText.greeting),
            ],
          ),
        ),
        const SizedBox(width: 12),
        _circleButton(
          Icons.refresh,
          Colors.white,
          _load,
        ),
        const SizedBox(width: 8),
        ListenableBuilder(
          listenable: widget.cart,
          builder: (context, _) {
            final count = widget.cart.totalItems;
            return Stack(
              clipBehavior: Clip.none,
              children: [
                _circleButton(
                  Icons.shopping_bag_outlined,
                  Colors.white,
                  () => context.push('/cart'),
                ),
                if (count > 0)
                  Positioned(
                    right: -2,
                    top: -2,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: CafeColors.accent,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '$count',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(width: 8),
        _circleButton(
          Icons.receipt_long_outlined,
          Colors.white,
          () => context.push('/history'),
        ),
        const SizedBox(width: 8),
        _userPhotoUrl.isNotEmpty
            ? InkWell(
                onTap: _showProfileSheet,
                customBorder: const CircleBorder(),
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: const BoxDecoration(
                    color: CafeColors.cream,
                    shape: BoxShape.circle,
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Image.network(
                    _userPhotoUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const Icon(
                      Icons.person_outline,
                      size: 20,
                      color: CafeColors.ink,
                    ),
                  ),
                ),
              )
            : _circleButton(
                Icons.person_outline,
                CafeColors.cream,
                _showProfileSheet,
              ),
      ],
    );
  }

  Widget _circleButton(
    IconData icon,
    Color bg,
    VoidCallback onTap,
  ) {
    return InkWell(
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
        child: Icon(icon, size: 20, color: CafeColors.ink),
      ),
    );
  }

  Widget _buildPromo() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Container(
        height: 252,
        width: double.infinity,
        color: CafeColors.cream,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(
              'assets/images/promo_coffee.jpg',
              fit: BoxFit.cover,
            ),
            Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('JEDA YANG KAMU BUTUHKAN',
                      style: CafeText.promoEyebrow),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: 195,
                    child: Text('Kopi enak.\nHari hangat.',
                        style: CafeText.promoTitle),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: 170,
                    child: Text(
                      'Racikan favorit, dibuat segar untuk setiap cerita.',
                      style: CafeText.promoDesc,
                    ),
                  ),
                  const Spacer(),
                  InkWell(
                    onTap: () => Scrollable.ensureVisible(
                      _menuSectionKey.currentContext!,
                      duration: const Duration(milliseconds: 400),
                    ),
                    child: Text('Lihat menu  →', style: CafeText.promoLink),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPromoDots() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 20,
          height: 5,
          decoration: BoxDecoration(
            color: CafeColors.accent,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 5),
        _dot(),
        const SizedBox(width: 5),
        _dot(),
      ],
    );
  }

  Widget _dot() {
    return Container(
      width: 5,
      height: 5,
      decoration: BoxDecoration(
        color: CafeColors.border,
        borderRadius: BorderRadius.circular(3),
      ),
    );
  }

  Widget _buildTableCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: CafeColors.border),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _freeTables == null
                ? 'Meja tersedia'
                : '±$_freeTables meja tersedia',
            style: CafeText.cardTitle,
          ),
          const SizedBox(height: 4),
          Text(
            'Pembaruan ${_hhmm(DateTime.now())} · perkiraan, bukan jaminan',
            style: CafeText.cardSub,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Kabari saya kalau ada meja',
                        style: CafeText.toggleTitle),
                    const SizedBox(height: 4),
                    Text('Notifikasi saja, bukan reservasi.',
                        style: CafeText.toggleSub),
                  ],
                ),
              ),
              Switch(
                value: _notifyMe,
                activeThumbColor: CafeColors.accent,
                onChanged: _onNotifyChanged,
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 50,
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () => context.push('/scan'),
              icon: const Icon(Icons.qr_code_scanner, size: 18),
              label: Text('Scan QR meja untuk dine-in',
                  style: CafeText.buttonLabel),
              style: ElevatedButton.styleFrom(
                backgroundColor: CafeColors.accent,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMenuSection() {
    final visible = _visibleMenus;
    final rows = <List<Map<String, dynamic>>>[];
    for (var i = 0; i < visible.length; i += 2) {
      rows.add(visible.sublist(
        i,
        i + 2 > visible.length ? visible.length : i + 2,
      ));
    }
    return Column(
      key: _menuSectionKey,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text('Mau pesan apa?', style: CafeText.sectionTitle),
            const Spacer(),
            IconButton(
              tooltip: 'Notifikasi',
              icon: const Icon(
                Icons.notifications_outlined,
                color: CafeColors.ink,
              ),
              onPressed: () => context.push('/notifications'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          height: 46,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: CafeColors.border),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              const Icon(Icons.search, size: 18, color: CafeColors.muted),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _searchController,
                  onChanged: (v) => setState(() => _query = v),
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: CafeColors.ink,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Cari kopi, makanan, atau favoritmu',
                    hintStyle: CafeText.searchHint,
                    border: InputBorder.none,
                    isDense: true,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          children: [
            for (final f in _filters)
              InkWell(
                onTap: () => setState(() => _filter = f),
                borderRadius: BorderRadius.circular(100),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color:
                        _filter == f ? CafeColors.accent : Colors.white,
                    border: _filter == f
                        ? null
                        : Border.all(color: CafeColors.border),
                    borderRadius: BorderRadius.circular(100),
                  ),
                  child: Text(
                    f,
                    style: _filter == f
                        ? CafeText.chipActive
                        : CafeText.chipInactive,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        if (visible.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: Text(
                'Tidak ada menu yang cocok.',
                style: CafeText.cardSub,
              ),
            ),
          )
        else
          for (final row in rows) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: _menuCard(row[0])),
                const SizedBox(width: 12),
                Expanded(
                  child: row.length > 1
                      ? _menuCard(row[1])
                      : const SizedBox.shrink(),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
        if (_activeOrder != null) ...[
          const SizedBox(height: 8),
          _buildActiveOrder(),
          const SizedBox(height: 20),
        ],
        ListenableBuilder(
          listenable: widget.cart,
          builder: (context, _) {
            if (widget.cart.isEmpty) return const SizedBox.shrink();
            return Column(
              children: [
                SizedBox(
                  height: 50,
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () => context.push('/cart'),
                    icon: const Icon(Icons.shopping_bag_outlined, size: 18),
                    label: Text(
                      'Keranjang · ${widget.cart.totalItems} item    '
                      '${_rupiah(widget.cart.totalPrice)}',
                      style: CafeText.buttonLabel,
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: CafeColors.accent,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
              ],
            );
          },
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            InkWell(
              onTap: () => context.push('/history'),
              child: Text('Riwayat transaksi →', style: CafeText.shortcut),
            ),
            InkWell(
              onTap: () => context.push('/profile'),
              child: Text('Profil saya →', style: CafeText.shortcut),
            ),
          ],
        ),
      ],
    );
  }

  Color _orderStatusColor(String status) => switch (status) {
        'masuk' => CafeColors.warnText,
        'sedang_dibuat' => const Color(0xFF1E88E5),
        'siap_diambil' => CafeColors.accent,
        'selesai' => const Color(0xFF2E7D32),
        'dibatalkan' => CafeColors.danger,
        _ => CafeColors.muted,
      };

  Widget _buildActiveOrder() {
    final order = _activeOrder!;
    final kode = order['kode'] as String? ?? '-';
    final rawStatus = order['status'] as String? ?? '';
    final status = _orderStatusLabel(rawStatus);
    final statusColor = _orderStatusColor(rawStatus);
    final mode = order['mode'] as String? ?? '';
    final tableKode = (order['tables'] is Map)
        ? (order['tables'] as Map)['kode'] as String? ?? ''
        : '';
    final waktuRaw = order['waktu_pesan'] as String?;
    final waktuPesan =
        waktuRaw == null ? null : DateTime.tryParse(waktuRaw)?.toLocal();
    final estimasiRaw = order['estimasi_siap_pada'] as String?;
    final estimasi = estimasiRaw == null
        ? null
        : DateTime.tryParse(estimasiRaw)?.toLocal();
    final items = List<Map<String, dynamic>>.from(
      (order['order_items'] as List?) ?? [],
    );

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
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    status,
                    style: CafeText.menuMeta.copyWith(
                      color: statusColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const Spacer(),
                Text(
                  waktuPesan == null ? '' : _hhmm(waktuPesan),
                  style: CafeText.menuMeta,
                ),
              ],
            ),
            if (items.isNotEmpty) ...[
              const SizedBox(height: 8),
              for (final it in items) ...[
                Text(
                  '${it['nama_snapshot'] ?? '-'} × ${it['jumlah'] ?? 1}',
                  style: CafeText.orderTitle.copyWith(fontSize: 15),
                ),
                if ((it['order_item_options'] as List?)?.isNotEmpty == true) ...[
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
                if ((it['catatan'] as String?)?.isNotEmpty == true) ...[
                  const SizedBox(height: 2),
                  Text('"${it['catatan']}"', style: CafeText.itemNote),
                ],
                const SizedBox(height: 4),
              ],
            ],
            const SizedBox(height: 4),
            Text(
              [
                mode == 'dine_in'
                    ? 'Dine-in${tableKode.isNotEmpty ? ' · Meja $tableKode' : ''}'
                    : 'Takeaway',
                estimasi == null
                    ? 'Lacak pesanan →'
                    : 'Siap sekitar ${_hhmm(estimasi)} · Lacak →',
              ].join(' · '),
              style: CafeText.menuMeta,
            ),
          ],
        ),
      ),
    );
  }
}
