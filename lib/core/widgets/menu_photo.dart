import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

/// Menampilkan foto menu dari URL (`http/https`), `data:image/...;base64,...`,
/// atau fallback aset lokal sesuai kategori & ketersediaan.
class MenuPhoto extends StatelessWidget {
  const MenuPhoto({
    super.key,
    required this.fotoUrl,
    required this.kategori,
    required this.available,
    this.height = 126,
    this.width = double.infinity,
    this.fit = BoxFit.cover,
  });

  final String? fotoUrl;
  final String? kategori;
  final bool available;
  final double height;
  final double? width;
  final BoxFit fit;

  String get _fallbackAsset => !available
      ? 'assets/images/menu_unavailable.jpg'
      : kategori == 'Kopi'
          ? 'assets/images/menu_coffee.jpg'
          : 'assets/images/menu_food.jpg';

  static Uint8List? tryDecodeDataUri(String? url) {
    if (url == null || !url.startsWith('data:image/')) return null;
    final comma = url.indexOf(',');
    if (comma == -1) return null;
    try {
      return base64Decode(url.substring(comma + 1));
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final url = fotoUrl?.trim();
    if (url != null && url.isNotEmpty) {
      final bytes = tryDecodeDataUri(url);
      if (bytes != null) {
        return Image.memory(
          bytes,
          height: height,
          width: width,
          fit: fit,
          errorBuilder: (_, _, _) => Image.asset(
            _fallbackAsset,
            height: height,
            width: width,
            fit: fit,
          ),
        );
      }
      return Image.network(
        url,
        height: height,
        width: width,
        fit: fit,
        errorBuilder: (_, _, _) => Image.asset(
          _fallbackAsset,
          height: height,
          width: width,
          fit: fit,
        ),
      );
    }
    return Image.asset(
      _fallbackAsset,
      height: height,
      width: width,
      fit: fit,
    );
  }
}
