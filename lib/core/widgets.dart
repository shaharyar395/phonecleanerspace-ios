import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'ads.dart';
import 'analytics.dart';
import 'format.dart';
import 'theme.dart';

class CleanerPage extends StatelessWidget {
  const CleanerPage({
    super.key,
    required this.title,
    required this.body,
    this.bottom,
    this.actions,
    this.showBack = true,
  });

  final String title;
  final Widget body;
  final Widget? bottom;
  final List<Widget>? actions;
  final bool showBack;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Scaffold(
      backgroundColor: palette.bg,
      appBar: AppBar(
        toolbarHeight: 64,
        automaticallyImplyLeading: false,
        leadingWidth: showBack && Navigator.of(context).canPop() ? 70 : 16,
        leading: showBack && Navigator.of(context).canPop()
            ? Padding(
                padding: const EdgeInsets.only(left: 12),
                child: Center(
                  child: Material(
                    color: palette.card,
                    borderRadius: BorderRadius.circular(15),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(15),
                      onTap: () {
                        AppAnalytics.instance
                          ..markExit('back_pressed')
                          ..entryMethod = 'back_button'
                          ..tap(label: 'back', contentType: 'button');
                        Navigator.of(context).maybePop();
                      },
                      child: SizedBox(
                        width: 46,
                        height: 46,
                        child: Icon(Icons.arrow_back_ios_new_rounded,
                            size: 20, color: palette.text),
                      ),
                    ),
                  ),
                ),
              )
            : const SizedBox.shrink(),
        title: Text(title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                fontWeight: FontWeight.w800, fontSize: 20, color: palette.text)),
        actions: actions,
      ),
      body: body,
      bottomNavigationBar: _pageBottom(context, bottom),
    );
  }

  Widget? _pageBottom(BuildContext context, Widget? bottom) {
    final path = GoRouterState.of(context).uri.path;
    const pages = {'/cleaning_results', '/media_overview', '/tips', '/system_info', '/about'};
    final show = pages.contains(path) || path == '/settings' || path.startsWith('/settings/');
    if (!show && bottom == null) return null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (show) const BottomBanner(),
        if (bottom != null)
          SafeArea(
            minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: bottom,
          ),
      ],
    );
  }
}

class CapsButton extends StatelessWidget {
  const CapsButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.filled = true,
    this.premium = false,
    this.busy = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool filled;
  final bool premium;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    // One accent: premium buttons use the same blue as every other primary button.
    final background = palette.cta;
    final foreground = palette.ctaText;
    void fire() {
      AppAnalytics.instance.tap(label: label, contentType: 'button');
      onPressed?.call();
    }
    final text = Text(
      label.toUpperCase(),
      style: const TextStyle(
          fontWeight: FontWeight.w800, letterSpacing: 0.4, fontSize: 15),
    );
    if (!filled) {
      return SizedBox(
        width: double.infinity,
        height: 58,
        child: OutlinedButton(
          onPressed: busy ? null : fire,
          style: OutlinedButton.styleFrom(
            foregroundColor: palette.text,
            backgroundColor: palette.iconBlock,
            side: BorderSide.none,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          ),
          child: busy
              ? SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: palette.cta),
                )
              : text,
        ),
      );
    }
    return SizedBox(
      width: double.infinity,
      height: 58,
      child: FilledButton(
        onPressed: busy ? null : fire,
        style: FilledButton.styleFrom(
          backgroundColor: background,
          foregroundColor: foreground,
          disabledBackgroundColor: background.withValues(alpha: 0.5),
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        ),
        child: busy
            ? SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2, color: foreground),
              )
            : text,
      ),
    );
  }
}

class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(18),
    this.radius = 24,
    this.color,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  final double radius;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final shape = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: shape, boxShadow: palette.cardShadow),
      child: Material(
        color: color ?? palette.card,
        borderRadius: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// Rounded-square icon holder used across lists and tiles.
class IconBlock extends StatelessWidget {
  const IconBlock(this.icon, {super.key, this.size = 46, this.color, this.background});

  final IconData icon;
  final double size;
  final Color? color;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: background ?? palette.iconBlock,
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      child: Icon(icon, size: size * 0.5, color: color ?? palette.accentSoft),
    );
  }
}

/// Small "PRO" pill shown on locked features.
class ProPill extends StatelessWidget {
  const ProPill({super.key, this.label = 'PRO'});

  final String label;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: palette.cta, borderRadius: BorderRadius.circular(12)),
      child: Text(label,
          style: TextStyle(
              color: palette.ctaText, fontWeight: FontWeight.w800, fontSize: 11, letterSpacing: 0.5)),
    );
  }
}

/// Thick progress ring (Home hero).
class RingProgress extends StatelessWidget {
  const RingProgress({
    super.key,
    required this.value,
    this.size = 148,
    this.stroke = 20,
    this.label,
    this.caption,
  });

  final double value;
  final double size;
  final double stroke;
  final String? label;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _RingPainter(
          value: value.clamp(0.0, 1.0),
          stroke: stroke,
          track: palette.iconBlock,
          color: palette.accentSoft,
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (label != null)
                Text(label!,
                    style: TextStyle(
                        color: palette.text, fontSize: size * 0.2, fontWeight: FontWeight.w800)),
              if (caption != null)
                Text(caption!,
                    style: TextStyle(color: palette.muted, fontSize: 12, fontWeight: FontWeight.w700)),
            ],
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.value, required this.stroke, required this.track, required this.color});

  final double value;
  final double stroke;
  final Color track;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = track;
    canvas.drawArc(rect, 0, 6.28318, false, paint);
    if (value <= 0) return;
    paint.color = color;
    canvas.drawArc(rect, -1.5708, value * 6.28318, false, paint);
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) =>
      old.value != value || old.color != color || old.track != track;
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          color: AppPalette.of(context).accentSoft,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.8,
          fontSize: 12,
        ),
      ),
    );
  }
}

