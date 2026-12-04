import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/ad_policy.dart';
import '../core/ads.dart';
import '../core/controller.dart';
import '../core/format.dart';
import '../core/l10n.dart';
import '../core/models.dart';
import '../core/platform.dart';
import '../core/theme.dart';
import '../core/widgets.dart';

class AppsGatePage extends StatefulWidget {
  const AppsGatePage({super.key});

  @override
  State<AppsGatePage> createState() => _AppsGatePageState();
}

class _AppsGatePageState extends State<AppsGatePage> {
  bool _shown = false;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    final app = context.read<AppController>();
    if (!app.premium && app.consented) {
      if (mounted) setState(() => _shown = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return CleanerPage(
      title: 'Apps',
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (context.app.premium)
            const PlatformNote('Premium skips the ads gate.')
          else
            AdGateMessage(loaded: _shown),
        ],
      ),
      bottom: CapsButton(label: 'CONTINUE', onPressed: () => context.push('/apps_overview')),
    );
  }
}

class AppsOverviewPage extends StatefulWidget {
  const AppsOverviewPage({super.key});

  @override
  State<AppsOverviewPage> createState() => _AppsOverviewPageState();
}

class _AppsOverviewPageState extends State<AppsOverviewPage> {
  @override
  void initState() {
    super.initState();
    context.read<AppController>().loadApps();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final palette = AppPalette.of(context);
    final unused = app.apps.where((item) => item.unused).length;
    final drainers = app.apps.where((item) => item.foregroundMs > 0).length;
    return CleanerPage(
      title: 'Apps',
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (app.appsNote.isNotEmpty) PlatformNote(app.appsNote),
          if (PlatformBridge.instance.isIos)
            const PlatformNote(
              'iOS does not allow a list of installed apps or screen time for other apps. Counts stay limited to this cleaner.',
            ),
          Text('${app.apps.length} apps', style: TextStyle(color: palette.text, fontSize: 28, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          const SectionLabel('Screen time'),
          _UsageChart(days: app.usageDays),
          if (PlatformBridge.instance.isAndroid && app.permission['usage'] != true)
            CapsButton(
              label: 'ALLOW USAGE ACCESS',
              onPressed: () => PlatformBridge.instance.openUsageSettings(),
            ),
          const SizedBox(height: 8),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Unused'),
            trailing: Text('$unused'),
            onTap: () => context.push('/app_list/unused'),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Battery drainers'),
            trailing: Text('$drainers'),
            onTap: () => context.push('/app_list/drainers'),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('App manager'),
            trailing: Text('${app.apps.length}'),
            onTap: () => context.push('/app_list/all'),
          ),
        ],
      ),
    );
  }
}

class _UsageChart extends StatelessWidget {
  const _UsageChart({required this.days});

  final List<DayUsage> days;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    if (days.isEmpty) {
      return Text(
        'No usage chart yet. On Android, allow usage access. On iOS this chart stays empty.',
        style: TextStyle(color: palette.muted, height: 1.3),
      );
    }
    final maxMs = days.fold<int>(1, (max, day) => day.ms > max ? day.ms : max);
    return SizedBox(
      height: 120,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final day in days)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: FractionallySizedBox(
                          heightFactor: day.ms / maxMs,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: palette.cta,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const SizedBox(width: double.infinity),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(day.label, style: TextStyle(color: palette.muted, fontSize: 10)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class AppListPage extends StatelessWidget {
  const AppListPage({super.key, required this.kind});

  final String kind;

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final items = switch (kind) {
      'unused' => app.apps.where((item) => item.unused).toList(),
      'drainers' => (app.apps.where((item) => item.foregroundMs > 0).toList()
            ..sort((a, b) => b.foregroundMs.compareTo(a.foregroundMs))),
      _ => app.apps,
    };
    return CleanerPage(
      title: switch (kind) {
        'unused' => 'Unused apps',
        'drainers' => 'Battery drainers',
        _ => 'App manager',
      },
      bottom: const BottomBanner(own: true),
      body: items.isEmpty
          ? const EmptyPanel(
              title: 'No apps in this list',
              body: 'Android needs usage access for unused and drainer lists. iOS cannot list other apps.',
            )
          : ListView.builder(
              itemCount: items.length,
              itemBuilder: (context, index) {
                final item = items[index];
                return ListTile(
                  title: Text(item.label, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(
                    '${formatBytes(item.sizeBytes)} · ${item.launchCount} ${trOf(context, 'times_opened')} · ${item.foregroundMs > 0 ? formatDuration(item.foregroundMs) : 'No screen time'}',
                  ),
                  trailing: kind == 'all' && PlatformBridge.instance.isAndroid
                      ? PopupMenuButton<String>(
                          onSelected: (value) {
                            AdService.instance.suppressNextAppOpen();
                            if (value == 'info') {
                              PlatformBridge.instance.openAppSettings(item.packageName);
                            } else {
                              PlatformBridge.instance.uninstallApp(item.packageName);
                            }
                            AdService.instance.showTrigger(AdTrigger.appAction);
                          },
                          itemBuilder: (context) => const [
                            PopupMenuItem(value: 'info', child: Text('APP INFO')),
                            PopupMenuItem(value: 'uninstall', child: Text('UNINSTALL')),
                          ],
                        )
                      : null,
                );
              },
            ),
    );
  }
}
