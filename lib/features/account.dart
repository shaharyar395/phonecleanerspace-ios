import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/ads.dart';
import '../core/billing.dart';
import '../core/controller.dart';
import '../core/format.dart';
import '../core/platform.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import 'premium.dart';

class AccountPage extends StatelessWidget {
  const AccountPage({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final palette = AppPalette.of(context);
    return Scaffold(
      backgroundColor: palette.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('Account', style: TextStyle(color: palette.text, fontSize: 28, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Text('Total freed', style: TextStyle(color: palette.muted)),
            Text(formatBytes(app.totalFreed), style: TextStyle(color: palette.text, fontSize: 32, fontWeight: FontWeight.w800)),
            Text('Last clean ${formatDate(app.lastCleanAt)}', style: TextStyle(color: palette.muted)),
            const NativeCard(),
            const SizedBox(height: 16),
            AppCard(
              onTap: app.signedIn ? null : () => context.push('/sign_in'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(app.signedIn ? app.accountEmail : 'Sign in', style: const TextStyle(fontWeight: FontWeight.w800)),
                  Text(
                    app.signedIn ? 'Signed in with ${app.authProvider}' : 'Email, Google, or Apple',
                    style: TextStyle(color: palette.muted),
                  ),
                  if (app.signedIn)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton(
                        onPressed: () => context.read<AppController>().signOut(),
                        child: const Text('SIGN OUT'),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            if (app.premium)
              AppCard(
                child: Row(
                  children: [
                    const IconBlock(Icons.workspace_premium_outlined),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(app.premiumPlus ? 'Premium Plus active' : 'Premium active',
                          style: TextStyle(color: palette.text, fontWeight: FontWeight.w800, fontSize: 16)),
                    ),
                    if (!app.premiumPlus)
                      TextButton(
                        onPressed: () => showPremiumOffer(context, plan: 'plus_yearly'),
                        child: const Text('GET PLUS'),
                      ),
                  ],
                ),
              ),
            if (!app.premium)
              CapsButton(label: 'UPGRADE', premium: true, onPressed: () => context.push('/premium')),
            const SizedBox(height: 8),
            _link(context, 'Explore Premium Features', '/premium_features'),
            _link(context, 'Redeem', '/redeem_subscription'),
            _link(context, 'Settings', '/settings'),
            _link(context, 'Themes', '/themes'),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Help & Feedback'),
              trailing: const Icon(Icons.open_in_new),
              onTap: () => launchUrl(
                Uri.parse('https://support.avg.com/'),
                mode: LaunchMode.externalApplication,
              ),
            ),
            _link(context, 'About', '/about'),
          ],
        ),
      ),
    );
  }

  Widget _link(BuildContext context, String title, String route) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(title),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => context.push(route),
    );
  }
}

class SignInPage extends StatefulWidget {
  const SignInPage({super.key});

  @override
  State<SignInPage> createState() => _SignInPageState();
}

class _SignInPageState extends State<SignInPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final ios = PlatformBridge.instance.isIos;
    final android = PlatformBridge.instance.isAndroid;
    return CleanerPage(
      title: 'Sign in',
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          TextField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(labelText: 'Email'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _password,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Password'),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: TextStyle(color: palette.danger)),
          ],
          const SizedBox(height: 16),
          CapsButton(label: 'SIGN IN', busy: _busy, onPressed: () => _submit(false)),
          const SizedBox(height: 8),
          CapsButton(label: 'CREATE ACCOUNT', filled: false, onPressed: () => _submit(true)),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              onPressed: () => context.push('/forgot_password'),
              child: const Text('FORGOT PASSWORD'),
            ),
          ),
          if (android || !ios) ...[
            const SizedBox(height: 8),
            GoogleAuthButton(onPressed: _google),
          ],
          if (ios) ...[
            const SizedBox(height: 8),
            AppleAuthButton(onPressed: _apple),
          ],
          const SizedBox(height: 16),
          TextButton(onPressed: _policy, child: const Text('PRIVACY POLICY')),
        ],
      ),
    );
  }

  Future<void> _submit(bool create) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final app = context.read<AppController>();
    final error = create
        ? await app.createAccount(_email.text, _password.text)
        : await app.signInWithEmail(_email.text, _password.text);
    if (!mounted) return;
    setState(() => _busy = false);
    if (error != null) {
      setState(() => _error = error);
    } else {
      context.pop();
    }
  }

  Future<void> _google() async {
    if (PlatformBridge.instance.isAndroid) {
      final picked = await PlatformBridge.instance.googleAccount();
      final pickedEmail = asString(picked['email']);
      if (pickedEmail.contains('@') && mounted) {
        await context.read<AppController>().signInProvider('google', pickedEmail);
        if (mounted) context.pop();
        return;
      }
    }
    if (!mounted) return;
    final email = TextEditingController(text: 'user@gmail.com');
    final palette = AppPalette.of(context);
    final ok = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: palette.card,
      builder: (context) {
        return Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Google', style: TextStyle(color: palette.text, fontSize: 22, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              const Text(
                'Google Sign-In needs google-services.json. This build stores a local Google-linked session after you confirm.',
              ),
              const SizedBox(height: 12),
              TextField(controller: email, decoration: const InputDecoration(labelText: 'Google email')),
              const SizedBox(height: 12),
              CapsButton(label: 'CONTINUE', onPressed: () => Navigator.pop(context, true)),
            ],
          ),
        );
      },
    );
    if (ok == true && mounted) {
      await context.read<AppController>().signInProvider('google', email.text);
      if (mounted) context.pop();
    }
    email.dispose();
  }

  Future<void> _apple() async {
    final ok = await confirmSheet(
      context,
      title: 'Sign in with Apple',
      body:
          'The Apple capability is in the Xcode project. Until an Apple developer team is attached, confirm to store a local Apple-linked session.',
      confirm: 'CONTINUE',
    );
    if (ok && mounted) {
      await context.read<AppController>().signInProvider('apple', 'apple.user@privaterelay.appleid.com');
      if (mounted) context.pop();
    }
  }

  Future<void> _policy() {
    return launchUrl(Uri.parse('https://sites.google.com/view/occessstudiollc/privacy-policy'), mode: LaunchMode.externalApplication);
  }
}

