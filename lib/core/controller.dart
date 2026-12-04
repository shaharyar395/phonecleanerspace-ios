import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:provider/provider.dart';

import '../data/scanner.dart';
import 'ad_policy.dart';
import 'ads.dart';
import 'analytics.dart';
import 'billing.dart';
import 'format.dart';
import 'models.dart';
import 'platform.dart';
import 'prefs.dart';
import 'theme.dart';

class AppController extends ChangeNotifier {
  AppController({AppPrefs? prefs, JunkScanner? scanner, PlatformBridge? platform})
    : prefs = prefs ?? AppPrefs(),
      scanner = scanner ?? JunkScanner(),
      platform = platform ?? PlatformBridge.instance;

  final AppPrefs prefs;
  final JunkScanner scanner;
  final PlatformBridge platform;

  bool ready = false;
  bool onboarded = false;
  bool consented = false;
  bool premium = false;
  /// Premium Plus (App Lock, Photo Vault, Scam Protection). Implies [premium].
  bool premiumPlus = false;
  /// '' | 'premium' | 'plus'
  String plan = '';
  bool personalizedAds = false;
  String accountEmail = '';
  String accountPasswordHash = '';
  String authProvider = '';
  ThemeMode themeMode = ThemeMode.system;
  AppAccent accent = AppAccent.blue;
  String languageId = 'en';
  Set<String> quickClean = defaultQuickCleanSelection();
  AnalysisPrefs analysis = AnalysisPrefs();
  NotificationPrefs notifications = NotificationPrefs();
  AutoCleanPrefs autoClean = AutoCleanPrefs();
  CloudPrefs cloud = CloudPrefs();
  PrivacyPrefs privacy = PrivacyPrefs();
  bool realtimeLeftovers = true;
  bool batteryMonitoring = false;
  int totalFreed = 0;
  int lastCleanAt = 0;
  List<String> dashboard = List<String>.from(kDashboardTiles);

  StorageSnapshot storage = const StorageSnapshot();
  ScanReport scan = ScanReport.empty();
  bool scanning = false;
  int sessionFreed = 0;
  List<JunkItem> sessionDeleted = const [];
  Map<String, bool> permission = {};
  List<MediaItem> photos = const [];
  List<MediaItem> videos = const [];
  List<MediaItem> audios = const [];
  List<MediaItem> others = const [];
  List<InstalledApp> apps = const [];
  List<DayUsage> usageDays = const [];
  String appsNote = '';
  Map<String, dynamic> system = {};
  Map<String, bool> partnerApps = {};
  bool busy = false;

  AppLanguage get language => languageById(languageId);
  bool get signedIn => accountEmail.isNotEmpty;

  int categoryBytes(String id) => scan.bytesFor(id);

  int get unneededBytes {
    var total = 0;
    for (final category in kQuickCategories.where((item) => item.alwaysAvailable)) {
      total += scan.bytesFor(category.id);
    }
    return total;
  }

  int get hiddenCacheBytes => scan.bytesFor('hidden_caches');

  int get reviewBytes => scan.bytesFor('downloads') + scan.bytesFor('large_old');

  int get freeUpBytes => unneededBytes + hiddenCacheBytes + reviewBytes;

