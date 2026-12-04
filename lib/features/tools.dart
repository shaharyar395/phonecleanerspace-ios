import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/ad_policy.dart';
import '../core/ads.dart';
import '../core/analytics.dart';
import '../core/controller.dart';
import '../core/l10n.dart';
import '../core/format.dart';
import '../core/models.dart';
import '../core/platform.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import 'premium.dart';

class ToolsPage extends StatefulWidget {
  const ToolsPage({super.key});

  @override
  State<ToolsPage> createState() => _ToolsPageState();
}

class _ToolsPageState extends State<ToolsPage> {
  @override
  void initState() {
    super.initState();
    context.read<AppController>().loadApps();
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Scaffold(
      backgroundColor: palette.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('Tools', style: TextStyle(color: palette.text, fontSize: 28, fontWeight: FontWeight.w800)),
            const SizedBox(height: 14),
            // Big primary Quick Clean card.
            Material(
              color: palette.cta,
              borderRadius: BorderRadius.circular(26),
              child: InkWell(
                borderRadius: BorderRadius.circular(26),
                onTap: () => context.push('/quick_clean'),
                child: SizedBox(
                  height: 96,
                  child: Row(
                    children: [
                      const SizedBox(width: 18),
                      IconBlock(Icons.cleaning_services_rounded,
                          size: 56, color: Colors.white, background: Colors.white.withValues(alpha: 0.18)),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Quick Clean',
                                style: TextStyle(color: palette.ctaText, fontSize: 20, fontWeight: FontWeight.w800)),
                            Text('Clear selected junk categories',
                                style: TextStyle(color: palette.ctaText.withValues(alpha: 0.85))),
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_right_rounded, color: palette.ctaText, size: 30),
                      const SizedBox(width: 12),
                    ],
                  ),
                ),
              ),
            ),
            _header('Remove junk'),
            _group([
              _tool(context, Icons.layers_clear_outlined, 'Deep Clean', 'Hidden caches and leftovers', '/deep_clean', 'deep_clean'),
              _tool(context, Icons.public_off_outlined, 'Browser Cleaner', 'Browser cache where readable', '/browser_cleaner', 'browser_cleaner'),
              _tool(context, Icons.autorenew_rounded, 'Auto Cleaning', 'Daily scheduled cleanup', '/auto_cleaning', 'auto_cleaning'),
            ]),
            _header('Make more room'),
            _group([
              _tool(context, Icons.cloud_upload_outlined, 'Cloud Transfers', 'Share media to Drive, Dropbox, or OneDrive', '/cloud_transfers', null),
              _tool(context, Icons.photo_size_select_large_outlined, 'Photo Optimizer', 'Recompress large photos', '/photo_optimizer', 'photo_optimizer'),
              _tool(context, Icons.video_settings_outlined, 'Video Optimizer', 'Transcode large videos toward 720p', '/video_optimizer', 'video_optimizer'),
            ]),
            const NativeCard(),
            _header('Reduce load'),
            _group([
              _tool(context, Icons.memory_outlined, 'System Info', 'Device, storage, and network', '/system_info', null),
              _tool(context, Icons.battery_charging_full_outlined, 'Battery', 'Level, charging and saving tips', '/battery_details', null),
              _tool(context, Icons.bedtime_outlined, 'Sleep Mode', 'Tips to stop background apps', '/sleep_mode', 'sleep_mode'),
            ]),
            _header('Security'),
            _group([
              _plus(context, Icons.lock_outline_rounded, 'App Lock', 'PIN, Face ID or Touch ID', '/app_lock'),
              _plus(context, Icons.photo_library_outlined, 'Photo Vault', 'Hide private photos and videos', '/photo_vault'),
              _plus(context, Icons.gpp_maybe_outlined, 'Scam Protection', 'Check links before you open them', '/scam_protection', anyPaid: true),
            ]),
            _header('Recommended apps'),
            _group([
            _partner(context, 'Antivirus', 'com.antivirus', 'https://play.google.com/store/apps/details?id=com.antivirus'),
            _partner(context, 'Secure VPN', 'com.avg.android.vpn', 'https://play.google.com/store/apps/details?id=com.avg.android.vpn'),
            _partner(
              context,
              'Alarm Clock Xtreme',
              'com.alarmclock.xtreme.free',
              'https://play.google.com/store/apps/details?id=com.alarmclock.xtreme.free',
            ),
            ]),
          ],
        ),
      ),
    );
  }

  Widget _header(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 22, 4, 10),
        child: Text(text,
            style: TextStyle(color: AppPalette.of(context).text, fontSize: 20, fontWeight: FontWeight.w800)),
      );

  Widget _group(List<Widget> rows) => AppCard(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(children: rows),
      );

  Widget _row(BuildContext context, IconData icon, String title, String subtitle, Widget trailing, VoidCallback onTap) {
    final palette = AppPalette.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            IconBlock(icon),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: TextStyle(color: palette.text, fontWeight: FontWeight.w800, fontSize: 16)),
                  Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: palette.muted)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            trailing,
          ],
        ),
      ),
    );
  }

  Widget _tool(BuildContext context, IconData icon, String title, String subtitle, String route, String? feature) {
    final locked = feature != null && !context.app.premium;
    final palette = AppPalette.of(context);
    return _row(
      context,
      icon,
      title,
      subtitle,
      locked ? const ProPill() : Icon(Icons.chevron_right_rounded, color: palette.muted),
      () {
        AppAnalytics.instance.tap(label: title, contentType: 'card');
        if (feature != null) {
          openPremiumRoute(context, feature, route);
        } else {
          context.push(route);
        }
      },
    );
  }

  /// Premium Plus tools. The screen itself shows the Plus upsell when not entitled.
  Widget _plus(BuildContext context, IconData icon, String title, String subtitle, String route, {bool anyPaid = false}) {
    final app = context.app;
    final locked = anyPaid ? !app.premium : !app.premiumPlus;
    final palette = AppPalette.of(context);
    return _row(
      context,
      icon,
      title,
      subtitle,
      locked ? const ProPill(label: 'PLUS') : Icon(Icons.chevron_right_rounded, color: palette.muted),
      () => context.push(route),
    );
  }

  Widget _partner(BuildContext context, String name, String packageName, String url) {
    final installed = context.app.partnerApps[packageName] == true;
    final ios = PlatformBridge.instance.isIos;
    return _row(
      context,
      Icons.apps_rounded,
      name,
      ios ? 'Install status is not available on iOS' : (installed ? 'Installed' : 'Not installed'),
      Icon(Icons.open_in_new, color: AppPalette.of(context).muted),
      () {
        AdService.instance.suppressNextAppOpen();
        launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      },
    );
  }
}

