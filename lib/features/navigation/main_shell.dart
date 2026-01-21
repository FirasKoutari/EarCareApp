import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/modern_bottom_nav.dart';
import '../home/presentation/pages/home_page.dart';
import '../audio/presentation/pages/record_page.dart';
import '../settings/presentation/pages/settings_page.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _currentIndex = 0;

  late final List<Widget> _pages = [
    const HomePage(),
    const RecordPage(),
    const SettingsPage(),
  ];

  void _onNavChanged(int index) {
    setState(() => _currentIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      extendBody: true,
      body: IndexedStack(index: _currentIndex, children: _pages),
      bottomNavigationBar: ModernBottomNav(
        currentIndex: _currentIndex,
        onChanged: _onNavChanged,
        items: buildDefaultNavItems(),
      ),
    );
  }
}
