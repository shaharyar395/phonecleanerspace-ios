import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'ad_policy.dart';
import 'adjust_tracker.dart';

import 'theme.dart';

class AdIds {
  static const androidApp = 'ca-app-pub-3940256099942544~3347511713';
  static const androidBanner = 'ca-app-pub-3940256099942544/6300978111';
  static const androidInterstitial = 'ca-app-pub-3940256099942544/1033173712';

  static const iosApp = 'ca-app-pub-9297250663056879~7197467650';
  static const iosBanner1 = 'ca-app-pub-9297250663056879/3202382321';
  static const iosBanner2 = 'ca-app-pub-9297250663056879/3258222644';
  static const iosInterstitial1 = 'ca-app-pub-9297250663056879/1328570010';
  static const iosInterstitial2 = 'ca-app-pub-9297250663056879/7338289644';
  static const iosRewardedInterstitial = 'ca-app-pub-9297250663056879/3015901255';
  static const iosRewarded = 'ca-app-pub-9297250663056879/6955146267';
  static const iosAppOpen = 'ca-app-pub-9297250663056879/1408461069';
  static const iosNative = 'ca-app-pub-9297250663056879/7286318756';
}

class AdService {
  AdService._();

  static final AdService instance = AdService._();

  bool ready = false;
  bool personalized = false;
  InterstitialAd? _interstitial;
  bool _loadingInterstitial = false;
  int _interstitialSlot = 0;
  AppOpenAd? _appOpen;
  bool _loadingAppOpen = false;
  bool _showingAppOpen = false;
  RewardedAd? _rewarded;
  bool _loadingRewarded = false;
  RewardedInterstitialAd? _rewardedInterstitial;
  bool _loadingRewardedInterstitial = false;
  DateTime? _lastShown;

  bool get supported =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  String bannerIdForSlot(int slot) {
    if (!Platform.isIOS) return AdIds.androidBanner;
    return slot == 2 ? AdIds.iosBanner2 : AdIds.iosBanner1;
  }

  String get interstitialId {
    if (!Platform.isIOS) return AdIds.androidInterstitial;
    final id = _interstitialSlot.isEven ? AdIds.iosInterstitial1 : AdIds.iosInterstitial2;
    _interstitialSlot++;
    return id;
  }

  AdRequest request() {
    return AdRequest(
      extras: personalized ? const {} : const {'npa': '1'},
    );
  }

  /// Google UMP consent (GDPR / US states). Shows the form only when required.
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

  Future<void> init() async {
    if (!supported || ready) return;
    await AdPolicy.init();
    await requestUmpConsent();
    try {
      await MobileAds.instance.initialize().timeout(const Duration(seconds: 4));
      ready = true;
    } catch (_) {
      ready = false;
    }
    if (!ready) return;
    _preload();
    if (Platform.isIOS) {
      _loadAppOpen();
      _loadRewarded();
      _loadRewardedInterstitial();
    }
  }

