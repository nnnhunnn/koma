import 'dart:io';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import '../storage/app_paths.dart';
import '../vfs/media_node.dart';
import '../vfs/media_source.dart';

class LibraryItemRecord {
  const LibraryItemRecord({
    required this.id,
    required this.tmdbId,
    required this.mediaType,
    required this.title,
    this.originalTitle,
    this.year,
    this.overview,
    this.posterUrl,
    this.backdropUrl,
    this.rating,
    this.files = const [],
  });

  final int id;
  final int? tmdbId;
  final String mediaType; // 'movie' | 'tv'
  final String title;
  final String? originalTitle;
  final int? year;
  final String? overview;
  final String? posterUrl;
  final String? backdropUrl;
  final double? rating;
  final List<MediaFileRecord> files;
}

class MediaFileRecord {
  const MediaFileRecord({
    required this.id,
    required this.itemId,
    required this.sourceId,
    required this.sourceType,
    required this.nodeId,
    required this.name,
    required this.path,
    required this.sizeBytes,
    this.season,
    this.episode,
    this.resolution,
    this.hdrType,
    this.videoCodec,
    this.audioCodec,
    this.durationSeconds = 0,
    this.lastPositionSeconds = 0,
    this.lastPlayedAt,
  });

  final int id;
  final int? itemId;
  final String sourceId;
  final SourceType sourceType;
  final String nodeId;
  final String name;
  final String path;
  final int sizeBytes;
  final int? season;
  final int? episode;
  final String? resolution;
  final String? hdrType;
  final String? videoCodec;
  final String? audioCodec;
  final int durationSeconds;
  final int lastPositionSeconds;
  final int? lastPlayedAt;

  double get progress =>
      durationSeconds > 0 ? (lastPositionSeconds / durationSeconds).clamp(0, 1) : 0;

  MediaNode toNode() => MediaNode(
        sourceId: sourceId,
        sourceType: sourceType,
        nodeId: nodeId,
        parentId: '',
        name: name,
        path: path,
        isDirectory: false,
        sizeBytes: sizeBytes,
      );
}

/// SQLite persistence layer separating logical影视 entries (`media_items`)
/// from physical files (`media_files`) so local + cloud versions aggregate
/// cleanly under a single editorial poster card.
class MediaDatabase {
  MediaDatabase._(this._db);

  final Database _db;
  static MediaDatabase? _instance;
  static MediaDatabase get instance => _instance!;

  static Future<MediaDatabase> initialize() async {
    if (_instance != null) return _instance!;
    if (Platform.isWindows || Platform.isLinux) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }

