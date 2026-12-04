# AVG Cleaner (Flutter)

Cross-platform cleaner modeled on the Android AVG Cleaner flow. Package id: `com.avg.cleaner`.

## Run Android

```powershell
$env:Path = "C:\Users\shaharyar\flutter\bin;" + $env:Path
flutter pub get
flutter run
```

Release APK (debug signing until you add a keystore):

```powershell
flutter build apk
```

### Release signing

1. Create a keystore:

```powershell
keytool -genkey -v -keystore android\upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

2. Copy `android/key.properties.example` to `android/key.properties` and set the passwords. `storeFile` is relative to `android/app` (`../upload-keystore.jks` points at `android/upload-keystore.jks`).
3. `flutter build apk` or `flutter build appbundle` then uses that keystore. Do not commit `key.properties` or the `.jks`.

## Run iOS

Open `ios/Runner.xcworkspace` in Xcode on a Mac. This Flutter SDK links plugins with Swift Package Manager inside that workspace, and `ios/Podfile` is included for CocoaPods.

On a Mac:

```bash
cd ios
pod install
cd ..
flutter build ios --no-codesign
```

If Xcode reports duplicate native modules, the app is linked twice. Either delete `ios/Podfile` and use the Swift package already in the workspace, or turn Swift Package Manager off and use pods only:

```bash
flutter config --no-enable-swift-package-manager
flutter pub get
cd ios && pod install
```

The Windows Flutter SDK does not register `flutter build ios` (only apk, appbundle, web, and windows). CocoaPods is not installed on this machine, so `pod install` has to run on a Mac. The Runner project, entitlements, Info.plist, and Podfile are in the repo.

Sign in with Apple is declared in `ios/Runner/Runner.entitlements`. Attach an Apple developer team in Xcode before the system Apple sheet can succeed. Until then the button stores a local Apple-linked session.

## AdMob test ids

| | Android | iOS |
| --- | --- | --- |
| App id | `ca-app-pub-3940256099942544~3347511713` | `ca-app-pub-3940256099942544~1458002511` |
| Banner | `ca-app-pub-3940256099942544/6300978111` | `ca-app-pub-3940256099942544/2934735716` |
| Interstitial | `ca-app-pub-3940256099942544/1033173712` | `ca-app-pub-3940256099942544/4411468910` |

Replace the manifest `com.google.android.gms.ads.APPLICATION_ID` and the iOS `GADApplicationIdentifier` before shipping. Premium hides ads.

## Known iOS limits

- Junk scan covers this app’s sandbox only. Photo library items are listed after permission and deleted only when you confirm.
- Installed-app lists, usage charts, All files access, browser data of other apps, and silent force-stop are not available. Those screens explain the limit.
- Auto Cleaning registers a `BGProcessingTask`. iOS may delay or skip it.
- Video optimize uses `AVAssetExportSession` at 720p. Photo optimize writes a JPEG back to Photos.
- Wi-Fi SSID is not available without a special entitlement, so Wi-Fi-only cloud transfer does not block sharing on iOS.
- Google Sign-In and Sign in with Apple store a local session until `google-services.json` / an Apple team are added. Play Billing and StoreKit receipt checks are stubbed: confirm sets `premium=true`.

## Android notes

- Quick Clean walks app cache plus public folders it can read (Download, thumbnails, browser caches). All files access unlocks more of `Android/data`.
- Photo and video optimizers use MediaStore. Video transcode uses Media3 Transformer toward 720p.
- Auto Cleaning uses WorkManager every 24 hours and a boot receiver re-arms it.
- Sleep Mode opens the system App info page. The Accessibility service does not press force-stop.
