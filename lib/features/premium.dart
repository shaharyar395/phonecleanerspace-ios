import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/ad_policy.dart';
import '../core/billing.dart';
import '../core/controller.dart';
import '../core/reward_gate.dart';
import '../core/models.dart';
import '../core/theme.dart';
import '../core/widgets.dart';

Future<bool> showPremiumOffer(
  BuildContext context, {
  bool discounted = false,
  String plan = 'yearly',
}) async {
  final palette = AppPalette.of(context);
  final billing = BillingService.instance;
  await billing.init();
  if (!context.mounted) return false;
  // Plan ids: yearly / monthly (Premium), plus_yearly / plus_monthly (Premium Plus).
  var current = plan;
  String? error;
  var busy = false;
  final bought = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (sheetContext) {
      return StatefulBuilder(
        builder: (sheetContext, setSheet) {
          Widget tile(String id, String title, String productId, String fallback, String per, String caption) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _PlanTile(
                id: id,
                title: title,
                price: '${billing.price(productId, fallback)} / $per',
                caption: caption,
                selected: current == id,
                onTap: () => setSheet(() => current = id),
              ),
            );
          }

          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 44,
                        height: 5,
                        decoration: BoxDecoration(color: palette.line, borderRadius: BorderRadius.circular(4)),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      discounted ? 'Exclusive offer' : 'Choose your plan',
                      style: TextStyle(color: palette.text, fontSize: 24, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Premium removes ads and unlocks every cleaning tool. Premium Plus adds App Lock, '
                      'Photo Vault and Scam Protection.',
                      style: TextStyle(color: palette.muted, height: 1.35),
                    ),
                    const SizedBox(height: 16),
                    Text('PREMIUM', style: TextStyle(color: palette.accentSoft, fontWeight: FontWeight.w800, letterSpacing: 0.8, fontSize: 12)),
                    const SizedBox(height: 8),
                    tile('yearly', 'Yearly', BillingService.premiumYearly, discounted ? r'$35.99' : r'$39.99', 'year', 'Best value'),
                    tile('monthly', 'Monthly', BillingService.premiumMonthly, discounted ? r'$4.49' : r'$4.99', 'month', 'Cancel anytime'),
                    const SizedBox(height: 6),
                    Text('PREMIUM PLUS', style: TextStyle(color: palette.accentSoft, fontWeight: FontWeight.w800, letterSpacing: 0.8, fontSize: 12)),
                    const SizedBox(height: 8),
                    tile('plus_yearly', 'Plus yearly', BillingService.plusYearly, r'$59.99', 'year', 'Everything + security'),
                    tile('plus_monthly', 'Plus monthly', BillingService.plusMonthly, r'$7.99', 'month', 'Everything + security'),
                    if (error != null) ...[
                      const SizedBox(height: 4),
                      Text(error!, style: TextStyle(color: palette.danger, fontWeight: FontWeight.w700)),
                    ],
                    const SizedBox(height: 12),
                    CapsButton(
                      label: 'Continue',
                      busy: busy,
                      onPressed: () async {
                        setSheet(() {
                          busy = true;
                          error = null;
                        });
                        final productId = switch (current) {
                          'monthly' => BillingService.premiumMonthly,
                          'plus_yearly' => BillingService.plusYearly,
                          'plus_monthly' => BillingService.plusMonthly,
                          _ => BillingService.premiumYearly,
                        };
                        final err = await billing.buy(productId);
                        if (!sheetContext.mounted) return;
                        if (err == null) {
                          Navigator.pop(sheetContext, true);
                        } else {
                          setSheet(() {
                            busy = false;
                            error = err;
                          });
                        }
                      },
                    ),
                    Center(
                      child: TextButton(
                        onPressed: () => billing.restore(),
                        child: const Text('RESTORE PURCHASES'),
                      ),
                    ),
                    Text(
                      'Subscriptions renew automatically until cancelled in your App Store settings.',
                      style: TextStyle(color: palette.muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    },
  );
  if (bought != true || !context.mounted) return false;
  return context.read<AppController>().premium;
}

class _PlanTile extends StatelessWidget {
  const _PlanTile({
    required this.id,
    required this.title,
    required this.price,
    required this.caption,
    required this.selected,
    required this.onTap,
  });

  final String id;
  final String title;
  final String price;
  final String caption;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Material(
      color: selected ? palette.iconBlock : palette.bg,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: selected ? palette.cta : Colors.transparent, width: 2.5),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: TextStyle(color: palette.text, fontWeight: FontWeight.w800, fontSize: 16)),
                    Text(caption, style: TextStyle(color: palette.muted)),
                  ],
                ),
              ),
              Text(price, style: TextStyle(color: palette.text, fontWeight: FontWeight.w800)),
              const SizedBox(width: 10),
              Icon(selected ? Icons.check_circle : Icons.circle_outlined,
                  color: selected ? palette.cta : palette.muted),
            ],
          ),
        ),
      ),
    );
  }
}

