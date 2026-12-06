import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/auth_repository.dart';
import '../data/item_repository.dart';
import '../routes/app_routes.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../utils/view_status.dart';
import '../widgets/need_card.dart';
import '../widgets/posko_app_bar.dart';
import '../widgets/posko_bottom_nav.dart';
import '../widgets/posko_dialog.dart';
import '../widgets/posko_widgets.dart';
import '../widgets/state_view.dart';
import '../widgets/status_widgets.dart';

/// Beranda: status koneksi, tombol Terima Bantuan, Profil & Keluar, dan kebutuhan terbaru.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _repository = ItemRepository();
  ViewStatus _status = ViewStatus.loading;
  String _errorMessage = '';
  final bool _simulateError = false;

  @override
  void initState() {
    super.initState();
    _loadItems();
  }

  Future<void> _loadItems() async {
    if (_status != ViewStatus.loading) {
      setState(() => _status = ViewStatus.loading);
    }
    try {
      await _repository.fetchItems(simulateError: _simulateError);
      if (!mounted) return;
      setState(() => _status = ViewStatus.success);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
        _status = ViewStatus.error;
      });
    }
  }

  Future<void> _onBackPressed() async {
    final keluar = await showPoskoDialog(
      context,
      title: 'Keluar dari aplikasi?',
      message: 'Anda yakin ingin menutup aplikasi PoskoSync?',
      confirmLabel: 'Keluar',
      cancelLabel: 'Batal',
    );
    if (keluar == true) SystemNavigator.pop();
  }

  Future<void> _logout() async {
    final keluar = await showPoskoDialog(
      context,
      title: 'Keluar dari akun?',
      message: 'Anda akan keluar dan kembali ke halaman Masuk.',
      confirmLabel: 'Keluar',
      cancelLabel: 'Batal',
    );
    if (keluar != true || !mounted) return;
    AuthRepository.instance.logout();
    Navigator.pushNamedAndRemoveUntil(
      context,
      AppRoutes.login,
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _onBackPressed();
      },
      child: Scaffold(
        backgroundColor: AppColors.surface,
        appBar: PoskoAppBar(
          title: 'Beranda',
          actions: [
            IconButton(
              tooltip: 'Terima Bantuan',
              icon: const Icon(Icons.move_to_inbox_rounded,
                  color: AppColors.primary, size: 25),
              onPressed: () =>
                  Navigator.pushNamed(context, AppRoutes.receiveAid),
            ),
            IconButton(
              tooltip: 'Profil Posko',
              icon: const Icon(Icons.person_outline_rounded,
                  color: AppColors.ink, size: 25),
              onPressed: () => Navigator.pushNamed(context, AppRoutes.profile),
            ),
            IconButton(
              tooltip: 'Keluar',
              icon: const Icon(Icons.logout_rounded,
                  color: AppColors.danger, size: 24),
              onPressed: _logout,
            ),
          ],
        ),
        body: SafeArea(child: _buildContent()),
        bottomNavigationBar: const PoskoBottomNav(currentIndex: 0),
      ),
    );
  }

  Widget _buildContent() {
    return switch (_status) {
      ViewStatus.loading => const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              PoskoLogo(size: 104),
              SizedBox(height: 24),
              SizedBox(
                width: 34,
                height: 34,
                child: CircularProgressIndicator(
                  strokeWidth: 3,
                  color: AppColors.primary,
                  backgroundColor: AppColors.primaryTint,
                ),
              ),
            ],
          ),
        ),
      ViewStatus.error =>
        ErrorView(message: _errorMessage, onRetry: _loadItems),
      ViewStatus.success => _buildSummary(),
    };
  }

  Widget _buildSummary() {
    return ListenableBuilder(
      listenable: _repository,
      builder: (context, _) {
        final latest = _repository.items.take(3).toList();
        return ListView(
          padding: const EdgeInsets.fromLTRB(
            AppDimens.screenPadding,
            10,
            AppDimens.screenPadding,
            24,
          ),
          children: [
            const ConnectionBanner(),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Kebutuhan terbaru',
                  style: TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
                GestureDetector(
                  onTap: () =>
                      Navigator.pushNamed(context, AppRoutes.requirements),
                  child: const Text(
                    'Lihat semua',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primaryDark,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (latest.isEmpty)
              const PoskoBanner(
                icon: Icons.check_circle_outline_rounded,
                title: 'Belum ada kebutuhan',
                subtitle: 'Tambahkan kebutuhan bantuan melalui menu Kebutuhan',
                tinted: true,
              )
            else
              for (final item in latest)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: NeedCard(
                    item: item,
                    onTap: () => Navigator.pushNamed(
                      context,
                      AppRoutes.detail,
                      arguments: item,
                    ),
                  ),
                ),
          ],
        );
      },
    );
  }
}