    final db = await openDatabase(
      AppPaths.instance.databasePath,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE sources (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            type TEXT NOT NULL,
            root_path_or_url TEXT NOT NULL,
            username TEXT,
            password TEXT,
            extra_json TEXT
          )
        ''');
        await db.execute('''
          CREATE TABLE media_items (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            tmdb_id INTEGER,
            media_type TEXT NOT NULL,
            title TEXT NOT NULL,
            original_title TEXT,
            year INTEGER,
            overview TEXT,
            poster_url TEXT,
            backdrop_url TEXT,
            rating REAL,
            UNIQUE(tmdb_id, media_type)
          )
        ''');
        await db.execute('''
          CREATE TABLE media_files (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            item_id INTEGER REFERENCES media_items(id) ON DELETE SET NULL,
            source_id TEXT NOT NULL,
            source_type TEXT NOT NULL,
            node_id TEXT NOT NULL,
            name TEXT NOT NULL,
            path TEXT NOT NULL,
            size_bytes INTEGER DEFAULT 0,
            season INTEGER,
            episode INTEGER,
            resolution TEXT,
            hdr_type TEXT,
            bit_depth INTEGER,
            color_space TEXT,
            video_codec TEXT,
            audio_codec TEXT,
            duration_seconds INTEGER DEFAULT 0,
            last_position_seconds INTEGER DEFAULT 0,
            last_played_at INTEGER,
            UNIQUE(source_id, node_id)
          )
        ''');
        await db.execute('''
          CREATE TABLE scan_queue (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            source_id TEXT NOT NULL,
            folder_node_id TEXT NOT NULL,
            UNIQUE(source_id, folder_node_id)
          )
        ''');
      },
    );

    _instance = MediaDatabase._(db);
    return _instance!;
  }

  Future<void> upsertSource(SourceConfig config) async {
    await _db.insert(
      'sources',
      {
        'id': config.id,
        'name': config.name,
        'type': config.type.wireName,
        'root_path_or_url': config.rootPathOrUrl,
        'username': config.username,
        'password': config.password,
        'extra_json': config.extraJson,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteSource(String sourceId) async {
    await _db.delete('sources', where: 'id = ?', whereArgs: [sourceId]);
    await _db.delete('media_files', where: 'source_id = ?', whereArgs: [sourceId]);
    await _db.delete('scan_queue', where: 'source_id = ?', whereArgs: [sourceId]);
  }

  Future<List<SourceConfig>> listSources() async {
    final rows = await _db.query('sources');
    return rows
        .map((r) => SourceConfig(
              id: r['id'] as String,
              name: r['name'] as String,
              type: SourceTypeCodec.fromWire(r['type'] as String),
              rootPathOrUrl: r['root_path_or_url'] as String,
              username: r['username'] as String?,
              password: r['password'] as String?,
              extraJson: r['extra_json'] as String?,
            ))
        .toList();
  }

  Future<int> upsertMediaItem({
    required int? tmdbId,
    required String mediaType,
    required String title,
    String? originalTitle,
    int? year,
    String? overview,
    String? posterUrl,
    String? backdropUrl,
    double? rating,
  }) async {
    if (tmdbId != null) {
      final existing = await _db.query(
        'media_items',
        where: 'tmdb_id = ? AND media_type = ?',
        whereArgs: [tmdbId, mediaType],
        limit: 1,
      );
      if (existing.isNotEmpty) {
        return existing.first['id'] as int;
      }
    }
    return _db.insert('media_items', {
      'tmdb_id': tmdbId,
      'media_type': mediaType,
      'title': title,
      'original_title': originalTitle,
      'year': year,
      'overview': overview,
      'poster_url': posterUrl,
      'backdrop_url': backdropUrl,
      'rating': rating,
    });
  }

  Future<void> upsertMediaFile({
    required int? itemId,
    required MediaNode node,
    int? season,
    int? episode,
    String? resolution,
    String? hdrType,
  }) async {
    await _db.insert(
      'media_files',
      {
        'item_id': itemId,
        'source_id': node.sourceId,
        'source_type': node.sourceType.wireName,
        'node_id': node.nodeId,
        'name': node.name,
        'path': node.path,
        'size_bytes': node.sizeBytes,
        'season': season,
        'episode': episode,
        'resolution': resolution,
        'hdr_type': hdrType,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> updatePlaybackProgress({
    required String sourceId,
    required String nodeId,
    required int positionSeconds,
    required int durationSeconds,
    String? resolution,
    String? hdrType,
    String? videoCodec,
    String? audioCodec,
  }) async {
    final updates = <String, Object?>{
      'last_position_seconds': positionSeconds,
      'duration_seconds': durationSeconds,
      'last_played_at': DateTime.now().millisecondsSinceEpoch,
    };
    if (resolution != null && resolution.isNotEmpty) {
      updates['resolution'] = resolution;
    }
    if (hdrType != null && hdrType.isNotEmpty) {
      updates['hdr_type'] = hdrType;
    }
    if (videoCodec != null) updates['video_codec'] = videoCodec;
    if (audioCodec != null) updates['audio_codec'] = audioCodec;

    await _db.update(
      'media_files',
      updates,
      where: 'source_id = ? AND node_id = ?',
      whereArgs: [sourceId, nodeId],
    );
  }

  Future<List<LibraryItemRecord>> listLibraryItems() async {
    final itemRows = await _db.query('media_items', orderBy: 'id DESC');
    final fileRows = await _db.query('media_files');

    final filesByItem = <int, List<MediaFileRecord>>{};
    for (final r in fileRows) {
      final itemId = r['item_id'] as int?;
      if (itemId == null) continue;
      filesByItem.putIfAbsent(itemId, () => []).add(_rowToFile(r));
    }

    return itemRows
        .map((r) {
          final id = r['id'] as int;
          return LibraryItemRecord(
            id: id,
            tmdbId: r['tmdb_id'] as int?,
            mediaType: r['media_type'] as String,
            title: r['title'] as String,
            originalTitle: r['original_title'] as String?,
            year: r['year'] as int?,
            overview: r['overview'] as String?,
            posterUrl: r['poster_url'] as String?,
            backdropUrl: r['backdrop_url'] as String?,
            rating: (r['rating'] as num?)?.toDouble(),
            files: filesByItem[id] ?? const [],
          );
        })
        .where((item) => item.files.isNotEmpty)
        .toList();
  }

  Future<List<MediaFileRecord>> listContinueWatching({int limit = 10}) async {
    final rows = await _db.query(
      'media_files',
      where: 'last_played_at IS NOT NULL AND last_position_seconds > 5',
      orderBy: 'last_played_at DESC',
      limit: limit,
    );
    return rows.map(_rowToFile).toList();
  }

  Future<void> enqueueScanFolder(String sourceId, String folderNodeId) async {
    await _db.insert(
      'scan_queue',
      {'source_id': sourceId, 'folder_node_id': folderNodeId},
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  Future<String?> dequeueScanFolder(String sourceId) async {
    final rows = await _db.query(
      'scan_queue',
      where: 'source_id = ?',
      whereArgs: [sourceId],
      orderBy: 'id ASC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final id = rows.first['id'] as int;
    final folder = rows.first['folder_node_id'] as String;
    await _db.delete('scan_queue', where: 'id = ?', whereArgs: [id]);
    return folder;
  }

  MediaFileRecord _rowToFile(Map<String, Object?> r) => MediaFileRecord(
        id: r['id'] as int,
        itemId: r['item_id'] as int?,
        sourceId: r['source_id'] as String,
        sourceType: SourceTypeCodec.fromWire(r['source_type'] as String),
        nodeId: r['node_id'] as String,
        name: r['name'] as String,
        path: r['path'] as String,
        sizeBytes: (r['size_bytes'] as int?) ?? 0,
        season: r['season'] as int?,
        episode: r['episode'] as int?,
        resolution: r['resolution'] as String?,
        hdrType: r['hdr_type'] as String?,
        videoCodec: r['video_codec'] as String?,
        audioCodec: r['audio_codec'] as String?,
        durationSeconds: (r['duration_seconds'] as int?) ?? 0,
        lastPositionSeconds: (r['last_position_seconds'] as int?) ?? 0,
        lastPlayedAt: r['last_played_at'] as int?,
      );
}