/// Opens a Premium feature. Free users get the opt-in rewarded unlock for features
/// that have a pass (same as Android); others go to the upsell screen.
Future<void> openPremiumRoute(BuildContext context, String featureId, String route) async {
  final premium = context.read<AppController>().premium;
  if (premium) {
    context.push(route);
    return;
  }
  final pass = PassFeature.byId(featureId);
  if (pass == null) {
    context.push('/feature_upsell/$featureId');
    return;
  }
  final unlocked = await requestFeaturePass(context, pass);
  if (!unlocked || !context.mounted) return;
  if (pass.kind == RewardKind.runs) FeaturePass.consume(pass);
  context.push(route);
}

class PremiumPlans extends StatelessWidget {
  const PremiumPlans({
    super.key,
    required this.onYearly,
    required this.onMonthly,
    required this.onIgnore,
  });

  final VoidCallback onYearly;
  final VoidCallback onMonthly;
  final VoidCallback onIgnore;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Go Premium',
          style: TextStyle(color: palette.text, fontSize: 28, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Text(
          'Remove ads and unlock Deep Clean, optimizers, Sleep Mode, and Auto Cleaning.',
          style: TextStyle(color: palette.muted, height: 1.35),
        ),
        const SizedBox(height: 16),
        _PriceCard(
          title: 'YEARLY',
          price: r'$39.99',
          caption: 'Best value',
          onPressed: onYearly,
        ),
        const SizedBox(height: 12),
        _PriceCard(
          title: 'MONTHLY',
          price: r'$4.99',
          caption: 'Cancel anytime',
          onPressed: onMonthly,
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.center,
          child: TextButton(
            onPressed: onIgnore,
            child: Text('IGNORE OFFER', style: TextStyle(color: palette.muted, fontWeight: FontWeight.w800)),
          ),
        ),
      ],
    );
  }
}

class _PriceCard extends StatelessWidget {
  const _PriceCard({
    required this.title,
    required this.price,
    required this.caption,
    required this.onPressed,
  });

  final String title;
  final String price;
  final String caption;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return AppCard(
      onTap: onPressed,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(color: palette.accentSoft, fontWeight: FontWeight.w800)),
                Text(caption, style: TextStyle(color: palette.muted)),
              ],
            ),
          ),
          Text(price, style: TextStyle(color: palette.text, fontSize: 22, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}

class PremiumGatePage extends StatelessWidget {
  const PremiumGatePage({super.key});

  @override
  Widget build(BuildContext context) {
    return CleanerPage(
      title: 'Premium',
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          PremiumPlans(
            onYearly: () => _buy(context, 'yearly'),
            onMonthly: () => _buy(context, 'monthly'),
            onIgnore: () => _ignore(context),
          ),
        ],
      ),
    );
  }

  Future<void> _buy(BuildContext context, String plan) async {
    final ok = await showPremiumOffer(context, plan: plan);
    if (ok && context.mounted) context.go('/premium_resolve?next=/onboarding');
  }

  Future<void> _ignore(BuildContext context) async {
    final bought = await showPremiumOffer(context, discounted: true);
    if (!context.mounted) return;
    if (bought) {
      context.go('/premium_resolve?next=/onboarding');
    } else {
      context.go('/onboarding');
    }
  }
}

