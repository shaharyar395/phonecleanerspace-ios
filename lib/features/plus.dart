import 'dart:async';
import 'dart:io';

import 'package:battery_plus/battery_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';

import '../core/ads.dart';
import '../core/controller.dart';
import '../core/format.dart';
import '../core/security.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import 'premium.dart';

// =====================================================================================
// Premium Plus screens: App Lock, Photo Vault, Scam Protection (+ Battery details).
// Same features as Android PlusScreens.kt, adapted to what iOS allows.
// =====================================================================================

/// Shown when a Premium Plus feature is opened without Plus.
class PlusLockedPage extends StatelessWidget {
  const PlusLockedPage({super.key, required this.title, required this.body, required this.icon});

  final String title;
  final String body;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return CleanerPage(
      title: title,
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          AppCard(
            radius: 28,
            padding: const EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [IconBlock(icon, size: 64), const Spacer(), const ProPill(label: 'PLUS')]),
                const SizedBox(height: 18),
                Text(title, style: TextStyle(color: palette.text, fontSize: 26, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                Text(body, style: TextStyle(color: palette.muted, height: 1.45, fontSize: 15)),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const PlatformNote('Included in Premium Plus, together with App Lock, Photo Vault and Scam Protection.'),
        ],
      ),
      bottom: CapsButton(
        label: 'Get Premium Plus',
        onPressed: () => showPremiumOffer(context, plan: 'plus_yearly'),
      ),
    );
  }
}

// ------------------------------------------------------------------------------ PIN pad

class PinPad extends StatefulWidget {
  const PinPad({super.key, required this.title, required this.onComplete, this.subtitle, this.error});

  final String title;
  final String? subtitle;
  final String? error;

  /// Return false to shake/clear (wrong PIN).
  final FutureOr<bool> Function(String pin) onComplete;

  @override
  State<PinPad> createState() => _PinPadState();
}

class _PinPadState extends State<PinPad> {
  String _pin = '';

  Future<void> _tap(String d) async {
    if (_pin.length >= 4) return;
    setState(() => _pin += d);
    if (_pin.length == 4) {
      final ok = await widget.onComplete(_pin);
      if (!mounted) return;
      if (!ok) {
        HapticFeedback.heavyImpact();
      }
      setState(() => _pin = '');
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    Widget key(String label, {VoidCallback? onTap, IconData? icon}) {
      return Padding(
        padding: const EdgeInsets.all(8),
        child: Material(
          color: palette.card,
          borderRadius: BorderRadius.circular(22),
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: onTap ?? () => _tap(label),
            child: SizedBox(
              width: 78,
              height: 64,
              child: Center(
                child: icon != null
                    ? Icon(icon, color: palette.text)
                    : Text(label, style: TextStyle(color: palette.text, fontSize: 26, fontWeight: FontWeight.w800)),
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(widget.title, textAlign: TextAlign.center,
            style: TextStyle(color: palette.text, fontSize: 22, fontWeight: FontWeight.w800)),
        if (widget.subtitle != null) ...[
          const SizedBox(height: 6),
          Text(widget.subtitle!, textAlign: TextAlign.center, style: TextStyle(color: palette.muted)),
        ],
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < 4; i++)
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 9),
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: i < _pin.length ? palette.cta : palette.iconBlock,
                ),
              ),
          ],
        ),
        SizedBox(
          height: 30,
          child: widget.error == null
              ? null
              : Center(child: Text(widget.error!, style: TextStyle(color: palette.danger, fontWeight: FontWeight.w700))),
        ),
        for (final row in const [
          ['1', '2', '3'],
          ['4', '5', '6'],
          ['7', '8', '9'],
        ])
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [for (final d in row) key(d)]),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const SizedBox(width: 94),
            key('0'),
            key('', icon: Icons.backspace_outlined, onTap: () {
              if (_pin.isNotEmpty) setState(() => _pin = _pin.substring(0, _pin.length - 1));
            }),
          ],
        ),
      ],
    );
  }
}

/// Create a PIN (twice) + a recovery question. Returns true when saved.
Future<bool> setupSecurityPin(BuildContext context) async {
  final ok = await Navigator.of(context).push<bool>(
    MaterialPageRoute(builder: (_) => const _PinSetupPage(), fullscreenDialog: true),
  );
  return ok == true;
}

class _PinSetupPage extends StatefulWidget {
  const _PinSetupPage();

  @override
  State<_PinSetupPage> createState() => _PinSetupPageState();
}

