import 'media_node.dart';

class SourceConfig {
  const SourceConfig({
    required this.id,
    required this.name,
    required this.type,
    required this.rootPathOrUrl,
    this.username,
    this.password,
    this.extraJson,
  });

  final String id;
  final String name;
  final SourceType type;
  final String rootPathOrUrl;
  final String? username;
  final String? password;
  final String? extraJson;
}

/// Unified Virtual File System contract for local, WebDAV, and cloud sources.
abstract class MediaSource {
  SourceConfig get config;

  /// List immediate children of [folderNodeId] (empty string means root).
  Future<List<MediaNode>> listChildren(String folderNodeId);

  /// True if the source can be handed directly to libmpv without localhost proxy.
  bool get supportsDirectLocalPath;

  /// Returns an absolute local path when [supportsDirectLocalPath] is true.
  Future<String?> resolveDirectLocalPath(MediaNode node) async => null;

  /// Returns an upstream HTTP URL + auth headers for [LocalStreamProxy].
  Future<StreamDescriptor> resolveRemoteStream(
    MediaNode node, {
    bool forceRefresh = false,
  });

  /// Optional sibling subtitle lookup for the same directory.
  Future<List<MediaNode>> findSiblingSubtitles(MediaNode videoNode) async =>
      const [];

  /// Quick connectivity check for the UI mount form.
  Future<bool> testConnection();
}

/// Drop-in contract for native cloud drives (Aliyun, 115, Quark, Google Drive).
abstract class CloudDriveProvider extends MediaSource {
  Future<void> refreshAccessToken();

  /// Minimum delay between directory listing calls to respect anti-abuse limits.
  Duration get rateLimitInterval => const Duration(milliseconds: 650);
}
