import 'dart:io';
import 'package:path/path.dart' as p;
import 'media_node.dart';
import 'media_source.dart';

/// Zero-overhead local filesystem media source.
/// Hands files directly to libmpv without proxying and discovers sibling subtitles.
class LocalMediaSource extends MediaSource {
  LocalMediaSource(this.config);

  @override
  final SourceConfig config;

  @override
  bool get supportsDirectLocalPath => true;

  @override
  Future<bool> testConnection() async {
    return Directory(config.rootPathOrUrl).exists();
  }

  @override
  Future<List<MediaNode>> listChildren(String folderNodeId) async {
    final targetPath = folderNodeId.isEmpty
        ? config.rootPathOrUrl
        : p.join(config.rootPathOrUrl, folderNodeId);
    final dir = Directory(targetPath);
    if (!await dir.exists()) return const [];

    final nodes = <MediaNode>[];
    await for (final entity in dir.list(followLinks: false)) {
      final name = p.basename(entity.path);
      if (name.startsWith('.')) continue;

      final stat = await entity.stat();
      final isDir = stat.type == FileSystemEntityType.directory;
      final relPath = p.relative(entity.path, from: config.rootPathOrUrl);

      final node = MediaNode(
        sourceId: config.id,
        sourceType: SourceType.local,
        nodeId: relPath,
        parentId: folderNodeId,
        name: name,
        path: entity.path,
        isDirectory: isDir,
        sizeBytes: isDir ? 0 : stat.size,
        modifiedAt: stat.modified,
      );

      if (isDir || node.isVideo || node.isSubtitle) {
        nodes.add(node);
      }
    }

    nodes.sort((a, b) {
      if (a.isDirectory != b.isDirectory) return a.isDirectory ? -1 : 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return nodes;
  }

  @override
  Future<String?> resolveDirectLocalPath(MediaNode node) async {
    return node.path;
  }

  @override
  Future<StreamDescriptor> resolveRemoteStream(
    MediaNode node, {
    bool forceRefresh = false,
  }) {
    throw UnsupportedError('LocalMediaSource uses direct local paths.');
  }

  @override
  Future<List<MediaNode>> findSiblingSubtitles(MediaNode videoNode) async {
    final file = File(videoNode.path);
    final dir = file.parent;
    if (!await dir.exists()) return const [];

    final stem = p.basenameWithoutExtension(videoNode.name).toLowerCase();
    final results = <MediaNode>[];

    await for (final entity in dir.list(followLinks: false)) {
      if (entity is! File) continue;
      final name = p.basename(entity.path);
      final candidate = MediaNode(
        sourceId: config.id,
        sourceType: SourceType.local,
        nodeId: p.relative(entity.path, from: config.rootPathOrUrl),
        parentId: videoNode.parentId,
        name: name,
        path: entity.path,
        isDirectory: false,
      );
      if (candidate.isSubtitle && name.toLowerCase().startsWith(stem)) {
        results.add(candidate);
      }
    }
    return results;
  }
}
