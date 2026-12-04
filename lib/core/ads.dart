import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'ad_policy.dart';
import 'adjust_tracker.dart';
import 'analytics.dart';
import 'platform.dart';
import 'theme.dart';

class AdIds {
  static const iosBanner1 = 'ca-app-pub-9297250663056879/3202382321';
  static const iosBanner2 = 'ca-app-pub-9297250663056879/3258222644';
  static const iosInterstitial1 = 'ca-app-pub-9297250663056879/1328570010';
  static const iosInterstitial2 = 'ca-app-pub-9297250663056879/7338289644';
  static const iosRewardedInterstitial = 'ca-app-pub-9297250663056879/3015901255';
  static const iosRewarded = 'ca-app-pub-9297250663056879/6955146267';
  static const iosAppOpen = 'ca-app-pub-9297250663056879/1408461069';
  static const iosNative = 'ca-app-pub-9297250663056879/7286318756';

  static const sampleBanner = 'ca-app-pub-3940256099942544/2934735716';
  static const sampleInterstitial = 'ca-app-pub-3940256099942544/4411468910';
  static const sampleRewarded = 'ca-app-pub-3940256099942544/1712485313';
  static const sampleRewardedInterstitial = 'ca-app-pub-3940256099942544/6978759866';
  static const sampleAppOpen = 'ca-app-pub-3940256099942544/5575463023';
  static const sampleNative = 'ca-app-pub-3940256099942544/3986624511';
}

class AdService {
  AdService._();

  static final AdService instance = AdService._();

  bool ready = false;
  bool personalized = false;
  bool _storeInstall = false;
  bool _suppressAppOpen = false;
  int _preferredInterstitial = 0;
  InterstitialAd? _interstitial;
  bool _loadingInterstitial = false;
  AppOpenAd? _appOpen;
  bool _loadingAppOpen = false;
  RewardedAd? _rewarded;
  bool _loadingRewarded = false;
  bool _loadingRewardedInterstitial = false;
  RewardedInterstitialAd? _rewardedInterstitial;

  bool get supported => !kIsWeb && Platform.isIOS;

  bool get _sampleAllowed => kDebugMode && !_storeInstall;

  AdRequest request() => AdRequest(extras: personalized ? const {} : const {'npa': '1'});

  Future<void> requestUmpConsent() async {
    if (!supported) return;
    final done = Completer<void>();
    try {
      ConsentInformation.instance.requestConsentInfoUpdate(
        ConsentRequestParameters(),
        () {
          ConsentForm.loadAndShowConsentFormIfRequired((_) {
            if (!done.isCompleted) done.complete();
          });
        },
        (_) {
          if (!done.isCompleted) done.complete();
        },
      );
      await done.future.timeout(const Duration(seconds: 20), onTimeout: () {});
    } catch (_) {}
  }

  Future<bool> get privacyOptionsRequired async {
    try {
      return await ConsentInformation.instance.getPrivacyOptionsRequirementStatus() ==
          PrivacyOptionsRequirementStatus.required;
    } catch (_) {
      return false;
    }
  }

  void showPrivacyOptions() {
    try {
      ConsentForm.showPrivacyOptionsForm((_) {});
    } catch (_) {}
  }

  Future<bool> get _canRequest async {
    if (!AdPolicy.adsOn || AdPolicy.premium) return false;
    try {
      return await ConsentInformation.instance.canRequestAds();
    } catch (_) {
      return false;
    }
  }

  Future<void> init() async {
    if (!supported || ready) return;
    await AdPolicy.init();
    _storeInstall = await PlatformBridge.instance.storeInstall();
    await requestUmpConsent();
    if (!await _canRequest) return;
    try {
      if (_sampleAllowed) {
        await MobileAds.instance.updateRequestConfiguration(
          RequestConfiguration(testDeviceIds: const ['Simulator']),
        );
      }
      await MobileAds.instance.initialize().timeout(const Duration(seconds: 4));
      ready = true;
    } catch (_) {
      ready = false;
    }
    if (!ready) return;
    _preloadInterstitial();
    _loadRewarded();
    _loadRewardedInterstitial();
    if (!AdPolicy.isFirstSession) _loadAppOpen();
  }

  void suppressNextAppOpen() => _suppressAppOpen = true;