class FocusCleanPage extends StatelessWidget {
  const FocusCleanPage({super.key, required this.featureId});

  final String featureId;

  @override
  Widget build(BuildContext context) {
    final feature = featureById(featureId);
    final app = context.app;
    final categories = featureId == 'browser_cleaner'
        ? {'browser_data'}
        : {'hidden_caches', 'residual_files', 'app_leftovers', 'browser_data', 'ad_caches'};
    final bytes = categories.fold<int>(0, (sum, id) => sum + app.scan.bytesFor(id));
    final ios = PlatformBridge.instance.isIos;
    return CleanerPage(
      title: feature.title,
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(formatBytes(bytes), style: TextStyle(color: AppPalette.of(context).text, fontSize: 32, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text(feature.detail, style: TextStyle(color: AppPalette.of(context).muted, height: 1.35)),
          const SizedBox(height: 16),
          if (featureId == 'deep_clean') const NativeCard(),
          const SectionLabel('FAQ'),
          const ExpansionTile(
            title: Text('What gets deleted?'),
            children: [
              Padding(
                padding: EdgeInsets.all(12),
                child: Text('Only files from the latest scan in the categories for this tool. Camera photos are not included.'),
              ),
            ],
          ),
          const ExpansionTile(
            title: Text('Why is the size small?'),
            children: [
              Padding(
                padding: EdgeInsets.all(12),
                child: Text('Android hides other apps’ private data. iOS only exposes this app’s sandbox plus the photo library for media tools.'),
              ),
            ],
          ),
          if (ios) const PlatformNote('iOS cannot clear other browsers or another app’s cache. The clean button still removes sandbox matches.'),
        ],
      ),
      bottom: CapsButton(
        label: featureId == 'browser_cleaner' ? 'CLEAN BROWSER DATA' : 'START DEEP CLEAN',
        onPressed: () async {
          final items = app.scan.items.where((item) => categories.contains(item.category)).toList();
          if (items.isEmpty) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Nothing to clean in this tool.')));
            return;
          }
          context.push('/cleaning', extra: items);
        },
      ),
    );
  }
}

