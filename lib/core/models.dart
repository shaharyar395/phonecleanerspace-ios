import 'format.dart';

class AppLanguage {
  const AppLanguage({
    required this.id,
    required this.label,
    required this.languageCode,
    this.countryCode,
    this.rtl = false,
  });

  final String id;
  final String label;
  final String languageCode;
  final String? countryCode;
  final bool rtl;
}

const List<AppLanguage> kLanguages = [
  AppLanguage(id: 'ca', label: 'Català', languageCode: 'ca'),
  AppLanguage(id: 'da', label: 'Dansk', languageCode: 'da'),
  AppLanguage(id: 'de', label: 'Deutsch', languageCode: 'de'),
  AppLanguage(id: 'en', label: 'English', languageCode: 'en'),
  AppLanguage(id: 'es', label: 'Español', languageCode: 'es'),
  AppLanguage(id: 'fr', label: 'Français', languageCode: 'fr'),
  AppLanguage(id: 'id', label: 'Indonesia', languageCode: 'id'),
  AppLanguage(id: 'it', label: 'Italiano', languageCode: 'it'),
  AppLanguage(id: 'hu', label: 'Magyar', languageCode: 'hu'),
  AppLanguage(id: 'nl', label: 'Nederlands', languageCode: 'nl'),
  AppLanguage(id: 'nb', label: 'Norsk bokmål', languageCode: 'nb'),
  AppLanguage(id: 'pl', label: 'Polski', languageCode: 'pl'),
  AppLanguage(id: 'pt', label: 'Português', languageCode: 'pt'),
  AppLanguage(
    id: 'pt_PT',
    label: 'Português (Portugal)',
    languageCode: 'pt',
    countryCode: 'PT',
  ),
  AppLanguage(id: 'ro', label: 'Română', languageCode: 'ro'),
  AppLanguage(id: 'sk', label: 'Slovenčina', languageCode: 'sk'),
  AppLanguage(id: 'fi', label: 'Suomi', languageCode: 'fi'),
  AppLanguage(id: 'sv', label: 'Svenska', languageCode: 'sv'),
  AppLanguage(id: 'tr', label: 'Türkçe', languageCode: 'tr'),
  AppLanguage(id: 'cs', label: 'Čeština', languageCode: 'cs'),
  AppLanguage(id: 'el', label: 'Ελληνικά', languageCode: 'el'),
  AppLanguage(id: 'bg', label: 'Български', languageCode: 'bg'),
  AppLanguage(id: 'ru', label: 'Русский', languageCode: 'ru'),
  AppLanguage(id: 'uk', label: 'Українська', languageCode: 'uk'),
  AppLanguage(id: 'ar', label: 'العربية', languageCode: 'ar', rtl: true),
  AppLanguage(id: 'hi', label: 'हिन्दी', languageCode: 'hi'),
  AppLanguage(id: 'th', label: 'ไทย', languageCode: 'th'),
  AppLanguage(id: 'ko', label: '한국어', languageCode: 'ko'),
  AppLanguage(id: 'zh', label: '中文 (简体)', languageCode: 'zh'),
  AppLanguage(id: 'ja', label: '日本語', languageCode: 'ja'),
  AppLanguage(id: 'vi', label: 'Tiếng Việt', languageCode: 'vi'),
];

AppLanguage languageById(String id) {
  return kLanguages.firstWhere(
    (language) => language.id == id,
    orElse: () => kLanguages.firstWhere((language) => language.id == 'en'),
  );
}

class QuickCategory {
  const QuickCategory({
    required this.id,
    required this.label,
    required this.description,
    required this.defaultOn,
    required this.alwaysAvailable,
  });

  final String id;
  final String label;
  final String description;
  final bool defaultOn;
  final bool alwaysAvailable;
}

