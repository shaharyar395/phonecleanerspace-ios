# Feature parity

Status is for this Flutter app (Phone Cleaner+) versus the Android cleaner flow the screens were copied from.

| Area | Android behavior | Flutter status |
| --- | --- | --- |
| Splash, get started, database update, intro | First-run path | Done |
| Premium gate YEARLY / MONTHLY | First-run plans | Done, local confirm |
| Onboarding access + scan | Two steps, SEE RESULTS | Done |
| Permissions | All files, usage, notifications | Android requests media + notifications; settings links for All files and usage. iOS: Photos + notifications |
| Permission needed | Shown when something is still missing | Done, with continue anyway |
| Scanning and ready | First scan then Quick Clean or continue | Done |
| Continue ads and consent | Personalized ads vs upgrade | Done. Offline continues if the ad does not load |
| Home free space and segmented bar | Unneeded / hidden caches / files to review | Done from the last scan |
| Quick Clean categories | Always-on set plus optional, downloads unticked | Done |
| Finish cleaning animation | Then advanced issues, resolve all, space cleaned | Done |
| Real delete | Filesystem where allowed | Android and iOS sandbox. iOS does not delete other apps’ files |
| Tools groups | Remove junk, make room, reduce load, more by AVG | Done. Partner install detection on Android |
| Photo Optimizer | JPEG recompress | Done on both platforms |
| Video Optimizer | ~720p transcode | Android Media3, iOS AVAssetExportSession |
| Storage donut and grids | Photos, video, audio, other, apps | Done. Audio/other on iOS explained as unavailable |
| Photo analysis | Similar, bad quality, screenshots, old, optimizable | On-device from media metadata and a thumbnail hash |
| Apps overview | Counts, screen time, unused, drainers, uninstall | Android via usage stats. iOS explains the platform limit |
| Tips | From scans, priority order, some premium | Done |
| System info | Model, OS, uptime, RAM, storage, network, Bluetooth | Best effort per platform |
| Cloud transfers | Share sheet, delete after, Wi-Fi only | Done. No OAuth |
| Sleep Mode | Multi-select and force-stop | Android opens App info. Accessibility service is a no-op stub. iOS explains it is unavailable |
| Deep Clean / Browser Cleaner | Landing, FAQ, sizes | Done. iOS limited to sandbox matches |
| Auto Cleaning | Master, categories, daily, threshold | Android WorkManager + boot. iOS BGProcessingTask best effort |
| Account | Freed, sign in, upgrade, redeem, settings, themes, help, about | Done |
| Auth | Email/password, forgot password, Google, Apple | Local email. Google and Apple confirm a local session |
| Premium | Plans, ignore, 10% sheet, explore, feature upsell | Local `premium` flag |
| Settings tree | Quick Clean, analysis, notifications, realtime, cloud, privacy, language | Done |
| Themes | Dark / light / system and green / blue / purple | Done |
| Languages | 31 names, Arabic RTL | Picker lists all 31. Copy is English. Arabic flips layout |
| Ads | AdMob, hidden when premium | Test ids wired. Scaffolding only |
| Simulate premium | Debug toggle | On About |

## Out of scope

- Real Play Billing / StoreKit server validation
- AVG cloud account backend
- Firebase until `google-services.json` and `GoogleService-Info.plist` are added
- Silent force-stop of other apps

## 1.3.23 (build 135) — redesign + Android parity (Claude, not compiled)

### New look (same as Android 1.3.23)
- Dark "Navy + Blue": bg #0E1726, card #18233A, icon block #22304C, text white / #A9B4C8, accent #2563EB, soft accent #60A5FA.
- Light "White + Blue": bg #F5F6FA, white cards + soft shadow, text #111827 / #4B5563, icon block #E8EFFD, accent #2563EB.
- **Same blue #2563EB on Android and iOS.** Default accent = Blue (Green / Purple still selectable). Premium no longer uses gold (one-accent design).
- Thick UI: 58 pt buttons radius 18, cards radius 20–28, rounded icon blocks, square back button, filled-pill tab bar,
  heavier type. Home = ring hero card + icon tiles; Quick Clean = summary card; Tools = big blue Quick Clean card,
  grouped rows, PRO / PLUS pills. Native ad template follows the theme. All "AVG" text removed ("Phone Cleaner+").

### Added for Android parity
| Area | iOS now |
| --- | --- |
| Premium Plus plan | `premiumPlus` flag; paywall shows Premium + Premium Plus (monthly / yearly) |
| Billing | StoreKit via `in_app_purchase` (`lib/core/billing.dart`). Create subscriptions `premium_monthly`, `premium_yearly`, `plus_monthly`, `plus_yearly` in App Store Connect. Restore purchases on paywall + About. Redeem = Apple offer-code sheet + restore. Debug builds unlock without the store; release builds never do |
| Ad rules | `lib/core/ad_policy.dart` = Android AdPolicy: 45 s full-screen gap, 30 s feature-tap cooldown, 8/session + 30/day interstitials, 90 s after rewarded, app open after ≥5 min background / 20 min cooldown / 6 per day, no interstitial or app open in the first session, native refresh 60 s, no ads for Premium/Plus |
| Rewarded feature passes | `FeaturePass` + opt-in sheet (`lib/core/reward_gate.dart`): Watch video / Get Premium / Cancel, reward only when earned, one retry, one courtesy pass per day, daily caps. Deep Clean, Browser Cleaner, Auto Cleaning (3 days), Photo / Video Optimizer, Sleep Mode, Purple theme (24 h) |
| UMP consent | Google UMP form before ads init; "Ad privacy choices" in Settings ▸ Privacy |
| Firebase Auth | Email sign in / create / reset email via `firebase_auth` (uses existing GoogleService-Info.plist). Falls back to the local account if Firebase can't start |
| App Lock (Plus) | Locks THIS app with PIN / Face ID / Touch ID, relock delay, recovery question. iOS cannot lock other apps — screen explains Screen Time / "Require Face ID" |
| Photo Vault (Plus) | PIN-protected, app-private storage; add via picker, restore via share sheet (Save Image), delete. View/restore/delete work without Plus |
| Scam Protection | On-device link checker (port of ScamDetector.kt), paste from clipboard, history. iOS cannot read messages/notifications, so no real-time warnings |
| Battery details | Level, charging state, Low Power Mode, saving tips (`battery_plus`). iOS has no per-app battery data |
| Custom dashboard | Extra shortcuts: Deep Clean, System Info, Cloud Transfers, Themes, Battery, App Lock, Photo Vault, Scam Protection |

New packages: battery_plus, firebase_core, firebase_auth, image_picker, in_app_purchase(+_storekit), local_auth.
Info.plist: NSFaceIDUsageDescription added; display name "Phone Cleaner+". Version 1.3.23+135.
Run `flutter pub get` and `cd ios && pod install` before building.

### Android-only (cannot work on iOS — Apple does not allow it)
Locking other apps, force-stopping apps (Sleep Mode), other apps' hidden caches, reading notifications/SMS for scam links,
per-app battery use. The iOS screens explain each limit.