class PremiumPage extends StatelessWidget {
  const PremiumPage({super.key});

  @override
  Widget build(BuildContext context) {
    final premium = context.app.premium;
    return CleanerPage(
      title: 'Upgrade',
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (premium)
            const PlatformNote('Premium is active on this device. Ads stay hidden and tools are unlocked.')
          else
            PremiumPlans(
              onYearly: () => _buy(context, 'yearly'),
              onMonthly: () => _buy(context, 'monthly'),
              onIgnore: () => _ignore(context),
            ),
          const SizedBox(height: 8),
          CapsButton(
            label: 'EXPLORE PREMIUM FEATURES',
            filled: false,
            onPressed: () => context.push('/premium_features'),
          ),
        ],
      ),
    );
  }

  Future<void> _buy(BuildContext context, String plan) async {
    final ok = await showPremiumOffer(context, plan: plan);
    if (ok && context.mounted) context.push('/premium_resolve');
  }

  Future<void> _ignore(BuildContext context) async {
    await showPremiumOffer(context, discounted: true);
  }
}

class PremiumResolvePage extends StatefulWidget {
  const PremiumResolvePage({super.key, this.next});

  final String? next;

  @override
  State<PremiumResolvePage> createState() => _PremiumResolvePageState();
}

class _PremiumResolvePageState extends State<PremiumResolvePage> {
  double _progress = 0;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    for (var step = 1; step <= 10; step++) {
      await Future<void>.delayed(const Duration(milliseconds: 140));
      if (!mounted) return;
      setState(() => _progress = step / 10);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final done = _progress >= 1;
    return CleanerPage(
      title: 'Premium',
      showBack: false,
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(done ? Icons.verified : Icons.hourglass_top, color: palette.premium, size: 48),
            const SizedBox(height: 16),
            Text(
              done ? 'Premium is ready' : 'Activating premium',
              style: TextStyle(color: palette.text, fontSize: 28, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            LinearProgressIndicator(value: _progress, color: palette.premium, backgroundColor: palette.line),
            const SizedBox(height: 12),
            Text(
              'This device stores a local premium flag. Store receipts are not validated in this build.',
              style: TextStyle(color: palette.muted, height: 1.35),
            ),
          ],
        ),
      ),
      bottom: CapsButton(
        label: 'CONTINUE',
        onPressed: done
            ? () {
                final next = widget.next;
                if (next != null && next.isNotEmpty) {
                  context.go(next);
                } else if (context.canPop()) {
                  context.pop();
                } else {
                  context.go('/home');
                }
              }
            : null,
      ),
    );
  }
}

class PremiumFeaturesPage extends StatefulWidget {
  const PremiumFeaturesPage({super.key});

  @override
  State<PremiumFeaturesPage> createState() => _PremiumFeaturesPageState();
}

class _PremiumFeaturesPageState extends State<PremiumFeaturesPage> {
  final _controller = PageController();
  int _index = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final feature = kFeatures[_index];
    return CleanerPage(
      title: 'Premium features',
      body: Column(
        children: [
          Expanded(
            child: PageView.builder(
              controller: _controller,
              itemCount: kFeatures.length,
              onPageChanged: (value) => setState(() => _index = value),
              itemBuilder: (context, index) {
                final item = kFeatures[index];
                return Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.workspace_premium, color: palette.premium, size: 42),
                      const SizedBox(height: 16),
                      Text(item.title, style: TextStyle(color: palette.text, fontSize: 28, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 8),
                      Text(item.summary, style: TextStyle(color: palette.muted, height: 1.4, fontSize: 16)),
                    ],
                  ),
                );
              },
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < kFeatures.length; i++)
                Container(
                  width: i == _index ? 18 : 7,
                  height: 7,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                    color: i == _index ? palette.cta : palette.line,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
        ],
      ),
      bottom: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CapsButton(label: 'LEARN MORE', onPressed: () => context.push('/feature/${feature.id}')),
          const SizedBox(height: 8),
          CapsButton(
            label: 'UPGRADE',
            premium: true,
            filled: false,
            onPressed: () => context.push('/premium'),
          ),
        ],
      ),
    );
  }
}

