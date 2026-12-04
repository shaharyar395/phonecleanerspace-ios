import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:provider/provider.dart';

import '../features/account.dart';
import '../features/apps.dart';
import '../features/cleaning.dart';
import '../features/home.dart';
import '../features/onboarding.dart';
import '../features/plus.dart';
import '../features/premium.dart';
import '../features/settings.dart';
import '../features/storage.dart';
import '../features/tools.dart';
import 'ads.dart';
import 'controller.dart';
import 'models.dart';
import 'theme.dart';
import 'widgets.dart';

class FeatureAdObserver extends NavigatorObserver {
  static const _blocked = {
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
    '/storage_gate',
    '/apps_gate',
    '/premium',
    '/premium_resolve',
    '/premium_features',
    '/sign_in',
    '/forgot_password',
    '/redeem_subscription',
    '/redeem_activation',
  };

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is! PageRoute) return;
    final nav = navigator;
    if (nav == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!nav.context.mounted) return;
      final path = GoRouter.of(nav.context).state.uri.path;
      if (!_wantsAd(path)) return;
      final app = nav.context.read<AppController>();
      if (app.premium) return;
      AdService.instance.showInterstitial();
    });
  }

  bool _wantsAd(String path) {
    if (_blocked.contains(path) || path.startsWith('/settings')) return false;
    const prefixes = [
      '/quick_clean',
      '/cleaning',
      '/media_overview',
      '/photo_grid',
      '/apps_overview',
      '/app_list',
      '/tips',
      '/system_info',
      '/cloud_transfers',
      '/auto_cleaning',
      '/themes',
      '/about',
      '/licenses',
      '/deep_clean',
      '/browser_cleaner',
      '/sleep_mode',
      '/photo_optimizer',
      '/video_optimizer',
      '/feature',
      '/battery_details',
      '/scam_protection',
    ];
    return prefixes.any(path.startsWith);
  }
}

