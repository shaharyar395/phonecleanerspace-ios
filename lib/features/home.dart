import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/ads.dart';
import '../core/analytics.dart';
import '../core/controller.dart';
import '../core/l10n.dart';
import '../core/format.dart';
import '../core/platform.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import 'premium.dart';

class MainShell extends StatelessWidget {
  const MainShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: shell,
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const BottomBanner(),
          NavigationBar(
        selectedIndex: shell.currentIndex,
        onDestinationSelected: (index) {
          const names = ['home', 'tools', 'storage', 'account'];
          AppAnalytics.instance
            ..tap(label: names[index], contentType: 'bottom_tab')
            ..entryMethod = 'bottom_nav';
          shell.goBranch(index, initialLocation: index == shell.currentIndex);
        },
        destinations: [
          NavigationDestination(icon: const Icon(Icons.home_outlined), selectedIcon: const Icon(Icons.home), label: trOf(context, 'home')),
          NavigationDestination(icon: const Icon(Icons.handyman_outlined), selectedIcon: const Icon(Icons.handyman), label: trOf(context, 'tools')),
          NavigationDestination(
            icon: const Icon(Icons.pie_chart_outline),
            selectedIcon: const Icon(Icons.pie_chart),
            label: trOf(context, 'storage'),
          ),
          NavigationDestination(icon: const Icon(Icons.person_outline), selectedIcon: const Icon(Icons.person), label: trOf(context, 'account')),
        ],
          ),
        ],
      ),
    );
  }
}

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final palette = AppPalette.of(context);
    return Scaffold(
      backgroundColor: palette.bg,
      body: SafeArea(
        child: RefreshIndicator(
          color: palette.cta,
          onRefresh: () async {
            final controller = context.read<AppController>();
            await controller.runScan();
            await controller.loadMedia();
            await controller.refreshAll();
          },
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              Row(
                children: [
                  Text('Phone Cleaner+', style: TextStyle(color: palette.text, fontSize: 24, fontWeight: FontWeight.w800)),
                  const Spacer(),
                  if (!app.premium)
                    _UpgradePill(onTap: () => context.push('/premium')),
                ],
              ),
              const SizedBox(height: 16),
              // Hero card: thick ring + free space + junk found.
              AppCard(
                radius: 28,
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        RingProgress(
                          value: app.storage.totalBytes == 0
                              ? 0
                              : (app.storage.totalBytes - app.storage.freeBytes) / app.storage.totalBytes,
                          size: 136,
                          stroke: 20,
                          label: app.storage.totalBytes == 0
                              ? '--'
                              : '${(((app.storage.totalBytes - app.storage.freeBytes) / app.storage.totalBytes) * 100).round()}%',
                          caption: 'used',
                        ),
                        const SizedBox(width: 18),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(trOf(context, 'free_space'), style: TextStyle(color: palette.muted, fontWeight: FontWeight.w700)),
                              Text(
                                app.storage.totalBytes == 0 ? trOf(context, 'measuring') : formatBytes(app.storage.freeBytes),
                                style: TextStyle(color: palette.text, fontSize: 26, fontWeight: FontWeight.w800),
                              ),
                              if (app.storage.totalBytes > 0)
                                Text('of ${formatBytes(app.storage.totalBytes)}', style: TextStyle(color: palette.muted)),
                              const SizedBox(height: 12),
                              Text('Junk found', style: TextStyle(color: palette.muted, fontWeight: FontWeight.w700)),
                              Text(
                                formatBytes(app.freeUpBytes),
                                style: TextStyle(color: palette.accentSoft, fontSize: 22, fontWeight: FontWeight.w800),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (app.storage.note.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      PlatformNote(app.storage.note),
                    ],
                    const SizedBox(height: 16),
                    SegmentedBar(
                      parts: [
                        (value: app.unneededBytes, color: palette.cta),
                        (value: app.hiddenCacheBytes, color: palette.hidden),
                        (value: app.reviewBytes, color: palette.review),
                      ],
                    ),
                    const SizedBox(height: 8),
                    _legend(palette.cta, trOf(context, 'unneeded'), app.unneededBytes, palette),
                    _legend(palette.hidden, trOf(context, 'hidden_caches'), app.hiddenCacheBytes, palette),
                    _legend(palette.review, trOf(context, 'review'), app.reviewBytes, palette),
                    if (app.scan.note.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(app.scan.note, style: TextStyle(color: palette.muted, height: 1.3)),
                    ],
                    const SizedBox(height: 16),
                    CapsButton(label: trOf(context, 'quick_clean'), onPressed: () => context.push('/quick_clean')),
                  ],
                ),
              ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  onPressed: () => context.push('/settings/quick_clean'),
                  child: Text(trOf(context, 'customize').toUpperCase()),
                ),
              ),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 1.35,
                children: [
                  for (final tile in app.dashboard) _tile(context, tile),
                ],
              ),
              if (PlatformBridge.instance.isIos) ...[
                const SizedBox(height: 12),
                const PlatformNote(
                  'iOS cleans this app sandbox and Photos items you select. Other apps’ caches stay private to those apps.',
                ),
              ],
              const SizedBox(height: 12),
              const NativeCard(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _legend(Color color, String label, int bytes, AppPalette palette) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          Container(width: 12, height: 12, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4))),
          const SizedBox(width: 8),
          Expanded(child: Text(label, style: TextStyle(color: palette.muted))),
          Text(formatBytes(bytes), style: TextStyle(color: palette.text, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }

  Widget _tile(BuildContext context, String id) {
    final palette = AppPalette.of(context);
    final premium = context.app.premium;
    final (icon, label, locked, route, feature) = switch (id) {
      'sleep_mode' => (Icons.bedtime_outlined, trOf(context, 'sleep_mode'), true, '/sleep_mode', 'sleep_mode'),
      'tips' => (Icons.lightbulb_outline, trOf(context, 'tips'), false, '/tips', ''),
      'media' => (Icons.photo_outlined, trOf(context, 'media'), false, '/media_overview', ''),
      'apps' => (Icons.apps, trOf(context, 'apps'), false, '/apps_gate', ''),
      'auto_cleaning' => (Icons.autorenew, trOf(context, 'auto_cleaning'), true, '/auto_cleaning', 'auto_cleaning'),
      'deep_clean' => (Icons.layers_clear_outlined, 'Deep Clean', true, '/deep_clean', 'deep_clean'),
      'system_info' => (Icons.memory_outlined, 'System Info', false, '/system_info', ''),
      'cloud_transfers' => (Icons.cloud_upload_outlined, 'Cloud Transfers', false, '/cloud_transfers', ''),
      'themes' => (Icons.palette_outlined, 'Themes', false, '/themes', ''),
      'battery' => (Icons.battery_charging_full_outlined, 'Battery', false, '/battery_details', ''),
      // Plus screens show their own upsell when not entitled.
      'app_lock' => (Icons.lock_outline_rounded, 'App Lock', false, '/app_lock', ''),
      'photo_vault' => (Icons.photo_library_outlined, 'Photo Vault', false, '/photo_vault', ''),
      'scam_protection' => (Icons.gpp_maybe_outlined, 'Scam Protection', false, '/scam_protection', ''),
      _ => (Icons.circle, id, false, '/home', ''),
    };
    return AppCard(
      onTap: () {
        AppAnalytics.instance
          ..tap(label: label, contentType: 'card')
          ..entryMethod = 'home_card';
        if (locked && !premium) {
          openPremiumRoute(context, feature, route);
        } else if (id == 'apps') {
          context.push('/apps_gate');
        } else {
          context.push(route);
        }
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IconBlock(icon, size: 50),
              const Spacer(),
              if (locked && !premium) const ProPill(),
            ],
          ),
          Text(label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: palette.text, fontWeight: FontWeight.w800, fontSize: 16)),
        ],
      ),
    );
  }
}

class _UpgradePill extends StatelessWidget {
  const _UpgradePill({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Material(
      color: palette.cta,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Text(
            trOf(context, 'upgrade').toUpperCase(),
            style: TextStyle(color: palette.ctaText, fontWeight: FontWeight.w800, fontSize: 12),
          ),
        ),
      ),
    );
  }
}

