import 'package:flutter/material.dart';
import 'core/theme/app_theme.dart';
import 'presentation/splash_screen.dart';
import 'features/audio/presentation/pages/all_audios_page.dart';
import 'services/ad_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize AdMob
  await AdService.initialize();

  // Load first interstitial ad
  AdService().loadInterstitialAd();

  runApp(const EarApp());
}

class EarApp extends StatelessWidget {
  const EarApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Ear Aid',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      home: const SplashScreen(),
      routes: {'/all-audios': (context) => const AllAudiosPage()},
    );
  }
}
