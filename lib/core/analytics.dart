import 'dart:io';

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/scheduler.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'platform.dart';

/// GA4 events shared with the Android Phone Cleaner+ app.
class AppAnalytics {
  AppAnalytics._();

  static final AppAnalytics instance = AppAnalytics._();

  static const _shell = {
    'home',
    'tools',
    'storage',
    'account',
    'settings',
    'splash',
    'onboarding',
    'premium',
    'paywall',
    'unknown',
    'sign_in',
    'about',
  };

  static const _adFeatures = {
    'general_navigation',
    'quick_clean',
    'tips',
    'media',
    'apps',
    'sleep_mode',
    'photo_optimizer',
    'video_optimizer',
    'cloud_transfers',
    'system_info',
    'deep_clean',
    'browser_cleaner',
    'auto_cleaning',
    'scam_protection',
    'app_lock',
    'photo_vault',
    'qc_hidden_caches',
    'qc_browser_data',
    'apps_deep_clean',
    'apps_force_stop',
    'theme_purple',
    'optimizer',
  };

  static const _introScreens = {
    'none',
    'splash',
    'get_started',
    'updating_db',
    'intro',
    'onboarding',
    'permissions',
    'permission_needed',
    'scanning',
    'ready',
    'continue_ads',
    'consent',
  };

  FirebaseAnalytics? _client;
  FirebaseAnalytics get _analytics => _client ??= FirebaseAnalytics.instance;
  bool _ready = false;
  String _screen = '';
  String _path = '';
  void Function(String from, String to, String entry, String exit)? onNavigate;
  String lastScreen = 'none';
  String lastButtonClicked = 'none';
  String entryMethod = 'none';
  String activeFeature = 'general_navigation';
  String _lastAction = 'none';
  String? _exitType;
  bool _nonMinimizeExitLogged = false;
  DateTime _entered = DateTime.now();
  DateTime? _tutorialBegan;
  bool _tutorialBegun = false;
  bool _tutorialDone = false;
  bool _introSkipped = false;
  final Map<String, int> _stepNumbers = {};
  final Map<String, DateTime> _stepEntered = {};
  final Map<String, int> _permissionAttempts = {};
  final Map<String, DateTime> _recentTaps = {};
  DateTime? _opStarted;
  String? _checkoutItem;
  double _checkoutValue = 0;
  String _checkoutCurrency = 'USD';
  String _checkoutOffer = 'standard_price';
  int _trialDays = 3;
  String _savedTier = 'free';
  String _savedPlan = '';
  int _trialEndMs = 0;
  String _purchaseToken = '';
  String _appName = 'phone_cleaner';
  String _appVersion = '0';
  final Set<String> _once = {};

  String get screenName => _screen.isEmpty ? 'home' : _screen;