class _PinSetupPageState extends State<_PinSetupPage> {
  String? _first;
  String? _error;
  bool _questions = false;
  final _answer = TextEditingController();
  String _question = 'What was the name of your first school?';

  static const _questionsList = [
    'What was the name of your first school?',
    'What is your favourite food?',
    'In which city were you born?',
    'What was your first pet\'s name?',
  ];

  @override
  void dispose() {
    _answer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    if (_questions) {
      return CleanerPage(
        title: 'Recovery question',
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text('If you forget your PIN, this answer lets you set a new one.',
                style: TextStyle(color: palette.muted, height: 1.4)),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              value: _question,
              isExpanded: true,
              items: [for (final q in _questionsList) DropdownMenuItem(value: q, child: Text(q))],
              onChanged: (v) => setState(() => _question = v ?? _question),
            ),
            const SizedBox(height: 12),
            TextField(controller: _answer, decoration: const InputDecoration(labelText: 'Answer')),
          ],
        ),
        bottom: CapsButton(
          label: 'Save',
          onPressed: () async {
            if (_answer.text.trim().isEmpty) return;
            await SecurityStore.setPin(_first!);
            await SecurityStore.setRecovery(_question, _answer.text);
            if (context.mounted) Navigator.pop(context, true);
          },
        ),
      );
    }
    return CleanerPage(
      title: 'Security PIN',
      body: Center(
        child: SingleChildScrollView(
          child: PinPad(
            title: _first == null ? 'Create a 4-digit PIN' : 'Enter the PIN again',
            subtitle: 'Used for App Lock and Photo Vault',
            error: _error,
            onComplete: (pin) {
              if (_first == null) {
                setState(() {
                  _first = pin;
                  _error = null;
                });
                return true;
              }
              if (pin != _first) {
                setState(() {
                  _first = null;
                  _error = 'PINs did not match. Start again.';
                });
                return false;
              }
              setState(() => _questions = true);
              return true;
            },
          ),
        ),
      ),
    );
  }
}

/// Asks for the PIN (or Face ID / Touch ID). Returns true when unlocked.
Future<bool> verifySecurityPin(BuildContext context, {String title = 'Enter your PIN'}) async {
  if (SecurityStore.biometrics && await SecurityStore.biometricsAvailable) {
    if (await SecurityStore.authenticateBiometric('Unlock Phone Cleaner+')) return true;
  }
  if (!context.mounted) return false;
  final ok = await Navigator.of(context).push<bool>(
    MaterialPageRoute(builder: (_) => _PinVerifyPage(title: title), fullscreenDialog: true),
  );
  return ok == true;
}

class _PinVerifyPage extends StatefulWidget {
  const _PinVerifyPage({required this.title});

  final String title;

  @override
  State<_PinVerifyPage> createState() => _PinVerifyPageState();
}

class _PinVerifyPageState extends State<_PinVerifyPage> {
  String? _error;

  @override
  Widget build(BuildContext context) {
    return CleanerPage(
      title: 'Locked',
      body: Center(
        child: SingleChildScrollView(
          child: Column(
            children: [
              PinPad(
                title: widget.title,
                error: _error,
                onComplete: (pin) {
                  if (SecurityStore.checkPin(pin)) {
                    Navigator.pop(context, true);
                    return true;
                  }
                  setState(() => _error = 'Wrong PIN');
                  return false;
                },
              ),
              TextButton(onPressed: () => _forgot(context), child: const Text('FORGOT PIN?')),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> _forgot(BuildContext context) async {
  final answer = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Forgot PIN'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(SecurityStore.question.isEmpty ? 'No recovery question was set.' : SecurityStore.question),
          const SizedBox(height: 12),
          TextField(controller: answer, decoration: const InputDecoration(labelText: 'Answer')),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('CANCEL')),
        TextButton(onPressed: () => Navigator.pop(ctx, SecurityStore.checkAnswer(answer.text)), child: const Text('CHECK')),
      ],
    ),
  );
  answer.dispose();
  if (!context.mounted) return;
  if (ok == true) {
    final saved = await setupSecurityPin(context);
    if (saved && context.mounted) Navigator.pop(context, true);
  } else if (ok == false) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('That answer is not correct.')));
  }
}

// ------------------------------------------------------------------------------ App Lock

class AppLockPage extends StatefulWidget {
  const AppLockPage({super.key});

  @override
  State<AppLockPage> createState() => _AppLockPageState();
}

class _AppLockPageState extends State<AppLockPage> {
  bool _bioAvailable = false;