class SegmentedBar extends StatelessWidget {
  const SegmentedBar({
    super.key,
    required this.parts,
  });

  final List<({int value, Color color})> parts;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final total = parts.fold<int>(0, (sum, part) => sum + part.value);
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        height: 14,
        child: total == 0
            ? ColoredBox(color: palette.line)
            : Row(
                children: [
                  for (final part in parts)
                    if (part.value > 0)
                      Expanded(
                        flex: part.value,
                        child: ColoredBox(color: part.color),
                      ),
                ],
              ),
      ),
    );
  }
}

class DonutChart extends StatelessWidget {
  const DonutChart({super.key, required this.parts, this.center});

  final List<({int value, Color color})> parts;
  final String? center;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return SizedBox(
      width: 180,
      height: 180,
      child: CustomPaint(
        painter: _DonutPainter(parts: parts, track: palette.iconBlock),
        child: Center(
          child: Text(
            center ?? '',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: palette.text,
              fontWeight: FontWeight.w800,
              fontSize: 16,
            ),
          ),
        ),
      ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  _DonutPainter({required this.parts, required this.track});

  final List<({int value, Color color})> parts;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.16;
    final rect = Offset.zero & size;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.butt;
    paint.color = track;
    canvas.drawArc(rect.deflate(stroke / 2), 0, 6.28318, false, paint);
    final total = parts.fold<int>(0, (sum, part) => sum + (part.value < 0 ? 0 : part.value));
    if (total <= 0) return;
    var start = -1.5708;
    for (final part in parts) {
      if (part.value <= 0) continue;
      final sweep = (part.value / total) * 6.28318;
      paint.color = part.color;
      canvas.drawArc(rect.deflate(stroke / 2), start, sweep, false, paint);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter oldDelegate) => true;
}

class EmptyPanel extends StatelessWidget {
  const EmptyPanel({super.key, required this.title, required this.body, this.action});

  final String title;
  final String body;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconBlock(Icons.inbox_outlined, size: 64),
            const SizedBox(height: 12),
            Text(title, style: TextStyle(color: palette.text, fontWeight: FontWeight.w800, fontSize: 18)),
            const SizedBox(height: 8),
            Text(body, textAlign: TextAlign.center, style: TextStyle(color: palette.muted, height: 1.35)),
            if (action != null) ...[const SizedBox(height: 16), action!],
          ],
        ),
      ),
    );
  }
}

class PlatformNote extends StatelessWidget {
  const PlatformNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    if (text.trim().isEmpty) return const SizedBox.shrink();
    final palette = AppPalette.of(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.iconBlock,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Text(text, style: TextStyle(color: palette.text, height: 1.35)),
    );
  }
}

class SwitchRow extends StatelessWidget {
  const SwitchRow({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(title, style: TextStyle(color: palette.text, fontWeight: FontWeight.w700)),
      subtitle: subtitle == null
          ? null
          : Text(subtitle!, style: TextStyle(color: palette.muted, height: 1.3)),
      value: value,
      activeThumbColor: palette.cta,
      onChanged: onChanged == null
          ? null
          : (value) {
              AppAnalytics.instance.tap(label: title, contentType: 'toggle', selection: value ? 'on' : 'off');
              onChanged!(value);
            },
    );
  }
}

class ByteText extends StatelessWidget {
  const ByteText(this.bytes, {super.key, this.style});

  final int bytes;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return Text(formatBytes(bytes), style: style);
  }
}

class GoogleAuthButton extends StatelessWidget {
  const GoogleAuthButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 58,
      child: OutlinedButton.icon(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          backgroundColor: const Color(0xFFFFFFFF),
          foregroundColor: const Color(0xFF1F1F1F),
          side: const BorderSide(color: Color(0xFFDADCE0)),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        ),
        icon: const Icon(Icons.g_mobiledata, size: 28, color: Color(0xFF1F1F1F)),
        label: const Text(
          'SIGN IN WITH GOOGLE',
          style: TextStyle(
            color: Color(0xFF1F1F1F),
            fontWeight: FontWeight.w800,
            letterSpacing: 0.4,
          ),
        ),
      ),
    );
  }
}

class AppleAuthButton extends StatelessWidget {
  const AppleAuthButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final background = dark ? Colors.white : Colors.black;
    final foreground = dark ? Colors.black : Colors.white;
    return SizedBox(
      width: double.infinity,
      height: 58,
      child: FilledButton.icon(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: background,
          foregroundColor: foreground,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        ),
        icon: Icon(Icons.apple, color: foreground),
        label: const Text(
          'SIGN IN WITH APPLE',
          style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 0.4),
        ),
      ),
    );
  }
}

Future<bool> confirmSheet(
  BuildContext context, {
  required String title,
  required String body,
  required String confirm,
}) async {
  final palette = AppPalette.of(context);
  final result = await showModalBottomSheet<bool>(
    context: context,
    backgroundColor: palette.card,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (context) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: TextStyle(color: palette.text, fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Text(body, style: TextStyle(color: palette.muted, height: 1.35)),
            const SizedBox(height: 16),
            CapsButton(label: confirm, onPressed: () => Navigator.pop(context, true)),
            const SizedBox(height: 8),
            CapsButton(
              label: 'NOT NOW',
              filled: false,
              onPressed: () => Navigator.pop(context, false),
            ),
          ],
        ),
      );
    },
  );
  return result ?? false;
}
