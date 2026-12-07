import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/theme/cafe_design.dart';
import '../../auth/data/auth_repository.dart';
import '../../auth/presentation/widgets/auth_field.dart';

/// Profil saya — mengikuti token desain Figma "Pemrograman-Mobile"
/// (frame Customer · Profil).
///
/// Menampilkan data dari `public.users`, bisa ubah nama & no HP,
/// dan keluar dari akun. Kode member tampil apa adanya (belum ada
/// mekanisme penerbitan kode member di MVP).
class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key, required this.auth});

  final AuthRepository auth;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _profile;
  bool _editing = false;
  bool _saving = false;
  bool _uploadingPhoto = false;
  final _picker = ImagePicker();
  final _namaController = TextEditingController();
  final _noHpController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _namaController.dispose();
    _noHpController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final uid = widget.auth.currentUser?.id;
    if (uid == null) {
      setState(() {
        _loading = false;
        _error = 'Sesi berakhir, silakan masuk lagi.';
      });
      return;
    }
    try {
      final row = await Supabase.instance.client
          .from('users')
          .select('nama, email, no_hp, foto_url, member_code, role, dibuat_pada')
          .eq('id', uid)
          .maybeSingle();
      if (!mounted) return;
      setState(() {
        _loading = false;
        _profile = row;
        _namaController.text = (row?['nama'] as String?) ?? '';
        _noHpController.text = (row?['no_hp'] as String?) ?? '';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
    }
  }

  Future<void> _save() async {
    final uid = widget.auth.currentUser?.id;
    final nama = _namaController.text.trim();
    if (uid == null || nama.isEmpty) {
      setState(() => _error = 'Nama tidak boleh kosong.');
      return;
    }
    setState(() => _saving = true);
    try {
      await Supabase.instance.client.from('users').update({
        'nama': nama,
        'no_hp': _noHpController.text.trim().isEmpty
            ? null
            : _noHpController.text.trim(),
      }).eq('id', uid);
      if (!mounted) return;
      setState(() {
        _saving = false;
        _editing = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profil berhasil diperbarui.')),
      );
      _load();
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal menyimpan profil: $e')),
      );
    }
  }

  Future<void> _pickAndUploadPhoto(ImageSource source) async {
    final uid = widget.auth.currentUser?.id;
    if (uid == null || _uploadingPhoto) return;
    try {
      final picked = await _picker.pickImage(
        source: source,
        maxWidth: 800,
        imageQuality: 85,
        preferredCameraDevice: CameraDevice.front,
      );
      if (picked == null) return;
      setState(() => _uploadingPhoto = true);

      final bytes = await picked.readAsBytes();
      final name = picked.name;
      final ext = name.contains('.') ? name.split('.').last.toLowerCase() : 'jpg';
      final safeExt = const {'jpg', 'jpeg', 'png', 'webp'}.contains(ext)
          ? ext
          : 'jpg';
      final contentType = switch (safeExt) {
        'png' => 'image/png',
        'webp' => 'image/webp',
        _ => 'image/jpeg',
      };
      final path = '$uid/avatar.$safeExt';
      final client = Supabase.instance.client;
      await client.storage.from('profile-photos').uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: contentType, upsert: true),
          );
      final publicUrl = client.storage.from('profile-photos').getPublicUrl(path);
      final versionedUrl =
          '$publicUrl?t=${DateTime.now().millisecondsSinceEpoch}';

      await client
          .from('users')
          .update({'foto_url': versionedUrl})
          .eq('id', uid);

      if (!mounted) return;
      setState(() {
        _uploadingPhoto = false;
        _profile = {...?_profile, 'foto_url': versionedUrl};
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Foto profil berhasil diperbarui.')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _uploadingPhoto = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal mengunggah foto profil: $e')),
      );
    }
  }

  Future<void> _removePhoto() async {
    final uid = widget.auth.currentUser?.id;
    if (uid == null || _uploadingPhoto) return;
    setState(() => _uploadingPhoto = true);
    try {
      await Supabase.instance.client
          .from('users')
          .update({'foto_url': null})
          .eq('id', uid);
      if (!mounted) return;
      setState(() {
        _uploadingPhoto = false;
        _profile = {...?_profile, 'foto_url': null};
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Foto profil dihapus.')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _uploadingPhoto = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal menghapus foto: $e')),
      );
    }
  }

  void _showPhotoOptions() {
    final hasPhoto = ((_profile?['foto_url'] as String?) ?? '').isNotEmpty;
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: const Text('Ambil foto dari Kamera'),
              onTap: () {
                Navigator.of(sheetCtx).pop();
                _pickAndUploadPhoto(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Pilih dari Galeri'),
              onTap: () {
                Navigator.of(sheetCtx).pop();
                _pickAndUploadPhoto(ImageSource.gallery);
              },
            ),
            if (hasPhoto)
              ListTile(
                leading: const Icon(
                  Icons.delete_outline,
                  color: CafeColors.danger,
                ),
                title: const Text(
                  'Hapus foto profil',
                  style: TextStyle(color: CafeColors.danger),
                ),
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  _removePhoto();
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final nama = (_profile?['nama'] as String?) ?? '';
    final email = (_profile?['email'] as String?) ??
        widget.auth.currentUser?.email ??
        '';
    final role = (_profile?['role'] as String?) ?? 'customer';
    final memberCode = (_profile?['member_code'] as String?) ?? '';
    final fotoUrl = (_profile?['foto_url'] as String?) ?? '';
    final initial = nama.isEmpty ? '?' : nama[0].toUpperCase();

    return Scaffold(
      backgroundColor: CafeColors.background,
      appBar: AppBar(
        backgroundColor: CafeColors.background,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: CafeColors.ink),
          onPressed: () => context.canPop() ? context.pop() : context.go('/'),
        ),
        title: Text('Profil saya', style: CafeText.pageTitle),
        centerTitle: false,
        actions: [
          if (!_loading && _profile != null)
            TextButton(
              onPressed: _editing
                  ? null
                  : () => setState(() => _editing = true),
              child: Text('Ubah', style: CafeText.shortcut),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null && _profile == null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('Gagal memuat profil:\n$_error',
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
              : SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                  child: Column(
                    children: [
                      const SizedBox(height: 12),
                      InkWell(
                        onTap: _uploadingPhoto ? null : _showPhotoOptions,
                        customBorder: const CircleBorder(),
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Container(
                              width: 88,
                              height: 88,
                              decoration: const BoxDecoration(
                                color: CafeColors.cream,
                                shape: BoxShape.circle,
                              ),
                              clipBehavior: Clip.antiAlias,
                              alignment: Alignment.center,
                              child: _uploadingPhoto
                                  ? const SizedBox(
                                      width: 24,
                                      height: 24,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: CafeColors.accent,
                                      ),
                                    )
                                  : fotoUrl.isNotEmpty
                                      ? Image.network(
                                          fotoUrl,
                                          width: 88,
                                          height: 88,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, _, _) => Text(
                                            initial,
                                            style: CafeText.greeting,
                                          ),
                                        )
                                      : Text(
                                          initial,
                                          style: CafeText.greeting,
                                        ),
                            ),
                            Positioned(
                              right: 0,
                              bottom: 0,
                              child: Container(
                                width: 28,
                                height: 28,
                                decoration: BoxDecoration(
                                  color: CafeColors.accent,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: CafeColors.background,
                                    width: 2,
                                  ),
                                ),
                                child: const Icon(
                                  Icons.camera_alt_outlined,
                                  size: 14,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Ketuk foto untuk ubah (Kamera / Galeri)',
                        style: CafeText.menuMeta,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        nama.isEmpty ? 'Kamu' : nama,
                        style: CafeText.cardTitle,
                      ),
                      const SizedBox(height: 4),
                      Text(email, style: CafeText.cardSub),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: CafeColors.softGreen,
                          borderRadius: BorderRadius.circular(100),
                        ),
                        child: Text(
                          role == 'customer'
                              ? 'Member'
                              : role[0].toUpperCase() + role.substring(1),
                          style: CafeText.toggleTitle.copyWith(
                            color: CafeColors.accent,
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          border: Border.all(color: CafeColors.border),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: _editing
                            ? Column(
                                children: [
                                  AuthField(
                                    label: 'Nama',
                                    controller: _namaController,
                                    textCapitalization:
                                        TextCapitalization.words,
                                  ),
                                  const SizedBox(height: 16),
                                  AuthField(
                                    label: 'No HP',
                                    controller: _noHpController,
                                    hint: '08xxxxxxxxxx',
                                    keyboardType: TextInputType.phone,
                                  ),
                                  const SizedBox(height: 16),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: OutlinedButton(
                                          onPressed: _saving
                                              ? null
                                              : () => setState(
                                                    () => _editing = false,
                                                  ),
                                          style: OutlinedButton.styleFrom(
                                            foregroundColor: CafeColors.ink,
                                            side: const BorderSide(
                                              color: CafeColors.border,
                                            ),
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                          ),
                                          child: const Text('Batal'),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: ElevatedButton(
                                          onPressed:
                                              _saving ? null : _save,
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor:
                                                CafeColors.accent,
                                            foregroundColor: Colors.white,
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                          ),
                                          child: _saving
                                              ? const SizedBox(
                                                  width: 16,
                                                  height: 16,
                                                  child:
                                                      CircularProgressIndicator(
                                                    strokeWidth: 2,
                                                    color: Colors.white,
                                                  ),
                                                )
                                              : const Text('Simpan'),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              )
                            : Column(
                                children: [
                                  _infoRow('Nama', nama),
                                  const Divider(
                                    color: CafeColors.border,
                                    height: 24,
                                  ),
                                  _infoRow('Email', email),
                                  const Divider(
                                    color: CafeColors.border,
                                    height: 24,
                                  ),
                                  _infoRow(
                                    'No HP',
                                    (_profile?['no_hp'] as String?)
                                            ?.isNotEmpty ==
                                        true
                                        ? _profile!['no_hp'] as String
                                        : 'Belum diisi',
                                  ),
                                  const Divider(
                                    color: CafeColors.border,
                                    height: 24,
                                  ),
                                  _infoRow(
                                    'Kode member',
                                    memberCode.isEmpty
                                        ? 'Belum ada'
                                        : memberCode,
                                  ),
                                ],
                              ),
                      ),
                      const SizedBox(height: 20),
                      SizedBox(
                        height: 50,
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () => widget.auth.signOut(),
                          icon: const Icon(
                            Icons.logout,
                            size: 18,
                            color: CafeColors.danger,
                          ),
                          label: Text(
                            'Keluar',
                            style: CafeText.buttonLabel.copyWith(
                              color: CafeColors.danger,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(
                              color: CafeColors.danger,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 110,
          child: Text(label, style: CafeText.cardSub),
        ),
        Expanded(
          child: Text(
            value,
            style: CafeText.body,
            textAlign: TextAlign.right,
          ),
        ),
      ],
    );
  }
}