  @override
  void initState() {
    super.initState();
    SecurityStore.init().then((_) async {
      final bio = await SecurityStore.biometricsAvailable;
      if (mounted) setState(() => _bioAvailable = bio);
    });
  }

  String _timing(int ms) => switch (ms) {
        0 => 'Immediately',
        60000 => 'After 1 minute',
        300000 => 'After 5 minutes',
        _ => 'After ${ms ~/ 60000} minutes',
      };

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    if (!app.premiumPlus) {
      return const PlusLockedPage(
        title: 'App Lock',
        icon: Icons.lock_outline_rounded,
        body: 'Protect Phone Cleaner+ and your Photo Vault with a PIN, Face ID or Touch ID.',
      );
    }
    final palette = AppPalette.of(context);
    return CleanerPage(
      title: 'App Lock',
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          AppCard(
            radius: 28,
            child: Row(
              children: [
                const IconBlock(Icons.lock_outline_rounded, size: 56),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('App Lock', style: TextStyle(color: palette.text, fontSize: 20, fontWeight: FontWeight.w800)),
                      Text(SecurityStore.appLockEnabled ? 'On' : 'Off',
                          style: TextStyle(color: palette.accentSoft, fontWeight: FontWeight.w800)),
                    ],
                  ),
                ),
                Switch(
                  value: SecurityStore.appLockEnabled,
                  onChanged: (on) async {
                    if (on && !SecurityStore.hasPin) {
                      final saved = await setupSecurityPin(context);
                      if (!saved) return;
                    }
                    await SecurityStore.setAppLock(on);
                    setState(() {});
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const PlatformNote(
            'iOS does not allow an app to lock other apps. App Lock locks Phone Cleaner+ and your Photo Vault. '
            'To lock other apps, use Screen Time ▸ App Limits or the "Require Face ID" option on the app icon (iOS 18+).',
          ),
          const SectionLabel('Unlock'),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            child: Column(
              children: [
                SwitchRow(
                  title: 'Face ID / Touch ID',
                  subtitle: _bioAvailable ? 'Unlock without typing the PIN' : 'Not set up on this device',
                  value: SecurityStore.biometrics && _bioAvailable,
                  onChanged: _bioAvailable
                      ? (v) async {
                          await SecurityStore.setBiometrics(v);
                          setState(() {});
                        }
                      : null,
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Lock again', style: TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(_timing(SecurityStore.relockMs)),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    final ms = await showModalBottomSheet<int>(
                      context: context,
                      builder: (ctx) => SafeArea(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final v in const [0, 60000, 300000])
                              ListTile(
                                title: Text(_timing(v)),
                                trailing: SecurityStore.relockMs == v ? Icon(Icons.check, color: palette.cta) : null,
                                onTap: () => Navigator.pop(ctx, v),
                              ),
                          ],
                        ),
                      ),
                    );
                    if (ms != null) {
                      await SecurityStore.setRelockMs(ms);
                      setState(() {});
                    }
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(SecurityStore.hasPin ? 'Change PIN' : 'Create PIN',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    if (SecurityStore.hasPin && !await verifySecurityPin(context, title: 'Enter your current PIN')) return;
                    if (!context.mounted) return;
                    await setupSecurityPin(context);
                    setState(() {});
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Wraps the whole app: shows the lock screen on start and after the relock delay.
class AppLockGate extends StatefulWidget {
  const AppLockGate({super.key, required this.child, required this.plus});

  final Widget child;
  final bool plus;

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> with WidgetsBindingObserver {
  bool _locked = false;
  bool _ready = false;
  DateTime? _pausedAt;
  String? _error;

  bool get _active => widget.plus && SecurityStore.appLockEnabled && SecurityStore.hasPin;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SecurityStore.init().then((_) {
      if (!mounted) return;
      setState(() {
        _ready = true;
        _locked = _active;
      });
      if (_locked) _tryBiometric();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _pausedAt = DateTime.now();
    } else if (state == AppLifecycleState.resumed && _active && !_locked) {
      final at = _pausedAt;
      if (at != null && DateTime.now().difference(at).inMilliseconds >= SecurityStore.relockMs) {
        setState(() => _locked = true);
        _tryBiometric();
      }
    }
  }

  Future<void> _tryBiometric() async {
    if (!SecurityStore.biometrics || !await SecurityStore.biometricsAvailable) return;
    if (await SecurityStore.authenticateBiometric('Unlock Phone Cleaner+') && mounted) {
      setState(() => _locked = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready || !_locked) return widget.child;
    final palette = AppPalette.of(context);
    return Stack(
      children: [
        widget.child,
        Positioned.fill(
          child: Material(
            color: palette.bg,
            child: SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      const IconBlock(Icons.lock_outline_rounded, size: 64),
                      const SizedBox(height: 16),
                      PinPad(
                        title: 'Phone Cleaner+ is locked',
                        subtitle: 'Enter your PIN',
                        error: _error,
                        onComplete: (pin) {
                          if (SecurityStore.checkPin(pin)) {
                            setState(() {
                              _locked = false;
                              _error = null;
                            });
                            return true;
                          }
                          setState(() => _error = 'Wrong PIN');
                          return false;
                        },
                      ),
                      if (SecurityStore.biometrics)
                        TextButton.icon(
                          onPressed: _tryBiometric,
                          icon: const Icon(Icons.face_retouching_natural),
                          label: const Text('USE FACE ID / TOUCH ID'),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ------------------------------------------------------------------------------ Photo Vault

class PhotoVaultPage extends StatefulWidget {
  const PhotoVaultPage({super.key});

  @override
  State<PhotoVaultPage> createState() => _PhotoVaultPageState();
}

class _PhotoVaultPageState extends State<PhotoVaultPage> {
  bool _unlocked = false;
  bool _busy = false;
  List<File> _files = const [];

  @override
  void initState() {
    super.initState();
    SecurityStore.init().then((_) => _open());
  }

  Future<void> _open() async {
    final files = await SecurityStore.vaultFiles();
    if (!mounted) return;
    final plus = context.read<AppController>().premiumPlus;
    // Nothing stored and no Plus → just show the locked page (build handles it).
    if (!SecurityStore.hasPin || (!plus && files.isEmpty)) {
      setState(() => _files = files);
      return;
    }
    final ok = await verifySecurityPin(context, title: 'Enter your PIN to open the vault');
    if (!mounted) return;
    if (!ok) {
      Navigator.of(context).maybePop();
      return;
    }
    setState(() {
      _files = files;
      _unlocked = true;
    });
  }

  Future<void> _reload() async {
    final files = await SecurityStore.vaultFiles();
    if (mounted) setState(() => _files = files);
  }

  Future<void> _add() async {
    if (!SecurityStore.hasPin) {
      final saved = await setupSecurityPin(context);
      if (!saved || !mounted) return;
      setState(() => _unlocked = true);
    }
    setState(() => _busy = true);
    try {
      final picked = await ImagePicker().pickMultipleMedia();
      for (final x in picked) {
        await SecurityStore.addToVault(File(x.path));
      }
      if (picked.isNotEmpty && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('${picked.length} item(s) added. iOS does not let apps delete from Photos silently — '
              'delete the originals in Photos if you want them hidden.'),
        ));
      }
    } catch (_) {}
    await _reload();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final palette = AppPalette.of(context);
    // Viewing / restoring / deleting works without Plus (like Android). Adding needs Plus.
    if (!app.premiumPlus && _files.isEmpty) {
      return const PlusLockedPage(
        title: 'Photo Vault',
        icon: Icons.photo_library_outlined,
        body: 'Keep private photos and videos behind your PIN, Face ID or Touch ID, inside the app.',
      );
    }
    if (SecurityStore.hasPin && !_unlocked) {
      return const CleanerPage(title: 'Photo Vault', body: Center(child: CircularProgressIndicator()));
    }
    return CleanerPage(
      title: 'Photo Vault',
      body: _files.isEmpty
          ? EmptyPanel(
              title: 'Your vault is empty',
              body: 'Add photos and videos. They are stored inside the app and need your PIN to open.',
            )
          : GridView.builder(
              padding: const EdgeInsets.all(16),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3, mainAxisSpacing: 8, crossAxisSpacing: 8),
              itemCount: _files.length,
              itemBuilder: (context, i) {
                final f = _files[i];
                final video = RegExp(r'\.(mov|mp4|m4v)$', caseSensitive: false).hasMatch(f.path);
                return InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => _openItem(f, video),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: video
                        ? Container(
                            color: palette.iconBlock,
                            child: Icon(Icons.play_circle_fill, color: palette.accentSoft, size: 40),
                          )
                        : Image.file(f, fit: BoxFit.cover, cacheWidth: 300),
                  ),
                );
              },
            ),
      bottom: app.premiumPlus
          ? CapsButton(label: 'Add photos & videos', busy: _busy, onPressed: _add)
          : const PlatformNote('Adding new items needs Premium Plus. You can still view, restore and delete.'),
    );
  }

  Future<void> _openItem(File f, bool video) async {
    final palette = AppPalette.of(context);
    final action = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!video)
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.55),
                  child: ClipRRect(borderRadius: BorderRadius.circular(20), child: Image.file(f)),
                ),
              const SizedBox(height: 10),
              Text(formatBytes(f.lengthSync()), style: TextStyle(color: palette.muted)),
              const SizedBox(height: 10),
              CapsButton(label: 'Restore to Photos', onPressed: () => Navigator.pop(ctx, 'restore')),
              const SizedBox(height: 8),
              CapsButton(label: 'Delete from vault', filled: false, onPressed: () => Navigator.pop(ctx, 'delete')),
            ],
          ),
        ),
      ),
    );
    if (!mounted) return;
    if (action == 'restore') {
      // Share sheet → "Save Image / Save Video" puts it back in Photos.
      AdService.instance.suppressNextAppOpen();
      await SharePlus.instance.share(ShareParams(files: [XFile(f.path)]));
    } else if (action == 'delete') {
      final sure = await confirmSheet(context,
          title: 'Delete from vault?', body: 'This item will be removed for good.', confirm: 'DELETE');
      if (sure) {
        await f.delete();
        await _reload();
      }
    }
  }
}

