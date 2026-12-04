import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';
import 'theme.dart';

class PrefKeys {
  static const onboarded = 'onboarded';
  static const consented = 'consented';
  static const premium = 'premium';
  static const premiumPlus = 'premium_plus';
  static const accountEmail = 'account_email';
  static const accountPasswordHash = 'account_password_hash';
  static const authProvider = 'auth_provider';
  static const themeMode = 'theme_mode';
  static const accent = 'accent';
  static const language = 'language';
  static const quickClean = 'quick_clean_categories';
  static const analysis = 'analysis_prefs';
  static const notifications = 'notification_prefs';
  static const autoClean = 'auto_clean_prefs';
  static const autoCleanEnabled = 'auto_clean_enabled';
  static const cloud = 'cloud_prefs';
  static const privacy = 'privacy_toggles';
  static const totalFreed = 'total_freed';
  static const lastCleanAt = 'last_clean_at';
  static const personalizedAds = 'personalized_ads';
  static const realtimeLeftovers = 'realtime_leftovers';
  static const batteryMonitoring = 'battery_monitoring';
  static const dashboard = 'dashboard_tiles';
  static const lastScan = 'last_scan';
  static const pendingOriginals = 'pending_original_deletes';
}

class AnalysisPrefs {
  AnalysisPrefs({
    this.findUnwantedPhotos = true,
    this.scanSd = true,
    List<String>? tipPriority,
  }) : tipPriority = List<String>.from(tipPriority ?? kTipPriorities);

  bool findUnwantedPhotos;
  bool scanSd;
  List<String> tipPriority;

  AnalysisPrefs clone() => AnalysisPrefs(
    findUnwantedPhotos: findUnwantedPhotos,
    scanSd: scanSd,
    tipPriority: tipPriority,
  );

  Map<String, dynamic> toJson() => {
    'findUnwantedPhotos': findUnwantedPhotos,
    'scanSd': scanSd,
    'tipPriority': tipPriority,
  };

  factory AnalysisPrefs.fromJson(Map<String, dynamic>? json) {
    if (json == null) return AnalysisPrefs();
    final raw = json['tipPriority'];
    final order = raw is List
        ? raw.map((entry) => entry.toString()).toList()
        : List<String>.from(kTipPriorities);
    for (final id in kTipPriorities) {
      if (!order.contains(id)) order.add(id);
    }
    return AnalysisPrefs(
      findUnwantedPhotos: json['findUnwantedPhotos'] != false,
      scanSd: json['scanSd'] != false,
      tipPriority: order,
    );
  }
}

class ChannelPref {
  ChannelPref({
    this.enabled = true,
    this.frequency = 'weekly',
    this.day = 'monday',
    this.thresholdMb = 100,
  });

  bool enabled;
  String frequency;
  String day;
  int thresholdMb;

  ChannelPref clone() => ChannelPref(
    enabled: enabled,
    frequency: frequency,
    day: day,
    thresholdMb: thresholdMb,
  );

  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'frequency': frequency,
    'day': day,
    'thresholdMb': thresholdMb,
  };

  factory ChannelPref.fromJson(Map<String, dynamic>? json) {
    if (json == null) return ChannelPref();
    return ChannelPref(
      enabled: json['enabled'] != false,
      frequency: json['frequency']?.toString() ?? 'weekly',
      day: json['day']?.toString() ?? 'monday',
      thresholdMb: json['thresholdMb'] is num
          ? (json['thresholdMb'] as num).toInt()
          : 100,
    );
  }
}

class NotificationPrefs {
  NotificationPrefs({
    this.master = true,
    Map<String, ChannelPref>? channels,
  }) : channels = channels ??
            {
              for (final id in kNotificationChannels) id: ChannelPref(),
            };

  bool master;
  Map<String, ChannelPref> channels;

  NotificationPrefs clone() => NotificationPrefs(
    master: master,
    channels: channels.map((key, value) => MapEntry(key, value.clone())),
  );

  Map<String, dynamic> toJson() => {
    'master': master,
    'channels': channels.map((key, value) => MapEntry(key, value.toJson())),
  };

