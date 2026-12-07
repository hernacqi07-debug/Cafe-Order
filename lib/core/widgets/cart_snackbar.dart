import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../theme/cafe_design.dart';

/// Menampilkan notifikasi keranjang yang sesuai tema aplikasi, otomatis
/// hilang, dan aman diklik meskipun layar asal sudah ditutup (pop).
void showCartAddedSnackBar(BuildContext context, String menuName) {
  final messenger = ScaffoldMessenger.of(context);
  final router = GoRouter.of(context);

  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      behavior: SnackBarBehavior.floating,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
      ),
      backgroundColor: CafeColors.accent,
      duration: const Duration(seconds: 2),
      dismissDirection: DismissDirection.horizontal,
      content: Row(
        children: [
          const Icon(
            Icons.shopping_bag_outlined,
            color: Colors.white,
            size: 18,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '$menuName masuk keranjang',
              style: CafeText.buttonLabel.copyWith(
                fontSize: 13,
                color: Colors.white,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
      action: SnackBarAction(
        label: 'Keranjang',
        textColor: CafeColors.cream,
        onPressed: () {
          messenger.hideCurrentSnackBar();
          router.push('/cart');
        },
      ),
    ),
  );
}