// ------------------------------------------------------------------------------ Scam Protection

class ScamProtectionPage extends StatefulWidget {
  const ScamProtectionPage({super.key});

  @override
  State<ScamProtectionPage> createState() => _ScamProtectionPageState();
}

class _ScamProtectionPageState extends State<ScamProtectionPage> {
  final _link = TextEditingController();
  ScamResult? _result;

  @override
  void initState() {
    super.initState();
    SecurityStore.init().then((_) => mounted ? setState(() {}) : null);
  }

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  Future<void> _check([String? text]) async {
    final raw = (text ?? _link.text).trim();
    if (raw.isEmpty) return;
    final urls = ScamDetector.extractUrls(raw);
    final target = urls.isNotEmpty ? urls.first : raw;
    if (!ScamDetector.looksLikeLink(target)) {
      setState(() => _result = null);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('That does not look like a link.')));
      return;
    }
    final r = ScamDetector.check(target);
    await SecurityStore.addScamHistory(r);
    if (mounted) setState(() => _result = r);
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text ?? '';
    if (text.isEmpty) return;
    _link.text = text;
    await _check(text);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    // Link check: any paid plan (like Android). Real-time warnings don't exist on iOS.
    if (!app.premium) {
      return const PlusLockedPage(
        title: 'Scam Protection',
        icon: Icons.gpp_maybe_outlined,
        body: 'Check any link before you open it. Phone Cleaner+ looks for fake brand sites, risky domains, '
            'hidden redirects and app-file downloads — all on your device.',
      );
    }
    final palette = AppPalette.of(context);
    final history = SecurityStore.scamHistory;
    return CleanerPage(
      title: 'Scam Protection',
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          AppCard(
            radius: 28,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const IconBlock(Icons.gpp_maybe_outlined, size: 56),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text('Check a link',
                          style: TextStyle(color: palette.text, fontSize: 20, fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _link,
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                  decoration: InputDecoration(
                    hintText: 'Paste a link or a message',
                    filled: true,
                    fillColor: palette.iconBlock,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                  ),
                  onSubmitted: (_) => _check(),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(child: CapsButton(label: 'Paste', filled: false, onPressed: _paste)),
                    const SizedBox(width: 10),
                    Expanded(child: CapsButton(label: 'Check', onPressed: () => _check())),
                  ],
                ),
              ],
            ),
          ),
          if (_result != null) ...[
            const SizedBox(height: 12),
            _ResultCard(result: _result!),
          ],
          const SizedBox(height: 12),
          const PlatformNote(
            'iOS does not let apps read your messages or notifications, so links cannot be checked automatically. '
            'Copy a link and tap Paste. Nothing is sent anywhere — the check runs on your iPhone.',
          ),
          if (history.isNotEmpty) ...[
            Row(
              children: [
                const Expanded(child: SectionLabel('Recent checks')),
                TextButton(
                  onPressed: () async {
                    await SecurityStore.clearScamHistory();
                    setState(() {});
                  },
                  child: const Text('CLEAR'),
                ),
              ],
            ),
            for (final h in history.take(10))
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  h['level'] == 'safe' ? Icons.check_circle : Icons.warning_rounded,
                  color: h['level'] == 'safe' ? palette.accentSoft : palette.danger,
                ),
                title: Text('${h['url']}', maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text('${h['level']}'.toUpperCase(),
                    style: TextStyle(color: palette.muted, fontWeight: FontWeight.w700, fontSize: 12)),
                onTap: () {
                  _link.text = '${h['url']}';
                  _check();
                },
              ),
          ],
        ],
      ),
    );
  }
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({required this.result});

  final ScamResult result;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final (title, color, icon) = switch (result.level) {
      ScamLevel.safe => ('Looks safe', palette.accentSoft, Icons.verified_user_outlined),
      ScamLevel.suspicious => ('Suspicious', palette.danger, Icons.warning_amber_rounded),
      ScamLevel.dangerous => ('Dangerous — do not open', palette.danger, Icons.dangerous_outlined),
    };
    return AppCard(
      radius: 24,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconBlock(icon, size: 50, color: color),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: TextStyle(color: color, fontSize: 19, fontWeight: FontWeight.w800)),
                    Text(result.host, style: TextStyle(color: palette.muted)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (final r in result.reasons)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Container(width: 7, height: 7, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Text(r, style: TextStyle(color: palette.text, height: 1.35))),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------------------ Battery details

class BatteryDetailsPage extends StatefulWidget {
  const BatteryDetailsPage({super.key});

  @override
  State<BatteryDetailsPage> createState() => _BatteryDetailsPageState();
}

class _BatteryDetailsPageState extends State<BatteryDetailsPage> {
  final _battery = Battery();
  int? _level;
  BatteryState _state = BatteryState.unknown;
  bool _lowPower = false;
  StreamSubscription<BatteryState>? _sub;

  @override
  void initState() {
    super.initState();
    _load();
    _sub = _battery.onBatteryStateChanged.listen((s) {
      if (mounted) {
        setState(() => _state = s);
        _load();
      }
    });
  }

  Future<void> _load() async {
    try {
      final level = await _battery.batteryLevel;
      final low = await _battery.isInBatterySaveMode;
      if (mounted) {
        setState(() {
          _level = level;
          _lowPower = low;
        });
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final state = switch (_state) {
      BatteryState.charging => 'Charging',
      BatteryState.full => 'Full',
      BatteryState.discharging => 'On battery',
      BatteryState.connectedNotCharging => 'Plugged in, not charging',
      _ => 'Unknown',
    };
    return CleanerPage(
      title: 'Battery',
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            AppCard(
              radius: 28,
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  RingProgress(
                    value: (_level ?? 0) / 100,
                    size: 136,
                    label: _level == null ? '--' : '$_level%',
                    caption: 'battery',
                  ),
                  const SizedBox(width: 18),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Status', style: TextStyle(color: palette.muted, fontWeight: FontWeight.w700)),
                        Text(state, style: TextStyle(color: palette.text, fontSize: 20, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 12),
                        Text('Low Power Mode', style: TextStyle(color: palette.muted, fontWeight: FontWeight.w700)),
                        Text(_lowPower ? 'On' : 'Off',
                            style: TextStyle(color: palette.accentSoft, fontSize: 20, fontWeight: FontWeight.w800)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SectionLabel('Save battery'),
            for (final (icon, title, body) in const [
              (Icons.battery_saver_outlined, 'Turn on Low Power Mode', 'Settings ▸ Battery ▸ Low Power Mode.'),
              (Icons.brightness_6_outlined, 'Lower screen brightness', 'Or turn on Auto-Brightness in Accessibility ▸ Display.'),
              (Icons.sync_disabled_outlined, 'Limit Background App Refresh', 'Settings ▸ General ▸ Background App Refresh.'),
              (Icons.location_off_outlined, 'Review Location Services', 'Set rarely used apps to "Never" or "While Using".'),
              (Icons.battery_charging_full_outlined, 'Optimised Battery Charging', 'Settings ▸ Battery ▸ Battery Health & Charging.'),
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: AppCard(
                  child: Row(
                    children: [
                      IconBlock(icon),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(title, style: TextStyle(color: palette.text, fontWeight: FontWeight.w800, fontSize: 16)),
                            const SizedBox(height: 2),
                            Text(body, style: TextStyle(color: palette.muted, height: 1.3)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            const PlatformNote(
              'iOS does not share per-app battery use or battery health with apps. See Settings ▸ Battery for those.',
            ),
          ],
        ),
      ),
    );
  }
}