  factory NotificationPrefs.fromJson(Map<String, dynamic>? json) {
    if (json == null) return NotificationPrefs();
    final raw = json['channels'];
    final channels = <String, ChannelPref>{};
    for (final id in kNotificationChannels) {
      Map<String, dynamic>? item;
      if (raw is Map && raw[id] is Map) {
        item = (raw[id] as Map).map((key, value) => MapEntry(key.toString(), value));
      }
      channels[id] = ChannelPref.fromJson(item);
    }
    return NotificationPrefs(master: json['master'] != false, channels: channels);
  }
}

class AutoCleanPrefs {
  AutoCleanPrefs({
    this.enabled = false,
    Map<String, bool>? categories,
    this.keepDays = 30,
    this.frequency = 'daily',
    this.thresholdMb = 200,
  }) : categories = categories ??
            {for (final id in kAutoCleanCategories) id: id == 'junk'};

  bool enabled;
  Map<String, bool> categories;
  int keepDays;
  String frequency;
  int thresholdMb;

  AutoCleanPrefs clone() => AutoCleanPrefs(
    enabled: enabled,
    categories: Map<String, bool>.from(categories),
    keepDays: keepDays,
    frequency: frequency,
    thresholdMb: thresholdMb,
  );

  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'categories': categories,
    'keepDays': keepDays,
    'frequency': frequency,
    'thresholdMb': thresholdMb,
  };

  factory AutoCleanPrefs.fromJson(Map<String, dynamic>? json) {
    if (json == null) return AutoCleanPrefs();
    final categories = {for (final id in kAutoCleanCategories) id: id == 'junk'};
    final raw = json['categories'];
    if (raw is Map) {
      for (final id in kAutoCleanCategories) {
        if (raw[id] is bool) categories[id] = raw[id] as bool;
      }
    }
    return AutoCleanPrefs(
      enabled: json['enabled'] == true,
      categories: categories,
      keepDays: json['keepDays'] is num ? (json['keepDays'] as num).toInt() : 30,
      frequency: json['frequency']?.toString() ?? 'daily',
      thresholdMb: json['thresholdMb'] is num
          ? (json['thresholdMb'] as num).toInt()
          : 200,
    );
  }
}

class CloudPrefs {
  CloudPrefs({
    Map<String, bool>? providers,
    this.deleteAfter = false,
    this.wifiOnly = true,
  }) : providers = providers ??
            {'drive': true, 'dropbox': true, 'onedrive': true};

  Map<String, bool> providers;
  bool deleteAfter;
  bool wifiOnly;

  CloudPrefs clone() => CloudPrefs(
    providers: Map<String, bool>.from(providers),
    deleteAfter: deleteAfter,
    wifiOnly: wifiOnly,
  );

  Map<String, dynamic> toJson() => {
    'providers': providers,
    'deleteAfter': deleteAfter,
    'wifiOnly': wifiOnly,
  };

  factory CloudPrefs.fromJson(Map<String, dynamic>? json) {
    if (json == null) return CloudPrefs();
    final providers = {'drive': true, 'dropbox': true, 'onedrive': true};
    final raw = json['providers'];
    if (raw is Map) {
      for (final id in providers.keys) {
        if (raw[id] is bool) providers[id] = raw[id] as bool;
      }
    }
    return CloudPrefs(
      providers: providers,
      deleteAfter: json['deleteAfter'] == true,
      wifiOnly: json['wifiOnly'] != false,
    );
  }
}

class PrivacyPrefs {
  PrivacyPrefs({this.shareUsageAvg = false, this.shareThirdParty = false});

  bool shareUsageAvg;
  bool shareThirdParty;

  PrivacyPrefs clone() => PrivacyPrefs(
    shareUsageAvg: shareUsageAvg,
    shareThirdParty: shareThirdParty,
  );

  Map<String, dynamic> toJson() => {
    'shareUsageAvg': shareUsageAvg,
    'shareThirdParty': shareThirdParty,
  };

