import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

/// Every ad rule of the monetization spec — same numbers as Android `AdPolicy.kt`.
///
///  - Premium / Premium Plus → no ads of any kind.
///  - Full-screen gap (interstitial + app open share ONE clock): 45 s.
///  - Feature tap / tab interstitial cooldown: 30 s.
///  - Interstitials: 8 per session, 30 per day.
///  - After a rewarded ad: no interstitial / app open for 90 s.
///  - App open: resume after ≥ 5 min in background, resume cooldown 20 min, 6 per day.
///  - First session: banner + native + rewarded only — no interstitial, no app open.
class AdPolicy {
  AdPolicy._();

  static const fullscreenGap = Duration(seconds: 45);
  static const featureClickCooldown = Duration(seconds: 30);
  static const rewardedGap = Duration(seconds: 90);
  static const interstitialsPerSession = 8;
  static const interstitialsPerDay = 30;
  static const appOpenBackgroundMin = Duration(minutes: 5);
  static const appOpenResumeCooldown = Duration(minutes: 20);
  static const appOpenPerDay = 6;
  static const nativeRefresh = Duration(seconds: 60);

  static SharedPreferences? _prefs;
  static bool premium = false;
  static bool fullscreenShowing = false;
  static int sessionNumber = 1;
  static DateTime? _lastFullscreen;
  static DateTime? _lastFeatureClick;
  static DateTime? _lastRewarded;
  static DateTime? _lastAppOpen;
  static DateTime? _backgroundAt;
  static int _interstitialsThisSession = 0;

  static Future<void> init() async {
    if (_prefs != null) return;
    final p = await SharedPreferences.getInstance();
    _prefs = p;
    sessionNumber = (p.getInt('ad_sessions') ?? 0) + 1;
    await p.setInt('ad_sessions', sessionNumber);
  }

  static bool get isFirstSession => sessionNumber <= 1;

  static String _today() {
    final d = DateTime.now();
    return '${d.year}-${d.month}-${d.day}';
  }

  static int _dayCount(String name) {
    final p = _prefs;
    if (p == null) return 0;
    return p.getString('${name}_day') == _today() ? (p.getInt('${name}_count') ?? 0) : 0;
  }

  static void _bumpDay(String name) {
    final p = _prefs;
    if (p == null) return;
    final n = _dayCount(name) + 1;
    p.setString('${name}_day', _today());
    p.setInt('${name}_count', n);
  }

  static bool _elapsed(DateTime? at, Duration gap) =>
      at == null || DateTime.now().difference(at) >= gap;

  static bool get rewardedGapOk => _elapsed(_lastRewarded, rewardedGap);

  /// Interstitial on a feature tap / tab switch / screen open.
  static bool interstitialAllowed() {
    if (premium || fullscreenShowing || isFirstSession) return false;
    if (!rewardedGapOk) return false;
    if (!_elapsed(_lastFullscreen, fullscreenGap)) return false;
    if (!_elapsed(_lastFeatureClick, featureClickCooldown)) return false;
    if (_interstitialsThisSession >= interstitialsPerSession) return false;
    if (_dayCount('inter') >= interstitialsPerDay) return false;
    return true;
  }

  static void noteInterstitialShown() {
    final now = DateTime.now();
    _lastFullscreen = now;
    _lastFeatureClick = now;
    _interstitialsThisSession++;
    _bumpDay('inter');
  }

  static void noteRewardedShown() => _lastRewarded = DateTime.now();

  static void noteBackground() => _backgroundAt = DateTime.now();

  static bool appOpenAllowed() {
    if (premium || fullscreenShowing || isFirstSession) return false;
    if (!_elapsed(_lastFullscreen, fullscreenGap) || !rewardedGapOk) return false;
    if (_dayCount('appopen') >= appOpenPerDay) return false;
    final bg = _backgroundAt;
    if (bg == null || DateTime.now().difference(bg) < appOpenBackgroundMin) return false;
    if (!_elapsed(_lastAppOpen, appOpenResumeCooldown)) return false;
    return true;
  }

  static void noteAppOpenShown() {
    final now = DateTime.now();
    _lastFullscreen = now;
    _lastAppOpen = now;
    _bumpDay('appopen');
  }
}

enum RewardKind { thisScan, runs, duration, units }

