import 'package:flutter/material.dart';

import '../../../../core/theme/cafe_design.dart';

/// Banner foto di bagian atas halaman Masuk/Daftar yang bisa di-slide.
/// Setiap slide menampilkan satu foto secara penuh dan rapi.
class AuthBrandSlider extends StatefulWidget {
  const AuthBrandSlider({super.key});

  @override
  State<AuthBrandSlider> createState() => _AuthBrandSliderState();
}

class _AuthBrandSliderState extends State<AuthBrandSlider> {
  static const _images = [
    'assets/images/brand_starbucks.jpg',
    'assets/images/brand_tomoro.jpg',
    'assets/images/brand_kopi_kenangan.jpg',
  ];

  final _controller = PageController();
  int _current = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          height: 190,
          width: double.infinity,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: CafeColors.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: PageView.builder(
            controller: _controller,
            itemCount: _images.length,
            onPageChanged: (index) => setState(() => _current = index),
            itemBuilder: (_, index) {
              return Padding(
                padding: const EdgeInsets.all(20),
                child: Image.asset(
                  _images[index],
                  fit: BoxFit.contain,
                  width: double.infinity,
                  height: double.infinity,
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < _images.length; i++)
              GestureDetector(
                onTap: () => _controller.animateToPage(
                  i,
                  duration: const Duration(milliseconds: 280),
                  curve: Curves.easeOut,
                ),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  width: _current == i ? 20 : 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: _current == i
                        ? CafeColors.accent
                        : CafeColors.border,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
