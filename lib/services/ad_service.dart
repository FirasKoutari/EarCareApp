import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

class AdService {
  static final AdService _instance = AdService._internal();
  factory AdService() => _instance;
  AdService._internal();

  InterstitialAd? _interstitialAd;
  bool _isInterstitialAdReady = false;
  int _numInterstitialLoadAttempts = 0;
  static const int maxFailedLoadAttempts = 3;

  // Your Ad Unit IDs
  static String get interstitialAdUnitId {
    if (Platform.isAndroid) {
      return 'ca-app-pub-4536946169629812/3004674847';
    } else if (Platform.isIOS) {
      return 'ca-app-pub-4536946169629812/3004674847';
    } else {
      throw UnsupportedError('Unsupported platform');
    }
  }

  /// Initialize the Mobile Ads SDK
  static Future<void> initialize() async {
    // Configure test devices for development
    await MobileAds.instance.setRequestConfiguration(
      RequestConfiguration(
        testDeviceIds: ['616F6F9B88BBEDAC3B0F719455C83348'], // Your device ID
        keywords: <String>['health', 'fitness'],
      ),
    );

    await MobileAds.instance.initialize();
    debugPrint('✅ AdMob initialized with test device configuration');
  }

  /// Load an interstitial ad
  void loadInterstitialAd() {
    InterstitialAd.load(
      adUnitId: interstitialAdUnitId,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (InterstitialAd ad) {
          debugPrint('✅ Interstitial ad loaded');
          _interstitialAd = ad;
          _numInterstitialLoadAttempts = 0;
          _isInterstitialAdReady = true;

          // Set up callbacks
          _interstitialAd!.fullScreenContentCallback =
              FullScreenContentCallback(
                onAdShowedFullScreenContent: (InterstitialAd ad) =>
                    debugPrint('📺 Interstitial ad showed full screen'),
                onAdDismissedFullScreenContent: (InterstitialAd ad) {
                  debugPrint('❌ Interstitial ad dismissed');
                  ad.dispose();
                  _isInterstitialAdReady = false;
                  loadInterstitialAd(); // Load next ad
                },
                onAdFailedToShowFullScreenContent:
                    (InterstitialAd ad, AdError error) {
                      debugPrint('⚠️ Interstitial ad failed to show: $error');
                      ad.dispose();
                      _isInterstitialAdReady = false;
                      loadInterstitialAd(); // Load next ad
                    },
              );
        },
        onAdFailedToLoad: (LoadAdError error) {
          debugPrint('⚠️ Interstitial ad failed to load: $error');
          _numInterstitialLoadAttempts += 1;
          _interstitialAd = null;
          _isInterstitialAdReady = false;

          if (_numInterstitialLoadAttempts < maxFailedLoadAttempts) {
            Future.delayed(
              Duration(seconds: _numInterstitialLoadAttempts * 2),
              loadInterstitialAd,
            );
          }
        },
      ),
    );
  }

  /// Show the interstitial ad if it's ready
  Future<void> showInterstitialAd() async {
    if (_isInterstitialAdReady && _interstitialAd != null) {
      await _interstitialAd!.show();
      _isInterstitialAdReady = false;
      _interstitialAd = null;
    } else {
      debugPrint('⚠️ Interstitial ad not ready yet');
      loadInterstitialAd(); // Try to load if not ready
    }
  }

  /// Check if ad is ready
  bool get isInterstitialAdReady => _isInterstitialAdReady;

  /// Dispose ads
  void dispose() {
    _interstitialAd?.dispose();
  }
}
