import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/ad_policy.dart';
import '../core/ads.dart';
import '../core/analytics.dart';
import '../core/controller.dart';
import '../core/reward_gate.dart';
import '../core/l10n.dart';
import '../core/models.dart';
import '../core/platform.dart';
import '../core/prefs.dart';
import '../core/theme.dart';
import '../core/widgets.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return CleanerPage(
      title: trOf(context, 'settings'),
      body: ListView(
        children: [
          _tile(context, trOf(context, 'quick_clean'), '/settings/quick_clean'),
          _tile(context, trOf(context, 'analysis'), '/settings/analysis'),
          _tile(context, trOf(context, 'notifications'), '/settings/notifications'),
          _tile(context, trOf(context, 'realtime'), '/settings/realtime'),
          _tile(context, trOf(context, 'cloud'), '/settings/cloud'),
          _tile(context, trOf(context, 'privacy'), '/settings/privacy'),
          _tile(context, trOf(context, 'language'), '/settings/language'),
          _tile(context, trOf(context, 'auto_cleaning'), '/auto_cleaning'),
          _tile(context, trOf(context, 'themes'), '/themes'),
        ],
      ),
    );
  }

  Widget _tile(BuildContext context, String title, String route) {
    return ListTile(
      title: Text(title),
      trailing: const Icon(Icons.chevron_right),
      onTap: () {
        AppAnalytics.instance.tap(label: title, contentType: 'button');
        context.push(route);
      },
    );
  }
}

class QuickCleanSettingsPage extends StatelessWidget {
  const QuickCleanSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final selected = context.app.quickClean;
    return CleanerPage(
      title: 'Quick Clean',
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          for (final category in kQuickCategories)
            SwitchRow(
              title: category.label,
              subtitle: category.description,
              value: selected.contains(category.id),
              onChanged: (value) => context.read<AppController>().toggleQuickCategory(category.id, value),
            ),
        ],
      ),
    );
  }
}

class AnalysisSettingsPage extends StatelessWidget {
  const AnalysisSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final analysis = context.app.analysis;
    return CleanerPage(
      title: 'Analysis',
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SwitchRow(
            title: 'Find unwanted photos',
            subtitle: 'Similar, bad quality, screenshots, old, and optimizable buckets.',
            value: analysis.findUnwantedPhotos,
            onChanged: (value) {
              final next = analysis.clone()..findUnwantedPhotos = value;
              context.read<AppController>().saveAnalysis(next);
            },
          ),
          SwitchRow(
            title: 'Scan SD card',
            subtitle: PlatformBridge.instance.isIos
                ? 'Not available on iOS. The sandbox scan still runs.'
                : 'Include public folders such as Download and thumbnails.',
            value: analysis.scanSd,
            onChanged: PlatformBridge.instance.isIos
                ? null
                : (value) {
                    final next = analysis.clone()..scanSd = value;
                    context.read<AppController>().saveAnalysis(next);
                  },
          ),
          const SectionLabel('Tip priority'),
          ReorderableListView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            onReorderItem: (oldIndex, newIndex) {
              final next = analysis.clone();
              final item = next.tipPriority.removeAt(oldIndex);
              next.tipPriority.insert(newIndex, item);
              context.read<AppController>().saveAnalysis(next);
            },
            children: [
              for (final id in analysis.tipPriority)
                ListTile(key: ValueKey(id), title: Text(id), trailing: const Icon(Icons.drag_handle)),
            ],
          ),
        ],
      ),
    );
  }
}

class NotificationSettingsPage extends StatelessWidget {
  const NotificationSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final prefs = context.app.notifications;
    return CleanerPage(
      title: 'Notifications',
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SwitchRow(
            title: 'Master',
            value: prefs.master,
            onChanged: (value) {
              final next = prefs.clone()..master = value;
              context.read<AppController>().saveNotifications(next);
            },
          ),
          for (final id in kNotificationChannels)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(_label(id)),
              subtitle: Text(prefs.channels[id]?.enabled == true ? 'On' : 'Off'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/settings/notifications/$id'),
            ),
        ],
      ),
    );
  }

  String _label(String id) {
    return switch (id) {
      'junk' => 'Junk',
      'applications' => 'Applications',
      'photos' => 'Photos',
      'other' => 'Other',
      'progress' => 'Progress',
      _ => id,
    };
  }
}