class SleepModePage extends StatefulWidget {
  const SleepModePage({super.key});

  @override
  State<SleepModePage> createState() => _SleepModePageState();
}

class _SleepModePageState extends State<SleepModePage> {
  final Set<String> _selected = {};

  @override
  void initState() {
    super.initState();
    context.read<AppController>().loadApps();
  }

  @override
  Widget build(BuildContext context) {
    final ios = PlatformBridge.instance.isIos;
    final palette = AppPalette.of(context);
    if (ios) {
      return CleanerPage(
        title: 'Sleep Mode',
        body: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: const [
              PlatformNote('Sleep Mode is not available on iOS.'),
              Text(
                'iOS does not let an app force-stop other apps or open their system settings for that action. This screen is here so the premium tool still has a place in the app.',
              ),
              NativeCard(),
            ],
          ),
        ),
      );
    }
    final apps = context.app.apps.where((item) => !item.system).toList();
    return CleanerPage(
      title: 'Sleep Mode',
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const PlatformNote(
            'Android opens the system App info page so you can force-stop each app. This cleaner does not stop apps silently.',
          ),
          TextButton(
            onPressed: () => PlatformBridge.instance.openAccessibilitySettings(),
            child: const Text('OPTIONAL ACCESSIBILITY SERVICE'),
          ),
          Text(
            'The bundled Accessibility service does not tap force-stop for you. Enable it only if you add that automation later.',
            style: TextStyle(color: palette.muted, height: 1.3),
          ),
          for (final item in apps)
            CheckboxListTile(
              value: _selected.contains(item.packageName),
              onChanged: (value) {
                setState(() {
                  if (value ?? false) {
                    _selected.add(item.packageName);
                  } else {
                    _selected.remove(item.packageName);
                  }
                });
              },
              title: Text(item.label),
              subtitle: Text(item.packageName, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          if (apps.isEmpty) const Text('Allow package visibility to list apps.'),
        ],
      ),
      bottom: CapsButton(
        label: 'OPEN FORCE-STOP',
        onPressed: _selected.isEmpty
            ? null
            : () async {
                for (final packageName in _selected) {
                  await PlatformBridge.instance.openAppSettings(packageName);
                }
              },
      ),
    );
  }
}

class PhotoOptimizerPage extends StatefulWidget {
  const PhotoOptimizerPage({super.key});

  @override
  State<PhotoOptimizerPage> createState() => _PhotoOptimizerPageState();
}

