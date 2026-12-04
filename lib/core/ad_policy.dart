import 'dart:async';

import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Ad rules shared with the Android Phone Cleaner+ app.
/// Numbers come from Firebase Remote Config. The defaults below apply until a fetch activates.
class AdPolicy {
  AdPolicy._();

  static const enabledAds = 'enabled_ads';
  static const enabledInterstitialAds = 'enabled_interstitial_ads';
  static const enabledSmallBannerAds = 'enabled_small_banner_ads';
  static const enabledBigBannerAds = 'enabled_big_banner_ads';
  static const enabledNativeAds = 'enabled_native_ads';
  static const interstitialCooldownSec = 'enabled_cooldown_interstitial_ads';
  static const rewardedGapSec = 'ads_rewarded_gap_sec';
  static const refreshSec = 'ads_native_banner_refresh_sec';
  static const tier2AfterDays = 'ads_tier2_after_days';
  static const tier3Enabled = 'ads_tier3_enabled';
  static const featureClickCooldownSec = 'ads_feature_click_cooldown_sec';
  static const i09Every = 'ads_i09_every_nth';
  static const i10Every = 'ads_i10_every_nth';
  static const minActions = 'ads_min_actions_between_interstitials';
  static const interstitialsPerSessionKey = 'ads_interstitial_per_session';
  static const interstitialsPerDayKey = 'ads_interstitial_per_day';
  static const appOpenSplashWaitMs = 'ads_app_open_splash_wait_ms';
  static const appOpenBackgroundMinKey = 'ads_app_open_background_min';
  static const appOpenResumeCooldownMin = 'ads_app_open_resume_cooldown_min';
  static const appOpenPerDayKey = 'ads_app_open_per_day';

  static const defaults = <String, Object>{
    enabledAds: true,
    enabledInterstitialAds: true,
    enabledSmallBannerAds: true,
    enabledBigBannerAds: true,
    enabledNativeAds: false,
    interstitialCooldownSec: 10,
    rewardedGapSec: 90,
    refreshSec: 60,
    tier2AfterDays: 7,
    tier3Enabled: false,
    featureClickCooldownSec: 30,
    i09Every: 2,
    i10Every: 3,
    minActions: 2,
    interstitialsPerSessionKey: 8,
    interstitialsPerDayKey: 30,
    appOpenSplashWaitMs: 2500,
    appOpenBackgroundMinKey: 5,
    appOpenResumeCooldownMin: 20,
    appOpenPerDayKey: 6,
    'reward_cap_qc_hidden_caches': 5,
    'reward_cap_qc_browser_data': 5,
    'reward_cap_deep_clean': 5,
    'reward_cap_browser_cleaner': 3,
    'reward_cap_auto_cleaning': 0,
    'reward_cap_photo_optimizer': 3,
    'reward_cap_video_optimizer': 3,
    'reward_cap_sleep_mode': 5,
    'reward_cap_apps_deep_clean': 5,
    'reward_cap_apps_force_stop': 5,
    'reward_cap_theme_purple': 0,
  };

  /// Bumps when Remote Config activates so open screens re-read the flags.
  static final generation = ValueNotifier<int>(0);

  static SharedPreferences? _prefs;
  static FirebaseRemoteConfig? _remote;
  static bool _premium = false;
  static bool get premium => _premium;
  static set premium(bool value) {
    _premium = value;
    generation.value++;
  }

  static bool fullscreenShowing = false;
  static int sessionNumber = 1;
  static bool optimizerDone = false;
  static bool openedFromTip = false;
  static DateTime? _wallClosedAt;
  static DateTime? _lastFeatureClick;
  static DateTime? _lastRewarded;
  static DateTime? _lastAppOpen;
  static DateTime? _backgroundAt;
  static int _interstitialsThisSession = 0;
  static int _actionsSinceInterstitial = 0;
  static final Map<String, int> _nth = {};

  static Future<void> init() async {
    if (_prefs != null) return;
    final p = await SharedPreferences.getInstance();
    _prefs = p;
    if (!p.containsKey('ad_install_at')) {
      await p.setInt('ad_install_at', DateTime.now().millisecondsSinceEpoch);
    }
    sessionNumber = (p.getInt('ad_sessions') ?? 0) + 1;
    await p.setInt('ad_sessions', sessionNumber);
    try {
      final remote = FirebaseRemoteConfig.instance;
      await remote.setConfigSettings(RemoteConfigSettings(
        fetchTimeout: const Duration(seconds: 10),
        minimumFetchInterval: const Duration(seconds: 60),
      ));
      await remote.setDefaults(defaults);
      _remote = remote;
      unawaited(remote.fetchAndActivate().then((_) {
        generation.value++;
      }).catchError((_) {}));
      remote.onConfigUpdated.listen((_) async {
        try {
          await remote.activate();
        } catch (_) {}
        generation.value++;
      });
    } catch (_) {}
  }

  static bool flag(String key) {
    final fallback = defaults[key] == true;
    final remote = _remote;
    if (remote == null) return fallback;
    try {
      return remote.getBool(key);
    } catch (_) {
      return fallback;
    }
  }

  static int number(String key) {
    final fallback = defaults[key];
    final base = fallback is int ? fallback : 0;
    final remote = _remote;
    if (remote == null) return base;
    try {
      return remote.getInt(key);
    } catch (_) {
      return base;
    }
  }

  static bool get adsOn => flag(enabledAds);
  static bool get interstitialsOn => adsOn && flag(enabledInterstitialAds);
  static bool get nativeOn => adsOn && flag(enabledNativeAds);

  static bool bannerAllowed(int heightPoints) =>
      adsOn && (heightPoints >= 200 ? flag(enabledBigBannerAds) : flag(enabledSmallBannerAds));

