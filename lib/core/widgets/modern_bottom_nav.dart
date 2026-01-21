import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

class ModernBottomNav extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onChanged;
  final List<NavItem> items;

  const ModernBottomNav({
    super.key,
    required this.currentIndex,
    required this.onChanged,
    required this.items,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: NavigationBar(
          height: 72,
          selectedIndex: currentIndex,
          onDestinationSelected: onChanged,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          indicatorColor: AppColors.primary.withValues(alpha: 0.12),
          backgroundColor: AppColors.surfaceLight,
          surfaceTintColor: Colors.transparent,
          destinations: [
            for (final item in items)
              NavigationDestination(
                icon: Icon(item.icon, color: AppColors.textMuted),
                selectedIcon: Icon(item.icon, color: AppColors.primary),
                label: item.label,
              ),
          ],
        ),
      ),
    );
  }
}

class NavItem {
  final IconData icon;
  final String label;

  const NavItem({required this.icon, required this.label});
}

List<NavItem> buildDefaultNavItems() {
  return const [
    NavItem(icon: Icons.home_rounded, label: 'Home'),
    NavItem(icon: Icons.mic_rounded, label: 'Record'),
    NavItem(icon: Icons.settings_rounded, label: 'Settings'),
  ];
}
