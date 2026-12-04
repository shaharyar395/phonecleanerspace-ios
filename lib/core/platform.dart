import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'format.dart';

class PlatformBridge {
  PlatformBridge._();

  static final PlatformBridge instance = PlatformBridge._();
  static const MethodChannel _channel = MethodChannel('com.avg.cleaner/platform');

  bool get isAndroid => !kIsWeb && Platform.isAndroid;
  bool get isIos => !kIsWeb && Platform.isIOS;
  bool get isMobile => isAndroid || isIos;

  Future<Map<String, dynamic>> invoke(
    String method, [
    Map<String, Object?>? args,
  ]) async {
    if (!isMobile) return <String, dynamic>{};
    try {
      final raw = await _channel.invokeMethod<Object?>(method, args);
      return asMap(raw);
    } catch (error) {
      return <String, dynamic>{'ok': false, 'error': error.toString()};
    }
  }

  Future<Map<String, dynamic>> storageStats() => invoke('storageStats');

  Future<Map<String, dynamic>> listMedia(String kind) =>
      invoke('listMedia', {'kind': kind});

  Future<Map<String, dynamic>> deleteMedia(List<String> ids) =>
      invoke('deleteMedia', {'ids': ids});

  Future<Map<String, dynamic>> optimizePhotos(
    List<String> ids, {
    required bool replace,
  }) => invoke('optimizePhotos', {'ids': ids, 'replace': replace});

  Future<Map<String, dynamic>> optimizeVideos(
    List<String> ids, {
    required bool replace,
  }) => invoke('optimizeVideos', {'ids': ids, 'replace': replace});

  Future<Map<String, dynamic>> exportMedia(String id) =>
      invoke('exportMedia', {'id': id});

  Future<Map<String, dynamic>> listApps() => invoke('listApps');

  Future<Map<String, dynamic>> systemInfo() => invoke('systemInfo');

  Future<Map<String, dynamic>> permissionStatus() => invoke('permissionStatus');

  Future<Map<String, dynamic>> requestPermissions(List<String> types) =>
      invoke('requestPermissions', {'types': types});

  Future<void> openAllFilesSettings() => invoke('openAllFilesSettings');
  Future<void> openUsageSettings() => invoke('openUsageSettings');
  Future<void> openNotificationSettings() => invoke('openNotificationSettings');
  Future<void> openAccessibilitySettings() => invoke('openAccessibilitySettings');

  Future<void> openAppSettings(String packageName) =>
      invoke('openAppSettings', {'package': packageName});

  Future<void> uninstallApp(String packageName) =>
      invoke('uninstallApp', {'package': packageName});

  Future<Map<String, dynamic>> scheduleAutoClean(bool enabled) =>
      invoke('scheduleAutoClean', {'enabled': enabled});

  Future<Map<String, dynamic>> networkStatus() => invoke('networkStatus');

  /// True when this build was installed from the App Store or TestFlight.
  Future<bool> storeInstall() async {
    if (!isIos) return false;
    try {
      final raw = await _channel.invokeMethod<Object?>('storeInstall');
      return raw == true;
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, dynamic>> installedPackages(List<String> packages) =>
      invoke('installedPackages', {'packages': packages});

  Future<void> requestTracking() => invoke('requestTracking');

  Future<Map<String, dynamic>> junkReport() => invoke('junkReport');

  Future<Map<String, dynamic>> clearOwnCache() => invoke('clearOwnCache');

  Future<Map<String, dynamic>> googleAccount() => invoke('googleAccount');

  Future<Uint8List?> thumbnail(String id) async {
    final result = await invoke('thumbnail', {'id': id});
    final bytes = result['bytes'];
    if (bytes is Uint8List && bytes.isNotEmpty) return bytes;
    if (bytes is List<int> && bytes.isNotEmpty) return Uint8List.fromList(bytes);
    return null;
  }
}
