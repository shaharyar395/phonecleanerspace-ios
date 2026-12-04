import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/ad_policy.dart';
import '../core/ads.dart';
import '../core/controller.dart';
import '../core/format.dart';
import '../core/models.dart';
import '../core/platform.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import 'premium.dart';

class QuickCleanPage extends StatefulWidget {
  const QuickCleanPage({super.key});

  @override
  State<QuickCleanPage> createState() => _QuickCleanPageState();
}

class _QuickCleanPageState extends State<QuickCleanPage> {
  late Set<String> _selected;
  final Set<String> _items = {};

  @override
  void initState() {
    super.initState();
    final app = context.read<AppController>();
    _selected = Set<String>.from(app.quickClean);
    for (final item in app.scan.items) {
      if (_selected.contains(item.category)) _items.add(item.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final palette = AppPalette.of(context);
    return CleanerPage(
      title: 'Quick Clean',
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Summary card: total junk selected.
          Builder(builder: (context) {
            final selectedBytes = app.scan.items
                .where((item) => _items.contains(item.id))
                .fold<int>(0, (sum, item) => sum + item.bytes);
            return Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: AppCard(
                radius: 28,
                padding: const EdgeInsets.all(20),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Junk found', style: TextStyle(color: palette.muted, fontWeight: FontWeight.w700)),
                          Text(formatBytes(selectedBytes),
                              style: TextStyle(color: palette.text, fontSize: 34, fontWeight: FontWeight.w800)),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(color: palette.iconBlock, borderRadius: BorderRadius.circular(14)),
                      child: Text('${_items.length} items',
                          style: TextStyle(color: palette.accentSoft, fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
              ),
            );
          }),
          if (app.scan.note.isNotEmpty) PlatformNote(app.scan.note),
          for (final category in kQuickCategories) ...[
            _CategoryBlock(
              category: category,
              items: app.scan.items.where((item) => item.category == category.id).toList(),
              checked: _selected.contains(category.id),
              selectedItems: _items,
              onCategory: (value) {
                setState(() {
                  if (value) {
                    _selected.add(category.id);
                    for (final item in app.scan.items.where((item) => item.category == category.id)) {
                      _items.add(item.id);
                    }
                  } else {
                    _selected.remove(category.id);
                    _items.removeWhere(
                      (id) => app.scan.items.any((item) => item.id == id && item.category == category.id),
                    );
                  }
                });
              },
              onItem: (id, value) {
                setState(() {
                  if (value) {
                    _items.add(id);
                    _selected.add(category.id);
                  } else {
                    _items.remove(id);
                  }
                });
              },
            ),
          ],
          Text(
            PlatformBridge.instance.isIos
                ? 'Sizes are from this app sandbox. Other apps’ files are not visible on iOS.'
                : 'Android deletes files the storage APIs allow. Some folders stay locked without All files access.',
            style: TextStyle(color: palette.muted, height: 1.3),
          ),
          const NativeCard(),
        ],
      ),
      bottom: CapsButton(
        label: _items.isEmpty ? 'FINISH CLEANING' : 'CLEAN ${_items.length} SELECTED',
        onPressed: _items.isEmpty
            ? null
            : () {
                final chosen = app.scan.items.where((item) => _items.contains(item.id)).toList();
                context.push('/cleaning', extra: chosen);
              },
      ),
    );
  }
}

class _CategoryBlock extends StatelessWidget {
  const _CategoryBlock({
    required this.category,
    required this.items,
    required this.checked,
    required this.selectedItems,
    required this.onCategory,
    required this.onItem,
  });

  final QuickCategory category;
  final List<JunkItem> items;
  final bool checked;
  final Set<String> selectedItems;
  final ValueChanged<bool> onCategory;
  final void Function(String id, bool value) onItem;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final bytes = items.fold<int>(0, (sum, item) => sum + item.bytes);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        radius: 20,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            leading: Checkbox(
              value: checked && (items.isEmpty || items.every((item) => selectedItems.contains(item.id))),
              tristate: true,
              onChanged: (value) => onCategory(value ?? false),
              activeColor: palette.cta,
            ),
            title: Text(category.label,
                style: TextStyle(color: palette.text, fontWeight: FontWeight.w800, fontSize: 16)),
            subtitle: Text(
              '${formatBytes(bytes)} · ${items.length} items',
              style: TextStyle(color: palette.muted),
            ),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(category.description, style: TextStyle(color: palette.muted)),
              ),
              if (items.isEmpty)
                const ListTile(title: Text('Nothing in this category'))
              else
                for (final item in items.take(40))
                  CheckboxListTile(
                    value: selectedItems.contains(item.id),
                    onChanged: (value) => onItem(item.id, value ?? false),
                    activeColor: palette.cta,
                    title: Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(formatBytes(item.bytes)),
                  ),
              if (items.length > 40)
                ListTile(title: Text('${items.length - 40} more files are included when the category is checked')),
            ],
          ),
        ),
      ),
    );
  }
}

