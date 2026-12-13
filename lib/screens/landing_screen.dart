import 'dart:async';

import 'package:flutter/material.dart';

import '../data/auth_repository.dart';
import '../routes/app_routes.dart';

/// Halaman pembuka (Splash): latar gambar oranye abstrak, logo transparan tanpa kotak putih, judul & tagline.
class LandingScreen extends StatefulWidget {
  const LandingScreen({super.key});

  @override
  State<LandingScreen> createState() => _LandingScreenState();
}

class _LandingScreenState extends State<LandingScreen> {
  Timer? _timer;
  bool _precached = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
      _timer = Timer(const Duration(milliseconds: 1500), _goLogin);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_precached) return;
    _precached = true;
    final width = MediaQuery.sizeOf(context).width;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final cacheWidth = (width * dpr).round().clamp(360, 1440);
    unawaited(
      precacheImage(
        ResizeImage(
          const AssetImage('assets/images/auth_bg.jpg'),
          width: cacheWidth,
        ),
        context,
      ).catchError((_) {}),
    );
  }

  void _goLogin() {
    if (mounted && (ModalRoute.of(context)?.isCurrent ?? true)) {
      // Sesi tersimpan -> langsung ke Beranda tanpa login ulang.
      final loggedIn = AuthRepository.instance.currentAccount != null;
      Navigator.pushReplacementNamed(
        context,
        loggedIn ? AppRoutes.home : AppRoutes.login,
      );
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: GestureDetector(
        onTap: _goLogin,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(
              'assets/images/splash_bg.jpg',
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFFF9873A),
                      Color(0xFFF26A0D),
                      Color(0xFFE65100),
                    ],
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Spacer(flex: 3),
                    Image.asset(
                      'assets/images/logo_transparent.png',
                      width: 136,
                      height: 136,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => const Icon(
                        Icons.festival,
                        size: 96,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'PoskoSync',
                      style: TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Koordinasi kebutuhan bantuan\nbencana, online maupun offline',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: Colors.white.withValues(alpha: 0.94),
                        height: 1.45,
                      ),
                    ),
                    const Spacer(flex: 3),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
