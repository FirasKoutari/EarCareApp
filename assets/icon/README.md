# App Icon Setup

## Quick Setup Instructions:

### 1. Create Your Icon Image
You need to create a **1024x1024 PNG** image for your app icon with the hearing icon design matching your brand colors (blue gradient: #007AFF to #5AC8FA).

### 2. Place Icon Files
Put your icon images in the `assets/icon/` folder:
- `app_icon.png` - Full icon with background (1024x1024)
- `app_icon_foreground.png` - Just the hearing icon without background for Android adaptive icons (1024x1024)

### 3. Generate Icons
Run these commands in your terminal:

```bash
# Install dependencies
flutter pub get

# Generate app icons for all platforms
flutter pub run flutter_launcher_icons
```

### 4. Alternative: Use Online Tool
If you don't have an icon yet:
1. Go to https://icon.kitchen or https://www.appicon.co
2. Upload a simple hearing icon (you can use Material Icons hearing icon)
3. Set background color to #007AFF (blue)
4. Download the generated icons
5. Place them in assets/icon/ folder

### Icon Specifications:
- **iOS**: Rounded square with no transparency
- **Android**: Uses adaptive icons (separate foreground/background)
- **Background color**: #007AFF (primary blue)
- **Icon subject**: Hearing/ear icon in white

### Current Configuration:
```yaml
flutter_launcher_icons:
  android: true
  ios: true
  image_path: "assets/icon/app_icon.png"
  adaptive_icon_background: "#007AFF"
  adaptive_icon_foreground: "assets/icon/app_icon_foreground.png"
```

After running the commands, your app will have a professional icon on both Android and iOS! 🎨