  Future<bool> showAppOpen() async {
    if (!Platform.isIOS || !supported || !ready || _showingAppOpen) return false;
    if (!AdPolicy.appOpenAllowed()) return false;
    final ad = _appOpen;
    if (ad == null) {
      _loadAppOpen();
      return false;
    }
    _appOpen = null;
    _showingAppOpen = true;
    _lastShown = DateTime.now();
    AdPolicy.noteAppOpenShown();
    ad.onPaidEvent = (_, micros, _, currency) => AdjustTracker.revenue(micros / 1000000, currency);
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdImpression: (_) => AdjustTracker.impression(),
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        _showingAppOpen = false;
        _loadAppOpen();
      },
      onAdFailedToShowFullScreenContent: (ad, _) {
        ad.dispose();
        _showingAppOpen = false;
        _loadAppOpen();
      },
    );
    await ad.show();
    return true;
  }

  Future<bool> showRewarded() async {
    if (!Platform.isIOS || !supported || !ready) return false;
    if (_recentlyShown) return false;
    final ad = _rewarded;
    if (ad == null) {
      _loadRewarded();
      return showInterstitial();
    }
    _rewarded = null;
    _lastShown = DateTime.now();
    ad.onPaidEvent = (_, micros, _, currency) => AdjustTracker.revenue(micros / 1000000, currency);
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdImpression: (_) => AdjustTracker.impression(),
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        _loadRewarded();
      },
      onAdFailedToShowFullScreenContent: (ad, _) {
        ad.dispose();
        _loadRewarded();
      },
    );
    await ad.show(onUserEarnedReward: (_, _) {});
    return true;
  }

  Future<bool> showRewardedInterstitial() async {
    if (!Platform.isIOS || !supported || !ready) return false;
    if (_recentlyShown) return false;
    final ad = _rewardedInterstitial;
    if (ad == null) {
      _loadRewardedInterstitial();
      return showInterstitial();
    }
    _rewardedInterstitial = null;
    _lastShown = DateTime.now();
    ad.onPaidEvent = (_, micros, _, currency) => AdjustTracker.revenue(micros / 1000000, currency);
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdImpression: (_) => AdjustTracker.impression(),
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        _loadRewardedInterstitial();
      },
      onAdFailedToShowFullScreenContent: (ad, _) {
        ad.dispose();
        _loadRewardedInterstitial();
      },
    );
    await ad.show(onUserEarnedReward: (_, _) {});
    return true;
  }

  bool get _recentlyShown {
    final last = _lastShown;
    return last != null && DateTime.now().difference(last) < const Duration(seconds: 8);
  }

  /// Interstitial for a feature tap / tab switch / result screen.
  /// All frequency rules live in [AdPolicy] (same as Android). Never waits for a load:
  /// if no ad is ready it preloads one for next time.
  Future<bool> showInterstitial() async {
    if (!supported || !ready) return false;
    if (!AdPolicy.interstitialAllowed()) {
      _preload();
      return false;
    }
    final ad = _interstitial;
    if (ad == null) {
      _preload();
      return false;
    }
    _interstitial = null;
    _lastShown = DateTime.now();
    AdPolicy.fullscreenShowing = true;
    AdPolicy.noteInterstitialShown();
    ad.onPaidEvent = (_, micros, _, currency) => AdjustTracker.revenue(micros / 1000000, currency);
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdImpression: (_) => AdjustTracker.impression(),
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        AdPolicy.fullscreenShowing = false;
      },
      onAdFailedToShowFullScreenContent: (ad, _) {
        ad.dispose();
        AdPolicy.fullscreenShowing = false;
      },
    );
    await ad.show();
    _preload();
    return true;
  }

  /// Rewarded ad for a feature pass. Returns true ONLY when the reward was earned
  /// (closing early gives nothing). Waits up to ~5 s for a load; returns null on no fill.
  Future<bool?> showRewardedForReward() async {
    if (!supported || !ready) return null;
    var waited = 0;
    while (_rewarded == null && waited < 5000) {
      _loadRewarded();
      await Future<void>.delayed(const Duration(milliseconds: 250));
      waited += 250;
    }
    final ad = _rewarded;
    if (ad == null) return null;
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
    return done.future;
  }

  void _preload() {
    if (!supported || !ready || _loadingInterstitial || _interstitial != null) {
      return;
    }
    _loadingInterstitial = true;
    InterstitialAd.load(
      adUnitId: interstitialId,
      request: request(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _interstitial = ad;
          _loadingInterstitial = false;
        },
        onAdFailedToLoad: (_) {
          _loadingInterstitial = false;
        },
      ),
    );
  }

  void _loadAppOpen() {
    if (!Platform.isIOS || !supported || !ready || _loadingAppOpen || _appOpen != null) return;
    _loadingAppOpen = true;
    AppOpenAd.load(
      adUnitId: AdIds.iosAppOpen,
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
    if (!Platform.isIOS || !supported || !ready || _loadingRewarded || _rewarded != null) return;
    _loadingRewarded = true;
    RewardedAd.load(
      adUnitId: AdIds.iosRewarded,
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

  void _loadRewardedInterstitial() {
    if (!Platform.isIOS || !supported || !ready || _loadingRewardedInterstitial || _rewardedInterstitial != null) {
      return;
    }
    _loadingRewardedInterstitial = true;
    RewardedInterstitialAd.load(
      adUnitId: AdIds.iosRewardedInterstitial,
      request: request(),
      rewardedInterstitialAdLoadCallback: RewardedInterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _rewardedInterstitial = ad;
          _loadingRewardedInterstitial = false;
        },
        onAdFailedToLoad: (_) => _loadingRewardedInterstitial = false,
      ),
    );
  }
}