class NotificationDetailPage extends StatelessWidget {
  const NotificationDetailPage({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context) {
    final prefs = context.app.notifications;
    final channel = prefs.channels[id] ?? ChannelPref();
    return CleanerPage(
      title: id,
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SwitchRow(
            title: 'Enabled',
            value: channel.enabled,
            onChanged: (value) => _save(context, channel..enabled = value),
          ),
          DropdownButtonFormField<String>(
            initialValue: channel.frequency,
            decoration: const InputDecoration(labelText: 'Frequency'),
            items: const [
              DropdownMenuItem(value: 'daily', child: Text('Daily')),
              DropdownMenuItem(value: 'weekly', child: Text('Weekly')),
            ],
            onChanged: (value) {
              if (value != null) _save(context, channel..frequency = value);
            },
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: channel.day,
            decoration: const InputDecoration(labelText: 'Day'),
            items: const [
              DropdownMenuItem(value: 'monday', child: Text('Monday')),
              DropdownMenuItem(value: 'tuesday', child: Text('Tuesday')),
              DropdownMenuItem(value: 'wednesday', child: Text('Wednesday')),
              DropdownMenuItem(value: 'thursday', child: Text('Thursday')),
              DropdownMenuItem(value: 'friday', child: Text('Friday')),
              DropdownMenuItem(value: 'saturday', child: Text('Saturday')),
              DropdownMenuItem(value: 'sunday', child: Text('Sunday')),
            ],
            onChanged: (value) {
              if (value != null) _save(context, channel..day = value);
            },
          ),
          const SizedBox(height: 12),
          Text('Threshold ${channel.thresholdMb} MB'),
          Slider(
            value: channel.thresholdMb.toDouble(),
            min: 20,
            max: 1000,
            divisions: 49,
            label: '${channel.thresholdMb} MB',
            onChanged: (value) => _save(context, channel..thresholdMb = value.round()),
          ),
        ],
      ),
    );
  }

  void _save(BuildContext context, ChannelPref channel) {
    final previous = context.read<AppController>().notifications.channels[id]?.enabled;
    if (previous != channel.enabled) {
      AppAnalytics.instance.notificationSetting(id, channel.enabled);
    }
    final prefs = context.read<AppController>().notifications.clone();
    prefs.channels[id] = channel.clone();
    context.read<AppController>().saveNotifications(prefs);
  }
}

class RealtimeSettingsPage extends StatelessWidget {
  const RealtimeSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    return CleanerPage(
      title: 'Realtime',
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SwitchRow(
            title: 'App leftovers',
            subtitle: 'Watch for leftover folders during scans.',
            value: app.realtimeLeftovers,
            onChanged: (value) => context.read<AppController>().setRealtime(leftovers: value),
          ),
          SwitchRow(
            title: 'Battery monitoring',
            subtitle: PlatformBridge.instance.isIos
                ? 'iOS does not expose other apps’ battery use. The toggle is saved only.'
                : 'Include high screen-time apps in drainers.',
            value: app.batteryMonitoring,
            onChanged: (value) => context.read<AppController>().setRealtime(battery: value),
          ),
        ],
      ),
    );
  }
}

class CloudSettingsPage extends StatelessWidget {
  const CloudSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final cloud = context.app.cloud;
    return CleanerPage(
      title: 'Cloud services',
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          for (final entry in const [
            ('drive', 'Google Drive'),
            ('dropbox', 'Dropbox'),
            ('onedrive', 'OneDrive'),
          ])
            SwitchRow(
              title: entry.$2,
              subtitle: 'Shown as a destination hint. Sharing still uses the system sheet.',
              value: cloud.providers[entry.$1] ?? false,
              onChanged: (value) {
                final next = cloud.clone();
                next.providers[entry.$1] = value;
                context.read<AppController>().saveCloud(next);
              },
            ),
          SwitchRow(
            title: 'Delete after transfer',
            value: cloud.deleteAfter,
            onChanged: (value) {
              final next = cloud.clone()..deleteAfter = value;
              context.read<AppController>().saveCloud(next);
            },
          ),
          SwitchRow(
            title: 'Wi-Fi only',
            value: cloud.wifiOnly,
            onChanged: (value) {
              final next = cloud.clone()..wifiOnly = value;
              context.read<AppController>().saveCloud(next);
            },
          ),
        ],
      ),
    );
  }
}