GoRouter createRouter() {
  return GoRouter(
    initialLocation: '/splash',
    observers: [FeatureAdObserver()],
    errorBuilder: (context, state) => NotFoundPage(path: state.uri.toString()),
    routes: [
      GoRoute(path: '/splash', builder: (context, state) => const SplashPage()),
      GoRoute(path: '/get_started', builder: (context, state) => const GetStartedPage()),
      GoRoute(path: '/updating_db', builder: (context, state) => const UpdatingDbPage()),
      GoRoute(path: '/intro', builder: (context, state) => const IntroPage()),
      GoRoute(path: '/premium_gate', builder: (context, state) => const PremiumGatePage()),
      GoRoute(path: '/onboarding', builder: (context, state) => const OnboardingStepsPage()),
      GoRoute(path: '/permissions', builder: (context, state) => const PermissionsPage()),
      GoRoute(path: '/permission_needed', builder: (context, state) => const PermissionNeededPage()),
      GoRoute(path: '/scanning', builder: (context, state) => const ScanningPage()),
      GoRoute(path: '/ready', builder: (context, state) => const ReadyPage()),
      GoRoute(path: '/continue_ads', builder: (context, state) => const ContinueAdsPage()),
      GoRoute(path: '/consent', builder: (context, state) => const ConsentPage()),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => MainShell(shell: shell),
        branches: [
          StatefulShellBranch(
            routes: [GoRoute(path: '/home', builder: (context, state) => const HomePage())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: '/tools', builder: (context, state) => const ToolsPage())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: '/storage', builder: (context, state) => const StoragePage())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: '/account', builder: (context, state) => const AccountPage())],
          ),
        ],
      ),
      GoRoute(path: '/quick_clean', builder: (context, state) => const QuickCleanPage()),
      GoRoute(
        path: '/cleaning',
        builder: (context, state) {
          final extra = state.extra;
          final items = extra is List<JunkItem>
              ? extra
              : extra is List
              ? extra.whereType<JunkItem>().toList()
              : const <JunkItem>[];
          return CleaningPage(items: items);
        },
      ),
      GoRoute(path: '/advanced_issues', builder: (context, state) => const AdvancedIssuesPage()),
      GoRoute(path: '/cleaning_results', builder: (context, state) => const CleaningResultsPage()),
      GoRoute(path: '/space_cleaned', builder: (context, state) => const SpaceCleanedPage()),
      GoRoute(path: '/media_overview', builder: (context, state) => const MediaOverviewPage()),
      GoRoute(
        path: '/storage_gate/:kind',
        builder: (context, state) => StorageGatePage(kind: state.pathParameters['kind'] ?? 'photos'),
      ),
      GoRoute(
        path: '/photo_grid/:kind',
        builder: (context, state) => PhotoGridPage(kind: state.pathParameters['kind'] ?? 'photos'),
      ),
      GoRoute(path: '/apps_gate', builder: (context, state) => const AppsGatePage()),
      GoRoute(path: '/apps_overview', builder: (context, state) => const AppsOverviewPage()),
      GoRoute(
        path: '/app_list/:kind',
        builder: (context, state) => AppListPage(kind: state.pathParameters['kind'] ?? 'all'),
      ),
      GoRoute(path: '/tips', builder: (context, state) => const TipsPage()),
      GoRoute(path: '/system_info', builder: (context, state) => const SystemInfoPage()),
      GoRoute(path: '/cloud_transfers', builder: (context, state) => const CloudTransfersPage()),
      GoRoute(path: '/settings', builder: (context, state) => const SettingsPage()),
      GoRoute(path: '/settings/quick_clean', builder: (context, state) => const QuickCleanSettingsPage()),
      GoRoute(path: '/settings/analysis', builder: (context, state) => const AnalysisSettingsPage()),
      GoRoute(path: '/settings/notifications', builder: (context, state) => const NotificationSettingsPage()),
      GoRoute(
        path: '/settings/notifications/:id',
        builder: (context, state) => NotificationDetailPage(id: state.pathParameters['id'] ?? 'junk'),
      ),
      GoRoute(path: '/settings/realtime', builder: (context, state) => const RealtimeSettingsPage()),
      GoRoute(path: '/settings/cloud', builder: (context, state) => const CloudSettingsPage()),
      GoRoute(path: '/settings/privacy', builder: (context, state) => const PrivacySettingsPage()),
      GoRoute(path: '/settings/language', builder: (context, state) => const LanguageSettingsPage()),
      GoRoute(path: '/auto_cleaning', builder: (context, state) => const AutoCleaningPage()),
      GoRoute(
        path: '/auto_cleaning/:id',
        builder: (context, state) => AutoCleaningDetailPage(id: state.pathParameters['id'] ?? 'junk'),
      ),
      GoRoute(path: '/themes', builder: (context, state) => const ThemesPage()),
      GoRoute(path: '/premium', builder: (context, state) => const PremiumPage()),
      GoRoute(
        path: '/premium_resolve',
        builder: (context, state) => PremiumResolvePage(next: state.uri.queryParameters['next']),
      ),
      GoRoute(path: '/premium_features', builder: (context, state) => const PremiumFeaturesPage()),
      GoRoute(
        path: '/feature/:id',
        builder: (context, state) => FeaturePage(id: state.pathParameters['id'] ?? 'deep_clean'),
      ),
      GoRoute(
        path: '/feature_upsell/:id',
        builder: (context, state) => FeatureUpsellPage(id: state.pathParameters['id'] ?? 'deep_clean'),
      ),
      GoRoute(path: '/sign_in', builder: (context, state) => const SignInPage()),
      GoRoute(path: '/forgot_password', builder: (context, state) => const ForgotPasswordPage()),
      GoRoute(
        path: '/redeem_subscription',
        builder: (context, state) => RedeemSubscriptionPage(next: state.uri.queryParameters['next']),
      ),
      GoRoute(
        path: '/redeem_activation',
        builder: (context, state) => RedeemActivationPage(next: state.uri.queryParameters['next']),
      ),
      GoRoute(path: '/about', builder: (context, state) => const AboutPage()),
      GoRoute(path: '/licenses', builder: (context, state) => const LicensesPage()),
      GoRoute(
        path: '/deep_clean',
        builder: (context, state) => const FocusCleanPage(featureId: 'deep_clean'),
      ),
      GoRoute(
        path: '/browser_cleaner',
        builder: (context, state) => const FocusCleanPage(featureId: 'browser_cleaner'),
      ),
      GoRoute(path: '/sleep_mode', builder: (context, state) => const SleepModePage()),
      GoRoute(path: '/photo_optimizer', builder: (context, state) => const PhotoOptimizerPage()),
      GoRoute(path: '/video_optimizer', builder: (context, state) => const VideoOptimizerPage()),
      // Premium Plus + battery (parity with Android).
      GoRoute(path: '/app_lock', builder: (context, state) => const AppLockPage()),
      GoRoute(path: '/photo_vault', builder: (context, state) => const PhotoVaultPage()),
      GoRoute(path: '/scam_protection', builder: (context, state) => const ScamProtectionPage()),
      GoRoute(path: '/battery_details', builder: (context, state) => const BatteryDetailsPage()),
    ],
  );
}

class NotFoundPage extends StatelessWidget {
  const NotFoundPage({super.key, required this.path});

  final String path;

  @override
  Widget build(BuildContext context) {
    return CleanerPage(
      title: 'Missing screen',
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Text(
          'No screen is registered for $path.',
          style: TextStyle(color: AppPalette.of(context).text),
        ),
      ),
      bottom: CapsButton(label: 'GO HOME', onPressed: () => context.go('/home')),
    );
  }
}
