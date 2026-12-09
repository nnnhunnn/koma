import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../core/app_controller.dart';
import '../../core/theme/koma_theme.dart';
import '../../core/vfs/media_node.dart';
import '../../core/vfs/media_source.dart';

class SourcesScreen extends StatelessWidget {
  const SourcesScreen({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final sources = controller.sources;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(32, 32, 32, 16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('MOUNT POINTS',
                      style: KomaTheme.monoMetric(context, size: 11)),
                  const SizedBox(height: 6),
                  Text('Sources',
                      style: KomaTheme.serifDisplay(context, size: 36)),
                ],
              ),
              const Spacer(),
              OutlinedButton.icon(
                onPressed: () => _addLocalFolder(context),
                icon: const Icon(Icons.create_new_folder_outlined, size: 16),
                label: const Text('Local Folder'),
              ),
              const SizedBox(width: 12),
              ElevatedButton.icon(
                onPressed: () => _showWebDavDialog(context),
                icon: const Icon(Icons.cloud_outlined, size: 16),
                label: const Text('Mount WebDAV / Cloud'),
              ),
            ],
          ),
        ),
        const Divider(),
        Expanded(
          child: sources.isEmpty
              ? Center(
                  child: Text(
                    'Mount a local folder or WebDAV endpoint (Alist / OpenList / NAS) to begin.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(24),
                  itemCount: sources.length,
                  separatorBuilder: (_, __) => const Divider(),
                  itemBuilder: (context, idx) {
                    final cfg = sources[idx];
                    return ListTile(
                      leading: Icon(
                        cfg.type == SourceType.local
                            ? Icons.storage
                            : Icons.cloud_outlined,
                      ),
                      title: Text(cfg.name),
                      subtitle: Text(
                        '${cfg.type.name.toUpperCase()} · ${cfg.rootPathOrUrl}',
                        style: KomaTheme.monoMetric(context, size: 11),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          OutlinedButton(
                            onPressed: () => controller.triggerScrape(cfg),
                            child: const Text('Scan & Scrape'),
                          ),
                          const SizedBox(width: 8),
                          IconButton(
                            icon: const Icon(Icons.delete_outline, size: 18),
                            onPressed: () => controller.removeSource(cfg.id),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Future<void> _addLocalFolder(BuildContext context) async {
    final path = await FilePicker.platform.getDirectoryPath();
    if (path == null) return;
    final cfg = SourceConfig(
      id: 'local_${DateTime.now().millisecondsSinceEpoch}',
      name: path.split(RegExp(r'[/\\]')).where((s) => s.isNotEmpty).last,
      type: SourceType.local,
      rootPathOrUrl: path,
    );
    await controller.addSource(cfg);
  }

  void _showWebDavDialog(BuildContext context) {
    final nameCtrl = TextEditingController(text: 'OpenList / WebDAV');
    final urlCtrl = TextEditingController(text: 'http://127.0.0.1:5244/dav');
    final userCtrl = TextEditingController();
    final passCtrl = TextEditingController();

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
        title: Text('Mount WebDAV / Cloud Gateway',
            style: KomaTheme.serifDisplay(ctx, size: 22)),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Label'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: urlCtrl,
                decoration: const InputDecoration(
                    labelText: 'WebDAV URL (Alist / OpenList / NAS)'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: userCtrl,
                decoration: const InputDecoration(labelText: 'Username'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: passCtrl,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Password'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              final cfg = SourceConfig(
                id: 'dav_${DateTime.now().millisecondsSinceEpoch}',
                name: nameCtrl.text.trim().isEmpty
                    ? 'WebDAV'
                    : nameCtrl.text.trim(),
                type: SourceType.webdav,
                rootPathOrUrl: urlCtrl.text.trim(),
                username: userCtrl.text.trim(),
                password: passCtrl.text,
              );
              await controller.addSource(cfg);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Mount'),
          ),
        ],
      ),
    );
  }
}