class FeaturePage extends StatelessWidget {
  const FeaturePage({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context) {
    final feature = featureById(id);
    final app = context.app;
    if (id == 'custom_dashboard') {
      return _DashboardEditor(feature: feature, premium: app.premium);
    }
    return CleanerPage(
      title: feature.title,
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(feature.detail, style: TextStyle(color: AppPalette.of(context).text, height: 1.4, fontSize: 16)),
          const SizedBox(height: 16),
          if (!app.premium) const PlatformNote('This tool stays locked until premium is confirmed on this device.'),
        ],
      ),
      bottom: app.premium
          ? CapsButton(label: 'OPEN', onPressed: () => context.push(feature.route))
          : CapsButton(
              label: 'UPGRADE',
              premium: true,
              onPressed: () => context.push('/feature_upsell/$id'),
            ),
    );
  }
}

class _DashboardEditor extends StatelessWidget {
  const _DashboardEditor({required this.feature, required this.premium});

  final FeatureInfo feature;
  final bool premium;

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    return CleanerPage(
      title: feature.title,
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(feature.detail, style: TextStyle(color: AppPalette.of(context).muted, height: 1.35)),
          const SizedBox(height: 12),
          if (!premium)
            const PlatformNote('Custom dashboard is a premium feature.')
          else
            for (final tile in [...kDashboardTiles, ...kDashboardExtras])
              SwitchRow(
                title: _tileLabel(tile),
                value: app.dashboard.contains(tile),
                onChanged: (value) {
                  final next = List<String>.from(app.dashboard);
                  if (value) {
                    if (!next.contains(tile)) next.add(tile);
                  } else {
                    next.remove(tile);
                  }
                  context.read<AppController>().setDashboard(next);
                },
              ),
        ],
      ),
      bottom: premium
          ? null
          : CapsButton(
              label: 'UPGRADE',
              premium: true,
              onPressed: () => context.push('/feature_upsell/custom_dashboard'),
            ),
    );
  }

  String _tileLabel(String id) {
    return switch (id) {
      'sleep_mode' => 'Sleep Mode',
      'tips' => 'Tips',
      'media' => 'Media',
      'apps' => 'Apps',
      'auto_cleaning' => 'Auto Cleaning',
      'deep_clean' => 'Deep Clean',
      'system_info' => 'System Info',
      'cloud_transfers' => 'Cloud Transfers',
      'themes' => 'Themes',
      'battery' => 'Battery',
      'app_lock' => 'App Lock (Plus)',
      'photo_vault' => 'Photo Vault (Plus)',
      'scam_protection' => 'Scam Protection',
      _ => id,
    };
  }
}

class FeatureUpsellPage extends StatelessWidget {
  const FeatureUpsellPage({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context) {
    final feature = featureById(id);
    final palette = AppPalette.of(context);
    return CleanerPage(
      title: 'Premium',
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Icon(Icons.lock_outline, color: palette.premium, size: 40),
          const SizedBox(height: 12),
          Text(feature.title, style: TextStyle(color: palette.text, fontSize: 28, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text(feature.detail, style: TextStyle(color: palette.muted, height: 1.4)),
        ],
      ),
      bottom: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CapsButton(
            label: 'UPGRADE',
            premium: true,
            onPressed: () async {
              final ok = await showPremiumOffer(context);
              if (ok && context.mounted) context.go('/premium_resolve?next=${Uri.encodeComponent(feature.route)}');
            },
          ),
          const SizedBox(height: 8),
          CapsButton(label: 'LEARN MORE', filled: false, onPressed: () => context.push('/feature/$id')),
        ],
      ),
    );
  }
}
