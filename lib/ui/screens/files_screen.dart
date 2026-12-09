import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import '../../core/app_controller.dart';
import '../../core/theme/koma_theme.dart';
import '../../core/vfs/media_node.dart';
import '../../core/vfs/media_source.dart';
import 'player_screen.dart';

/// Direct local player & unscraped folder browser.
/// Lets users play any local video immediately without indexing, or browse
/// mounted local/WebDAV/cloud trees directly.
class FilesScreen extends StatefulWidget {
  const FilesScreen({super.key, required this.controller});

  final AppController controller;

  @override
  State<FilesScreen> createState() => _FilesScreenState();
}

class _FilesScreenState extends State<FilesScreen> {
  SourceConfig? _selectedSource;
  final List<String> _folderStack = [''];
  List<MediaNode> _nodes = [];
  bool _loading = false;
  String? _error;

  Future<void> _openInstantLocalFile() async {
    final result = await FilePicker.platform.pickFiles(type: FileType.video);
    final filePath = result?.files.single.path;
    if (filePath == null || !mounted) return;

    final node = MediaNode(
      sourceId: '_direct_local',
      sourceType: SourceType.local,
      nodeId: filePath,
      parentId: '',
      name: p.basename(filePath),
      path: filePath,
      isDirectory: false,
    );

    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PlayerScreen(
          controller: widget.controller,
          title: node.name,
          node: node,
        ),
      ),
    );
  }

  Future<void> _browse(SourceConfig cfg, String folderId) async {
    setState(() {
      _selectedSource = cfg;
      _loading = true;
      _error = null;
    });
    try {
      final src = widget.controller.buildSourceFromConfig(cfg);
      final list = await src.listChildren(folderId);
      if (mounted) {
        setState(() {
          _nodes = list;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final sources = widget.controller.sources;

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
                  Text('DIRECT PLAYBACK',
                      style: KomaTheme.monoMetric(context, size: 11)),
                  const SizedBox(height: 6),
                  Text('Files', style: KomaTheme.serifDisplay(context, size: 36)),
                ],
              ),
              const Spacer(),
              ElevatedButton.icon(
                onPressed: _openInstantLocalFile,
                icon: const Icon(Icons.folder_open, size: 16),
                label: const Text('Open Local Video'),
              ),
            ],
          ),
        ),
        const Divider(),
        Expanded(
          child: _selectedSource == null
              ? _buildSourceList(sources)
              : _buildDirectoryBrowser(),
        ),
      ],
    );
  }

  Widget _buildSourceList(List<SourceConfig> sources) {
    if (sources.isEmpty) {
      return Center(
        child: Text(
          'No mounted sources yet. Use "Open Local Video" above or add a source in Sources.',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(24),
      itemCount: sources.length,
      separatorBuilder: (_, __) => const Divider(),
      itemBuilder: (context, index) {
        final cfg = sources[index];
        return ListTile(
          leading: Icon(
            cfg.type == SourceType.local ? Icons.storage : Icons.cloud_outlined,
            size: 20,
          ),
          title: Text(cfg.name),
          subtitle: Text(cfg.rootPathOrUrl,
              style: KomaTheme.monoMetric(context, size: 11)),
          trailing: const Icon(Icons.chevron_right, size: 18),
          onTap: () {
            _folderStack
              ..clear()
              ..add('');
            _browse(cfg, '');
          },
        );
      },
    );
  }

  Widget _buildDirectoryBrowser() {
    final cfg = _selectedSource!;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
          child: Row(
            children: [
              TextButton.icon(
                onPressed: () {
                  if (_folderStack.length > 1) {
                    _folderStack.removeLast();
                    _browse(cfg, _folderStack.last);
                  } else {
                    setState(() {
                      _selectedSource = null;
                      _nodes = [];
                    });
                  }
                },
                icon: const Icon(Icons.arrow_back, size: 16),
                label: Text(_folderStack.length > 1 ? 'UP' : 'ALL SOURCES'),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  '${cfg.name} / ${_folderStack.last}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: KomaTheme.monoMetric(context, size: 11),
                ),
              ),
            ],
          ),
        ),
        const Divider(),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator(strokeWidth: 1.5))
              : _error != null
                  ? Center(child: Text(_error!))
                  : ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      itemCount: _nodes.length,
                      separatorBuilder: (_, __) => const Divider(),
                      itemBuilder: (context, index) {
                        final node = _nodes[index];
                        return ListTile(
                          leading: Icon(
                            node.isDirectory
                                ? Icons.folder_outlined
                                : node.isVideo
                                    ? Icons.movie_outlined
                                    : Icons.subtitles_outlined,
                            size: 18,
                          ),
                          title: Text(node.name),
                          trailing: node.isDirectory
                              ? const Icon(Icons.chevron_right, size: 16)
                              : Text(
                                  _fmtSize(node.sizeBytes),
                                  style: KomaTheme.monoMetric(context, size: 11),
                                ),
                          onTap: () {
                            if (node.isDirectory) {
                              _folderStack.add(node.nodeId);
                              _browse(cfg, node.nodeId);
                            } else if (node.isVideo) {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => PlayerScreen(
                                    controller: widget.controller,
                                    title: node.name,
                                    node: node,
                                  ),
                                ),
                              );
                            }
                          },
                        );
                      },
                    ),
        ),
      ],
    );
  }

  String _fmtSize(int bytes) {
    if (bytes <= 0) return '';
    final mb = bytes / (1024 * 1024);
    return mb >= 1024
        ? '${(mb / 1024).toStringAsFixed(2)} GB'
        : '${mb.toStringAsFixed(0)} MB';
  }
}