  Future<void> showColdStartAppOpen() async {
    if (!supported || !ready || AdPolicy.isFirstSession || !AdPolicy.appOpenCommon()) return;
    _loadAppOpen();
    final wait = Duration(milliseconds: AdPolicy.number(AdPolicy.appOpenSplashWaitMs));
    final deadline = DateTime.now().add(wait);
    while (_appOpen == null && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    if (_appOpen == null || !AdPolicy.appOpenCommon()) return;
    await _presentAppOpen();
  }

  Future<bool> showResumeAppOpen() async {
    if (_suppressAppOpen) {
      _suppressAppOpen = false;
      return false;
    }
    if (!supported || !ready || !AdPolicy.appOpenResumeAllowed()) return false;
    if (_appOpen == null) {
      _loadAppOpen();
      return false;
    }
    return _presentAppOpen();
  }

  Future<bool> _presentAppOpen() async {
    final ad = _appOpen;
    if (ad == null) return false;
    _appOpen = null;
    AdPolicy.fullscreenShowing = true;
    AdPolicy.noteAppOpenShown();
    ad.onPaidEvent = (_, micros, _, currency) => AdjustTracker.revenue(micros / 1000000, currency);
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdImpression: (_) => AdjustTracker.impression(),
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        AdPolicy.fullscreenShowing = false;
        AdPolicy.noteAppOpenClosed();
        _loadAppOpen();
      },
      onAdFailedToShowFullScreenContent: (ad, _) {
        ad.dispose();
        AdPolicy.fullscreenShowing = false;
        _loadAppOpen();
      },
    );
    await ad.show();
    return true;
  }

  /// Rewarded video for a feature pass. True only when the reward callback fires.
  /// Null means no fill. False means the video closed early.
  Future<bool?> showRewardedForReward() async {
    if (!supported || !ready || !await _canRequest) return null;
    var waited = 0;
    while (_rewarded == null && waited < 5000) {
      _loadRewarded();
      await Future<void>.delayed(const Duration(milliseconds: 250));
      waited += 250;
    }
    final ad = _rewarded;
    final placement = 'watch_${AppAnalytics.instance.featureCategory}';
    if (ad == null) {
      AppAnalytics.instance.adAttempt(placement: placement, shown: false, format: 'rewarded');
      return null;
    }
    _rewarded = null;
    final done = Completer<bool>();
    var earned = false;
    AdPolicy.fullscreenShowing = true;
    ad.onPaidEvent = (_, micros, _, currency) => AdjustTracker.revenue(micros / 1000000, currency);
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdImpression: (_) => AdjustTracker.impression(),
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        AdPolicy.fullscreenShowing = false;
        _loadRewarded();
        if (!done.isCompleted) done.complete(earned);
      },
      onAdFailedToShowFullScreenContent: (ad, _) {
        ad.dispose();
        AdPolicy.fullscreenShowing = false;
        _loadRewarded();
        if (!done.isCompleted) done.complete(false);
      },
    );
    await ad.show(onUserEarnedReward: (_, _) {
      earned = true;
      AdPolicy.noteRewardedShown();
    });
    AppAnalytics.instance.adAttempt(placement: placement, shown: true, format: 'rewarded');
    return done.future;
  }

  void onNavigate({
    required String from,
    required String to,
    required String entry,
    required String exit,
  }) {
    const tabs = {'home', 'tools', 'storage', 'account'};
    const blocked = {
      'splash',
      'get_started',
      'updating_db',
      'intro',
      'consent',
      'onboarding',
      'permissions',
      'permission_needed',
      'scanning',
      'ready',
      'cleaning',
      'premium',
      'premium_gate',
      'premium_features',
      'premium_resolve',
      'paywall',
      'sign_in',
      'forgot_password',
      'redeem_subscription',
      'redeem_activation',
      'app_lock',
      'storage_gate',
      'apps_gate',
      'continue_ads',
    };
    const i10 = {'auto_cleaning', 'photo_vault', 'scam_protection', 'settings', 'about'};
    if (entry == 'bottom_nav' && to == 'home' && tabs.contains(from) && from != 'home') {
      AdPolicy.noteAction();
      unawaited(showTrigger(AdTrigger.backHome, ignoreFeatureCooldown: true));
      return;
    }
    if (exit == 'back_pressed') {
      AdPolicy.noteAction();
      final AdTrigger trigger;
      if (from == 'space_cleaned') {
        trigger = AdTrigger.spaceCleaned;
      } else if (to == 'tips' && AdPolicy.openedFromTip) {
        AdPolicy.openedFromTip = false;
        trigger = AdTrigger.tipsReturn;
      } else if ((from == 'photo_optimizer' || from == 'video_optimizer') && AdPolicy.optimizerDone) {
        AdPolicy.optimizerDone = false;
        trigger = AdTrigger.optimizerDone;
      } else if (i10.contains(from) || from.startsWith('settings')) {
        trigger = AdTrigger.exitSettings;
      } else if (tabs.contains(to)) {
        trigger = AdTrigger.backHome;
      } else {
        trigger = AdTrigger.backOther;
      }
      unawaited(showTrigger(trigger, ignoreFeatureCooldown: trigger == AdTrigger.backHome));
      return;
    }
    if (tabs.contains(from) && !tabs.contains(to) && !blocked.contains(to) && to != 'settings') {
      AdPolicy.noteAction();
      unawaited(showFeatureOpen(to));
    }
  }

  Future<bool> showFeatureOpen(String feature) {
    return _showInterstitial(
      placement: 'open_$feature',
      feature: feature,
      allowed: AdPolicy.featureClickAllowed,
      onShown: () => AdPolicy.noteInterstitialShown(featureClick: true),
    );
  }

  Future<bool> showTrigger(AdTrigger trigger, {bool ignoreFeatureCooldown = false}) {
    if (!AdPolicy.triggerAllowed(trigger, ignoreFeatureCooldown: ignoreFeatureCooldown)) {
      _preloadInterstitial();
      AppAnalytics.instance.adAttempt(placement: trigger.placement, shown: false, format: 'interstitial');
      return Future.value(false);
    }
    if (!AdPolicy.takeNth(trigger)) {
      _preloadInterstitial();
      return Future.value(false);
    }
    return _showInterstitial(
      placement: trigger.placement,
      feature: trigger.feature,
      allowed: () => true,
      onShown: () {
        AdPolicy.commitNth(trigger);
        AdPolicy.noteInterstitialShown(featureClick: trigger == AdTrigger.backHome);
      },
      onNotReady: () {},
    );
  }

  Future<bool> showInterstitial({String placement = 'open_feature'}) {
    return showFeatureOpen(placement.startsWith('open_') ? placement.substring(5) : placement);
  }

  Future<bool> _showInterstitial({
    required String placement,
    required String feature,
    required bool Function() allowed,
    required void Function() onShown,
    void Function()? onNotReady,
  }) async {
    if (!supported || !ready || !allowed() || !await _canRequest) {
      _preloadInterstitial();
      AppAnalytics.instance.adAttempt(placement: placement, shown: false, format: 'interstitial');
      return false;
    }
    final ad = _interstitial;
    if (ad == null) {
      _preloadInterstitial();
      onNotReady?.call();
      AppAnalytics.instance.adAttempt(placement: placement, shown: false, format: 'interstitial');
      return false;
    }
    _interstitial = null;
    AdPolicy.fullscreenShowing = true;
    onShown();
    ad.onPaidEvent = (_, micros, _, currency) => AdjustTracker.revenue(micros / 1000000, currency);
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdImpression: (_) => AdjustTracker.impression(),
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        AdPolicy.fullscreenShowing = false;
        AdPolicy.noteInterstitialClosed();
        _preloadInterstitial();
      },
      onAdFailedToShowFullScreenContent: (ad, _) {
        ad.dispose();
        AdPolicy.fullscreenShowing = false;
        _preloadInterstitial();
      },
    );
    await ad.show();
    AppAnalytics.instance.adAttempt(placement: placement, shown: true, format: 'interstitial');
    return true;
  }

  void _preloadInterstitial() {
    if (!supported || !ready || _loadingInterstitial || _interstitial != null || AdPolicy.isFirstSession) return;
    if (!AdPolicy.interstitialsOn) return;
    _loadInterstitialUnit(_preferredInterstitial, fallback: false);
  }

  void _loadInterstitialUnit(int slot, {required bool fallback}) {
    _loadingInterstitial = true;
    final production = slot.isEven ? AdIds.iosInterstitial1 : AdIds.iosInterstitial2;
    InterstitialAd.load(
      adUnitId: production,
      request: request(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _interstitial = ad;
          _loadingInterstitial = false;
          _preferredInterstitial = 1 - slot;
        },
        onAdFailedToLoad: (_) {
          _loadingInterstitial = false;
          if (!fallback) {
            _loadInterstitialUnit(1 - slot, fallback: true);
          } else if (_sampleAllowed) {
            _loadSampleInterstitial();
          }
        },
      ),
    );
  }

  void _loadSampleInterstitial() {
    _loadingInterstitial = true;
    InterstitialAd.load(
      adUnitId: AdIds.sampleInterstitial,
      request: request(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _interstitial = ad;
          _loadingInterstitial = false;
        },
        onAdFailedToLoad: (_) => _loadingInterstitial = false,
      ),
    );
  }

  void _loadAppOpen() {
    if (!supported || !ready || _loadingAppOpen || _appOpen != null || AdPolicy.isFirstSession) return;
    if (!AdPolicy.adsOn) return;
    _loadingAppOpen = true;
    AppOpenAd.load(
      adUnitId: AdIds.iosAppOpen,
      request: request(),
      adLoadCallback: AppOpenAdLoadCallback(
        onAdLoaded: (ad) {
          _appOpen = ad;
          _loadingAppOpen = false;
        },
        onAdFailedToLoad: (_) {
          _loadingAppOpen = false;
          if (_sampleAllowed) _loadSampleAppOpen();
        },
      ),
    );
  }

  void _loadSampleAppOpen() {
    _loadingAppOpen = true;
    AppOpenAd.load(
      adUnitId: AdIds.sampleAppOpen,
      request: request(),
      adLoadCallback: AppOpenAdLoadCallback(
        onAdLoaded: (ad) {
          _appOpen = ad;
          _loadingAppOpen = false;
        },
        onAdFailedToLoad: (_) => _loadingAppOpen = false,
      ),
    );
  }

  void _loadRewarded() {
    if (!supported || !ready || _loadingRewarded || _rewarded != null) return;
    if (!AdPolicy.adsOn) return;
    _loadingRewarded = true;
    RewardedAd.load(
      adUnitId: AdIds.iosRewarded,
      request: request(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          _rewarded = ad;
          _loadingRewarded = false;
        },
        onAdFailedToLoad: (_) {
          _loadingRewarded = false;
          if (_sampleAllowed) _loadSampleRewarded();
        },
      ),
    );
  }

  void _loadSampleRewarded() {
    if (_rewarded != null) return;
    _loadingRewarded = true;
    RewardedAd.load(
      adUnitId: AdIds.sampleRewarded,
      request: request(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          _rewarded = ad;
          _loadingRewarded = false;
        },
        onAdFailedToLoad: (_) => _loadingRewarded = false,
      ),
    );
  }

  /// Preload only. Feature gates use the rewarded video, not this unit.
  void _loadRewardedInterstitial() {
    if (!supported || !ready || _loadingRewardedInterstitial || _rewardedInterstitial != null) return;
    if (!AdPolicy.adsOn) return;
    _loadingRewardedInterstitial = true;
    RewardedInterstitialAd.load(
      adUnitId: AdIds.iosRewardedInterstitial,
      request: request(),
      rewardedInterstitialAdLoadCallback: RewardedInterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _rewardedInterstitial = ad;
          _loadingRewardedInterstitial = false;
        },
        onAdFailedToLoad: (_) {
          _loadingRewardedInterstitial = false;
          if (!_sampleAllowed || _rewardedInterstitial != null) return;
          RewardedInterstitialAd.load(
            adUnitId: AdIds.sampleRewardedInterstitial,
            request: request(),
            rewardedInterstitialAdLoadCallback: RewardedInterstitialAdLoadCallback(
              onAdLoaded: (ad) => _rewardedInterstitial = ad,
              onAdFailedToLoad: (_) {},
            ),
          );
        },
      ),
    );
  }
}

