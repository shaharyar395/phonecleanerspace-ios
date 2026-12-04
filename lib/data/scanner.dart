import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../core/models.dart';

class ScanReport {
  const ScanReport({
    required this.items,
    required this.note,
    required this.scannedAtMs,
  });

  final List<JunkItem> items;
  final String note;
  final int scannedAtMs;

  int bytesFor(String category) {
    var total = 0;
    for (final item in items) {
      if (item.category == category) total += item.bytes;
    }
    return total;
  }

  int countFor(String category) {
    var total = 0;
    for (final item in items) {
      if (item.category == category) total++;
    }
    return total;
  }

  Map<String, dynamic> toJson() => {
    'items': items.map((item) => item.toJson()).toList(),
    'note': note,
    'scannedAtMs': scannedAtMs,
  };

  factory ScanReport.fromJson(Map<String, dynamic> json) {
    final raw = json['items'];
    final items = <JunkItem>[];
    if (raw is List) {
      for (final entry in raw) {
        if (entry is Map) {
          items.add(
            JunkItem.fromJson(entry.map((key, value) => MapEntry(key.toString(), value))),
          );
        }
      }
    }
    return ScanReport(
      items: items,
      note: json['note']?.toString() ?? '',
      scannedAtMs: json['scannedAtMs'] is num ? (json['scannedAtMs'] as num).toInt() : 0,
    );
  }

  static ScanReport empty({String note = ''}) => ScanReport(
    items: const [],
    note: note,
    scannedAtMs: DateTime.now().millisecondsSinceEpoch,
  );
}

