import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../config/app_config.dart';
import '../../../core/theme/cafe_design.dart';
import '../../auth/data/auth_repository.dart';

/// Halaman splash screen saat aplikasi dibuka.
///
/// Menampilkan logo dan nama aplikasi dengan transisi halus dari native
/// launch screen, sembari memastikan profil/peran pengguna dimuat sebelum
/// diarahkan ke halaman tujuan.
class SplashPage extends StatefulWidget {
  const SplashPage({
    super.key,
    required this.config,
    required this.auth,
  });

  final AppConfig config;
  final AuthRepository auth;

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fadeAnimation;
  late final Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _fadeAnimation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOut,
    );
    _scaleAnimation = Tween<double>(begin: 0.92, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
    );
    _controller.forward();
    _navigateNext();
  }

  Future<void> _navigateNext() async {
    await Future.wait([
      Future<void>.delayed(const Duration(milliseconds: 1400)),
      if (widget.auth.isLoggedIn && widget.auth.role == null)
        widget.auth.fetchProfile(),
    ]);
    if (!mounted) return;
    context.go(widget.auth.isLoggedIn ? widget.auth.roleHome : '/login');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CafeColors.background,
      body: Center(
        child: FadeTransition(
          opacity: _fadeAnimation,
          child: ScaleTransition(
            scale: _scaleAnimation,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset(
                  'assets/images/splash_logo.png',
                  width: 168,
                  height: 168,
                ),
                const SizedBox(height: 12),
                Text(
                  widget.config.appName,
                  style: CafeText.greeting.copyWith(
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.4,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  widget.config.cafeName,
                  style: CafeText.cardSub.copyWith(fontSize: 13),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