class BottomBanner extends StatelessWidget {
  const BottomBanner({super.key, this.inline = false, this.own = false});

  final bool inline;
  final bool own;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: AdPolicy.generation,
      builder: (context, _, _) => _AnchoredBanner(inline: inline, own: own),
    );
  }
}

class _AnchoredBanner extends StatefulWidget {
  const _AnchoredBanner({required this.inline, required this.own});

  final bool inline;
  final bool own;

  @override
  State<_AnchoredBanner> createState() => _AnchoredBannerState();
}

class _AnchoredBannerState extends State<_AnchoredBanner> {
  static BannerAd? _sharedAd;
  static bool _sharedLoaded = false;
  static int _sharedWidth = 0;
  static DateTime? _sharedAt;
  BannerAd? _ad;
  bool _loaded = false;
  int _width = 0;
  DateTime? _loadedAt;
  Timer? _refresh;

  bool get _shared => !widget.inline && !widget.own;

  @override
  void initState() {
    super.initState();
    _refresh = Timer.periodic(const Duration(seconds: 5), (_) => _maybeRefresh());
  }

  @override
  void dispose() {
    _refresh?.cancel();
    if (!_shared) _ad?.dispose();
    super.dispose();
  }

  bool _settled() {
    final route = ModalRoute.of(context);
    if (route == null) return true;
    if (!route.isCurrent) return false;
    final status = route.animation?.status;
    return status == null || status == AnimationStatus.completed;
  }