  Future<void> bootstrap() async {
    await prefs.load();
    onboarded = prefs.onboarded;
    consented = prefs.consented;
    premium = prefs.premium;
    premiumPlus = prefs.premiumPlus;
    plan = premiumPlus ? 'plus' : (premium ? 'premium' : '');
    await AdPolicy.init();
    await FeaturePass.init();
    AdPolicy.premium = premium;
    personalizedAds = prefs.personalizedAds;
    accountEmail = prefs.accountEmail;
    accountPasswordHash = prefs.accountPasswordHash;
    authProvider = prefs.authProvider;
    themeMode = switch (prefs.themeMode) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    accent = accentFromId(prefs.accent);
    languageId = prefs.language;
    quickClean = prefs.quickClean;
    analysis = prefs.analysis;
    notifications = prefs.notifications;
    autoClean = prefs.autoClean;
    cloud = prefs.cloud;
    privacy = prefs.privacy;
    realtimeLeftovers = prefs.realtimeLeftovers;
    batteryMonitoring = prefs.batteryMonitoring;
    totalFreed = prefs.totalFreed;
    lastCleanAt = prefs.lastCleanAt;
    dashboard = prefs.dashboard;
    if (prefs.lastScanRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(prefs.lastScanRaw);
        if (decoded is Map) {
          scan = ScanReport.fromJson(
            decoded.map((key, value) => MapEntry(key.toString(), value)),
          );
        }
      } catch (_) {}
    }
    AdService.instance.personalized = personalizedAds;
    BillingService.instance.onEntitled = (plan) {
      if (!premium || (plan == 'plus' && !premiumPlus)) setPremium(true, plus: plan == 'plus');
    };
    BillingService.instance.init();
    ready = true;
    notifyListeners();
    await refreshAll();
    if (!premium && consented) {
      await AdService.instance.init();
    }
    await AppAnalytics.instance.syncSubscription(premium: premium);
  }

  Future<void> refreshAll() async {
    final storageMap = await platform.storageStats();
    if (storageMap.isNotEmpty && asInt(storageMap['totalBytes']) > 0) {
      storage = StorageSnapshot.fromMap(storageMap);
    }
    final status = await platform.permissionStatus();
    if (status.isNotEmpty) {
      permission = {
        'photos': asBool(status['photos']),
        'notifications': asBool(status['notifications']),
        'allFiles': asBool(status['allFiles']),
        'usage': asBool(status['usage']),
      };
    }
    await _applyDeferredOriginals();
    notifyListeners();
  }

  Future<void> setOnboarded() async {
    onboarded = true;
    await prefs.setBool(PrefKeys.onboarded, true);
    notifyListeners();
  }

  Future<void> setConsent({required bool personalized}) async {
    consented = true;
    personalizedAds = personalized;
    AdService.instance.personalized = personalized;
    await prefs.setBool(PrefKeys.consented, true);
    await prefs.setBool(PrefKeys.personalizedAds, personalized);
    if (personalized) await platform.requestTracking();
    if (!premium) await AdService.instance.init();
    notifyListeners();
  }

  /// [plus] true = Premium Plus. Turning premium off also ends Plus.
  Future<void> setPremium(bool value, {bool plus = false}) async {
    premium = value;
    premiumPlus = value && (plus || premiumPlus);
    plan = premiumPlus ? 'plus' : (premium ? 'premium' : '');
    AdPolicy.premium = value;
    await prefs.setBool(PrefKeys.premium, value);
    await prefs.setBool(PrefKeys.premiumPlus, premiumPlus);
    if (value) {
      AdService.instance.ready = false;
    } else if (consented) {
      await AdService.instance.init();
    }
    await syncAutoCleanSchedule();
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    themeMode = mode;
    final id = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
    await prefs.setString(PrefKeys.themeMode, id);
    notifyListeners();
  }

  Future<void> setAccent(AppAccent value) async {
    if (value == AppAccent.purple && !premium && !FeaturePass.valid(PassFeature.themePurple)) return;
    accent = value;
    await prefs.setString(PrefKeys.accent, value.name);
    notifyListeners();
  }

  Future<void> setLanguage(String id) async {
    languageId = id;
    await prefs.setString(PrefKeys.language, id);
    notifyListeners();
  }

  Future<void> setQuickClean(Set<String> value) async {
    quickClean = value;
    await prefs.setStringList(PrefKeys.quickClean, value.toList());
    notifyListeners();
  }

  Future<void> toggleQuickCategory(String id, bool enabled) async {
    final next = Set<String>.from(quickClean);
    if (enabled) {
      next.add(id);
    } else {
      next.remove(id);
    }
    await setQuickClean(next);
  }

  Future<void> saveAnalysis(AnalysisPrefs value) async {
    analysis = value;
    await prefs.setJson(PrefKeys.analysis, value.toJson());
    notifyListeners();
  }

  Future<void> saveNotifications(NotificationPrefs value) async {
    notifications = value;
    await prefs.setJson(PrefKeys.notifications, value.toJson());
    notifyListeners();
  }

  Future<void> saveAutoClean(AutoCleanPrefs value) async {
    autoClean = value;
    await prefs.setJson(PrefKeys.autoClean, value.toJson());
    await prefs.setBool(PrefKeys.autoCleanEnabled, value.enabled && premium);
    await prefs.setBool('auto_clean_screenshots', value.categories['screenshots'] == true);
    await prefs.setBool('auto_clean_originals', value.categories['optimized_originals'] == true);
    await prefs.setBool('auto_clean_downloads', value.categories['downloads'] == true);
    await prefs.setInt('auto_clean_keep_days', value.keepDays);
    await prefs.setInt('auto_clean_threshold_mb', value.thresholdMb);
    await syncAutoCleanSchedule();
    notifyListeners();
  }

  Future<void> saveCloud(CloudPrefs value) async {
    cloud = value;
    await prefs.setJson(PrefKeys.cloud, value.toJson());
    notifyListeners();
  }

  Future<void> savePrivacy(PrivacyPrefs value) async {
    privacy = value;
    await prefs.setJson(PrefKeys.privacy, value.toJson());
    notifyListeners();
  }

  Future<void> setRealtime({bool? leftovers, bool? battery}) async {
    if (leftovers != null) {
      realtimeLeftovers = leftovers;
      await prefs.setBool(PrefKeys.realtimeLeftovers, leftovers);
    }
    if (battery != null) {
      batteryMonitoring = battery;
      await prefs.setBool(PrefKeys.batteryMonitoring, battery);
    }
    notifyListeners();
  }

  Future<void> setDashboard(List<String> tiles) async {
    dashboard = tiles;
    await prefs.setStringList(PrefKeys.dashboard, tiles);
    notifyListeners();
  }

  Future<void> syncAutoCleanSchedule() async {
    final enabled = premium && autoClean.enabled;
    await prefs.setBool(PrefKeys.autoCleanEnabled, enabled);
    await platform.scheduleAutoClean(enabled);
  }

  Future<ScanReport> runScan() async {
    final trackScan = AppAnalytics.instance.screenName == 'quick_clean' ||
        AppAnalytics.instance.screenName == 'scanning' ||
        AppAnalytics.instance.activeFeature == 'quick_clean';
    if (trackScan) AppAnalytics.instance.featureStep('scan_started');
    try {
    scanning = true;
    FeaturePass.endScanPasses();
    notifyListeners();
    final appsResult = await platform.listApps();
    final packages = asMapList(appsResult['apps'])
        .map((item) => asString(item['packageName']))
        .where((item) => item.isNotEmpty)
        .toSet();
    scan = await scanner.scan(scanSd: analysis.scanSd, installedPackages: packages);
    if (Platform.isAndroid) {
      final report = await platform.junkReport();
      final measured = asMapList(report['items']).map(JunkItem.fromJson).toList();
      if (measured.isNotEmpty) {
        final seen = scan.items.map((item) => item.id).toSet();
        final merged = [
          ...scan.items,
          for (final item in measured)
            if (seen.add(item.id)) item,
        ];
        final note = asString(report['note']);
        scan = ScanReport(
          items: merged,
          note: [scan.note, note].where((line) => line.isNotEmpty).join(' '),
          scannedAtMs: scan.scannedAtMs,
        );
      }
    }
    await prefs.setString(PrefKeys.lastScan, jsonEncode(scan.toJson()));
    await refreshAll();
    scanning = false;
    notifyListeners();
    return scan;
    } catch (error) {
      scanning = false;
      notifyListeners();
      final text = error.toString().toLowerCase();
      await AppAnalytics.instance.appError(
        category: 'storage_error',
        code: text.contains('enospc') || text.contains('no space') ? 'err_no_space' : 'err_storage',
        message: error.runtimeType.toString(),
        trigger: 'start_scan',
      );
      rethrow;
    }
  }

  Future<int> cleanCategories(Set<String> categories) async {
    final selected = scan.items.where((item) => categories.contains(item.category)).toList();
    return cleanItems(selected);
  }

  Future<int> cleanItems(List<JunkItem> items) async {
    AppAnalytics.instance.featureStep('processing_started');
    if (items.isEmpty) {
      AppAnalytics.instance.featureComplete(processed: false);
      return 0;
    }
    busy = true;
    notifyListeners();
    var freed = 0;
    try {
    freed = await scanner.deleteItems(items);
    if (items.any((item) => item.category == 'hidden_caches')) {
      final cleared = await platform.clearOwnCache();
      freed += asInt(cleared['freed']);
    }
    sessionFreed = freed;
    sessionDeleted = items;
    totalFreed += freed;
    lastCleanAt = DateTime.now().millisecondsSinceEpoch;
    await prefs.setInt(PrefKeys.totalFreed, totalFreed);
    await prefs.setInt(PrefKeys.lastCleanAt, lastCleanAt);
    final removed = items.map((item) => item.path).toSet();
    scan = ScanReport(
      items: scan.items.where((item) => !removed.contains(item.path)).toList(),
      note: scan.note,
      scannedAtMs: scan.scannedAtMs,
    );
    await prefs.setString(PrefKeys.lastScan, jsonEncode(scan.toJson()));
    busy = false;
    notifyListeners();
    AppAnalytics.instance.featureComplete(processed: true);
    return freed;
    } catch (error) {
      busy = false;
      notifyListeners();
      final text = error.toString().toLowerCase();
      await AppAnalytics.instance.appError(
        category: 'storage_error',
        code: text.contains('enospc') || text.contains('no space') ? 'err_no_space' : 'err_storage',
        message: error.runtimeType.toString(),
        trigger: 'start_clean',
        fatal: true,
      );
      rethrow;
    }
  }

  Future<void> loadMedia() async {
    photos = await _media('photo');
    videos = await _media('video');
    audios = await _media('audio');
    others = await _media('other');
    notifyListeners();
  }

  Future<List<MediaItem>> _media(String kind) async {
    final raw = await platform.listMedia(kind);
    return asMapList(raw['items']).map(MediaItem.fromMap).toList();
  }

  List<MediaItem> mediaForKind(String kind) {
    switch (kind) {
      case 'video':
        return videos;
      case 'audio':
        return audios;
      case 'other':
        return others;
      case 'similar':
        return _similar(photos);
      case 'bad':
      case 'bad_quality':
        return photos.where((item) => item.isBadQuality).toList();
      case 'sensitive':
        return photos.where((item) => item.isScreenshot).toList();
      case 'old':
        return photos.where((item) => item.isOld).toList();
      case 'optimizable':
        return photos.where((item) => item.isOptimizable).toList();
      case 'photos':
      default:
        return photos;
    }
  }

  List<MediaItem> _similar(List<MediaItem> source) {
    final used = <int>{};
    final result = <MediaItem>[];
    for (var i = 0; i < source.length; i++) {
      if (used.contains(i) || source[i].hash.isEmpty) continue;
      final group = <int>[i];
      for (var j = i + 1; j < source.length; j++) {
        if (source[j].hash.isEmpty) continue;
        if (hammingHex(source[i].hash, source[j].hash) <= 10) group.add(j);
      }
      if (group.length > 1) {
        used.addAll(group);
        for (final index in group) {
          result.add(source[index]);
        }
      }
    }
    return result;
  }

  Future<int> deleteMedia(List<String> ids) async {
    if (ids.isEmpty) {
      AppAnalytics.instance.featureComplete(processed: false);
      return 0;
    }
    AppAnalytics.instance.featureStep('file_selected');
    final known = [...photos, ...videos, ...audios, ...others];
    final freedGuess = known
        .where((item) => ids.contains(item.id))
        .fold<int>(0, (sum, item) => sum + item.bytes);
    final result = await platform.deleteMedia(ids);
    final freed = asInt(result['freed']) > 0 ? asInt(result['freed']) : freedGuess;
    if (asBool(result['ok']) || asInt(result['deleted']) > 0 || result['error'] == null) {
      totalFreed += freed;
      lastCleanAt = DateTime.now().millisecondsSinceEpoch;
      await prefs.setInt(PrefKeys.totalFreed, totalFreed);
      await prefs.setInt(PrefKeys.lastCleanAt, lastCleanAt);
      sessionFreed = freed;
    }
    await loadMedia();
    await refreshAll();
    AppAnalytics.instance.featureComplete(processed: true);
    return freed;
  }

  Future<Map<String, dynamic>> optimizePhotos(
    List<String> ids, {
    required bool replace,
    void Function(int done, int total)? onProgress,
  }) async {
    if (ids.isNotEmpty) AppAnalytics.instance.featureStep('quality_chosen');
    busy = true;
    notifyListeners();
    var freed = 0;
    var before = 0;
    var after = 0;
    var optimized = 0;
    var failed = 0;
    var message = '';
    for (var index = 0; index < ids.length; index++) {
      onProgress?.call(index, ids.length);
      var result = await platform.optimizePhotos([ids[index]], replace: replace);
      if (result['ok'] != true) {
        result = await _optimizePhotosInDart([ids[index]]);
      }
      freed += asInt(result['freed']);
      before += asInt(result['before']);
      after += asInt(result['after']);
      optimized += asInt(result['optimized']);
      failed += asInt(result['failed']);
      final note = asString(result['message']);
      if (note.isNotEmpty) message = note;
    }
    onProgress?.call(ids.length, ids.length);
    final result = {
      'ok': optimized > 0,
      'freed': freed,
      'before': before,
      'after': after,
      'optimized': optimized,
      'failed': failed,
      'message': message,
    };
    if (freed > 0) {
      totalFreed += freed;
      lastCleanAt = DateTime.now().millisecondsSinceEpoch;
      sessionFreed = freed;
      await prefs.setInt(PrefKeys.totalFreed, totalFreed);
      await prefs.setInt(PrefKeys.lastCleanAt, lastCleanAt);
    }
    await loadMedia();
    busy = false;
    notifyListeners();
    AppAnalytics.instance.featureComplete(processed: ids.isNotEmpty && optimized > 0);
    return result;
  }

  Future<Map<String, dynamic>> _optimizePhotosInDart(List<String> ids) async {
    var freed = 0;
    var before = 0;
    var after = 0;
    var optimized = 0;
    var failed = 0;
    final selected = photos.where((item) => ids.contains(item.id) && item.path.isNotEmpty);
    for (final item in selected) {
      try {
        final file = File(item.path);
        if (!file.existsSync()) {
          failed++;
          continue;
        }
        final original = await file.readAsBytes();
        before += original.length;
        final decoded = img.decodeImage(original);
        if (decoded == null) {
          failed++;
          continue;
        }
        final longest = decoded.width > decoded.height ? decoded.width : decoded.height;
        final scale = longest > 1920 ? 1920 / longest : 1.0;
        final resized = scale < 1
            ? img.copyResize(
                decoded,
                width: (decoded.width * scale).round(),
                height: (decoded.height * scale).round(),
              )
            : decoded;
        final encoded = img.encodeJpg(resized, quality: 70);
        if (encoded.length >= original.length) {
          failed++;
          continue;
        }
        final copy = File('${file.parent.path}${Platform.pathSeparator}opt_${file.uri.pathSegments.last}');
        await copy.writeAsBytes(encoded, flush: true);
        freed += original.length - encoded.length;
        after += encoded.length;
        optimized++;
        if (autoClean.categories['optimized_originals'] == true) {
          await _rememberOriginal(item.id);
        } else {
          await file.delete();
        }
      } catch (_) {
        failed++;
      }
    }
    return {
      'ok': optimized > 0,
      'freed': freed,
      'before': before,
      'after': after,
      'optimized': optimized,
      'failed': failed,
      'message': optimized == 0 ? 'No sandbox photos could be recompressed.' : '',
    };
  }

  Future<void> _rememberOriginal(String id) async {
    final raw = prefs.pendingOriginalsRaw;
    final list = <Map<String, dynamic>>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        for (final entry in decoded) {
          if (entry is Map) {
            list.add(entry.map((key, value) => MapEntry(key.toString(), value)));
          }
        }
      }
    } catch (_) {}
    list.add({'id': id, 'at': DateTime.now().millisecondsSinceEpoch});
    await prefs.setString(PrefKeys.pendingOriginals, jsonEncode(list));
  }

  Future<void> _applyDeferredOriginals() async {
    if (autoClean.categories['optimized_originals'] != true) return;
    final cutoff = DateTime.now()
        .subtract(Duration(days: autoClean.keepDays))
        .millisecondsSinceEpoch;
    List<dynamic> decoded;
    try {
      final raw = jsonDecode(prefs.pendingOriginalsRaw);
      decoded = raw is List ? raw : <dynamic>[];
    } catch (_) {
      return;
    }
    final keep = <Map<String, dynamic>>[];
    final due = <String>[];
    for (final entry in decoded) {
      if (entry is! Map) continue;
      final map = entry.map((key, value) => MapEntry(key.toString(), value));
      final at = asInt(map['at']);
      final id = asString(map['id']);
      if (id.isNotEmpty && at > 0 && at <= cutoff) {
        due.add(id);
      } else if (id.isNotEmpty) {
        keep.add(map);
      }
    }
    if (due.isNotEmpty) {
      await platform.deleteMedia(due);
      await prefs.setString(PrefKeys.pendingOriginals, jsonEncode(keep));
    }
  }

  Future<Map<String, dynamic>> optimizeVideos(
    List<String> ids, {
    required bool replace,
    void Function(int done, int total)? onProgress,
  }) async {
    busy = true;
    notifyListeners();
    var freed = 0;
    var before = 0;
    var after = 0;
    var optimized = 0;
    var failed = 0;
    var message = '';
    for (var index = 0; index < ids.length; index++) {
      onProgress?.call(index, ids.length);
      final result = await platform.optimizeVideos([ids[index]], replace: replace);
      freed += asInt(result['freed']);
      before += asInt(result['before']);
      after += asInt(result['after']);
      optimized += asInt(result['optimized']);
      failed += asInt(result['failed']);
      final note = asString(result['message']);
      if (note.isNotEmpty) message = note;
    }
    onProgress?.call(ids.length, ids.length);
    final result = {
      'ok': optimized > 0,
      'freed': freed,
      'before': before,
      'after': after,
      'optimized': optimized,
      'failed': failed,
      'message': message,
    };
    if (freed > 0) {
      totalFreed += freed;
      lastCleanAt = DateTime.now().millisecondsSinceEpoch;
      sessionFreed = freed;
      await prefs.setInt(PrefKeys.totalFreed, totalFreed);
      await prefs.setInt(PrefKeys.lastCleanAt, lastCleanAt);
    }
    await loadMedia();
    busy = false;
    notifyListeners();
    return result;
  }

  Future<void> loadApps() async {
    final raw = await platform.listApps();
    apps = asMapList(raw['apps']).map(InstalledApp.fromMap).toList();
    usageDays = asMapList(raw['days']).map(DayUsage.fromMap).toList();
    appsNote = asString(raw['note']);
    final packages = await platform.installedPackages(const [
      'com.antivirus',
      'com.avg.android.vpn',
      'com.alarmclock.xtreme.free',
    ]);
    partnerApps = {};
    final installed = packages['installed'];
    if (installed is Map) {
      installed.forEach((key, value) {
        partnerApps[key.toString()] = asBool(value);
      });
    }
    notifyListeners();
  }

  Future<void> loadSystem() async {
    system = await platform.systemInfo();
    notifyListeners();
  }

  List<Tip> buildTips() {
    final tips = <Tip>[
      if (freeUpBytes > 20 * 1024 * 1024)
        Tip(
          id: 'junk',
          title: 'Junk is ready to clear',
          body: '${formatBytes(freeUpBytes)} can be reviewed in Quick Clean.',
          priority: 'junk',
          route: '/quick_clean',
        ),
      if (storage.freeBytes > 0 && storage.freeBytes < storage.totalBytes * 0.15)
        Tip(
          id: 'storage',
          title: 'Storage is getting tight',
          body: 'Less than 15% of storage is free. Clean junk or large media.',
          priority: 'storage',
          route: '/storage',
        ),
      if (photos.where((item) => item.isOld).length >= 5)
        Tip(
          id: 'old-photos',
          title: 'Old photos are piling up',
          body: 'Photos older than a year are ready to review.',
          priority: 'photos',
          route: '/photo_grid/old',
          premium: true,
        ),
      if (photos.where((item) => item.isOptimizable).isNotEmpty)
        Tip(
          id: 'optimize',
          title: 'Large photos can be optimized',
          body: 'Photo Optimizer recompresses heavy JPEGs.',
          priority: 'photos',
          route: '/photo_optimizer',
          premium: true,
        ),
      if (videos.where((item) => item.bytes >= 8 * 1024 * 1024).isNotEmpty)
        Tip(
          id: 'videos',
          title: 'Large videos found',
          body: 'Video Optimizer can transcode clips toward 720p.',
          priority: 'storage',
          route: '/video_optimizer',
          premium: true,
        ),
      if (apps.where((app) => app.unused).isNotEmpty)
        Tip(
          id: 'unused',
          title: 'Unused apps',
          body: 'Some apps have not been opened in 30 days.',
          priority: 'apps',
          route: '/app_list/unused',
        ),
      Tip(
        id: 'sleep',
        title: 'Sleep apps that drain battery',
        body: platform.isIos
            ? 'Sleep Mode is not available on iOS. Open the screen to see why.'
            : 'Open system force-stop for apps you rarely need running.',
        priority: 'battery',
        route: '/sleep_mode',
        premium: true,
      ),
      if (scan.bytesFor('browser_data') > 0)
        Tip(
          id: 'browser',
          title: 'Browser cache found',
          body: '${formatBytes(scan.bytesFor('browser_data'))} of browser data was measured.',
          priority: 'junk',
          route: '/browser_cleaner',
          premium: true,
        ),
    ];
    final order = analysis.tipPriority;
    tips.sort((a, b) {
      final ai = order.indexOf(a.priority);
      final bi = order.indexOf(b.priority);
      return (ai < 0 ? 99 : ai).compareTo(bi < 0 ? 99 : bi);
    });
    return tips;
  }

  String hashPassword(String email, String password) {
    return sha256.convert(utf8.encode('${email.trim().toLowerCase()}::$password')).toString();
  }

  bool get _firebaseReady => Firebase.apps.isNotEmpty;

  String _authError(FirebaseAuthException e) => switch (e.code) {
        'user-not-found' || 'wrong-password' || 'invalid-credential' => 'Email or password is wrong.',
        'email-already-in-use' => 'An account with this email already exists. Sign in instead.',
        'weak-password' => 'Use a stronger password (at least 6 characters).',
        'invalid-email' => 'That email address is not valid.',
        'network-request-failed' => 'No internet connection. Try again.',
        'too-many-requests' => 'Too many attempts. Wait a moment and try again.',
        _ => e.message ?? 'Sign-in failed. Try again.',
      };

  Future<String?> signInWithEmail(String email, String password) async {
    final normalized = email.trim().toLowerCase();
    if (!normalized.contains('@') || password.length < 6) {
      return 'Use a valid email and a password of at least 6 characters.';
    }
    if (_firebaseReady) {
      try {
        await FirebaseAuth.instance.signInWithEmailAndPassword(email: normalized, password: password);
        await signInProvider('email', normalized);
        return null;
      } on FirebaseAuthException catch (e) {
        return _authError(e);
      } catch (_) {}
    }
    if (accountEmail.isEmpty || accountPasswordHash.isEmpty) {
      return 'No local account yet. Create one first.';
    }
    if (normalized != accountEmail || hashPassword(normalized, password) != accountPasswordHash) {
      return 'Email or password does not match this device.';
    }
    authProvider = 'email';
    await prefs.setString(PrefKeys.authProvider, 'email');
    notifyListeners();
    return null;
  }

  Future<String?> createAccount(String email, String password) async {
    final normalized = email.trim().toLowerCase();
    if (!normalized.contains('@') || password.length < 6) {
      return 'Use a valid email and a password of at least 6 characters.';
    }
    if (_firebaseReady) {
      try {
        await FirebaseAuth.instance.createUserWithEmailAndPassword(email: normalized, password: password);
        await signInProvider('email', normalized);
        return null;
      } on FirebaseAuthException catch (e) {
        return _authError(e);
      } catch (_) {}
    }
    accountEmail = normalized;
    accountPasswordHash = hashPassword(normalized, password);
    authProvider = 'email';
    await prefs.setString(PrefKeys.accountEmail, normalized);
    await prefs.setString(PrefKeys.accountPasswordHash, accountPasswordHash);
    await prefs.setString(PrefKeys.authProvider, 'email');
    notifyListeners();
    return null;
  }

  Future<void> signInProvider(String provider, String email) async {
    accountEmail = email.trim().toLowerCase();
    authProvider = provider;
    accountPasswordHash = '';
    await prefs.setString(PrefKeys.accountEmail, accountEmail);
    await prefs.setString(PrefKeys.accountPasswordHash, '');
    await prefs.setString(PrefKeys.authProvider, provider);
    notifyListeners();
  }

  /// With Firebase: sends a reset email ([password] unused). Without: local reset.
  Future<String?> resetPassword(String email, String password) async {
    final normalized = email.trim().toLowerCase();
    if (_firebaseReady && normalized.contains('@')) {
      try {
        await FirebaseAuth.instance.sendPasswordResetEmail(email: normalized);
        return null;
      } on FirebaseAuthException catch (e) {
        return _authError(e);
      } catch (_) {}
    }
    if (normalized != accountEmail || accountEmail.isEmpty) {
      return 'That email does not match the local account on this device.';
    }
    if (authProvider == 'google' || authProvider == 'apple') {
      return 'This account uses $authProvider sign-in, so there is no local password to reset.';
    }
    if (password.length < 6) return 'Use at least 6 characters.';
    accountPasswordHash = hashPassword(normalized, password);
    await prefs.setString(PrefKeys.accountPasswordHash, accountPasswordHash);
    notifyListeners();
    return null;
  }

  Future<void> signOut() async {
    if (_firebaseReady) {
      try {
        await FirebaseAuth.instance.signOut();
      } catch (_) {}
    }
    accountEmail = '';
    accountPasswordHash = '';
    authProvider = '';
    await prefs.setString(PrefKeys.accountEmail, '');
    await prefs.setString(PrefKeys.accountPasswordHash, '');
    await prefs.setString(PrefKeys.authProvider, '');
    notifyListeners();
  }

  bool redeemCode(String code) {
    const accepted = {'AVGPLUS', 'CLEAN10', 'YEARLY', 'MONTHLY', 'AVG-PREMIUM'};
    return accepted.contains(code.trim().toUpperCase());
  }
}

extension AppControllerContext on BuildContext {
  AppController get app => watch<AppController>();
}