const List<QuickCategory> kQuickCategories = [
  QuickCategory(
    id: 'visible_caches',
    label: 'Visible caches',
    description: 'App cache and temporary files this cleaner can reach.',
    defaultOn: true,
    alwaysAvailable: true,
  ),
  QuickCategory(
    id: 'residual_files',
    label: 'Residual files',
    description: 'Leftover logs and temporary files.',
    defaultOn: true,
    alwaysAvailable: true,
  ),
  QuickCategory(
    id: 'installed_apks',
    label: 'Installed APKs',
    description: 'Installer packages sitting in downloads.',
    defaultOn: true,
    alwaysAvailable: true,
  ),
  QuickCategory(
    id: 'ad_caches',
    label: 'Ad caches',
    description: 'Cached advertising files.',
    defaultOn: true,
    alwaysAvailable: true,
  ),
  QuickCategory(
    id: 'thumbnails',
    label: 'Thumbnails',
    description: 'Gallery thumbnail caches.',
    defaultOn: true,
    alwaysAvailable: true,
  ),
  QuickCategory(
    id: 'empty_folders',
    label: 'Empty folders',
    description: 'Folders with nothing inside.',
    defaultOn: true,
    alwaysAvailable: true,
  ),
  QuickCategory(
    id: 'hidden_caches',
    label: 'Hidden caches',
    description: 'Dot-folders and hidden cache directories.',
    defaultOn: true,
    alwaysAvailable: false,
  ),
  QuickCategory(
    id: 'browser_data',
    label: 'Browser data',
    description: 'Browser cache folders when the system exposes them.',
    defaultOn: true,
    alwaysAvailable: false,
  ),
  QuickCategory(
    id: 'downloads',
    label: 'Downloads / files to review',
    description: 'Files in Download. Off until you choose them.',
    defaultOn: false,
    alwaysAvailable: false,
  ),
  QuickCategory(
    id: 'trash',
    label: 'Trash',
    description: 'Files already moved to trash folders.',
    defaultOn: true,
    alwaysAvailable: false,
  ),
  QuickCategory(
    id: 'large_old',
    label: 'Large / old files',
    description: 'Large or old files outside the camera roll.',
    defaultOn: false,
    alwaysAvailable: false,
  ),
  QuickCategory(
    id: 'app_leftovers',
    label: 'App leftovers',
    description: 'Folders left behind by removed apps, when readable.',
    defaultOn: true,
    alwaysAvailable: false,
  ),
];

QuickCategory categoryById(String id) {
  return kQuickCategories.firstWhere((category) => category.id == id);
}

Set<String> defaultQuickCleanSelection() {
  return kQuickCategories
      .where((category) => category.defaultOn)
      .map((category) => category.id)
      .toSet();
}

class JunkItem {
  const JunkItem({
    required this.id,
    required this.path,
    required this.name,
    required this.category,
    required this.bytes,
    this.isDir = false,
    this.deletable = true,
  });

  final String id;
  final String path;
  final String name;
  final String category;
  final int bytes;
  final bool isDir;
  final bool deletable;

  Map<String, dynamic> toJson() => {
    'id': id,
    'path': path,
    'name': name,
    'category': category,
    'bytes': bytes,
    'isDir': isDir,
    'deletable': deletable,
  };

  factory JunkItem.fromJson(Map<String, dynamic> json) {
    return JunkItem(
      id: asString(json['id']),
      path: asString(json['path']),
      name: asString(json['name']),
      category: asString(json['category']),
      bytes: asInt(json['bytes']),
      isDir: asBool(json['isDir']),
      deletable: json.containsKey('deletable') ? asBool(json['deletable']) : true,
    );
  }
}

class StorageSnapshot {
  const StorageSnapshot({
    this.totalBytes = 0,
    this.freeBytes = 0,
    this.photos = 0,
    this.videos = 0,
    this.audio = 0,
    this.other = 0,
    this.apps = 0,
    this.estimated = false,
    this.note = '',
  });

  final int totalBytes;
  final int freeBytes;
  final int photos;
  final int videos;
  final int audio;
  final int other;
  final int apps;
  final bool estimated;
  final String note;

  int get usedBytes {
    final used = totalBytes - freeBytes;
    return used < 0 ? 0 : used;
  }

  factory StorageSnapshot.fromMap(Map<String, dynamic> json) {
    return StorageSnapshot(
      totalBytes: asInt(json['totalBytes']),
      freeBytes: asInt(json['freeBytes']),
      photos: asInt(json['photos']),
      videos: asInt(json['videos']),
      audio: asInt(json['audio']),
      other: asInt(json['other']),
      apps: asInt(json['apps']),
      estimated: asBool(json['estimated']),
      note: asString(json['note']),
    );
  }
}

class MediaItem {
  const MediaItem({
    required this.id,
    required this.name,
    required this.kind,
    required this.bytes,
    this.width = 0,
    this.height = 0,
    this.dateMs = 0,
    this.bucket = '',
    this.hash = '',
    this.path = '',
    this.blur = 0,
    this.mean = 0,
  });