  BannerAd? get _held => _shared ? _sharedAd : _ad;
  set _held(BannerAd? value) {
    if (_shared) {
      _sharedAd = value;
    } else {
      _ad = value;
    }
  }

  bool get _isLoaded => _shared ? _sharedLoaded : _loaded;

  void _markLoaded(bool value, DateTime? at) {
    if (_shared) {
      _sharedLoaded = value;
      _sharedAt = at;
    } else {
      _loaded = value;
      _loadedAt = at;
    }
  }

  void _maybeRefresh() {
    final at = _shared && widget.own == false && widget.inline == false ? _sharedAt : _loadedAt;
    final held = _held;
    if (at == null || held == null) return;
    if (DateTime.now().difference(at) < AdPolicy.refreshInterval) return;
    held.dispose();
    _held = null;
    _markLoaded(false, null);
    _load();
  }

  Future<void> _load() async {
    final width = _shared ? (_width > 0 ? _width : _sharedWidth) : _width;
    if (!mounted || _held != null || width < 1) return;
    if (!widget.inline && !_settled()) return;
    if (!AdService.instance.ready || !await AdService.instance._canRequest) return;
    // Normal anchored adaptive height. The large adaptive size is a different unit.
    // ignore: deprecated_member_use
    final size = await AdSize.getCurrentOrientationAnchoredAdaptiveBannerAdSize(width);
    if (!mounted || size == null || _held != null) return;
    if (!AdPolicy.bannerAllowed(size.height)) return;
    final placement = widget.inline ? 'inline_banner' : 'bottom_banner';
    final unit = widget.inline ? AdIds.iosBanner2 : AdIds.iosBanner1;
    final ad = BannerAd(
      adUnitId: unit,
      size: size,
      request: AdService.instance.request(),
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          _markLoaded(true, DateTime.now());
          AppAnalytics.instance.adAttempt(placement: placement, shown: true, format: 'banner');
          if (mounted) setState(() {});
        },
        onAdImpression: (_) => AdjustTracker.impression(),
        onPaidEvent: (_, micros, _, currency) => AdjustTracker.revenue(micros / 1000000, currency),
        onAdFailedToLoad: (ad, _) {
          AppAnalytics.instance.adAttempt(placement: placement, shown: false, format: 'banner');
          ad.dispose();
          if (identical(_held, ad)) _held = null;
          _markLoaded(false, null);
          if (AdService.instance._sampleAllowed) _loadSample(size);
          if (mounted) setState(() {});
        },
      ),
    );
    _held = ad;
    if (_shared) _sharedWidth = width;
    await ad.load();
  }

  void _loadSample(AdSize size) {
    final ad = BannerAd(
      adUnitId: AdIds.sampleBanner,
      size: size,
      request: AdService.instance.request(),
      listener: BannerAdListener(
        onAdLoaded: (_) {
          _markLoaded(true, DateTime.now());
          if (mounted) setState(() {});
        },
        onAdFailedToLoad: (ad, _) {
          ad.dispose();
          if (identical(_held, ad)) _held = null;
          if (mounted) setState(() {});
        },
      ),
    );
    _held = ad;
    ad.load();
  }

  @override
  Widget build(BuildContext context) {
    if (_shared && !_settled()) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.floor();
        if (width > 0 && width != _width && _held == null) {
          _width = width;
          if (_shared) _sharedWidth = width;
          WidgetsBinding.instance.addPostFrameCallback((_) => _load());
        }
        final ad = _held;
        if (!_isLoaded || ad == null) return const SizedBox.shrink();
        return SizedBox(
          width: width.toDouble(),
          height: ad.size.height.toDouble(),
          child: AdWidget(ad: ad),
        );
      },
    );
  }
}

