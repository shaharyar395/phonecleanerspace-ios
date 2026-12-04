import 'package:adjust_sdk/adjust.dart';
import 'package:adjust_sdk/adjust_config.dart';
import 'package:adjust_sdk/adjust_event.dart';
import 'package:flutter/foundation.dart';

/// Adjust app token and the event tokens for this iOS app.
class AdjustTracker {
  static const appToken = 'jvr2eu852dxc';
  static const adRevenue = 'x6pgnz';
  static const startTrial = 'xe4r9h';
  static const adImpression = '2adu7o';

  static void init() {
    try {
      final config = AdjustConfig(
        appToken,
        kReleaseMode ? AdjustEnvironment.production : AdjustEnvironment.sandbox,
      );
      config.isAppTrackingTransparencyUsageEnabled = true;
      config.attConsentWaitingInterval = 30;
      Adjust.initSdk(config);
    } catch (_) {}
  }

  static void impression() => _event(adImpression);

  static void trialStarted() => _event(startTrial);

  static void revenue(num amount, String currency) {
    try {
      final event = AdjustEvent(adRevenue);
      event.setRevenue(amount, currency);
      Adjust.trackEvent(event);
    } catch (_) {}
  }

  static void _event(String token) {
    try {
      Adjust.trackEvent(AdjustEvent(token));
    } catch (_) {}
  }
}
