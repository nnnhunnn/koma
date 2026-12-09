enum SourceType {
  local,
  webdav,
  cloudDrive,
}

extension SourceTypeCodec on SourceType {
  String get wireName => switch (this) {
        SourceType.local => 'local',
        SourceType.webdav => 'webdav',
        SourceType.cloudDrive => 'cloud_drive',
      };

  static SourceType fromWire(String raw) => switch (raw) {
        'local' => SourceType.local,
        'webdav' => SourceType.webdav,
        'cloud_drive' => SourceType.cloudDrive,
        _ => SourceType.local,
      };
}

/// Unified node model supporting both:
/// - Path-addressed sources (Local FS, WebDAV)
/// - Native file_id-addressed sources (Aliyun, 115, Quark, Google Drive)
class MediaNode {
  const MediaNode({
    required this.sourceId,
    required this.sourceType,
    required this.nodeId,
    required this.parentId,
    required this.name,
    required this.path,
    required this.isDirectory,
    this.sizeBytes = 0,
    this.modifiedAt,
    this.etag,
  });

  final String sourceId;
  final SourceType sourceType;

  /// Relative path for Local/WebDAV, or native cloud `file_id` for cloud drives.
  final String nodeId;
  final String parentId;
  final String name;
  final String path;
  final bool isDirectory;
  final int sizeBytes;
  final DateTime? modifiedAt;
  final String? etag;

  bool get isVideo {
    if (isDirectory) return false;
    final lower = name.toLowerCase();
    return _videoExtensions.any(lower.endsWith);
  }

  bool get isSubtitle {
    if (isDirectory) return false;
    final lower = name.toLowerCase();
    return _subtitleExtensions.any(lower.endsWith);
  }

  static const _videoExtensions = <String>[
    '.mkv',
    '.mp4',
    '.mov',
    '.avi',
    '.m4v',
    '.ts',
    '.m2ts',
    '.webm',
    '.flv',
    '.wmv',
    '.iso',
  ];

  static const _subtitleExtensions = <String>[
    '.srt',
    '.ass',
    '.ssa',
    '.vtt',
    '.sub',
  ];
}

/// Resolved direct stream descriptor returned by remote/cloud sources
/// and consumed by LocalStreamProxy.
class StreamDescriptor {
  const StreamDescriptor({
    required this.url,
    this.headers = const {},
    this.expiresAt,
  });

  final Uri url;
  final Map<String, String> headers;
  final DateTime? expiresAt;

  bool get isExpired =>
      expiresAt != null && DateTime.now().isAfter(expiresAt!);
}