class NativeCard extends StatelessWidget {
  const NativeCard({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: AdPolicy.generation,
      builder: (context, _, _) => const _NativeBody(),
    );
  }
}

class _NativeBody extends StatefulWidget {
  const _NativeBody();

  @override
  State<_NativeBody> createState() => _NativeBodyState();
}

class _NativeBodyState extends State<_NativeBody> {
  NativeAd? _ad;
  bool _loaded = false;
  Timer? _refresh;
  bool? _dark;

  @override
  void initState() {
    super.initState();
    _refresh = Timer.periodic(AdPolicy.refreshInterval, (_) {
      if (!mounted) return;
      _ad?.dispose();
      _ad = null;
      _loaded = false;
      _load();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final dark = AppPalette.of(context).isDark;
    if (_dark != dark) {
      _dark = dark;
      _ad?.dispose();
      _ad = null;
      _loaded = false;
      _load();
    }
  }

  void _load() {
    if (!AdService.instance.ready || !AdPolicy.nativeOn || AdPolicy.premium) return;
    final dark = _dark ?? false;
    final card = dark ? const Color(0xFF18233A) : Colors.white;
    final text = dark ? Colors.white : const Color(0xFF111827);
    final muted = dark ? const Color(0xFFA9B4C8) : const Color(0xFF4B5563);
    final ad = NativeAd(
      adUnitId: AdIds.iosNative,
      request: AdService.instance.request(),
      nativeTemplateStyle: NativeTemplateStyle(
        templateType: TemplateType.medium,
        mainBackgroundColor: card,
        cornerRadius: 24,
        callToActionTextStyle: NativeTemplateTextStyle(
          textColor: Colors.white,
          backgroundColor: AppPalette.brandBlue,
          style: NativeTemplateFontStyle.bold,
          size: 15,
        ),
        primaryTextStyle: NativeTemplateTextStyle(textColor: text, style: NativeTemplateFontStyle.bold, size: 15),
        secondaryTextStyle: NativeTemplateTextStyle(textColor: muted, size: 13),
        tertiaryTextStyle: NativeTemplateTextStyle(textColor: muted, size: 13),
      ),
      listener: NativeAdListener(
        onAdLoaded: (ad) {
          AppAnalytics.instance.adAttempt(placement: 'native_card', shown: true, format: 'native');
          if (mounted) setState(() => _loaded = true);
        },
        onAdImpression: (_) => AdjustTracker.impression(),
        onPaidEvent: (_, micros, _, currency) => AdjustTracker.revenue(micros / 1000000, currency),
        onAdFailedToLoad: (ad, _) {
          AppAnalytics.instance.adAttempt(placement: 'native_card', shown: false, format: 'native');
          ad.dispose();
          if (identical(_ad, ad)) _ad = null;
          if (AdService.instance._sampleAllowed) _loadSample(card, text, muted);
          if (mounted) setState(() => _loaded = false);
        },
      ),
    );
    _ad = ad;
    ad.load();
  }

  void _loadSample(Color card, Color text, Color muted) {
    final ad = NativeAd(
      adUnitId: AdIds.sampleNative,
      request: AdService.instance.request(),
      nativeTemplateStyle: NativeTemplateStyle(
        templateType: TemplateType.medium,
        mainBackgroundColor: card,
        cornerRadius: 24,
        primaryTextStyle: NativeTemplateTextStyle(textColor: text, size: 15),
        secondaryTextStyle: NativeTemplateTextStyle(textColor: muted, size: 13),
      ),
      listener: NativeAdListener(
        onAdLoaded: (_) {
          if (mounted) setState(() => _loaded = true);
        },
        onAdFailedToLoad: (ad, _) {
          ad.dispose();
          if (mounted) setState(() => _loaded = false);
        },
      ),
    );
    _ad = ad;
    ad.load();
  }

  @override
  void dispose() {
    _refresh?.cancel();
    _ad?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ad = _ad;
    if (!_loaded || ad == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: SizedBox(width: double.infinity, height: 320, child: AdWidget(ad: ad)),
      ),
    );
  }
}

class AdGateMessage extends StatelessWidget {
  const AdGateMessage({super.key, this.loaded = false});

  final bool loaded;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(24),
        boxShadow: palette.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            loaded ? 'ADVERTISEMENT' : 'AD UNAVAILABLE',
            style: TextStyle(color: palette.muted, fontWeight: FontWeight.w800, letterSpacing: 0.6),
          ),
          const SizedBox(height: 8),
          Text(
            loaded ? 'An ad was shown. Continue to the next screen.' : 'Ads need a network connection. You can continue offline.',
            style: TextStyle(color: palette.text, height: 1.35),
          ),
        ],
      ),
    );
  }
}
