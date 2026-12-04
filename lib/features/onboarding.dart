import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/ads.dart';
import '../core/analytics.dart';
import '../core/controller.dart';
import '../core/format.dart';
import '../core/platform.dart';
import '../core/theme.dart';
import '../core/widgets.dart';

const _privacyUrl = 'https://sites.google.com/view/occessstudiollc/privacy-policy';

Future<void> _openPrivacy() async {
  final uri = Uri.parse(_privacyUrl);
  await launchUrl(uri, mode: LaunchMode.externalApplication);
}

class SplashPage extends StatefulWidget {
  const SplashPage({super.key});

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage> {
  @override
  void initState() {
    super.initState();
    Future<void>(() async {
      await Future.wait([
        Future<void>.delayed(const Duration(milliseconds: 900)),
        AdService.instance.showColdStartAppOpen(),
      ]);
      if (!mounted) return;
      final app = context.read<AppController>();
      if (!app.onboarded) {
        context.go('/get_started');
      } else if (!app.consented) {
        context.go('/consent');
      } else {
        context.go('/home');
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0E1726),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                color: AppPalette.brandBlue,
                borderRadius: BorderRadius.circular(30),
              ),
              child: const Icon(Icons.cleaning_services_rounded, color: Colors.white, size: 52),
            ),
            const SizedBox(height: 18),
            const Text(
              'Phone Cleaner+',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.2,
                fontSize: 26,
              ),
            ),
            const SizedBox(height: 8),
            const Text('Clean junk. Free space.', style: TextStyle(color: Color(0xFFA9B4C8), fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}

class GetStartedPage extends StatelessWidget {
  const GetStartedPage({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Scaffold(
      backgroundColor: palette.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Spacer(),
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(color: palette.cta, shape: BoxShape.circle),
                child: Icon(Icons.check, color: palette.ctaText, size: 40),
              ),
              const SizedBox(height: 20),
              Text(
                'Clean your phone',
                style: TextStyle(color: palette.text, fontSize: 32, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              Text(
                'By continuing you agree to the Terms of Use. Read the Privacy Policy to see how cleaning stats stay on this device.',
                style: TextStyle(color: palette.muted, height: 1.4),
              ),
              TextButton(
                onPressed: _openPrivacy,
                child: const Text('PRIVACY POLICY'),
              ),
              const Spacer(),
              CapsButton(label: 'GET STARTED', onPressed: () => context.go('/updating_db')),
              const SizedBox(height: 8),
              CapsButton(
                label: 'ALREADY PURCHASED',
                filled: false,
                onPressed: () => context.push('/redeem_subscription?next=/updating_db'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class UpdatingDbPage extends StatefulWidget {
  const UpdatingDbPage({super.key});

  @override
  State<UpdatingDbPage> createState() => _UpdatingDbPageState();
}

class _UpdatingDbPageState extends State<UpdatingDbPage> {
  double _value = 0.05;

  @override
  void initState() {
    super.initState();
    _tick();
  }

  Future<void> _tick() async {
    const steps = [0.18, 0.36, 0.55, 0.74, 0.9, 1.0];
    for (final step in steps) {
      await Future<void>.delayed(const Duration(milliseconds: 280));
      if (!mounted) return;
      setState(() => _value = step);
    }
    await Future<void>.delayed(const Duration(milliseconds: 250));
    if (!mounted) return;
    context.go('/intro');
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Scaffold(
      backgroundColor: palette.bg,
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Updating cleaning database',
              style: TextStyle(color: palette.text, fontSize: 28, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            Text(
              'Checking local cleaning rules. This step stays on device.',
              style: TextStyle(color: palette.muted, height: 1.35),
            ),
            const SizedBox(height: 20),
            LinearProgressIndicator(value: _value, color: palette.cta, backgroundColor: palette.line),
          ],
        ),
      ),
    );
  }
}

class IntroPage extends StatefulWidget {
  const IntroPage({super.key});

  @override
  State<IntroPage> createState() => _IntroPageState();
}

class _IntroPageState extends State<IntroPage> {
  final _controller = PageController();
  int _index = 0;
  bool _fromButton = false;

  static const _pages = [
    (Icons.cleaning_services, 'Clear junk', 'Find caches, thumbnails, and leftover files you can remove.'),
    (Icons.photo_library_outlined, 'Free up media', 'Review large photos, videos, and old screenshots.'),
    (Icons.shield_outlined, 'Stay in control', 'Nothing is deleted until you confirm it.'),
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final last = _index == _pages.length - 1;
    return Scaffold(
      backgroundColor: palette.bg,
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(
                onPressed: () => context.go('/premium_gate'),
                child: const Text('SKIP'),
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: _pages.length,
                onPageChanged: (value) {
                  if (!_fromButton && value != _index) AppAnalytics.instance.noteSwipe();
                  _fromButton = false;
                  setState(() => _index = value);
                },
                itemBuilder: (context, index) {
                  final page = _pages[index];
                  return Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(page.$1, size: 64, color: palette.cta),
                        const SizedBox(height: 24),
                        Text(page.$2, style: TextStyle(color: palette.text, fontSize: 32, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 12),
                        Text(page.$3, style: TextStyle(color: palette.muted, fontSize: 16, height: 1.4)),
                      ],
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: CapsButton(
                label: last ? 'GET STARTED' : 'NEXT',
                onPressed: () {
                  if (last) {
                    context.go('/premium_gate');
                  } else {
                    _fromButton = true;
                    _controller.nextPage(duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
                  }
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class OnboardingStepsPage extends StatefulWidget {
  const OnboardingStepsPage({super.key});

  @override
  State<OnboardingStepsPage> createState() => _OnboardingStepsPageState();
}

class _OnboardingStepsPageState extends State<OnboardingStepsPage> {
  int _step = 0;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final access = _step == 0;
    return Scaffold(
      backgroundColor: palette.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                access ? 'Step 1 of 2' : 'Step 2 of 2',
                style: TextStyle(color: palette.cta, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              Text(
                access ? 'Allow access' : 'Scan this device',
                style: TextStyle(color: palette.text, fontSize: 30, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              Text(
                access
                    ? 'Photos, files, and notifications let the cleaner measure real space. You can continue if you skip a permission.'
                    : 'The first scan looks for junk and media sizes. Nothing is deleted on this step.',
                style: TextStyle(color: palette.muted, height: 1.4, fontSize: 16),
              ),
              const Spacer(),
              CapsButton(
                label: access ? 'CONTINUE' : 'SEE RESULTS',
                onPressed: () {
                  if (access) {
                    setState(() => _step = 1);
                  } else {
                    context.go('/permissions');
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class PermissionsPage extends StatefulWidget {
  const PermissionsPage({super.key});

  @override
  State<PermissionsPage> createState() => _PermissionsPageState();
}

class _PermissionsPageState extends State<PermissionsPage> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final ios = Platform.isIOS;
    final palette = AppPalette.of(context);
    return CleanerPage(
      title: 'Permissions',
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            ios
                ? 'iOS can read your photo library and send notifications. It cannot grant All files or usage access.'
                : 'Android can request All files, usage access, and notifications.',
            style: TextStyle(color: palette.muted, height: 1.35),
          ),
          const SizedBox(height: 12),
          if (ios) ...[
            _perm(context, 'Photos', 'Scan library size, screenshots, and large media.'),
            _perm(context, 'Notifications', 'Cleaning reminders and progress alerts.'),
          ] else ...[
            _perm(context, 'All files', 'Scan public folders such as Download and thumbnails.'),
            _perm(context, 'Usage access', 'App screen time and unused-app lists.'),
            _perm(context, 'Notifications', 'Cleaning reminders and progress alerts.'),
          ],
        ],
      ),
      bottom: CapsButton(
        label: 'CONTINUE',
        busy: _busy,
        onPressed: _continue,
      ),
    );
  }

  Widget _perm(BuildContext context, String title, String body) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(body, style: TextStyle(color: AppPalette.of(context).muted, height: 1.3)),
          ],
        ),
      ),
    );
  }

  Future<void> _continue() async {
    setState(() => _busy = true);
    final bridge = PlatformBridge.instance;
    if (Platform.isIOS) {
      AppAnalytics.instance.permission(type: 'storage_media', status: 'prompt_shown', feature: 'quick_clean', trigger: 'auto_on_launch');
      await AppAnalytics.instance.notificationPermission('requested');
      AppAnalytics.instance.permission(type: 'notifications', status: 'prompt_shown', feature: 'quick_clean', trigger: 'auto_on_launch');
      AdService.instance.suppressNextAppOpen();
      await bridge.requestPermissions(const ['photos', 'notifications']);
    } else if (Platform.isAndroid) {
      await bridge.requestPermissions(const ['media', 'notifications']);
    }
    if (!mounted) return;
    await context.read<AppController>().refreshAll();
    if (!mounted) return;
    final updated = context.read<AppController>();
    if (Platform.isIOS) {
      AppAnalytics.instance.permission(
        type: 'storage_media',
        status: updated.permission['photos'] == true ? 'granted' : 'denied',
        feature: 'quick_clean',
        trigger: 'auto_on_launch',
      );
      await AppAnalytics.instance.notificationPermission(updated.permission['notifications'] == true ? 'granted' : 'denied');
      if (!mounted) return;
      AppAnalytics.instance.permission(
        type: 'notifications',
        status: updated.permission['notifications'] == true ? 'granted' : 'denied',
        feature: 'quick_clean',
        trigger: 'auto_on_launch',
      );
    }
    final missing = _missing(context.read<AppController>());
    setState(() => _busy = false);
    if (missing.isEmpty) {
      context.go('/scanning');
    } else {
      context.go('/permission_needed');
    }
  }

  List<String> _missing(AppController app) {
    if (Platform.isIOS) {
      return [
        if (app.permission['photos'] != true) 'Photos',
        if (app.permission['notifications'] != true) 'Notifications',
      ];
    }
    return [
      if (app.permission['allFiles'] != true) 'All files',
      if (app.permission['usage'] != true) 'Usage access',
      if (app.permission['notifications'] != true) 'Notifications',
    ];
  }
}

class PermissionNeededPage extends StatelessWidget {
  const PermissionNeededPage({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final missing = <String>[
      if (Platform.isIOS && app.permission['photos'] != true) 'Photos',
      if (Platform.isAndroid && app.permission['allFiles'] != true) 'All files',
      if (Platform.isAndroid && app.permission['usage'] != true) 'Usage access',
      if (app.permission['notifications'] != true) 'Notifications',
    ];
    return CleanerPage(
      title: 'Permission needed',
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const PlatformNote('You can continue with a smaller scan. Denied permissions stay explained on each screen.'),
          for (final item in missing)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: AppCard(
                child: Text(item, style: const TextStyle(fontWeight: FontWeight.w800)),
              ),
            ),
          if (missing.isEmpty)
            const Text('Required permissions are granted.'),
        ],
      ),
      bottom: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CapsButton(
            label: 'OPEN SETTINGS',
            onPressed: () async {
              final bridge = PlatformBridge.instance;
              if (Platform.isAndroid) {
                await bridge.openAllFilesSettings();
              } else {
                await bridge.openNotificationSettings();
              }
            },
          ),
          const SizedBox(height: 8),
          CapsButton(
            label: 'CONTINUE ANYWAY',
            filled: false,
            onPressed: () => context.go('/scanning'),
          ),
        ],
      ),
    );
  }
}

class ScanningPage extends StatefulWidget {
  const ScanningPage({super.key});

  @override
  State<ScanningPage> createState() => _ScanningPageState();
}

class _ScanningPageState extends State<ScanningPage> with SingleTickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat();

  @override
  void initState() {
    super.initState();
    _scan();
  }

  Future<void> _scan() async {
    final controller = context.read<AppController>();
    await controller.runScan();
    if (!mounted) return;
    await controller.loadMedia();
    if (!mounted) return;
    _spin.stop();
    context.go('/ready');
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Scaffold(
      backgroundColor: palette.bg,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RotationTransition(
              turns: _spin,
              child: Icon(Icons.radar, size: 72, color: palette.cta),
            ),
            const SizedBox(height: 16),
            Text(
              'Scanning',
              style: TextStyle(color: palette.text, fontSize: 28, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text('Looking for junk and media', style: TextStyle(color: palette.muted)),
          ],
        ),
      ),
    );
  }
}

class ReadyPage extends StatelessWidget {
  const ReadyPage({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final palette = AppPalette.of(context);
    return Scaffold(
      backgroundColor: palette.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('You are ready', style: TextStyle(color: palette.text, fontSize: 32, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Text(
                'Free up to ${formatBytes(app.freeUpBytes)}',
                style: TextStyle(color: palette.text, fontSize: 20, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              Text(
                app.scan.note.isEmpty
                    ? 'Run Quick Clean or continue to the home screen.'
                    : app.scan.note,
                style: TextStyle(color: palette.muted, height: 1.35),
              ),
              const Spacer(),
              CapsButton(
                label: 'QUICK CLEAN',
                onPressed: () => context.push('/quick_clean'),
              ),
              const SizedBox(height: 8),
              CapsButton(
                label: 'CONTINUE',
                filled: false,
                onPressed: () => context.go('/continue_ads'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ContinueAdsPage extends StatefulWidget {
  const ContinueAdsPage({super.key});

  @override
  State<ContinueAdsPage> createState() => _ContinueAdsPageState();
}

class _ContinueAdsPageState extends State<ContinueAdsPage> {
  final bool _loaded = false;
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final premium = context.app.premium;
    return CleanerPage(
      title: 'Continue',
      showBack: false,
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (premium)
            const PlatformNote('Premium skips ads.')
          else
            AdGateMessage(loaded: _loaded),
        ],
      ),
      bottom: CapsButton(
        label: 'CONTINUE',
        busy: _busy,
        onPressed: () async {
          setState(() => _busy = true);
          if (!context.read<AppController>().premium) {
            await AdService.instance.showInterstitial();
          }
          if (!context.mounted) return;
          context.go('/consent');
        },
      ),
    );
  }
}

class ConsentPage extends StatelessWidget {
  const ConsentPage({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return CleanerPage(
      title: 'Ads and privacy',
      showBack: false,
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            'Personalized ads use a device identifier. Upgrade removes ads. Limited ads stay available if you do not allow personalization.',
            style: TextStyle(color: palette.text, height: 1.4, fontSize: 16),
          ),
          const SizedBox(height: 12),
          TextButton(onPressed: _openPrivacy, child: const Text('PRIVACY POLICY')),
        ],
      ),
      bottom: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CapsButton(
            label: 'ALLOW PERSONALIZED ADS',
            onPressed: () async {
              final controller = context.read<AppController>();
              await controller.setConsent(personalized: true);
              await controller.setOnboarded();
              if (context.mounted) context.go('/home');
            },
          ),
          const SizedBox(height: 8),
          CapsButton(
            label: 'UPGRADE TO REMOVE ADS',
            premium: true,
            onPressed: () => context.push('/premium?next=/home'),
          ),
          const SizedBox(height: 8),
          CapsButton(
            label: 'USE LIMITED ADS',
            filled: false,
            onPressed: () async {
              final controller = context.read<AppController>();
              await controller.setConsent(personalized: false);
              await controller.setOnboarded();
              if (context.mounted) context.go('/home');
            },
          ),
        ],
      ),
    );
  }
}
