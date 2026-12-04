import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/ads.dart';
import '../core/controller.dart';
import '../core/format.dart';
import '../core/l10n.dart';
import '../core/platform.dart';
import '../core/theme.dart';
import '../core/widgets.dart';

class StoragePage extends StatelessWidget {
  const StoragePage({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final palette = AppPalette.of(context);
    final parts = [
      (label: 'Photos', kind: 'photos', value: app.storage.photos, color: palette.cta),
      (label: 'Video', kind: 'video', value: app.storage.videos, color: palette.hidden),
      (label: 'Audio', kind: 'audio', value: app.storage.audio, color: palette.premium),
      (label: 'Other', kind: 'other', value: app.storage.other, color: palette.muted),
      (label: 'Apps', kind: 'apps', value: app.storage.apps, color: palette.review),
    ];
    return Scaffold(
      backgroundColor: palette.bg,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            final controller = context.read<AppController>();
            await controller.refreshAll();
            await controller.loadMedia();
          },
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text('Storage', style: TextStyle(color: palette.text, fontSize: 28, fontWeight: FontWeight.w800)),
              if (app.storage.note.isNotEmpty) ...[
                const SizedBox(height: 8),
                PlatformNote(app.storage.note),
              ],
              const SizedBox(height: 12),
              Center(
                child: DonutChart(
                  parts: [for (final part in parts) (value: part.value, color: part.color)],
                  center: app.storage.totalBytes == 0 ? 'No data' : formatBytes(app.storage.usedBytes),
                ),
              ),
              const SizedBox(height: 12),
              for (final part in parts)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Container(width: 12, height: 12, decoration: BoxDecoration(color: part.color, shape: BoxShape.circle)),
                  title: Text(part.label),
                  trailing: Text(formatBytes(part.value), style: const TextStyle(fontWeight: FontWeight.w800)),
                  onTap: () {
                    if (part.kind == 'apps') {
                      context.push('/apps_gate');
                    } else {
                      context.push('/storage_gate/${part.kind}');
                    }
                  },
                ),
              if (app.analysis.findUnwantedPhotos) ...[
                const SectionLabel('Photo analysis'),
                const PlatformNote('Similar, quality, screenshots, and age are calculated on this device.'),
                for (final kind in const ['similar', 'bad', 'sensitive', 'old', 'optimizable'])
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(_analysisLabel(kind)),
                    trailing: Text('${app.mediaForKind(kind).length}'),
                    onTap: () => context.push('/storage_gate/$kind'),
                  ),
              ],
              if (PlatformBridge.instance.isIos) ...[
                const SizedBox(height: 12),
                Center(
                  child: AdBanner(enabled: !app.premium && app.consented, slot: 2),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String _analysisLabel(String kind) {
    return switch (kind) {
      'similar' => 'Similar',
      'bad' => 'Bad quality',
      'sensitive' => 'Sensitive / screenshots',
      'old' => 'Old',
      'optimizable' => 'Optimizable',
      _ => kind,
    };
  }
}

class MediaOverviewPage extends StatelessWidget {
  const MediaOverviewPage({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    return CleanerPage(
      title: 'Media',
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (PlatformBridge.instance.isIos)
            const PlatformNote('Photo and video sizes come from the Photos library after you allow access.'),
          for (final entry in [
            ('Photos', 'photos', app.storage.photos),
            ('Video', 'video', app.storage.videos),
            ('Audio', 'audio', app.storage.audio),
            ('Other', 'other', app.storage.other),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: AppCard(
                onTap: () => context.push('/storage_gate/${entry.$2}'),
                child: Row(
                  children: [
                    Expanded(child: Text(entry.$1, style: const TextStyle(fontWeight: FontWeight.w800))),
                    Text(formatBytes(entry.$3)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class StorageGatePage extends StatefulWidget {
  const StorageGatePage({super.key, required this.kind});

  final String kind;

  @override
  State<StorageGatePage> createState() => _StorageGatePageState();
}

class _StorageGatePageState extends State<StorageGatePage> {
  bool _shown = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final app = context.read<AppController>();
    if (!app.premium && app.consented) {
      final shown = await AdService.instance.showInterstitial();
      if (mounted) setState(() => _shown = shown);
    }
  }

  @override
  Widget build(BuildContext context) {
    final premium = context.app.premium;
    return CleanerPage(
      title: 'Before you continue',
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (premium)
            const PlatformNote('Premium skips the ads gate.')
          else
            AdGateMessage(loaded: _shown),
        ],
      ),
      bottom: CapsButton(
        label: 'CONTINUE',
        onPressed: () => context.push('/photo_grid/${widget.kind}'),
      ),
    );
  }
}

class PhotoGridPage extends StatefulWidget {
  const PhotoGridPage({super.key, required this.kind});

  final String kind;

  @override
  State<PhotoGridPage> createState() => _PhotoGridPageState();
}

class _PhotoGridPageState extends State<PhotoGridPage> {
  final Set<String> _selected = {};
  final Map<String, Uint8List?> _thumbs = {};
  bool _loading = true;
  bool _bySize = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await context.read<AppController>().loadMedia();
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final items = [...app.mediaForKind(widget.kind)];
    items.sort((a, b) => _bySize ? b.bytes.compareTo(a.bytes) : b.dateMs.compareTo(a.dateMs));
    final palette = AppPalette.of(context);
    return CleanerPage(
      title: _title(widget.kind),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : items.isEmpty
          ? EmptyPanel(
              title: 'Nothing to show',
              body: app.analysis.findUnwantedPhotos
                  ? 'No ${widget.kind} items were returned. Allow Photos access and pull to refresh from Storage.'
                  : 'Photo analysis is off in Settings.',
            )
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                  child: Row(
                    children: [
                      ChoiceChip(
                        label: Text(trOf(context, 'sort_date')),
                        selected: !_bySize,
                        onSelected: (_) => setState(() => _bySize = false),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: Text(trOf(context, 'sort_size')),
                        selected: _bySize,
                        onSelected: (_) => setState(() => _bySize = true),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: GridView.builder(
                    padding: const EdgeInsets.all(12),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                      childAspectRatio: 0.78,
                    ),
                    itemCount: items.length,
                    itemBuilder: (context, index) {
                      final item = items[index];
                      final selected = _selected.contains(item.id);
                      return InkWell(
                        onTap: () {
                          setState(() {
                            if (selected) {
                              _selected.remove(item.id);
                            } else {
                              _selected.add(item.id);
                            }
                          });
                        },
                        child: Container(
                          decoration: BoxDecoration(
                            color: palette.card,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: selected ? palette.cta : palette.line, width: selected ? 2 : 1),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: _Thumb(id: item.id, kind: item.kind, cache: _thumbs, selected: selected)),
                              Padding(
                                padding: const EdgeInsets.fromLTRB(6, 4, 6, 6),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11)),
                                    Text(formatBytes(item.bytes), style: TextStyle(color: palette.muted, fontSize: 11)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
      bottom: CapsButton(
        label: trOf(context, 'delete'),
        onPressed: _selected.isEmpty
            ? null
            : () async {
                final ok = await confirmSheet(
                  context,
                  title: 'Delete selected',
                  body: 'Selected media is removed with the system delete prompt when the platform requires one.',
                  confirm: 'DELETE',
                );
                if (!ok || !context.mounted) return;
                await context.read<AppController>().deleteMedia(_selected.toList());
                if (mounted) setState(_selected.clear);
              },
      ),
    );
  }

  String _title(String kind) {
    return switch (kind) {
      'video' => trOf(context, 'videos'),
      'audio' => 'Audio',
      'other' => 'Other',
      'similar' => 'Similar',
      'bad' => trOf(context, 'bad_quality'),
      'sensitive' => 'Screenshots',
      'old' => 'Old photos',
      'optimizable' => 'Optimizable',
      _ => 'Photos',
    };
  }

}

class _Thumb extends StatefulWidget {
  const _Thumb({
    required this.id,
    required this.kind,
    required this.cache,
    required this.selected,
  });

  final String id;
  final String kind;
  final Map<String, Uint8List?> cache;
  final bool selected;

  @override
  State<_Thumb> createState() => _ThumbState();
}

class _ThumbState extends State<_Thumb> {
  Uint8List? _bytes;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (widget.kind == 'audio' || widget.kind == 'other') {
      if (mounted) setState(() => _ready = true);
      return;
    }
    if (widget.cache.containsKey(widget.id)) {
      _bytes = widget.cache[widget.id];
      if (mounted) setState(() => _ready = true);
      return;
    }
    final bytes = await PlatformBridge.instance.thumbnail(widget.id);
    widget.cache[widget.id] = bytes;
    if (!mounted) return;
    setState(() {
      _bytes = bytes;
      _ready = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    if (_bytes != null) {
      return Stack(
        fit: StackFit.expand,
        children: [
          Image.memory(_bytes!, fit: BoxFit.cover),
          if (widget.selected) Container(color: palette.cta.withValues(alpha: 0.28)),
        ],
      );
    }
    return Center(
      child: _ready
          ? Icon(_fallback(widget.kind), color: palette.muted)
          : const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
    );
  }

  IconData _fallback(String kind) {
    return switch (kind) {
      'video' => Icons.movie_outlined,
      'audio' => Icons.audiotrack,
      'other' => Icons.insert_drive_file_outlined,
      _ => Icons.image_outlined,
    };
  }
}