/// Features a FREE user can unlock by watching a rewarded ad (same list as Android).
enum PassFeature {
  qcHiddenCaches('qc_hidden_caches', 'Hidden caches', RewardKind.thisScan, 1, 5,
      'clean Hidden caches in this scan'),
  qcBrowserData('qc_browser_data', 'Browser data', RewardKind.thisScan, 1, 5,
      'clean Browser data in this scan'),
  deepClean('deep_clean', 'Deep Clean', RewardKind.runs, 1, 5, 'run Deep Clean once'),
  browserCleaner('browser_cleaner', 'Browser Cleaner', RewardKind.runs, 1, 3,
      'run Browser Cleaner once'),
  autoCleaning('auto_cleaning', 'Automatic Cleaning', RewardKind.duration, 3 * 86400000, 0,
      'turn on Automatic Cleaning for 3 days'),
  photoOptimizer('photo_optimizer', 'Photo Optimizer', RewardKind.units, 10, 3,
      'optimize 10 photos (Low or Medium quality)'),
  videoOptimizer('video_optimizer', 'Video Optimizer', RewardKind.units, 1, 3,
      'optimize 1 video (Low or Medium quality)'),
  sleepMode('sleep_mode', 'Sleep Mode', RewardKind.runs, 1, 5, 'open Sleep Mode once'),
  themePurple('theme_purple', 'Purple theme', RewardKind.duration, 24 * 3600000, 0,
      'use the Purple accent for 24 hours');

  const PassFeature(this.id, this.title, this.kind, this.amount, this.cap, this.unlockText);

  final String id;
  final String title;
  final RewardKind kind;
  final int amount;

  /// Rewarded ads per day (0 = unlimited).
  final int cap;
  final String unlockText;

  static PassFeature? byId(String id) {
    for (final f in values) {
      if (f.id == id) return f;
    }
    return null;
  }
}

/// Stored rewarded passes (shared_preferences "pass_*" keys).
class FeaturePass {
  FeaturePass._();

  static SharedPreferences? _prefs;

  static Future<void> init() async {
    _prefs ??= await SharedPreferences.getInstance();
  }

  static String _today() => AdPolicy._today();

  static bool valid(PassFeature f) {
    final p = _prefs;
    if (p == null) return false;
    if (f.kind == RewardKind.duration) {
      return (p.getInt('pass_${f.id}_until') ?? 0) > DateTime.now().millisecondsSinceEpoch;
    }
    return (p.getInt('pass_${f.id}_uses') ?? 0) > 0;
  }

  static int usesLeft(PassFeature f) => _prefs?.getInt('pass_${f.id}_uses') ?? 0;

  static int until(PassFeature f) => _prefs?.getInt('pass_${f.id}_until') ?? 0;

  static int adsWatchedToday(PassFeature f) {
    final p = _prefs;
    if (p == null) return 0;
    return p.getString('pass_${f.id}_ads_day') == _today() ? (p.getInt('pass_${f.id}_ads') ?? 0) : 0;
  }

  static bool canWatch(PassFeature f) => f.cap <= 0 || adsWatchedToday(f) < f.cap;

  static bool get courtesyAvailable => _prefs?.getString('pass_courtesy_day') != _today();

  static void _grant(PassFeature f) {
    final p = _prefs;
    if (p == null) return;
    if (f.kind == RewardKind.duration) {
      final now = DateTime.now().millisecondsSinceEpoch;
      final from = until(f) > now ? until(f) : now;
      p.setInt('pass_${f.id}_until', from + f.amount);
    } else {
      p.setInt('pass_${f.id}_uses', f.amount);
    }
  }

  static void grantFromAd(PassFeature f) {
    _grant(f);
    final n = adsWatchedToday(f) + 1;
    _prefs?.setString('pass_${f.id}_ads_day', _today());
    _prefs?.setInt('pass_${f.id}_ads', n);
  }

  static void grantCourtesy(PassFeature f) {
    _grant(f);
    _prefs?.setString('pass_courtesy_day', _today());
  }

  static void consume(PassFeature f, [int count = 1]) {
    if (f.kind == RewardKind.duration) return;
    final left = usesLeft(f) - count;
    _prefs?.setInt('pass_${f.id}_uses', left < 0 ? 0 : left);
  }

  /// "This scan" passes end when a new scan starts.
  static void endScanPasses() {
    _prefs?.setInt('pass_${PassFeature.qcHiddenCaches.id}_uses', 0);
    _prefs?.setInt('pass_${PassFeature.qcBrowserData.id}_uses', 0);
  }
}