class _PhotoOptimizerPageState extends State<PhotoOptimizerPage> {
  final Set<String> _selected = {};
  bool _replace = true;
  bool _loading = true;
  double _progress = 0;
  int _shownBefore = 0;
  int _shownAfter = 0;
  bool _ran = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await context.read<AppController>().loadMedia();
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final items = context.app.photos.where((item) => item.bytes >= 1500 * 1024 || item.width >= 2400).toList()
      ..sort((a, b) => b.bytes.compareTo(a.bytes));
    return CleanerPage(
      title: 'Photo Optimizer',
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const PlatformNote('JPEG recompress and resize toward 1920px. Replace the original or keep an optimized copy.'),
                SwitchRow(
                  title: 'Replace originals',
                  subtitle: 'Off saves an optimized copy and can defer original deletion.',
                  value: _replace,
                  onChanged: (value) => setState(() => _replace = value),
                ),
                _OptimizeBar(
                  items: items,
                  selected: _selected,
                  estimate: 0.35,
                  progress: _progress,
                  ran: _ran,
                  shownBefore: _shownBefore,
                  shownAfter: _shownAfter,
                  onSelectAll: () => setState(() {
                    if (_selected.length == items.length) {
                      _selected.clear();
                    } else {
                      _selected
                        ..clear()
                        ..addAll(items.map((item) => item.id));
                    }
                  }),
                ),
                if (_ran) const NativeCard(),
                if (items.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 24),
                    child: Text('No large photos yet. Allow photo access and scan again.'),
                  )
                else
                  for (final item in items)
                    CheckboxListTile(
                      value: _selected.contains(item.id),
                      onChanged: (value) {
                        setState(() {
                          if (value ?? false) {
                            _selected.add(item.id);
                          } else {
                            _selected.remove(item.id);
                          }
                        });
                      },
                      title: Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text('${formatBytes(item.bytes)} · ${item.width}×${item.height}'),
                    ),
              ],
            ),
      bottom: CapsButton(
        label: trOf(context, 'optimize'),
        busy: context.app.busy,
        onPressed: _selected.isEmpty
            ? null
            : () async {
                setState(() {
                  _ran = false;
                  _progress = 0;
                });
                final result = await context.read<AppController>().optimizePhotos(
                  _selected.toList(),
                  replace: _replace,
                  onProgress: (done, total) {
                    if (!mounted || total == 0) return;
                    setState(() => _progress = done / total);
                  },
                );
                if (!context.mounted) return;
                setState(() {
                  _ran = true;
                  AdPolicy.optimizerDone = true;
                  _progress = 1;
                  _shownBefore = asInt(result['before']);
                  _shownAfter = asInt(result['after']);
                });
                final freed = asInt(result['freed']);
                final message = asString(result['message']);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      message.isEmpty
                          ? '${trOf(context, 'before')} ${formatBytes(_shownBefore)} → ${trOf(context, 'after')} ${formatBytes(_shownAfter)} · ${formatBytes(freed)}'
                          : message,
                    ),
                  ),
                );
              },
      ),
    );
  }
}

class VideoOptimizerPage extends StatefulWidget {
  const VideoOptimizerPage({super.key});

  @override
  State<VideoOptimizerPage> createState() => _VideoOptimizerPageState();
}

class _VideoOptimizerPageState extends State<VideoOptimizerPage> {
  final Set<String> _selected = {};
  bool _replace = false;
  bool _loading = true;
  double _progress = 0;
  int _shownBefore = 0;
  int _shownAfter = 0;
  bool _ran = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await context.read<AppController>().loadMedia();
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final items = context.app.videos.where((item) => item.bytes >= 8 * 1024 * 1024).toList()
      ..sort((a, b) => b.bytes.compareTo(a.bytes));
    return CleanerPage(
      title: 'Video Optimizer',
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const PlatformNote(
                  'Videos around 8 MB and larger can be transcoded toward 720p when the platform encoder is available.',
                ),
                SwitchRow(
                  title: 'Replace originals',
                  value: _replace,
                  onChanged: (value) => setState(() => _replace = value),
                ),
                _OptimizeBar(
                  items: items,
                  selected: _selected,
                  estimate: 0.45,
                  progress: _progress,
                  ran: _ran,
                  shownBefore: _shownBefore,
                  shownAfter: _shownAfter,
                  onSelectAll: () => setState(() {
                    if (_selected.length == items.length) {
                      _selected.clear();
                    } else {
                      _selected
                        ..clear()
                        ..addAll(items.map((item) => item.id));
                    }
                  }),
                ),
                if (_ran) const NativeCard(),
                if (items.isEmpty)
                  const Padding(padding: EdgeInsets.only(top: 24), child: Text('No videos at 8 MB or more were found.'))
                else
                  for (final item in items)
                    CheckboxListTile(
                      value: _selected.contains(item.id),
                      onChanged: (value) {
                        setState(() {
                          if (value ?? false) {
                            _selected.add(item.id);
                          } else {
                            _selected.remove(item.id);
                          }
                        });
                      },
                      title: Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(formatBytes(item.bytes)),
                    ),
              ],
            ),
      bottom: CapsButton(
        label: trOf(context, 'optimize'),
        busy: context.app.busy,
        onPressed: _selected.isEmpty
            ? null
            : () async {
                setState(() {
                  _ran = false;
                  _progress = 0;
                });
                final result = await context.read<AppController>().optimizeVideos(
                  _selected.toList(),
                  replace: _replace,
                  onProgress: (done, total) {
                    if (!mounted || total == 0) return;
                    setState(() => _progress = done / total);
                  },
                );
                if (!context.mounted) return;
                setState(() {
                  _ran = true;
                  AdPolicy.optimizerDone = true;
                  _progress = 1;
                  _shownBefore = asInt(result['before']);
                  _shownAfter = asInt(result['after']);
                });
                final freed = asInt(result['freed']);
                final failed = asInt(result['failed']);
                final message = asString(result['message']);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      message.isEmpty
                          ? '${trOf(context, 'before')} ${formatBytes(_shownBefore)} → ${trOf(context, 'after')} ${formatBytes(_shownAfter)} · ${formatBytes(freed)} · $failed'
                          : message,
                    ),
                  ),
                );
              },
      ),
    );
  }
}