  final String id;
  final String name;
  final String kind;
  final int bytes;
  final int width;
  final int height;
  final int dateMs;
  final String bucket;
  final String hash;
  final String path;
  final double blur;
  final double mean;

  bool get isScreenshot {
    final blob = '${bucket.toLowerCase()} ${name.toLowerCase()} ${path.toLowerCase()}';
    return blob.contains('screenshot') || blob.contains('screen_shot') || blob.contains('screen-shot');
  }

  bool get isOld {
    if (dateMs <= 0) return false;
    final age = DateTime.now().millisecondsSinceEpoch - dateMs;
    return age > const Duration(days: 365).inMilliseconds;
  }

  bool get isBadQuality {
    if (blur <= 0 && mean <= 0) return false;
    return blur < 90 || mean < 38 || mean > 225;
  }

  bool get isOptimizable => kind == 'photo' && (bytes >= 1500 * 1024 || width >= 2400);

  factory MediaItem.fromMap(Map<String, dynamic> json) {
    return MediaItem(
      id: asString(json['id']),
      name: asString(json['name']),
      kind: asString(json['kind']),
      bytes: asInt(json['bytes']),
      width: asInt(json['width']),
      height: asInt(json['height']),
      dateMs: asInt(json['dateMs']),
      bucket: asString(json['bucket']),
      hash: asString(json['hash']),
      path: asString(json['path']),
      blur: json['blur'] is num ? (json['blur'] as num).toDouble() : 0,
      mean: json['mean'] is num ? (json['mean'] as num).toDouble() : 0,
    );
  }
}

class InstalledApp {
  const InstalledApp({
    required this.packageName,
    required this.label,
    this.sizeBytes = 0,
    this.lastUsedMs = 0,
    this.foregroundMs = 0,
    this.launchCount = 0,
    this.system = false,
  });

  final String packageName;
  final String label;
  final int sizeBytes;
  final int lastUsedMs;
  final int foregroundMs;
  final int launchCount;
  final bool system;

  bool get unused {
    if (system) return false;
    if (lastUsedMs <= 0) return true;
    final age = DateTime.now().millisecondsSinceEpoch - lastUsedMs;
    return age > const Duration(days: 30).inMilliseconds;
  }

  factory InstalledApp.fromMap(Map<String, dynamic> json) {
    return InstalledApp(
      packageName: asString(json['packageName']),
      label: asString(json['label']).isEmpty
          ? asString(json['packageName'])
          : asString(json['label']),
      sizeBytes: asInt(json['sizeBytes']),
      lastUsedMs: asInt(json['lastUsedMs']),
      foregroundMs: asInt(json['foregroundMs']),
      launchCount: asInt(json['launchCount']),
      system: asBool(json['system']),
    );
  }
}

class DayUsage {
  const DayUsage({required this.label, required this.ms});

  final String label;
  final int ms;

  factory DayUsage.fromMap(Map<String, dynamic> json) {
    return DayUsage(label: asString(json['label']), ms: asInt(json['ms']));
  }
}

class Tip {
  const Tip({
    required this.id,
    required this.title,
    required this.body,
    required this.priority,
    required this.route,
    this.premium = false,
  });

  final String id;
  final String title;
  final String body;
  final String priority;
  final String route;
  final bool premium;
}

class FeatureInfo {
  const FeatureInfo({
    required this.id,
    required this.title,
    required this.summary,
    required this.route,
    required this.detail,
  });

  final String id;
  final String title;
  final String summary;
  final String route;
  final String detail;
}