  String get featureCategory => _shell.contains(_screen) ? 'general_navigation' : (_screen.isEmpty ? 'general_navigation' : _screen);

  Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _savedTier = prefs.getString('analytics_tier') ?? 'free';
      _savedPlan = prefs.getString('analytics_plan') ?? '';
      _trialEndMs = prefs.getInt('analytics_trial_end') ?? 0;
      _purchaseToken = prefs.getString('analytics_purchase_token') ?? '';
      final info = await PackageInfo.fromPlatform();
      _appName = sanitize(info.appName);
      _appVersion = sanitize(info.version);
      await _analytics.setAnalyticsCollectionEnabled(true);
      _ready = true;
    } catch (_) {
      _ready = false;
    }
  }

  void attach(GoRouter router) {
    void read() {
      try {
        _onRoute(router);
      } catch (_) {}
    }

    router.routerDelegate.addListener(read);
    SchedulerBinding.instance.addPostFrameCallback((_) => read());
  }

  void markExit(String type) => _exitType = type;

  void noteBackground() {
    if (_screen.isEmpty) return;
    _logScreenExit('app_minimized');
    _entered = DateTime.now();
  }

  void noteSwipe() {
    if (_screen == 'intro') _onboarding('start_here', 'swiped');
  }

  void tap({
    required String label,
    required String contentType,
    String selection = 'none',
  }) {
    final id = _itemId(label, contentType);
    final key = '$contentType|$id|$_screen';
    final now = DateTime.now();
    final previous = _recentTaps[key];
    if (previous != null && now.difference(previous).inMilliseconds < 400) return;
    _recentTaps[key] = now;
    _lastAction = id;
    lastButtonClicked = id;
    _send('select_content', {
      'content_type': _enum(contentType, const {'button', 'bottom_tab', 'card', 'toggle', 'chip'}, 'button'),
      'item_id': id,
      'screen_name': _name(_screen),
      'feature_category': featureCategory,
      'selection_value': _enum(selection, const {'none', 'on', 'off'}, 'none'),
    });
    _noteOnboardingAction(label);
  }

  void featureStep(String stepName) {
    final step = switch (stepName) {
      'scan_started' => '1',
      'processing_started' || 'file_selected' || 'quality_chosen' => '2',
      _ => '1',
    };
    if (step == '1') _opStarted = DateTime.now();
    _send('feature_step_progress', {
      'feature_category': sanitize(activeFeature == 'general_navigation' ? featureCategory : activeFeature),
      'step_number': step,
      'step_name': stepName,
    });
  }

  void featureComplete({required bool processed}) {
    final started = _opStarted ?? _entered;
    final seconds = DateTime.now().difference(started).inSeconds;
    _send('feature_complete', {
      'feature_category': sanitize(activeFeature == 'general_navigation' ? featureCategory : activeFeature),
      'status': processed ? 'success' : 'cancelled',
      'duration_sec': seconds < 0 ? '0' : '$seconds',
      'error_reason': 'none',
    });
    _opStarted = null;
  }

  void permission({
    required String type,
    required String status,
    required String feature,
    required String trigger,
  }) {
    final kind = type == 'notifications' ? 'notifications' : 'storage_media';
    var attempt = _permissionAttempts[kind] ?? 0;
    if (status == 'prompt_shown') {
      attempt = (attempt + 1).clamp(1, 9);
      _permissionAttempts[kind] = attempt;
    } else {
      attempt = attempt.clamp(1, 9);
    }
    _send('permission_event', {
      'permission_type': kind,
      'permission_status': _enum(status, const {'prompt_shown', 'granted', 'denied'}, 'prompt_shown'),
      'screen_name': _name(_screen),
      'feature_category': sanitize(feature),
      'trigger_source': trigger == 'feature_click' ? 'feature_click' : 'auto_on_launch',
      'request_attempt': '$attempt',
    });
  }

  Future<void> notificationPermission(String status) async {
    if (status != 'requested') {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool('analytics_notif_result') == true) return;
      await prefs.setBool('analytics_notif_result', true);
    }
    _notification(
      status == 'granted'
          ? 'notification_permission_granted'
          : status == 'denied'
              ? 'notification_permission_denied'
              : 'notification_permission_requested',
      {
        'notification_category': 'permission',
        'user_action': status == 'requested' ? 'requested' : status,
        'notification_id': 'post_notifications',
        if (status != 'requested') 'delivery_status': status,
      },
    );
  }

  Future<void> notificationSetting(String category, bool enabled) async {
    final action = enabled ? 'on' : 'off';
    final key = 'analytics_notif_$category';
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString(key) == action) return;
    await prefs.setString(key, action);
    _notification('notification_settings_changed', {
      'notification_category': sanitize(category),
      'user_action': action,
      'delivery_status': action,
    });
  }

  void beginCheckout({
    required String productId,
    required double value,
    required String currency,
    required String offerType,
    int trialDays = 3,
  }) {
    _checkoutItem = _planItem(productId);
    _checkoutValue = value < 0 ? 0 : value;
    _checkoutCurrency = _currency(currency);
    _checkoutOffer = offerType;
    _trialDays = trialDays < 1 ? 3 : trialDays;
    _send('begin_checkout', {
      'item_id': _checkoutItem!,
      'value': _checkoutValue,
      'currency': _checkoutCurrency,
    });
    _subscription('checkout', _checkoutItem!, 'none');
  }

  void purchaseResult({
    required String status,
    required String productId,
    String? transactionId,
    String errorCode = 'none',
  }) {
    final item = _checkoutItem ?? _planItem(productId);
    if (status == 'purchased') {
      final token = (transactionId ?? '').trim();
      if (token.isNotEmpty) {
        _purchaseToken = token.length > 100 ? token.substring(0, 100) : token;
        _send('purchase', {
          'transaction_id': _purchaseToken,
          'item_id': item,
          'value': _checkoutValue,
          'currency': _checkoutCurrency,
        });
      }
      final trial = _checkoutOffer.startsWith('free_trial');
      if (trial) {
        _trialEndMs = DateTime.now().add(Duration(days: _trialDays)).millisecondsSinceEpoch;
        _subscription('trial_started', item, 'none');
      }
      _savedPlan = item;
      _persistTier();
    } else if (status == 'restored') {
      _purchaseToken = (transactionId ?? _purchaseToken);
      _savedPlan = _planItem(productId);
      _subscription('restored', _savedPlan.contains('plus') ? 'plus_monthly' : 'pro_monthly', 'none');
      _persistTier();
    } else if (status == 'cancelled') {
      _subscription('cancelled', item, 'user_cancelled');
    } else if (status == 'expired') {
      _purchaseToken = '';
      _savedPlan = '';
      _savedTier = 'free';
      _subscription('expired', item, 'none');
      _persistTier();
    } else {
      _subscription('payment_failed', item, errorCode);
    }
  }

  Future<void> syncSubscription({required bool premium}) async {
    await _applyTier(premium: premium, checkout: false);
  }

  Future<void> billingFailed(String code, String message, {bool fatal = true}) async {
    await appError(
      category: 'billing_error',
      code: code,
      message: message,
      feature: 'premium',
      trigger: 'launch_billing',
      fatal: fatal,
    );
    await _applyTier(premium: false, checkout: false);
  }

  Future<void> appError({
    required String category,
    required String code,
    required String message,
    String? feature,
    String trigger = '',
    bool fatal = false,
  }) async {
    final network = await _network();
    _send('app_error', {
      'error_category': _enum(category, const {'network_error', 'file_transfer_error', 'storage_error', 'billing_error'}, 'network_error'),
      'error_code': _errorCode(code),
      'error_message': _message(message),
      'screen_name': _name(_screen),
      'feature_category': sanitize(feature ?? (category == 'billing_error' ? 'premium' : featureCategory)),
      'trigger_action': trigger.isEmpty ? (_lastAction == 'none' ? 'start_scan' : _lastAction) : sanitize(trigger),
      'previous_screen': _name(lastScreen),
      'previous_action': _name(lastButtonClicked),
      'network_status': network,
      'is_fatal': fatal ? 'true' : 'false',
    });
  }

  void adAttempt({
    required String placement,
    required bool shown,
    required String format,
  }) {
    final feature = _adFeature();
    _send('ad_impression', {
      'placement': sanitize(placement),
      'ad_status': shown ? 'shown' : 'not_ready',
      'ad_format': _enum(format, const {'interstitial', 'rewarded', 'native', 'banner'}, 'interstitial'),
      'screen_name': _name(_screen.isEmpty ? 'home' : _screen),
      'feature_category': feature,
      'ad_network': 'admob',
      'error_code': shown ? 'none' : 'no_fill',
    });
  }

  void _onRoute(GoRouter router) {
    final state = router.state;
    _path = state.uri.path;
    final name = _screenName(state.uri.path, state.pathParameters);
    if (name.isEmpty || name == _screen) return;
    final previous = _screen.isEmpty ? 'none' : _screen;
    final exit = _exitType ?? '';
    if (_screen.isNotEmpty) {
      if (_exitType == null && !_nonMinimizeExitLogged) _exitType = 'task_abandoned';
      if (_exitType != null && !(_exitType != 'app_minimized' && _nonMinimizeExitLogged)) {
        _logScreenExit(_exitType!);
      }
      _exitType = null;
      _lastAction = 'none';
    }
    _screen = name;
    _entered = DateTime.now();
    _nonMinimizeExitLogged = false;
    lastScreen = previous;
    final entry = entryMethod;
    entryMethod = 'none';
    onNavigate?.call(previous, name, entry, exit);
    if (!_shell.contains(name) && _tabOrHome(previous)) {
      activeFeature = name;
      _send('feature_start', {
        'feature_category': name,
        'source_screen': _tabOrHome(previous) ? previous : 'none',
      });
    }
    _send('screen_view', {
      'screen_name': name,
      'screen_class': name,
      'previous_screen': previous,
      'entry_method': _enum(entry, const {'bottom_nav', 'home_card', 'back_button', 'deep_link', 'none'}, 'none'),
      'feature_category': _shell.contains(name) ? 'general_navigation' : name,
    });
    if (name == 'premium' || name == 'premium_gate' || name == 'premium_resolve') {
      final onboarding = name == 'premium_gate' || _introScreens.contains(previous);
      final settings = const {'home', 'tools', 'account', 'settings', 'premium_features'}.contains(previous);
      _send('view_promotion', {
        'promotion_name': onboarding ? 'onboarding_paywall' : 'pro_paywall_v1',
        'creative_slot': onboarding ? 'onboarding_flow' : (settings ? 'settings_banner' : 'locked_feature_gate'),
      });
    }
    _viewOnboarding(name);
    if (name == 'premium_gate') _finishTutorial();
  }

  void _logScreenExit(String type) {
    if (type != 'app_minimized') {
      if (_nonMinimizeExitLogged) return;
      _nonMinimizeExitLogged = true;
    }
    final seconds = DateTime.now().difference(_entered).inSeconds;
    _send('screen_exit', {
      'screen_name': _name(_screen),
      'exit_type': _enum(type, const {'back_pressed', 'app_minimized', 'task_abandoned'}, 'task_abandoned'),
      'time_spent_sec': seconds < 0 ? 0 : seconds,
      'last_action': _name(_lastAction),
    });
  }

  void _viewOnboarding(String name) {
    final step = switch (name) {
      'get_started' => 'get_started',
      'consent' => 'consent',
      'intro' => 'start_here',
      'permissions' => 'permission_intro',
      _ => '',
    };
    if (step.isEmpty) return;
    if (name == 'get_started' && !_tutorialBegun) {
      _tutorialBegun = true;
      _tutorialBegan = DateTime.now();
      _send('tutorial_begin', {'onboarding_type': 'first_launch_intro'});
    }
    _onboarding(step, 'viewed');
  }

  void _noteOnboardingAction(String label) {
    final action = sanitize(label);
    if (_screen == 'intro' && action == 'skip') {
      _introSkipped = true;
      _onboarding('start_here', 'skipped');
      return;
    }
    final step = switch (_screen) {
      'get_started' => 'get_started',
      'consent' => 'consent',
      'intro' => 'start_here',
      'permissions' || 'onboarding' => 'permission_intro',
      _ => '',
    };
    if (step.isEmpty) return;
    if (action == 'next' || action == 'get_started' || action == 'continue' || action == 'see_results') {
      _onboarding(step, 'next_clicked');
    }
  }

  void _onboarding(String stepName, String action) {
    _stepNumbers.putIfAbsent(stepName, () => _stepNumbers.length + 1);
    final now = DateTime.now();
    final entered = _stepEntered[stepName] ?? now;
    if (action == 'viewed') _stepEntered[stepName] = now;
    final spent = now.difference(entered).inSeconds;
    _send('onboarding_step', {
      'step_number': _stepNumbers[stepName] ?? 1,
      'step_name': stepName,
      'user_action': _enum(action, const {'viewed', 'next_clicked', 'swiped', 'skipped'}, 'viewed'),
      'time_spent_sec': spent < 0 ? 0 : spent,
    });
    if (action == 'skipped') _introSkipped = true;
  }

  void _finishTutorial() {
    if (!_tutorialBegun || _tutorialDone) return;
    _tutorialDone = true;
    final began = _tutorialBegan ?? DateTime.now();
    final seconds = DateTime.now().difference(began).inSeconds;
    _send('tutorial_complete', {
      'completion_type': _introSkipped ? 'skipped_early' : 'completed_all_steps',
      'total_time_sec': seconds < 0 ? 0 : seconds,
    });
  }

  String _screenName(String path, Map<String, String> params) {
    final parts = path.split('/').where((part) => part.isNotEmpty).toList();
    if (parts.isEmpty) return 'unknown';
    if (parts.first == 'feature' && parts.length > 1) return sanitize(parts[1]);
    for (final key in const ['id', 'kind', 'cats', 'pkg']) {
      final value = params[key];
      if (value != null && value.isNotEmpty) return sanitize(value);
    }
    return sanitize(parts.first);
  }

  String _itemId(String label, String contentType) {
    final name = sanitize(label);
    if (_path.contains('/settings') || _screen.startsWith('settings')) return _fit('setting_$name');
    return _fit(switch (contentType) {
      'bottom_tab' => 'tab_$name',
      'card' => 'card_$name',
      'chip' => 'chip_$name',
      'toggle' => 'setting_$name',
      _ => 'btn_$name',
    });
  }

  bool _tabOrHome(String name) => const {'home', 'tools', 'storage', 'account'}.contains(name);

  String _adFeature() {
    final active = sanitize(activeFeature);
    if (_adFeatures.contains(active)) return active;
    final screen = sanitize(_screen);
    if (_adFeatures.contains(screen)) return screen;
    return 'general_navigation';
  }

  String _planItem(String productId) {
    final id = sanitize(productId);
    if (id.contains('plus') && id.contains('year')) return 'plus_yearly';
    if (id.contains('plus')) return 'plus_monthly';
    if (id.contains('year')) return 'pro_yearly';
    if (id.contains('week')) return 'pro_weekly';
    if (id.contains('month') || id.contains('premium')) return 'pro_monthly';
    return 'pro_monthly';
  }

  String offerForProduct(Object? product) {
    try {
      final dynamic details = product;
      final dynamic sk2 = details.sk2Product;
      final offers = sk2?.subscription?.promotionalOffers as List?;
      if (offers != null) {
        for (final offer in offers) {
          final mode = offer.paymentMode.toString();
          if (mode.contains('freeTrial')) {
            final unit = offer.period?.unit.toString() ?? '';
            final value = offer.period?.value;
            if (value == 3 && unit.contains('day')) return 'free_trial_3d';
            return 'free_trial';
          }
        }
      }
      final intro = details.skProduct?.introductoryPrice;
      if (intro != null) {
        final mode = intro.paymentMode.toString();
        if (mode.contains('free')) {
          final periods = intro.numberOfPeriods ?? intro.subscriptionPeriod?.numberOfUnits;
          final unit = intro.subscriptionPeriod?.unit.toString() ?? '';
          if (periods == 3 && unit.contains('day')) return 'free_trial_3d';
          return 'free_trial';
        }
        return 'intro_discount';
      }
    } catch (_) {}
    return 'standard_price';
  }

  int trialDays(Object? product) {
    try {
      final dynamic intro = (product as dynamic).skProduct?.introductoryPrice;
      final unit = intro?.subscriptionPeriod?.unit.toString() ?? '';
      final count = intro?.subscriptionPeriod?.numberOfUnits as int?;
      if (count == null) return 3;
      if (unit.contains('week')) return count * 7;
      if (unit.contains('day')) return count;
    } catch (_) {}
    return 3;
  }

  Future<void> _applyTier({required bool premium, required bool checkout}) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    String tier;
    if (_purchaseToken.isEmpty && !premium) {
      tier = 'free';
    } else if (_trialEndMs > now) {
      tier = 'trial_active';
    } else if (_trialEndMs > 0 && _trialEndMs <= now && _savedPlan.isNotEmpty) {
      tier = _tierForPlan(_savedPlan);
      _savedTier = tier;
    } else if (_savedPlan == 'pro_yearly' || _savedPlan == 'pro_weekly' || _savedPlan == 'plus_yearly') {
      tier = _tierForPlan(_savedPlan);
    } else if (_savedPlan.isNotEmpty) {
      tier = _tierForPlan(_savedPlan);
    } else if (premium) {
      tier = _savedTier == 'pro_yearly' || _savedTier == 'pro_weekly' ? _savedTier : 'pro_monthly';
    } else {
      tier = 'free';
    }
    if (!checkout && (_savedTier == 'pro_yearly' || _savedTier == 'pro_weekly') && tier == 'pro_monthly' && _savedPlan.isEmpty) {
      tier = _savedTier;
    }
    _savedTier = tier;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('analytics_tier', tier);
    await prefs.setString('analytics_plan', _savedPlan);
    await prefs.setInt('analytics_trial_end', _trialEndMs);
    await prefs.setString('analytics_purchase_token', _purchaseToken);
    await _property('subscription_tier', tier);
    await _property('is_paying_user', tier == 'free' ? 'false' : 'true');
  }

  Future<void> _persistTier() => _applyTier(premium: _purchaseToken.isNotEmpty || _savedPlan.isNotEmpty, checkout: true);

  String _tierForPlan(String plan) {
    if (plan.contains('year')) return 'pro_yearly';
    if (plan.contains('week')) return 'pro_weekly';
    return 'pro_monthly';
  }

  void _subscription(String status, String plan, String error) {
    _send('subscription_event', {
      'sub_status': _enum(status, const {'checkout', 'trial_started', 'payment_failed', 'cancelled', 'expired', 'restored'}, 'checkout'),
      'plan_id': _enum(plan, const {'pro_monthly', 'pro_yearly', 'plus_monthly', 'plus_yearly', 'pro_weekly'}, 'pro_monthly'),
      'offer_type': _enum(_checkoutOffer, const {'free_trial_3d', 'free_trial', 'intro_discount', 'standard_price'}, 'standard_price'),
      'screen_name': _name(_screen),
      'billing_error_code': _enum(error, const {'none', 'user_cancelled', 'item_already_owned', 'billing_unavailable'}, 'billing_unavailable'),
    });
  }

  Future<void> _notification(String name, Map<String, Object> extra) async {
    final onceKey = '$name|${extra['notification_id'] ?? extra['notification_category']}|${extra['user_action'] ?? extra['delivery_status'] ?? ''}';
    if (_once.contains(onceKey)) return;
    _once.add(onceKey);
    _send(name, {
      'app_name': _appName,
      'notification_timestamp': '${DateTime.now().millisecondsSinceEpoch}',
      'device_os': sanitize('iOS ${Platform.operatingSystemVersion}'),
      'app_version': _appVersion,
      ...extra,
    });
  }

  Future<String> _network() async {
    try {
      final status = await PlatformBridge.instance.networkStatus();
      if (status['wifi'] == true) return 'wifi';
      if (status['cellular'] == true) return 'mobile_data';
    } catch (_) {}
    return 'offline';
  }

  Future<void> _property(String name, String value) async {
    if (!_ready) return;
    final safe = sanitize(value, max: 36);
    try {
      await _analytics.setUserProperty(name: sanitize(name, max: 24), value: safe);
    } catch (_) {}
  }

  void _send(String name, Map<String, Object> parameters) {
    if (!_ready) return;
    final clean = <String, Object>{};
    parameters.forEach((key, value) {
      final safeKey = sanitize(key, max: 40);
      if (value is num || value is String) clean[safeKey] = value;
    });
    final call = switch (name) {
      'screen_view' => _analytics.logScreenView(
          screenName: clean['screen_name'] as String?,
          screenClass: clean['screen_class'] as String?,
          parameters: clean,
        ),
      'select_content' => _analytics.logSelectContent(
          contentType: clean['content_type'] as String? ?? 'button',
          itemId: clean['item_id'] as String? ?? 'btn_item',
          parameters: clean,
        ),
      'tutorial_begin' => _analytics.logTutorialBegin(parameters: clean),
      'tutorial_complete' => _analytics.logTutorialComplete(parameters: clean),
      'view_promotion' => _analytics.logViewPromotion(
          promotionName: clean['promotion_name'] as String?,
          creativeSlot: clean['creative_slot'] as String?,
          parameters: clean,
        ),
      'begin_checkout' => _analytics.logBeginCheckout(
          value: (clean['value'] as num?)?.toDouble(),
          currency: clean['currency'] as String?,
          parameters: clean,
        ),
      'purchase' => _analytics.logPurchase(
          currency: clean['currency'] as String?,
          value: (clean['value'] as num?)?.toDouble(),
          transactionId: clean['transaction_id'] as String?,
          parameters: clean,
        ),
      'ad_impression' => _analytics.logAdImpression(
          parameters: clean,
        ),
      _ => _analytics.logEvent(name: sanitize(name, max: 40), parameters: clean),
    };
    call.catchError((_) {});
  }
}