class CloudTransfersPage extends StatefulWidget {
  const CloudTransfersPage({super.key});

  @override
  State<CloudTransfersPage> createState() => _CloudTransfersPageState();
}

class _CloudTransfersPageState extends State<CloudTransfersPage> {
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await context.read<AppController>().loadMedia();
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final recent = [...app.photos, ...app.videos]..sort((a, b) => b.dateMs.compareTo(a.dateMs));
    final enabled = app.cloud.providers.entries.where((entry) => entry.value).map((entry) => entry.key).join(', ');
    return CleanerPage(
      title: 'Cloud transfers',
      actions: [
        IconButton(onPressed: () => context.push('/settings/cloud'), icon: const Icon(Icons.settings)),
      ],
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                PlatformNote('Share sheet only. No cloud sign-in. Enabled providers: ${enabled.isEmpty ? 'none' : enabled}.'),
                if (recent.isEmpty) ...[
                  const Padding(padding: EdgeInsets.only(top: 24), child: Text('No recent media to share.')),
                  const NativeCard(),
                  const BottomBanner(inline: true),
                ]
                else
                  for (final item in recent.take(40))
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text('${item.kind} · ${formatBytes(item.bytes)}'),
                      trailing: TextButton(
                        onPressed: () => _share(context, item),
                        child: const Text('SHARE'),
                      ),
                    ),
              ],
            ),
    );
  }

  Future<void> _share(BuildContext context, MediaItem item) async {
    final app = context.read<AppController>();
    if (app.cloud.wifiOnly) {
      final network = await PlatformBridge.instance.networkStatus();
      final wifi = asBool(network['wifi']);
      final reliable = asBool(network['reliable']);
      if (reliable && !wifi && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Wi-Fi only is on. Connect to Wi-Fi or change Cloud settings.')),
        );
        return;
      }
    }
    var path = item.path;
    if (path.isEmpty || !File(path).existsSync()) {
      final exported = await PlatformBridge.instance.exportMedia(item.id);
      path = asString(exported['path']);
    }
    if (!context.mounted) return;
    if (path.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not prepare a file to share.')));
      return;
    }
    AdService.instance.suppressNextAppOpen();
    await SharePlus.instance.share(ShareParams(files: [XFile(path)], text: item.name));
    await AdService.instance.showTrigger(AdTrigger.transfersDone);
    if (!context.mounted) return;
    if (app.cloud.deleteAfter) {
      final ok = await confirmSheet(
        context,
        title: 'Delete after transfer',
        body: 'Remove the original now that the share sheet closed?',
        confirm: 'DELETE',
      );
      if (ok && context.mounted) await context.read<AppController>().deleteMedia([item.id]);
    }
  }
}

class SystemInfoPage extends StatefulWidget {
  const SystemInfoPage({super.key});

  @override
  State<SystemInfoPage> createState() => _SystemInfoPageState();
}

