import 'package:flutter/material.dart';

import '../data/item_repository.dart';
import '../routes/app_routes.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../theme/app_text_styles.dart';

class _NavTab {
  final String label;
  final IconData icon;
  final String route;
  final bool showPendingBadge;

  const _NavTab(
    this.label,
    this.icon,
    this.route, {
    this.showPendingBadge = false,
  });
}

class PoskoBottomNav extends StatelessWidget {
  const PoskoBottomNav({super.key, required this.currentIndex});

  /// 0 Beranda, 1 Kebutuhan, 2 Antrean, 3 Distribusi, 4 Laporan.
  final int currentIndex;

  static const _tabs = [
    _NavTab('Beranda', Icons.home_outlined, AppRoutes.home),
    _NavTab('Kebutuhan', Icons.receipt_long_outlined, AppRoutes.requirements),
    _NavTab('Antrean', Icons.sync, AppRoutes.queue, showPendingBadge: true),
    _NavTab('Distribusi', Icons.inventory_2_outlined, AppRoutes.distribution),
    _NavTab('Laporan', Icons.history, AppRoutes.history),
  ];

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border, width: 1)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: AppDimens.navHeight,
          child: Row(
            children: [
              for (var i = 0; i < _tabs.length; i++)
                Expanded(
                  child: _NavItem(
                    tab: _tabs[i],
                    selected: i == currentIndex,
                    onTap: () {
                      if (i == currentIndex) return;
                      Navigator.pushReplacementNamed(context, _tabs[i].route);
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.tab,
    required this.selected,
    required this.onTap,
  });

  final _NavTab tab;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.primary : AppColors.navInactive;
    return Semantics(
      button: true,
      selected: selected,
      label: tab.label,
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(tab.icon, size: 24, color: color),
                if (tab.showPendingBadge)
                  Positioned(
                    right: -10,
                    top: -5,
                    child: ListenableBuilder(
                      listenable: ItemRepository.instance,
                      builder: (context, _) {
                        final count = ItemRepository.instance.pendingCount;
                        if (count == 0) return const SizedBox.shrink();
                        return Container(
                          constraints: const BoxConstraints(minWidth: 18),
                          height: 18,
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: AppColors.danger,
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: Text(
                            '$count',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppColors.surface,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              tab.label,
              style: selected
                  ? AppTextStyles.navLabelActive
                  : AppTextStyles.navLabel,
            ),
          ],
        ),
      ),
    );
  }
}
