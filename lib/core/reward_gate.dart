import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'ad_policy.dart';
import 'ads.dart';
import 'controller.dart';
import 'theme.dart';
import 'widgets.dart';

/// Opt-in rewarded unlock (same rules as Android `RewardGate.kt`):
///  1. Opt-in dialog: "Watch a short video to …" + Get Premium + Cancel. Never forced.
///  2. Reward only when earned. Closing the ad early gives nothing.
///  3. No fill: retry once, then ONE courtesy pass per day.
///  4. Daily cap per feature.
///
/// Returns true when the feature is unlocked (Premium, an active pass, or a new pass).
Future<bool> requestFeaturePass(BuildContext context, PassFeature feature, {bool force = false}) async {
  final premium = context.read<AppController>().premium;
  if (premium || (!force && FeaturePass.valid(feature))) return true;
  final result = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _RewardSheet(feature: feature),
  );
  return result == true;
}

class _RewardSheet extends StatefulWidget {
  const _RewardSheet({required this.feature});

  final PassFeature feature;

  @override
  State<_RewardSheet> createState() => _RewardSheetState();
}

enum _Phase { ask, loading, noFill, courtesy, cap }

class _RewardSheetState extends State<_RewardSheet> {
  late _Phase phase = FeaturePass.canWatch(widget.feature) ? _Phase.ask : _Phase.cap;

  Future<void> _watch() async {
    setState(() => phase = _Phase.loading);
    var earned = await AdService.instance.showRewardedForReward();
    // One retry after a no-fill (null). Closing the ad early (false) is not retried.
    earned ??= await AdService.instance.showRewardedForReward();
    if (!mounted) return;
    if (earned == false) {
      Navigator.pop(context, false);
      return;
    }
    if (earned == true) {
      FeaturePass.grantFromAd(widget.feature);
      Navigator.pop(context, true);
      return;
    }
    setState(() => phase = FeaturePass.courtesyAvailable ? _Phase.courtesy : _Phase.noFill);
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final f = widget.feature;
    final (title, body) = switch (phase) {
      _Phase.ask => ('Unlock ${f.title}', 'Watch a short video to ${f.unlockText}.'),
      _Phase.loading => ('Loading video…', 'This takes a few seconds.'),
      _Phase.noFill => ('No video right now', 'No video is available right now. Try again later or get Premium.'),
      _Phase.courtesy => ('No video right now', 'No video could be loaded, so this one is on us — once per day.'),
      _Phase.cap => ('Daily limit reached', 'You have used all free unlocks of ${f.title} for today. Get Premium for unlimited use.'),
    };
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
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
            const SizedBox(height: 18),
            Row(
              children: [
                IconBlock(phase == _Phase.cap ? Icons.lock_clock_outlined : Icons.play_circle_outline, size: 54),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(title,
                      style: TextStyle(color: palette.text, fontSize: 20, fontWeight: FontWeight.w800)),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(body, style: TextStyle(color: palette.muted, height: 1.4, fontSize: 15)),
            const SizedBox(height: 20),
            if (phase == _Phase.ask)
              CapsButton(label: 'Watch video', onPressed: _watch),
            if (phase == _Phase.loading)
              const Center(child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator())),
            if (phase == _Phase.courtesy)
              CapsButton(
                label: 'Continue',
                onPressed: () {
                  FeaturePass.grantCourtesy(widget.feature);
                  Navigator.pop(context, true);
                },
              ),
            if (phase != _Phase.loading) ...[
              const SizedBox(height: 10),
              CapsButton(
                label: 'Get Premium',
                filled: false,
                onPressed: () {
                  final router = GoRouter.of(context);
                  Navigator.pop(context);
                  router.push('/premium');
                },
              ),
              Center(
                child: TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('CANCEL'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
