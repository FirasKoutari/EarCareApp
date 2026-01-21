import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../widgets/settings_section.dart';
import '../widgets/settings_tile.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  // General Settings
  bool _keepScreenOn = true;
  bool _startMinimized = false;
  bool _showNotification = true;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Settings',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // General Settings Section
              SettingsSection(
                title: 'General',
                icon: Icons.settings,
                iconColor: AppColors.secondary,
                children: [
                  SettingsTile(
                    icon: Icons.screen_lock_portrait,
                    title: 'Keep Screen On',
                    subtitle: 'Prevent screen from turning off',
                    trailing: Switch(
                      value: _keepScreenOn,
                      onChanged: (value) {
                        setState(() => _keepScreenOn = value);
                      },
                      activeThumbColor: AppColors.secondary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SettingsTile(
                    icon: Icons.minimize,
                    title: 'Start Minimized',
                    subtitle: 'Start in background on device boot',
                    trailing: Switch(
                      value: _startMinimized,
                      onChanged: (value) {
                        setState(() => _startMinimized = value);
                      },
                      activeThumbColor: AppColors.secondary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SettingsTile(
                    icon: Icons.notifications,
                    title: 'Show Notification',
                    subtitle: 'Display persistent notification when active',
                    trailing: Switch(
                      value: _showNotification,
                      onChanged: (value) {
                        setState(() => _showNotification = value);
                      },
                      activeThumbColor: AppColors.secondary,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 24),

              // About Section
              SettingsSection(
                title: 'About',
                icon: Icons.info_outline,
                iconColor: AppColors.textMuted,
                children: [
                  SettingsTile(
                    icon: Icons.description,
                    title: 'Version',
                    subtitle: '1.0.0',
                    trailing: const SizedBox.shrink(),
                  ),
                  const SizedBox(height: 12),
                  SettingsTile(
                    icon: Icons.privacy_tip,
                    title: 'Privacy Policy',
                    trailing: const Icon(
                      Icons.open_in_new,
                      color: AppColors.textMuted,
                      size: 20,
                    ),
                    onTap: () {
                      // Open privacy policy
                    },
                  ),
                  const SizedBox(height: 12),
                  SettingsTile(
                    icon: Icons.help_outline,
                    title: 'Help & Support',
                    trailing: const Icon(
                      Icons.chevron_right,
                      color: AppColors.textMuted,
                    ),
                    onTap: () {
                      // Open help
                    },
                  ),
                ],
              ),

              const SizedBox(height: 40),
            ],
          ),
        ),
      ),
    );
  }
}