class _SystemInfoPageState extends State<SystemInfoPage> {
  @override
  void initState() {
    super.initState();
    context.read<AppController>().loadSystem();
  }

  @override
  Widget build(BuildContext context) {
    final info = context.app.system;
    final rows = [
      ('Model', asString(info['model'])),
      ('OS', asString(info['os'])),
      ('Uptime', asString(info['uptime'])),
      ('RAM', asString(info['ram'])),
      ('Storage', asString(info['storage'])),
      ('Wi-Fi', asString(info['wifi'])),
      ('IP', asString(info['ip'])),
      ('Bluetooth', asString(info['bluetooth'])),
      ('Mobile data', asString(info['mobileData'])),
    ];
    return CleanerPage(
      title: 'System info',
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (asString(info['note']).isNotEmpty) PlatformNote(asString(info['note'])),
          for (final row in rows) ...[
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(row.$1),
              subtitle: Text(row.$2.isEmpty ? 'Unavailable' : row.$2),
            ),
            if (row.$1 == 'RAM') const NativeCard(),
          ],
        ],
      ),
    );
  }
}

class TipsPage extends StatelessWidget {
  const TipsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final tips = context.app.buildTips();
    final palette = AppPalette.of(context);
    return CleanerPage(
      title: 'Tips',
      body: tips.isEmpty
          ? const EmptyPanel(title: 'No tips yet', body: 'Run a scan and open Storage so tips can use fresh numbers.')
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  'Ordered by your tip priority.',
                  style: TextStyle(color: palette.muted),
                ),
                for (var index = 0; index < tips.length; index++) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: AppCard(
                      onTap: () {
                        final tip = tips[index];
                        AdPolicy.openedFromTip = true;
                        if (tip.premium && !context.read<AppController>().premium) {
                          final feature = tip.route.contains('sleep')
                              ? 'sleep_mode'
                              : tip.route.contains('video')
                              ? 'video_optimizer'
                              : tip.route.contains('photo_optimizer')
                              ? 'photo_optimizer'
                              : tip.route.contains('browser')
                              ? 'browser_cleaner'
                              : 'photo_optimizer';
                          context.push('/feature_upsell/$feature');
                        } else {
                          context.push(tip.route);
                        }
                      },
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(child: Text(tips[index].title, style: const TextStyle(fontWeight: FontWeight.w800))),
                              if (tips[index].premium) Icon(Icons.lock_outline, color: palette.premium, size: 18),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(tips[index].body, style: TextStyle(color: palette.muted, height: 1.3)),
                        ],
                      ),
                    ),
                  ),
                  if ((index + 1) % 3 == 0) const NativeCard(),
                ],
              ],
            ),
    );
  }
}

class _OptimizeBar extends StatelessWidget {
  const _OptimizeBar({
    required this.items,
    required this.selected,
    required this.estimate,
    required this.progress,
    required this.ran,
    required this.shownBefore,
    required this.shownAfter,
    required this.onSelectAll,
  });

  final List<MediaItem> items;
  final Set<String> selected;
  final double estimate;
  final double progress;
  final bool ran;
  final int shownBefore;
  final int shownAfter;
  final VoidCallback onSelectAll;

  @override
  Widget build(BuildContext context) {
    final chosen = items.where((item) => selected.contains(item.id));
    final before = ran && shownBefore > 0
        ? shownBefore
        : chosen.fold<int>(0, (sum, item) => sum + item.bytes);
    final after = ran && shownAfter > 0 ? shownAfter : (before * estimate).round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(onPressed: items.isEmpty ? null : onSelectAll, child: Text(trOf(context, 'select_all').toUpperCase())),
        ),
        Text(
          '${trOf(context, 'before')} ${formatBytes(before)}  →  ${trOf(context, 'after')} ${formatBytes(after)}',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Text('${trOf(context, 'progress')} ${(progress * 100).round()}%'),
        const SizedBox(height: 6),
        LinearProgressIndicator(value: progress.clamp(0, 1)),
        const SizedBox(height: 8),
      ],
    );
  }
}