const List<FeatureInfo> kFeatures = [
  FeatureInfo(
    id: 'deep_clean',
    title: 'Deep Clean',
    summary: 'Hidden caches, leftovers, and residual files in one pass.',
    route: '/deep_clean',
    detail:
        'Deep Clean adds hidden caches, browser leftovers, and app folders that Quick Clean leaves alone. On Android it deletes what the storage APIs allow. On iOS it reports sandbox junk only.',
  ),
  FeatureInfo(
    id: 'auto_cleaning',
    title: 'Auto Cleaning',
    summary: 'Daily cleanup for junk, downloads, and screenshots.',
    route: '/auto_cleaning',
    detail:
        'Turn on a daily pass for junk, old downloads, screenshots, and optimized originals. Android uses WorkManager and re-arms after reboot. iOS uses a best-effort background task.',
  ),
  FeatureInfo(
    id: 'browser_cleaner',
    title: 'Browser Cleaner',
    summary: 'Browser cache sizes and a focused clean.',
    route: '/browser_cleaner',
    detail:
        'Shows cache left by Chrome, Firefox, Opera, and Samsung Internet when those folders are readable. iOS cannot clear other browsers.',
  ),
  FeatureInfo(
    id: 'sleep_mode',
    title: 'Sleep Mode',
    summary: 'Send selected apps to their system force-stop screen.',
    route: '/sleep_mode',
    detail:
        'Pick apps and open each system App info page so you can force-stop them. Silent force-stop is not available. An optional Accessibility service can be enabled later for assistance. Sleep Mode actions are not available on iOS.',
  ),
  FeatureInfo(
    id: 'custom_dashboard',
    title: 'Custom dashboard',
    summary: 'Choose the shortcuts on Home.',
    route: '/feature/custom_dashboard',
    detail: 'Show or hide Sleep Mode, Tips, Media, Apps, and Auto Cleaning on the Home tab.',
  ),
  FeatureInfo(
    id: 'photo_optimizer',
    title: 'Photo Optimizer',
    summary: 'Recompress large photos and show bytes freed.',
    route: '/photo_optimizer',
    detail:
        'Lists large photos, resizes them toward 1920px, and saves a JPEG. You can replace the original or keep an optimized copy.',
  ),
  FeatureInfo(
    id: 'video_optimizer',
    title: 'Video Optimizer',
    summary: 'Transcode videos around 8 MB and up toward 720p.',
    route: '/video_optimizer',
    detail:
        'Lists large videos and transcodes them toward 720p when the platform encoder is available, then shows a summary of bytes freed.',
  ),
];

FeatureInfo featureById(String id) {
  return kFeatures.firstWhere(
    (feature) => feature.id == id,
    orElse: () => kFeatures.first,
  );
}

const List<String> kDashboardTiles = [
  'sleep_mode',
  'tips',
  'media',
  'apps',
  'auto_cleaning',
];

/// Extra shortcuts for the custom dashboard (same set as Android DashboardShortcuts).
/// The last three are Premium Plus only.
const List<String> kDashboardExtras = [
  'deep_clean',
  'system_info',
  'cloud_transfers',
  'themes',
  'battery',
  'app_lock',
  'photo_vault',
  'scam_protection',
];

const List<String> kTipPriorities = [
  'storage',
  'junk',
  'photos',
  'apps',
  'battery',
];

const List<String> kNotificationChannels = [
  'junk',
  'applications',
  'photos',
  'other',
  'progress',
];

const List<String> kAutoCleanCategories = [
  'junk',
  'downloads',
  'screenshots',
  'optimized_originals',
];

int hammingHex(String a, String b) {
  if (a.isEmpty || b.isEmpty) return 64;
  final ai = int.tryParse(a, radix: 16);
  final bi = int.tryParse(b, radix: 16);
  if (ai == null || bi == null) return 64;
  var x = ai ^ bi;
  var count = 0;
  for (var i = 0; i < 64; i++) {
    if ((x & 1) == 1) count++;
    x = x >>> 1;
  }
  return count;
}

const List<String> kRoutePaths = [
  '/splash',
  '/get_started',
  '/updating_db',
  '/intro',
  '/premium_gate',
  '/onboarding',
  '/permissions',
  '/permission_needed',
  '/scanning',
  '/ready',
  '/continue_ads',
  '/consent',
  '/home',
  '/tools',
  '/storage',
  '/account',
  '/quick_clean',
  '/cleaning',
  '/advanced_issues',
  '/cleaning_results',
  '/space_cleaned',
  '/media_overview',
  '/storage_gate/:kind',
  '/photo_grid/:kind',
  '/apps_gate',
  '/apps_overview',
  '/app_list/:kind',
  '/tips',
  '/system_info',
  '/cloud_transfers',
  '/settings',
  '/settings/quick_clean',
  '/settings/analysis',
  '/settings/notifications',
  '/settings/notifications/:id',
  '/settings/realtime',
  '/settings/cloud',
  '/settings/privacy',
  '/settings/language',
  '/auto_cleaning',
  '/auto_cleaning/:id',
  '/themes',
  '/premium',
  '/premium_resolve',
  '/premium_features',
  '/feature/:id',
  '/feature_upsell/:id',
  '/sign_in',
  '/forgot_password',
  '/redeem_subscription',
  '/redeem_activation',
  '/about',
  '/licenses',
  '/deep_clean',
  '/browser_cleaner',
  '/sleep_mode',
  '/photo_optimizer',
  '/video_optimizer',
];