String sanitize(String raw, {int max = 100}) {
  var value = raw.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');
  value = value.replaceAll(RegExp(r'^_+|_+$'), '');
  if (value.isEmpty || !RegExp(r'^[a-z]').hasMatch(value)) value = 'item_$value'.replaceAll(RegExp(r'_+$'), '');
  if (value.startsWith('firebase_') || value.startsWith('ga_') || value.startsWith('google_') || value.startsWith('gtag')) {
    value = 'item_$value';
  }
  if (value.length > max) value = value.substring(0, max).replaceAll(RegExp(r'_+$'), '');
  if (value.isEmpty) return 'item';
  return value;
}

String _name(String raw) {
  final value = sanitize(raw);
  return value.isEmpty ? 'none' : value;
}

String _fit(String raw) => sanitize(raw, max: 40);

String _enum(String raw, Set<String> allowed, String fallback) {
  final value = sanitize(raw);
  return allowed.contains(value) ? value : fallback;
}

String _currency(String raw) {
  final value = raw.trim().toUpperCase();
  return RegExp(r'^[A-Z]{3}$').hasMatch(value) ? value : 'USD';
}

String _errorCode(String raw) {
  const allowed = {
    'err_timeout',
    'err_no_space',
    'err_wifi_lost',
    'err_auth',
    'err_transfer',
    'err_storage',
    'err_unknown',
    'billing_unavailable',
    'user_cancelled',
    'item_already_owned',
    'plan_unavailable',
  };
  final value = sanitize(raw);
  if (allowed.contains(value)) return value;
  if (value.startsWith('http_')) return value.length <= 40 ? value : value.substring(0, 40);
  return 'err_unknown';
}

String _message(String raw) {
  var value = raw.replaceAll(RegExp(r'[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}', caseSensitive: false), ' ');
  value = value.replaceAll(RegExp(r'([A-Za-z]:\\|\\\\|content://|/)[^\s]+'), ' ');
  final clean = sanitize(value);
  return clean == 'item' ? 'unknown' : clean;
}