  factory PrivacyPrefs.fromJson(Map<String, dynamic>? json) {
    if (json == null) return PrivacyPrefs();
    return PrivacyPrefs(
      shareUsageAvg: json['shareUsageAvg'] == true,
      shareThirdParty: json['shareThirdParty'] == true,
    );
  }
}

class AppPrefs {
  SharedPreferences? _prefs;

  Future<void> load() async {
    _prefs ??= await SharedPreferences.getInstance();
  }

  SharedPreferences get _store {
    final prefs = _prefs;
    if (prefs == null) {
      throw StateError('Preferences are not loaded');
    }
    return prefs;
  }

  bool get onboarded => _store.getBool(PrefKeys.onboarded) ?? false;
  bool get consented => _store.getBool(PrefKeys.consented) ?? false;
  bool get premium => _store.getBool(PrefKeys.premium) ?? false;
  bool get premiumPlus => _store.getBool(PrefKeys.premiumPlus) ?? false;
  String get accountEmail => _store.getString(PrefKeys.accountEmail) ?? '';
  String get accountPasswordHash =>
      _store.getString(PrefKeys.accountPasswordHash) ?? '';
  String get authProvider => _store.getString(PrefKeys.authProvider) ?? '';
  String get themeMode => _store.getString(PrefKeys.themeMode) ?? 'system';
  String get accent => _store.getString(PrefKeys.accent) ?? AppAccent.blue.name;
  String get language => _store.getString(PrefKeys.language) ?? 'en';
  bool get personalizedAds => _store.getBool(PrefKeys.personalizedAds) ?? false;
  bool get realtimeLeftovers => _store.getBool(PrefKeys.realtimeLeftovers) ?? true;
  bool get batteryMonitoring => _store.getBool(PrefKeys.batteryMonitoring) ?? false;
  int get totalFreed => _store.getInt(PrefKeys.totalFreed) ?? 0;
  int get lastCleanAt => _store.getInt(PrefKeys.lastCleanAt) ?? 0;

  Set<String> get quickClean {
    final stored = _store.getStringList(PrefKeys.quickClean);
    if (stored == null || stored.isEmpty) return defaultQuickCleanSelection();
    return stored.toSet();
  }

  List<String> get dashboard {
    final stored = _store.getStringList(PrefKeys.dashboard);
    if (stored == null || stored.isEmpty) return List<String>.from(kDashboardTiles);
    return stored;
  }

  AnalysisPrefs get analysis =>
      AnalysisPrefs.fromJson(_decode(PrefKeys.analysis));
  NotificationPrefs get notifications =>
      NotificationPrefs.fromJson(_decode(PrefKeys.notifications));
  AutoCleanPrefs get autoClean =>
      AutoCleanPrefs.fromJson(_decode(PrefKeys.autoClean));
  CloudPrefs get cloud => CloudPrefs.fromJson(_decode(PrefKeys.cloud));
  PrivacyPrefs get privacy => PrivacyPrefs.fromJson(_decode(PrefKeys.privacy));

  String get lastScanRaw => _store.getString(PrefKeys.lastScan) ?? '';
  String get pendingOriginalsRaw =>
      _store.getString(PrefKeys.pendingOriginals) ?? '[]';

  Map<String, dynamic>? _decode(String key) {
    final raw = _store.getString(key);
    if (raw == null || raw.isEmpty) return null;
    final decoded = jsonDecode(raw);
    if (decoded is Map) {
      return decoded.map((key, value) => MapEntry(key.toString(), value));
    }
    return null;
  }

  Future<void> setBool(String key, bool value) => _store.setBool(key, value);
  Future<void> setString(String key, String value) => _store.setString(key, value);
  Future<void> setInt(String key, int value) => _store.setInt(key, value);
  Future<void> setStringList(String key, List<String> value) =>
      _store.setStringList(key, value);

  Future<void> setJson(String key, Map<String, dynamic> value) {
    return _store.setString(key, jsonEncode(value));
  }

  Future<void> remove(String key) => _store.remove(key);
}