class PrivacySettingsPage extends StatelessWidget {
  const PrivacySettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final privacy = context.app.privacy;
    return CleanerPage(
      title: 'Privacy',
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Privacy Policy'),
            onTap: () => launchUrl(Uri.parse('https://sites.google.com/view/occessstudiollc/privacy-policy'), mode: LaunchMode.externalApplication),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Ad privacy choices'),
            subtitle: const Text('Change your ad consent (Google UMP)'),
            onTap: () => AdService.instance.showPrivacyOptions(),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Product policy'),
            onTap: () => launchUrl(Uri.parse('https://www.avg.com/en-us/eula'), mode: LaunchMode.externalApplication),
          ),
          SwitchRow(
            title: 'Share usage data',
            subtitle: 'Stored locally on this device.',
            value: privacy.shareUsageAvg,
            onChanged: (value) {
              final next = privacy.clone()..shareUsageAvg = value;
              context.read<AppController>().savePrivacy(next);
            },
          ),
          SwitchRow(
            title: 'Share with third parties',
            subtitle: 'Stored locally. Ads personalization is chosen on the consent screen.',
            value: privacy.shareThirdParty,
            onChanged: (value) {
              final next = privacy.clone()..shareThirdParty = value;
              context.read<AppController>().savePrivacy(next);
            },
          ),
        ],
      ),
    );
  }
}

class LanguageSettingsPage extends StatelessWidget {
  const LanguageSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final current = context.app.languageId;
    return CleanerPage(
      title: 'Language',
      body: ListView(
        children: [
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('English strings are shipped. Other languages fall back to English. Arabic uses right-to-left layout.'),
          ),
          for (final language in kLanguages)
            ListTile(
              title: Text(language.label),
              trailing: current == language.id ? const Icon(Icons.check) : null,
              onTap: () => context.read<AppController>().setLanguage(language.id),
            ),
        ],
      ),
    );
  }
}

class AutoCleaningPage extends StatelessWidget {
  const AutoCleaningPage({super.key});

  @override
  Widget build(BuildContext context) {
    final prefs = context.app.autoClean;
    final premium = context.app.premium;
    return CleanerPage(
      title: 'Auto Cleaning',
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (!premium) const PlatformNote('Auto Cleaning is a premium tool. The schedule is saved and runs after you unlock it.'),
          PlatformNote(
            PlatformBridge.instance.isAndroid
                ? 'Android uses WorkManager and re-arms the daily job after reboot.'
                : 'iOS schedules a best-effort background task. The system may delay or skip it.',
          ),
          SwitchRow(
            title: 'Master',
            value: prefs.enabled,
            onChanged: (value) {
              final next = prefs.clone()..enabled = value;
              context.read<AppController>().saveAutoClean(next);
            },
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Frequency'),
            subtitle: Text(prefs.frequency),
          ),
          Text('Notification threshold ${prefs.thresholdMb} MB'),
          Slider(
            value: prefs.thresholdMb.toDouble(),
            min: 50,
            max: 2000,
            divisions: 39,
            label: '${prefs.thresholdMb} MB',
            onChanged: (value) {
              final next = prefs.clone()..thresholdMb = value.round();
              context.read<AppController>().saveAutoClean(next);
            },
          ),
          for (final id in kAutoCleanCategories)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(_label(id)),
              subtitle: Text(prefs.categories[id] == true ? 'On · keep ${prefs.keepDays} days' : 'Off'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/auto_cleaning/$id'),
            ),
        ],
      ),
    );
  }

  String _label(String id) {
    return switch (id) {
      'junk' => 'Junk',
      'downloads' => 'Downloads',
      'screenshots' => 'Screenshots',
      'optimized_originals' => 'Optimized originals',
      _ => id,
    };
  }
}