class AdBanner extends StatefulWidget {
  const AdBanner({super.key, required this.enabled, this.slot = 1});

  final bool enabled;
  final int slot;

  @override
  State<AdBanner> createState() => _AdBannerState();
}

class _AdBannerState extends State<AdBanner> {
  BannerAd? _ad;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant AdBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enabled != widget.enabled || oldWidget.slot != widget.slot) {
      _ad?.dispose();
      _ad = null;
      _loaded = false;
      _load();
    }
  }

  void _load() {
    if (!widget.enabled || !AdService.instance.supported || !AdService.instance.ready) {
      return;
    }
    final ad = BannerAd(
      adUnitId: AdService.instance.bannerIdForSlot(widget.slot),
      size: AdSize.banner,
      request: AdService.instance.request(),
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          if (mounted) setState(() => _loaded = true);
        },
        onAdImpression: (_) => AdjustTracker.impression(),
        onPaidEvent: (_, micros, _, currency) => AdjustTracker.revenue(micros / 1000000, currency),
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
    _ad?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded || _ad == null) return const SizedBox.shrink();
    return SizedBox(
      width: _ad!.size.width.toDouble(),
      height: _ad!.size.height.toDouble(),
      child: AdWidget(ad: _ad!),
    );
  }
}

class AdNative extends StatefulWidget {
  const AdNative({super.key, required this.enabled});

  final bool enabled;

  @override
  State<AdNative> createState() => _AdNativeState();
}

class _AdNativeState extends State<AdNative> {
  NativeAd? _ad;
  bool _loaded = false;
  Timer? _refresh;
  bool? _dark;

  @override
  void initState() {
    super.initState();
    // Native refresh: never sooner than 60 s (AdPolicy.nativeRefresh).
    _refresh = Timer.periodic(AdPolicy.nativeRefresh, (_) {
      if (!mounted || !widget.enabled) return;
      _ad?.dispose();
      _ad = null;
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

  @override
  void didUpdateWidget(covariant AdNative oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enabled != widget.enabled) {
      _ad?.dispose();
      _ad = null;
      _loaded = false;
      _load();
    }
  }

  void _load() {
    if (!widget.enabled || !Platform.isIOS || !AdService.instance.ready) return;
    if (AdPolicy.premium) return;
    final dark = _dark ?? false;
    final card = dark ? const Color(0xFF18233A) : Colors.white;
    final text = dark ? Colors.white : const Color(0xFF111827);
    final muted = dark ? const Color(0xFFA9B4C8) : const Color(0xFF4B5563);
    final ad = NativeAd(
      adUnitId: AdIds.iosNative,
      request: AdService.instance.request(),
      nativeTemplateStyle: NativeTemplateStyle(
        templateType: TemplateType.small,
        mainBackgroundColor: card,
        cornerRadius: 24,
        callToActionTextStyle: NativeTemplateTextStyle(
          textColor: Colors.white,
          backgroundColor: AppPalette.brandBlue,
          style: NativeTemplateFontStyle.bold,
          size: 15,
        ),
        primaryTextStyle: NativeTemplateTextStyle(
          textColor: text, style: NativeTemplateFontStyle.bold, size: 15),
        secondaryTextStyle: NativeTemplateTextStyle(textColor: muted, size: 13),
        tertiaryTextStyle: NativeTemplateTextStyle(textColor: muted, size: 13),
      ),
      listener: NativeAdListener(
        onAdLoaded: (ad) {
          if (mounted) setState(() => _loaded = true);
        },
        onAdImpression: (_) => AdjustTracker.impression(),
        onPaidEvent: (_, micros, _, currency) => AdjustTracker.revenue(micros / 1000000, currency),
        onAdFailedToLoad: (ad, _) {
          ad.dispose();
          if (identical(_ad, ad)) _ad = null;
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
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: SizedBox(width: double.infinity, height: 120, child: AdWidget(ad: ad)),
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
            style: TextStyle(
              color: palette.muted,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            loaded
                ? 'An ad was shown. Continue to the next screen.'
                : 'Ads need a network connection. You can continue offline.',
            style: TextStyle(color: palette.text, height: 1.35),
          ),
        ],
      ),
    );
  }
}
