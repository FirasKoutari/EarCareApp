# AdMob Integration Guide for Ear Aid App

## ✅ What Has Been Configured

### 1. **Package Installation**
- Added `google_mobile_ads: ^5.2.0` to pubspec.yaml
- Package installed successfully

### 2. **AdService Created**
- Location: `lib/services/ad_service.dart`
- Handles interstitial ad loading and display
- Currently using TEST ad units (safe for testing)

### 3. **Android Configuration**
- Updated `android/app/src/main/AndroidManifest.xml`
- Added AdMob App ID meta-data (currently using test ID)

### 4. **App Integration**
- **main.dart**: Initializes AdMob on app startup
- **onboarding_screen.dart**: Shows ad after onboarding completion
- **recording_modal.dart**: Shows ad after saving a recording

---

## 🚀 How to Get Your Real AdMob IDs

### Step 1: Create AdMob Account
1. Go to https://admob.google.com/
2. Sign in with your Google account
3. Click "Get Started" to create an AdMob account

### Step 2: Create an App
1. Click "Apps" in the sidebar
2. Click "Add App"
3. Select "Android" (add iOS separately if needed)
4. Enter app name: **Ear Aid**
5. Click "Add"
6. You'll receive an **App ID** like: `ca-app-pub-XXXXXXXXXXXXXXXX~YYYYYYYYYY`

### Step 3: Create Ad Units
1. Click "Ad units" tab
2. Click "Add Ad Unit"
3. Select "Interstitial"
4. Enter name: "Interstitial - After Recording"
5. Click "Create Ad Unit"
6. You'll receive an **Ad Unit ID** like: `ca-app-pub-XXXXXXXXXXXXXXXX/ZZZZZZZZZZ`

---

## 🔧 Replace Test IDs with Real IDs

### 1. Update AndroidManifest.xml
File: `android/app/src/main/AndroidManifest.xml`

Replace this line:
```xml
<meta-data
    android:name="com.google.android.gms.ads.APPLICATION_ID"
    android:value="ca-app-pub-3940256099942544~3347511713"/>
```

With your real App ID:
```xml
<meta-data
    android:name="com.google.android.gms.ads.APPLICATION_ID"
    android:value="ca-app-pub-XXXXXXXXXXXXXXXX~YYYYYYYYYY"/>
```

### 2. Update AdService
File: `lib/services/ad_service.dart`

Find this section:
```dart
static String get interstitialAdUnitId {
  if (Platform.isAndroid) {
    return 'ca-app-pub-3940256099942544/1033173712'; // Test ID
    // For production, replace with your real ad unit ID:
    // return 'ca-app-pub-XXXXXXXXXXXXXXXX/YYYYYYYYYY';
```

Replace with:
```dart
static String get interstitialAdUnitId {
  if (Platform.isAndroid) {
    return 'ca-app-pub-XXXXXXXXXXXXXXXX/ZZZZZZZZZZ'; // Your real Ad Unit ID
```

---

## 📍 Where Ads Are Displayed

1. **After Onboarding** (first time user completes onboarding)
2. **After Recording** (when user saves an audio recording)

You can add more ad triggers by using:
```dart
await AdService().showInterstitialAd();
```

---

## 🧪 Testing Ads

### Current Setup (Test Mode)
- Test ads will show immediately
- No risk of policy violations
- Safe for development

### Before Publishing
1. Get real AdMob IDs from admob.google.com
2. Replace test IDs with real IDs
3. Test with real ads (limited impressions OK during testing)
4. Build release version: `flutter build apk --release`

---

## 💰 Adding More Ad Placements

You can show ads at other points by calling:

```dart
import 'package:ear_app/services/ad_service.dart';

// Show ad
await AdService().showInterstitialAd();

// Check if ad is ready
if (AdService().isInterstitialAdReady) {
  await AdService().showInterstitialAd();
}
```

### Good places to add ads:
- After user views all recordings
- After user changes settings
- When user opens the app (but not too frequently)
- After user listens to a recording

---

## ⚠️ Important Notes

1. **Don't click your own ads** - Can get your account banned
2. **Use test IDs during development** - Already configured
3. **Frequency capping** - Don't show ads too often (users will hate it)
4. **Load next ad** - Service automatically loads next ad after showing one
5. **iOS setup** - If supporting iOS, also update `ios/Runner/Info.plist`

---

## 📊 Monitoring Performance

After publishing with real ads:
1. Visit https://admob.google.com/
2. Check "Dashboard" for impressions, clicks, revenue
3. Monitor "Policy Center" for any violations
4. Adjust ad frequency based on user feedback

---

## 🛠️ iOS Setup (If Needed)

Add to `ios/Runner/Info.plist`:
```xml
<key>GADApplicationIdentifier</key>
<string>ca-app-pub-XXXXXXXXXXXXXXXX~YYYYYYYYYY</string>
<key>SKAdNetworkItems</key>
<array>
  <dict>
    <key>SKAdNetworkIdentifier</key>
    <string>cstr6suwn9.skadnetwork</string>
  </dict>
</array>
```

Update `ad_service.dart` iOS Ad Unit ID:
```dart
} else if (Platform.isIOS) {
  return 'ca-app-pub-XXXXXXXXXXXXXXXX/YYYYYYYYYY'; // Your iOS Ad Unit ID
```