class AutoCleaningDetailPage extends StatelessWidget {
  const AutoCleaningDetailPage({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context) {
    final prefs = context.app.autoClean;
    final enabled = prefs.categories[id] ?? false;
    return CleanerPage(
      title: id,
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SwitchRow(
            title: 'Include in auto clean',
            value: enabled,
            onChanged: (value) {
              final next = prefs.clone();
              next.categories[id] = value;
              context.read<AppController>().saveAutoClean(next);
            },
          ),
          if (id != 'junk') ...[
            Text('Keep for ${prefs.keepDays} days'),
            Slider(
              value: prefs.keepDays.toDouble(),
              min: 1,
              max: 90,
              divisions: 89,
              label: '${prefs.keepDays} days',
              onChanged: (value) {
                final next = prefs.clone()..keepDays = value.round();
                context.read<AppController>().saveAutoClean(next);
              },
            ),
          ],
          Text(
            id == 'junk'
                ? 'Clears this app cache on the schedule.'
                : 'Items older than the keep window are eligible. Downloads and screenshots need storage permission on Android.',
          ),
        ],
      ),
    );
  }
}

class ThemesPage extends StatefulWidget {
  const ThemesPage({super.key});

  @override
  State<ThemesPage> createState() => _ThemesPageState();
}

class _ThemesPageState extends State<ThemesPage> {
  ThemeMode? _mode;
  AppAccent? _accent;

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final palette = AppPalette.of(context);
    final mode = _mode ?? app.themeMode;
    final accent = _accent ?? app.accent;
    final darkPreview = mode == ThemeMode.dark ||
        (mode == ThemeMode.system && Theme.of(context).brightness == Brightness.dark);
    final previewBg = darkPreview ? const Color(0xFF18233A) : Colors.white;
    final accentColor = switch (accent) {
      AppAccent.green => const Color(0xFF1DBF73),
      AppAccent.blue => const Color(0xFF2563EB),
      AppAccent.purple => const Color(0xFF8B5CF6),
    };
    return CleanerPage(
      title: trOf(context, 'themes'),
      body: Column(
        children: [
          const Spacer(),
          Container(
            width: 140,
            height: 220,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: previewBg, borderRadius: BorderRadius.circular(16)),
            child: Column(
              children: [
                const SizedBox(height: 16),
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(color: accentColor, shape: BoxShape.circle),
                ),
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < 3; i++)
                      Container(
                        width: 20,
                        height: 20,
                        margin: const EdgeInsets.symmetric(horizontal: 5),
                        decoration: BoxDecoration(
                          color: darkPreview ? const Color(0xFF22304C) : const Color(0xFFE8EFFD),
                          shape: BoxShape.circle,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                for (final option in ThemeMode.values)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: InkWell(
                        onTap: () => setState(() => _mode = option),
                        child: Container(
                          height: 40,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: mode == option ? palette.cta : palette.card,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            trOf(context, switch (option) {
                              ThemeMode.dark => 'dark',
                              ThemeMode.light => 'light',
                              ThemeMode.system => 'system',
                            }),
                            style: TextStyle(
                              color: mode == option ? palette.ctaText : palette.text,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                for (final choice in AppAccent.values)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: InkWell(
                        onTap: () async {
                          if (choice == AppAccent.purple && !app.premium) {
                            // Free users: 24 h Purple pass via the opt-in rewarded video.
                            final ok = await requestFeaturePass(context, PassFeature.themePurple);
                            if (!ok || !mounted) return;
                          }
                          setState(() => _accent = choice);
                        },
                        child: Container(
                          height: 44,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: palette.card, borderRadius: BorderRadius.circular(8)),
                          child: choice == AppAccent.purple && !app.premium && !FeaturePass.valid(PassFeature.themePurple)
                              ? Icon(Icons.lock, color: palette.premium)
                              : Container(
                                  width: accent == choice ? 20 : 14,
                                  height: accent == choice ? 20 : 14,
                                  decoration: BoxDecoration(
                                    color: switch (choice) {
                                      AppAccent.green => const Color(0xFF1DBF73),
                                      AppAccent.blue => const Color(0xFF2563EB),
                                      AppAccent.purple => const Color(0xFF8B5CF6),
                                    },
                                    shape: BoxShape.circle,
                                  ),
                                ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            child: CapsButton(
              label: trOf(context, 'set_theme'),
              onPressed: () async {
                final controller = context.read<AppController>();
                await controller.setThemeMode(mode);
                await controller.setAccent(accent);
                if (context.mounted) context.pop();
              },
            ),
          ),
        ],
      ),
    );
  }
}