class CleaningPage extends StatefulWidget {
  const CleaningPage({super.key, required this.items});

  final List<JunkItem> items;

  @override
  State<CleaningPage> createState() => _CleaningPageState();
}

class _CleaningPageState extends State<CleaningPage> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  @override
  void initState() {
    super.initState();
    _controller.forward();
    _run();
  }

  Future<void> _run() async {
    await Future<void>.delayed(const Duration(milliseconds: 700));
    if (!mounted) return;
    await context.read<AppController>().cleanItems(widget.items);
    if (!mounted) return;
    context.go('/advanced_issues');
  }

  @override
  void dispose() {
    _controller.dispose();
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
            AnimatedBuilder(
              animation: _controller,
              builder: (context, _) {
                return SizedBox(
                  width: 160,
                  child: LinearProgressIndicator(
                    value: _controller.value,
                    color: palette.cta,
                    backgroundColor: palette.line,
                  ),
                );
              },
            ),
            const SizedBox(height: 18),
            Text('Cleaning', style: TextStyle(color: palette.text, fontSize: 28, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Text('Removing selected junk', style: TextStyle(color: palette.muted)),
          ],
        ),
      ),
    );
  }
}

class AdvancedIssuesPage extends StatelessWidget {
  const AdvancedIssuesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final leftovers = app.scan.items.where((item) {
      return item.category == 'downloads' ||
          item.category == 'large_old' ||
          item.category == 'hidden_caches' ||
          item.category == 'browser_data';
    }).toList();
    final bytes = leftovers.fold<int>(0, (sum, item) => sum + item.bytes);
    final palette = AppPalette.of(context);
    return CleanerPage(
      title: 'Advanced issues',
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            leftovers.isEmpty
                ? 'No advanced issues left from this scan.'
                : '${leftovers.length} items still need a decision.',
            style: TextStyle(color: palette.text, fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Text(formatBytes(bytes), style: TextStyle(color: palette.muted)),
          const SizedBox(height: 12),
          if (!app.premium)
            const PlatformNote('Resolve all is a premium action. You can skip and keep these files.'),
          for (final item in leftovers.take(30))
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text('${categoryById(item.category).label} · ${formatBytes(item.bytes)}'),
            ),
        ],
      ),
      bottom: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CapsButton(
            label: 'RESOLVE ALL',
            premium: true,
            onPressed: leftovers.isEmpty
                ? null
                : () async {
                    if (!context.read<AppController>().premium) {
                      final bought = await showPremiumOffer(context);
                      if (!bought || !context.mounted) return;
                    }
                    await context.read<AppController>().cleanItems(leftovers);
                    if (context.mounted) context.go('/cleaning_results');
                  },
          ),
          const SizedBox(height: 8),
          CapsButton(
            label: 'SKIP',
            filled: false,
            onPressed: () => context.go('/cleaning_results'),
          ),
        ],
      ),
    );
  }
}

class CleaningResultsPage extends StatelessWidget {
  const CleaningResultsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final palette = AppPalette.of(context);
    final groups = <String, int>{};
    for (final item in app.sessionDeleted) {
      groups[item.category] = (groups[item.category] ?? 0) + item.bytes;
    }
    return CleanerPage(
      title: 'Cleaning results',
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Removed ${formatBytes(app.sessionFreed)}',
            style: TextStyle(color: palette.text, fontSize: 24, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          if (groups.isEmpty)
            const Text('No files were deleted in this pass.')
            else
            for (final entry in groups.entries)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(categoryById(entry.key).label),
                trailing: Text(formatBytes(entry.value)),
              ),
          const NativeCard(),
        ],
      ),
      bottom: CapsButton(label: 'SEE SPACE CLEANED', onPressed: () => context.go('/space_cleaned')),
    );
  }
}

class SpaceCleanedPage extends StatelessWidget {
  const SpaceCleanedPage({super.key});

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
              Icon(Icons.check_circle, color: palette.cta, size: 56),
              const SizedBox(height: 16),
              Text('Space cleaned', style: TextStyle(color: palette.muted, fontWeight: FontWeight.w700)),
              Text(
                formatBytes(app.sessionFreed),
                style: TextStyle(color: palette.text, fontSize: 40, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              Text(
                'Lifetime freed ${formatBytes(app.totalFreed)}',
                style: TextStyle(color: palette.muted),
              ),
              const NativeCard(),
              const Spacer(),
              CapsButton(
                label: 'DONE',
                onPressed: () {
                  AdService.instance.showTrigger(AdTrigger.spaceCleaned);
                  if (!app.consented) {
                    context.go('/continue_ads');
                  } else {
                    context.go('/home');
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