  static Duration get refreshInterval => Duration(seconds: number(refreshSec).clamp(1, 86400));

  static int rewardCap(PassFeature feature) => number('reward_cap_${feature.id}');

  static int get _daysSinceInstall {
    final at = _prefs?.getInt('ad_install_at') ?? DateTime.now().millisecondsSinceEpoch;
    return DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(at)).inDays;
  }

  static bool tierOn(int tier) {
    if (tier <= 1) return true;
    if (tier == 2) return _daysSinceInstall >= number(tier2AfterDays);
    return flag(tier3Enabled);
  }

  static void noteAction() => _actionsSinceInterstitial++;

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

  static bool get rewardedGapOk => _elapsed(_lastRewarded, Duration(seconds: number(rewardedGapSec)));

  static bool get _wallOk => _elapsed(_wallClosedAt, Duration(seconds: number(interstitialCooldownSec)));

  static bool get _featureClickOk =>
      _elapsed(_lastFeatureClick, Duration(seconds: number(featureClickCooldownSec)));

  static bool _capsOk() {
    if (_interstitialsThisSession >= number(interstitialsPerSessionKey)) return false;
    if (_dayCount('inter') >= number(interstitialsPerDayKey)) return false;
    return true;
  }

  /// Home or tab feature open. Does not use the 2-action rule.
  static bool featureClickAllowed() {
    if (!interstitialsOn || premium || fullscreenShowing || isFirstSession) return false;
    if (!_wallOk || !rewardedGapOk || !_featureClickOk) return false;
    return _capsOk();
  }

  /// I-01 … I-10. [ignoreFeatureCooldown] lets a return ad follow the ad that played on the way in.
  static bool triggerAllowed(AdTrigger trigger, {bool ignoreFeatureCooldown = false}) {
    if (!interstitialsOn || premium || fullscreenShowing || isFirstSession) return false;
    if (!tierOn(trigger.tier) || !_wallOk || !rewardedGapOk) return false;
    if (trigger == AdTrigger.backHome) {
      if (!ignoreFeatureCooldown && !_featureClickOk) return false;
    } else if (_actionsSinceInterstitial < number(minActions)) {
      return false;
    }
    return _capsOk();
  }

  static bool takeNth(AdTrigger trigger) {
    final key = trigger.nthKey;
    if (key == null) return true;
    final every = number(key).clamp(1, 100);
    final next = (_nth[trigger.name] ?? 0) + 1;
    if (next % every != 0) {
      _nth[trigger.name] = next;
      return false;
    }
    return true;
  }

  static void commitNth(AdTrigger trigger) {
    final key = trigger.nthKey;
    if (key == null) return;
    _nth[trigger.name] = (_nth[trigger.name] ?? 0) + 1;
  }

  static void noteInterstitialShown({bool featureClick = false}) {
    if (featureClick) _lastFeatureClick = DateTime.now();
    _interstitialsThisSession++;
    _actionsSinceInterstitial = 0;
    _bumpDay('inter');
  }

  /// The shared full-screen clock starts when the interstitial closes.
  static void noteInterstitialClosed() => _wallClosedAt = DateTime.now();

  static void noteRewardedShown() => _lastRewarded = DateTime.now();

  static void noteBackground() => _backgroundAt = DateTime.now();

  static bool appOpenCommon() {
    if (!adsOn || premium || fullscreenShowing || isFirstSession) return false;
    if (!_wallOk || !rewardedGapOk) return false;
    if (_dayCount('appopen') >= number(appOpenPerDayKey)) return false;
    return true;
  }

  static bool appOpenResumeAllowed() {
    if (!appOpenCommon()) return false;
    final bg = _backgroundAt;
    if (bg == null) return false;
    if (DateTime.now().difference(bg) < Duration(minutes: number(appOpenBackgroundMinKey))) return false;
    if (!_elapsed(_lastAppOpen, Duration(minutes: number(appOpenResumeCooldownMin)))) return false;
    return true;
  }

  static void noteAppOpenShown() {
    _lastAppOpen = DateTime.now();
    _bumpDay('appopen');
  }

  static void noteAppOpenClosed() => _wallClosedAt = DateTime.now();
}

enum AdTrigger {
  spaceCleaned('space_cleaned', 1, 'quick_clean'),
  tipsReturn('tips_return', 1, 'tips'),
  mediaDeleted('media_deleted', 1, 'media'),
  appAction('app_action_result', 1, 'apps'),
  sleepResult('sleep_result', 1, 'sleep_mode'),
  optimizerDone('optimizer_done', 1, 'optimizer'),
  transfersDone('transfers_done', 1, 'cloud_transfers'),
  backHome('back_to_home', 1, 'general_navigation'),
  backOther('back_to_other', 2, 'general_navigation', AdPolicy.i09Every),
  exitSettings('exit_settings', 2, 'settings', AdPolicy.i10Every);

  const AdTrigger(this.placement, this.tier, this.feature, [this.nthKey]);

  final String placement;
  final int tier;
  final String feature;
  final String? nthKey;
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
  sleepMode('sleep_mode', 'Sleep Mode', RewardKind.runs, 1, 5, 'run Sleep Mode once'),
  appsDeepClean('apps_deep_clean', 'Deep Clean selected apps', RewardKind.runs, 1, 5,
      'Deep Clean the selected apps once'),
  appsForceStop('apps_force_stop', 'Force stop', RewardKind.runs, 1, 5,
      'force stop the selected apps once'),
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

  static bool canWatch(PassFeature f) {
    final cap = AdPolicy.rewardCap(f);
    return cap <= 0 || adsWatchedToday(f) < cap;
  }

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