class ForgotPasswordPage extends StatefulWidget {
  const ForgotPasswordPage({super.key});

  @override
  State<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends State<ForgotPasswordPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CleanerPage(
      title: 'Forgot password',
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text('This device stores the account locally. Enter the same email to set a new password.'),
          const SizedBox(height: 12),
          TextField(controller: _email, decoration: const InputDecoration(labelText: 'Email')),
          const SizedBox(height: 12),
          TextField(
            controller: _password,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'New password'),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: TextStyle(color: AppPalette.of(context).danger)),
          ],
        ],
      ),
      bottom: CapsButton(
        label: 'RESET PASSWORD',
        onPressed: () async {
          final error = await context.read<AppController>().resetPassword(_email.text, _password.text);
          if (!context.mounted) return;
          if (error != null) {
            setState(() => _error = error);
          } else {
            context.pop();
          }
        },
      ),
    );
  }
}

class RedeemSubscriptionPage extends StatefulWidget {
  const RedeemSubscriptionPage({super.key, this.next});

  final String? next;

  @override
  State<RedeemSubscriptionPage> createState() => _RedeemSubscriptionPageState();
}

class _RedeemSubscriptionPageState extends State<RedeemSubscriptionPage> {
  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return CleanerPage(
      title: 'Redeem',
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const IconBlock(Icons.card_giftcard_rounded, size: 64),
          const SizedBox(height: 16),
          Text('Redeem a code',
              style: TextStyle(color: palette.text, fontSize: 26, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text(
            'Activation codes are App Store offer codes. Tap Redeem, enter your code in the App Store sheet, '
            'and your subscription is restored here automatically.',
            style: TextStyle(color: palette.muted, height: 1.4),
          ),
        ],
      ),
      bottom: CapsButton(
        label: 'REDEEM',
        onPressed: () async {
          await BillingService.instance.presentRedeemSheet();
          if (!context.mounted) return;
          final next = widget.next ?? '/account';
          context.push('/redeem_activation?next=${Uri.encodeComponent(next)}');
        },
      ),
    );
  }
}

class RedeemActivationPage extends StatefulWidget {
  const RedeemActivationPage({super.key, this.next});

  final String? next;

  @override
  State<RedeemActivationPage> createState() => _RedeemActivationPageState();
}

class _RedeemActivationPageState extends State<RedeemActivationPage> {
  double _value = 0;

  @override
  void initState() {
    super.initState();
    _run();
  }

  /// Restores App Store purchases (an entitlement sets Premium via BillingService.onEntitled).
  Future<void> _run() async {
    final restore = BillingService.instance.restore();
    for (var step = 1; step <= 8; step++) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      if (!mounted) return;
      setState(() => _value = step / 8);
    }
    await restore;
  }

  @override
  Widget build(BuildContext context) {
    final done = _value >= 1;
    return CleanerPage(
      title: 'Activation',
      showBack: false,
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              !done
                  ? 'Activating code'
                  : (context.app.premium ? 'Subscription active' : 'No active subscription found'),
              style: TextStyle(color: AppPalette.of(context).text, fontSize: 28, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 16),
            LinearProgressIndicator(value: _value),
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
                } else {
                  context.go('/home');
                }
              }
            : null,
      ),
    );
  }
}

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    return CleanerPage(
      title: 'About',
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          FutureBuilder<PackageInfo>(
            future: PackageInfo.fromPlatform(),
            builder: (context, snapshot) {
              final info = snapshot.data;
              final version = info == null ? '1.0.0' : '${info.version} (${info.buildNumber})';
              return ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Version'),
                subtitle: Text(version),
              );
            },
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Licenses'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/licenses'),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Restore purchases'),
            trailing: const Icon(Icons.refresh),
            onTap: () async {
              await BillingService.instance.restore();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Purchases restored from the App Store.')),
                );
              }
            },
          ),
          if (kDebugMode)
            SwitchRow(
              title: 'Simulate Premium (debug only)',
              subtitle: 'Not shown in release builds.',
              value: app.premium,
              onChanged: (value) => context.read<AppController>().setPremium(value),
            ),
        ],
      ),
    );
  }
}

class LicensesPage extends StatelessWidget {
  const LicensesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return CleanerPage(
      title: 'Licenses',
      body: FutureBuilder<List<LicenseEntry>>(
        future: _load(),
        builder: (context, snapshot) {
          final entries = snapshot.data ?? const <LicenseEntry>[];
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          return ListView.builder(
            itemCount: entries.length,
            itemBuilder: (context, index) {
              final entry = entries[index];
              return ExpansionTile(
                title: Text(entry.packages.join(', ')),
                children: [
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(entry.paragraphs.map((p) => p.text).join('\n\n')),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  Future<List<LicenseEntry>> _load() async {
    final entries = <LicenseEntry>[];
    await for (final entry in LicenseRegistry.licenses) {
      entries.add(entry);
      if (entries.length > 80) break;
    }
    return entries;
  }
}