class JunkScanner {
  Future<ScanReport> scan({
    required bool scanSd,
    required Set<String> installedPackages,
  }) async {
    final roots = <Directory>[];
    final notes = <String>[];
    try {
      roots.add(await getTemporaryDirectory());
      roots.add(await getApplicationCacheDirectory());
    } catch (error) {
      notes.add('Private cache was not readable ($error).');
    }

    if (Platform.isAndroid && scanSd) {
      const candidates = [
        '/storage/emulated/0/Download',
        '/storage/emulated/0/Downloads',
        '/storage/emulated/0/DCIM/.thumbnails',
        '/storage/emulated/0/Pictures/.thumbnails',
        '/storage/emulated/0/.thumbnails',
        '/storage/emulated/0/Android/data/com.avg.cleaner/cache',
        '/storage/emulated/0/LOST.DIR',
        '/storage/emulated/0/Documents',
        '/storage/emulated/0/Movies',
        '/storage/emulated/0/Music',
        '/storage/emulated/0/WhatsApp',
        '/storage/emulated/0/Telegram',
        '/storage/emulated/0/.cache',
        '/storage/emulated/0/cache',
        '/storage/emulated/0/temp',
        '/storage/emulated/0/tmp',
        '/storage/emulated/0/Android/obb',
        '/storage/emulated/0/Android/media',
      ];
      for (final path in candidates) {
        final dir = Directory(path);
        if (dir.existsSync()) roots.add(dir);
      }
      final browserCaches = [
        '/storage/emulated/0/Android/data/com.android.chrome/cache',
        '/storage/emulated/0/Android/data/org.mozilla.firefox/cache',
        '/storage/emulated/0/Android/data/com.opera.browser/cache',
        '/storage/emulated/0/Android/data/com.sec.android.app.sbrowser/cache',
      ];
      for (final path in browserCaches) {
        final dir = Directory(path);
        if (dir.existsSync()) roots.add(dir);
      }
      final dataRoot = Directory('/storage/emulated/0/Android/data');
      if (dataRoot.existsSync()) {
        try {
          for (final entity in dataRoot.listSync(followLinks: false)) {
            if (entity is! Directory) continue;
            final packageName = entity.path.split('/').last;
            if (packageName == 'com.avg.cleaner') continue;
            if (!installedPackages.contains(packageName)) {
              roots.add(entity);
            } else {
              final cache = Directory('${entity.path}/cache');
              final codeCache = Directory('${entity.path}/code_cache');
              if (cache.existsSync()) roots.add(cache);
              if (codeCache.existsSync()) roots.add(codeCache);
            }
          }
        } catch (_) {
          notes.add('Android/data is locked. Allow All files access to scan more leftovers.');
        }
      }
      for (final packageName in installedPackages.take(180)) {
        for (final suffix in ['cache', 'code_cache']) {
          final dir = Directory('/storage/emulated/0/Android/data/$packageName/$suffix');
          if (dir.existsSync()) roots.add(dir);
        }
      }
    } else if (Platform.isIOS) {
      notes.add(
        'iOS only allows cleaning this app sandbox. Photo library size is reported separately and is not deleted as junk.',
      );
    } else if (Platform.isAndroid && !scanSd) {
      notes.add('SD card scan is off in Analysis settings. Only app cache was checked.');
    }

    final items = <JunkItem>[];
    final seen = <String>{};
    for (final root in roots) {
      _walk(
        directory: root,
        depth: 0,
        items: items,
        seen: seen,
        installedPackages: installedPackages,
      );
      if (items.length > 4000) break;
    }

    if (items.isEmpty && notes.isEmpty) {
      notes.add(
        Platform.isIOS
            ? 'No junk files were found in this app sandbox.'
            : 'No junk files were found in the folders this app can read.',
      );
    }
    return ScanReport(
      items: items,
      note: notes.join(' '),
      scannedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
  }

  void _walk({
    required Directory directory,
    required int depth,
    required List<JunkItem> items,
    required Set<String> seen,
    required Set<String> installedPackages,
  }) {
    if (depth > 8 || items.length > 4000) return;
    List<FileSystemEntity> children;
    try {
      children = directory.listSync(followLinks: false);
    } catch (_) {
      return;
    }
    if (children.isEmpty && depth > 0 && _safe(directory.path)) {
      _add(
        items,
        seen,
        JunkItem(
          id: directory.path,
          path: directory.path,
          name: _name(directory.path),
          category: 'empty_folders',
          bytes: 0,
          isDir: true,
        ),
      );
      return;
    }
    for (final entity in children) {
      if (items.length > 4000) return;
      if (entity is Directory) {
        final lower = entity.path.toLowerCase();
        if (lower.endsWith('/cache') || lower.contains('/cache/')) {
          _walk(
            directory: entity,
            depth: depth + 1,
            items: items,
            seen: seen,
            installedPackages: installedPackages,
          );
        } else if (lower.contains('.thumbnails') || lower.endsWith('/thumbnails')) {
          _walk(
            directory: entity,
            depth: depth + 1,
            items: items,
            seen: seen,
            installedPackages: installedPackages,
          );
        } else {
          _walk(
            directory: entity,
            depth: depth + 1,
            items: items,
            seen: seen,
            installedPackages: installedPackages,
          );
        }
      } else if (entity is File) {
        final item = _classify(entity, installedPackages);
        if (item != null) _add(items, seen, item);
      }
    }
  }

  void _add(List<JunkItem> items, Set<String> seen, JunkItem item) {
    if (!_safe(item.path) || !seen.add(item.path)) return;
    items.add(item);
  }

  JunkItem? _classify(File file, Set<String> installedPackages) {
    final path = file.path.replaceAll('\\', '/');
    final lower = path.toLowerCase();
    final name = _name(path);
    int bytes;
    DateTime modified;
    try {
      bytes = file.lengthSync();
      modified = file.lastModifiedSync();
    } catch (_) {
      return null;
    }
    if (bytes < 0) return null;
    final age = DateTime.now().difference(modified);

    String category;
    if (lower.endsWith('.apk')) {
      category = 'installed_apks';
    } else if (lower.contains('/.thumbnails') ||
        lower.contains('/thumbnails/') ||
        lower.endsWith('.thumb') ||
        name.startsWith('.thumb')) {
      category = 'thumbnails';
    } else if (lower.contains('/ads/') ||
        lower.contains('adcache') ||
        lower.contains('admob') ||
        lower.contains('applovin') ||
        lower.contains('/vungle') ||
        lower.contains('chartboost') ||
        lower.contains('unityads') ||
        lower.contains('mopub') ||
        lower.contains('ironsource') ||
        lower.contains('fyber')) {
      category = 'ad_caches';
    } else if (lower.contains('/.trash') ||
        lower.contains('/trash/') ||
        lower.contains('lost.dir')) {
      category = 'trash';
    } else if (name.startsWith('.') || lower.contains('/.')) {
      category = 'visible_caches';
    } else if (lower.contains('/download/') || lower.contains('/downloads/')) {
      if (bytes >= 50 * 1024 * 1024 || age.inDays >= 180) {
        category = 'large_old';
      } else {
        category = 'downloads';
      }
    } else if ((lower.endsWith('.log') || lower.endsWith('.tmp') || lower.endsWith('.temp')) &&
        !lower.contains('/dcim/')) {
      category = 'residual_files';
    } else if (bytes >= 80 * 1024 * 1024 &&
        age.inDays >= 180 &&
        !lower.contains('/dcim/') &&
        (lower.contains('/movies/') || lower.contains('/documents/'))) {
      category = 'large_old';
    } else if (lower.contains('/cache') || lower.contains('/tmp') || lower.contains('/caches/')) {
      category = 'visible_caches';
    } else if (_looksLikeLeftover(lower, installedPackages)) {
      category = 'app_leftovers';
    } else {
      return null;
    }

    return JunkItem(
      id: path,
      path: path,
      name: name,
      category: category,
      bytes: bytes,
    );
  }

  bool _looksLikeLeftover(String lower, Set<String> installedPackages) {
    if (installedPackages.isEmpty) return false;
    if (!lower.contains('/android/data/')) return false;
    final parts = lower.split('/');
    final index = parts.indexOf('data');
    if (index < 0 || index + 1 >= parts.length) return false;
    final packageName = parts[index + 1];
    if (packageName == 'com.avg.cleaner') return false;
    return !installedPackages.contains(packageName);
  }

  bool _safe(String path) {
    final normalized = path.replaceAll('\\', '/');
    if (normalized.length < 12) return false;
    const blocked = [
      '/storage/emulated/0',
      '/storage/emulated/0/DCIM',
      '/storage/emulated/0/Download',
      '/storage/emulated/0/Downloads',
      '/storage/emulated/0/Android',
      '/storage/emulated/0/Pictures',
    ];
    if (blocked.contains(normalized)) return false;
    if (normalized.contains('/flutter_assets/')) return false;
    if (Platform.isIOS) {
      return normalized.contains('/Caches') ||
          normalized.contains('/tmp') ||
          normalized.contains('/Library/Caches');
    }
    if (Platform.isAndroid) {
      return normalized.startsWith('/storage/') ||
          normalized.startsWith('/data/') ||
          normalized.contains('/cache');
    }
    return normalized.contains('cache') || normalized.contains('tmp');
  }

  String _name(String path) {
    final parts = path.split(RegExp(r'[\\/]'));
    return parts.isEmpty ? path : parts.last;
  }

  Future<int> deleteItems(List<JunkItem> items) async {
    var freed = 0;
    for (final item in items) {
      if (!item.deletable || !_safe(item.path)) continue;
      try {
        if (item.isDir) {
          final dir = Directory(item.path);
          if (!dir.existsSync()) continue;
          if (item.category == 'app_leftovers') {
            final size = item.bytes;
            dir.deleteSync(recursive: true);
            freed += size;
          } else if (dir.listSync(followLinks: false).isEmpty) {
            dir.deleteSync();
          }
        } else {
          final file = File(item.path);
          if (!file.existsSync()) continue;
          final size = file.lengthSync();
          file.deleteSync();
          freed += size;
        }
      } catch (_) {}
    }
    return freed;
  }
}
