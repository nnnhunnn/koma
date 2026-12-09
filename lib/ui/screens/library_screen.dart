import 'dart:io';
import 'package:flutter/material.dart';
import '../../core/app_controller.dart';
import '../../core/database/media_database.dart';
import '../../core/theme/koma_theme.dart';
import '../../core/vfs/media_node.dart';
import 'player_screen.dart';

/// Editorial Zen poster wall with generous negative space (Ma / 間),
/// hairline frames, and multi-source version aggregation.
class LibraryScreen extends StatelessWidget {
  const LibraryScreen({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final items = controller.libraryItems;
    final recent = controller.continueWatching;
    final scrape = controller.activeScrape;

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(32, 32, 32, 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('ARCHIVE', style: KomaTheme.monoMetric(context, size: 11)),
                    const SizedBox(height: 6),
                    Text('Library', style: KomaTheme.serifDisplay(context, size: 36)),
                  ],
                ),
                const Spacer(),
                if (scrape != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      border: Border.all(color: Theme.of(context).colorScheme.primary),
                    ),
                    child: Text(
                      'INDEXING ${scrape.scannedFiles} · MATCHED ${scrape.matchedItems}',
                      style: KomaTheme.monoMetric(
                        context,
                        size: 11,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SliverToBoxAdapter(child: Divider()),

        if (recent.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(32, 24, 32, 12),
              child: Text('CONTINUE WATCHING',
                  style: KomaTheme.monoMetric(context, size: 11)),
            ),
          ),
          SliverToBoxAdapter(
            child: SizedBox(
              height: 116,
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                scrollDirection: Axis.horizontal,
                itemCount: recent.length,
                separatorBuilder: (_, __) => const SizedBox(width: 16),
                itemBuilder: (context, idx) => _ContinueCard(
                  file: recent[idx],
                  onTap: () => _openFile(context, recent[idx]),
                ),
              ),
            ),
          ),
        ],

        if (items.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(40),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Silence before the first frame.',
                        style: KomaTheme.serifDisplay(context, size: 24)),
                    const SizedBox(height: 10),
                    Text(
                      'Mount a local folder or WebDAV / cloud source in Sources to index your library,\n'
                      'or open any local file directly from Files.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.all(32),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 185,
                mainAxisSpacing: 28,
                crossAxisSpacing: 20,
                childAspectRatio: 0.58,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, index) => _PosterCard(
                  controller: controller,
                  item: items[index],
                  onTap: () => _openItem(context, items[index]),
                ),
                childCount: items.length,
              ),
            ),
          ),
      ],
    );
  }

  void _openItem(BuildContext context, LibraryItemRecord item) {
    if (item.files.length == 1) {
      _openFile(context, item.files.first, titleOverride: item.title);
      return;
    }

    // Multi-version / multi-episode selector sheet
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Theme.of(context).colorScheme.surfaceContainerLow,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(24),
          children: [
            Text(item.title, style: KomaTheme.serifDisplay(ctx, size: 24)),
            const SizedBox(height: 6),
            Text(
              '${item.files.length} AVAILABLE SOURCES / EPISODES',
              style: KomaTheme.monoMetric(ctx, size: 11),
            ),
            const Divider(height: 24),
            for (final f in item.files)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(f.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(
                  [
                    f.sourceType == SourceType.local ? 'LOCAL' : 'CLOUD',
                    if (f.resolution != null) f.resolution!,
                    if (f.hdrType != null) '${f.hdrType!}→SDR',
                  ].join(' · '),
                  style: KomaTheme.monoMetric(ctx, size: 11),
                ),
                trailing: const Icon(Icons.play_arrow, size: 18),
                onTap: () {
                  Navigator.pop(ctx);
                  _openFile(context, f, titleOverride: item.title);
                },
              ),
          ],
        ),
      ),
    );
  }

  void _openFile(
    BuildContext context,
    MediaFileRecord file, {
    String? titleOverride,
  }) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PlayerScreen(
          controller: controller,
          title: titleOverride ?? file.name,
          node: file.toNode(),
          startPosition: Duration(seconds: file.lastPositionSeconds),
        ),
      ),
    ).then((_) => controller.refreshAll());
  }
}

class _PosterCard extends StatelessWidget {
  const _PosterCard({
    required this.controller,
    required this.item,
    required this.onTap,
  });

  final AppController controller;
  final LibraryItemRecord item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final primaryFile = item.files.first;
    final hairline = Theme.of(context).colorScheme.outline;

    return InkWell(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerLow,
                border: Border.all(color: hairline, width: 1),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (item.posterUrl != null)
                    FutureBuilder<File?>(
                      future: controller.posterCache.getOrFetch(item.posterUrl!),
                      builder: (context, snap) {
                        if (snap.data != null) {
                          return Image.file(snap.data!, fit: BoxFit.cover);
                        }
                        return _placeholderFrame(context);
                      },
                    )
                  else
                    _placeholderFrame(context),
                  if (primaryFile.resolution != null)
                    Positioned(
                      top: 8,
                      right: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        color: const Color(0xCC0E0E0D),
                        child: Text(
                          primaryFile.resolution!,
                          style: KomaTheme.monoMetric(
                            context,
                            size: 10,
                            color: KomaColors.sumiInkPrimary,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            item.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context)
                .textTheme
                .bodyMedium
                ?.copyWith(fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 3),
          Text(
            [
              if (item.year != null) '${item.year}',
              item.files.length > 1 ? '${item.files.length} FILES' : primaryFile.sourceType.name.toUpperCase(),
            ].join(' · '),
            style: KomaTheme.monoMetric(context, size: 10),
          ),
        ],
      ),
    );
  }

  Widget _placeholderFrame(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Text(
          item.title,
          textAlign: TextAlign.center,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: KomaTheme.serifDisplay(context, size: 18),
        ),
      ),
    );
  }
}

class _ContinueCard extends StatelessWidget {
  const _ContinueCard({required this.file, required this.onTap});

  final MediaFileRecord file;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        width: 240,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          border: Border.all(color: Theme.of(context).colorScheme.outline),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              file.sourceType == SourceType.local ? 'LOCAL' : 'CLOUD',
              style: KomaTheme.monoMetric(context, size: 10),
            ),
            const SizedBox(height: 6),
            Text(
              file.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const Spacer(),
            LinearProgressIndicator(
              value: file.progress,
              minHeight: 2,
              backgroundColor: Theme.of(context).colorScheme.outline,
              color: Theme.of(context).colorScheme.primary,
            ),
          ],
        ),
      ),
    );
  }
}
