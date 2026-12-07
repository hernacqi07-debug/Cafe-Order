import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/theme/cafe_design.dart';
import '../data/admin_repository.dart';

/// Tambah / edit menu (C2).
///
/// Field: nama, kategori, deskripsi, harga, stasiun (Bar/Dapur),
/// waktu produksi (menit), batas penyimpanan (menit, opsional —
/// kosong = pakai default cafe), foto (URL, opsional), tersedia.
class MenuFormPage extends StatefulWidget {
  const MenuFormPage({super.key, this.menu});

  /// Null = tambah baru; terisi = edit.
  final Map<String, dynamic>? menu;

  @override
  State<MenuFormPage> createState() => _MenuFormPageState();
}

class _MenuFormPageState extends State<MenuFormPage> {
  final _repo = AdminRepository();
  final _picker = ImagePicker();
  final _nama = TextEditingController();
  final _kategori = TextEditingController();
  final _deskripsi = TextEditingController();
  final _harga = TextEditingController();
  final _waktu = TextEditingController();
  final _batasSimpan = TextEditingController();
  final _foto = TextEditingController();

  List<Map<String, dynamic>> _stations = [];
  String? _stationId;
  String? _cafeId;
  Uint8List? _pickedBytes;
  String? _pickedName;
  bool _available = true;
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final m = widget.menu;
    if (m != null) {
      _nama.text = m['nama'] as String? ?? '';
      _kategori.text = m['kategori'] as String? ?? '';
      _deskripsi.text = m['deskripsi'] as String? ?? '';
      _harga.text = (m['harga'] as int? ?? 0).toString();
      _waktu.text = (m['waktu_produksi_menit'] as int? ?? 5).toString();
      _batasSimpan.text =
          (m['batas_penyimpanan_menit'] as int?)?.toString() ?? '';
      _foto.text = m['foto_url'] as String? ?? '';
      _stationId = m['station_id'] as String?;
      _available = m['is_available'] as bool? ?? true;
    } else {
      _waktu.text = '5';
    }
    _load();
  }

  Future<void> _load() async {
    try {
      final cafe = await _repo.fetchCafe();
      final stations = await _repo.fetchStations();
      if (!mounted) return;
      setState(() {
        _cafeId = cafe?['id'] as String?;
        _stations = stations;
        _stationId ??= stations.isNotEmpty
            ? stations.first['id'] as String?
            : null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Gagal memuat: $e';
      });
    }
  }

  Future<void> _pickPhoto() async {
    try {
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1200,
        imageQuality: 85,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      setState(() {
        _pickedBytes = bytes;
        _pickedName = picked.name;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Gagal memilih foto: $e');
    }
  }

  void _clearPhoto() {
    setState(() {
      _pickedBytes = null;
      _pickedName = null;
      _foto.clear();
    });
  }

  Future<void> _save() async {
    final harga = int.tryParse(_harga.text.trim());
    final waktu = int.tryParse(_waktu.text.trim());
    final batasSimpan = _batasSimpan.text.trim().isEmpty
        ? null
        : int.tryParse(_batasSimpan.text.trim());
    if (_nama.text.trim().isEmpty || harga == null || waktu == null) {
      setState(() => _error = 'Isi nama, harga (angka), dan waktu produksi.');
      return;
    }
    if (_stationId == null || _cafeId == null) {
      setState(() => _error = 'Stasiun/cafe belum termuat. Coba lagi.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      var fotoUrl = _foto.text.trim();
      if (_pickedBytes != null) {
        fotoUrl = await _repo.uploadMenuPhoto(
          bytes: _pickedBytes!,
          filename: _pickedName ?? 'menu.jpg',
        );
      }
      await _repo.upsertMenu(
        id: widget.menu?['id'] as String?,
        cafeId: _cafeId!,
        stationId: _stationId!,
        nama: _nama.text,
        deskripsi: _deskripsi.text,
        kategori: _kategori.text,
        harga: harga,
        fotoUrl: fotoUrl,
        waktuProduksiMenit: waktu,
        batasSimpanMenit: batasSimpan,
        isAvailable: _available,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Gagal menyimpan: $e';
      });
    }
  }

  @override
  void dispose() {
    _nama.dispose();
    _kategori.dispose();
    _deskripsi.dispose();
    _harga.dispose();
    _waktu.dispose();
    _batasSimpan.dispose();
    _foto.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.menu != null;
    return Scaffold(
      backgroundColor: CafeColors.background,
      appBar: AppBar(
        backgroundColor: CafeColors.background,
        elevation: 0,
        title: Text(
          isEdit ? 'Edit Menu' : 'Tambah Menu',
          style: CafeText.pageTitle,
        ),
        centerTitle: false,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _field('Nama menu', _nama, hint: 'Kopi Susu Aren'),
                  const SizedBox(height: 16),
                  _field('Kategori', _kategori, hint: 'Kopi'),
                  const SizedBox(height: 16),
                  _field(
                    'Deskripsi',
                    _deskripsi,
                    hint: 'Manis pas, creamy',
                    maxLines: 3,
                  ),
                  const SizedBox(height: 16),
                  _field(
                    'Harga (Rp)',
                    _harga,
                    hint: '22000',
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text('Stasiun', style: CafeText.toggleTitle),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: _stationId,
                    decoration: _decoration(),
                    items: _stations
                        .map(
                          (s) => DropdownMenuItem<String>(
                            value: s['id'] as String,
                            child: Text(s['nama'] as String? ?? ''),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => setState(() => _stationId = v),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: _field(
                          'Waktu produksi (mnt)',
                          _waktu,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _field(
                          'Batas simpan (mnt)',
                          _batasSimpan,
                          hint: 'kosong = default',
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _photoSection(),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Switch(
                        value: _available,
                        activeThumbColor: CafeColors.accent,
                        onChanged: (v) =>
                            setState(() => _available = v),
                      ),
                      Text(
                        _available ? 'Tersedia' : 'Habis',
                        style: CafeText.toggleTitle,
                      ),
                    ],
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _error!,
                      style: CafeText.cardSub
                          .copyWith(color: CafeColors.danger),
                    ),
                  ],
                  const SizedBox(height: 20),
                  SizedBox(
                    height: 50,
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _saving ? null : _save,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: CafeColors.accent,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: _saving
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              isEdit ? 'Simpan perubahan' : 'Tambah menu',
                              style: CafeText.buttonLabel,
                            ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _photoSection() {
    final hasUrl = _foto.text.trim().isNotEmpty;
    final hasPhoto = _pickedBytes != null || hasUrl;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Foto menu (opsional)', style: CafeText.toggleTitle),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: CafeColors.border),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: _pickedBytes != null
                    ? Image.memory(
                        _pickedBytes!,
                        height: 160,
                        width: double.infinity,
                        fit: BoxFit.cover,
                      )
                    : hasUrl
                        ? Image.network(
                            _foto.text.trim(),
                            height: 160,
                            width: double.infinity,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => _photoPlaceholder(
                              'Gagal memuat pratinjau URL foto',
                            ),
                          )
                        : _photoPlaceholder('Belum ada foto dipilih'),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: _saving ? null : _pickPhoto,
                    icon: const Icon(Icons.photo_library_outlined, size: 18),
                    label: Text(hasPhoto ? 'Ganti foto' : 'Pilih foto'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: CafeColors.accent,
                      side: const BorderSide(color: CafeColors.accent),
                    ),
                  ),
                  if (hasPhoto) ...[
                    const SizedBox(width: 8),
                    TextButton.icon(
                      onPressed: _saving ? null : _clearPhoto,
                      icon: const Icon(
                        Icons.delete_outline,
                        size: 18,
                        color: CafeColors.danger,
                      ),
                      label: Text(
                        'Hapus',
                        style: CafeText.cardSub.copyWith(
                          color: CafeColors.danger,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _foto,
                keyboardType: TextInputType.url,
                style: CafeText.body,
                onChanged: (_) {
                  if (_pickedBytes != null) {
                    setState(() {
                      _pickedBytes = null;
                      _pickedName = null;
                    });
                  } else {
                    setState(() {});
                  }
                },
                decoration: _decoration(
                  hint: 'Atau tempel URL foto (https://...)',
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _photoPlaceholder(String label) {
    return Container(
      height: 120,
      width: double.infinity,
      color: CafeColors.background,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.add_photo_alternate_outlined,
            size: 32,
            color: CafeColors.muted,
          ),
          const SizedBox(height: 6),
          Text(label, style: CafeText.cardSub),
        ],
      ),
    );
  }

  Widget _field(
    String label,
    TextEditingController controller, {
    String? hint,
    int maxLines = 1,
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: CafeText.toggleTitle),
        const SizedBox(height: 8),
        TextField(
          controller: controller,
          maxLines: maxLines,
          keyboardType: keyboardType,
          inputFormatters: inputFormatters,
          style: CafeText.body,
          decoration: _decoration(hint: hint),
        ),
      ],
    );
  }

  InputDecoration _decoration({String? hint}) {
    return InputDecoration(
      hintText: hint,
      hintStyle: CafeText.searchHint,
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: CafeColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: CafeColors.border),
      ),
    );
  }
}
