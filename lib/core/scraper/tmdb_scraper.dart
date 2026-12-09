import 'dart:convert';
import 'dart:math';
import 'package:http/http.dart' as http;
import '../database/media_database.dart';
import '../vfs/media_node.dart';
import '../vfs/media_source.dart';
import 'filename_parser.dart';

class ScrapeProgress {
  const ScrapeProgress({
    required this.scannedFiles,
    required this.matchedItems,
    required this.currentPath,
    this.isDone = false,
  });

  final int scannedFiles;
  final int matchedItems;
  final String currentPath;
  final bool isDone;
}

/// Dual-speed TMDB scraper:
/// - Local sources: fast traversal without artificial delay.
/// - Cloud / WebDAV sources: rate-limited (token bucket + jitter) and strictly
///   zero-download (metadata parsed from filenames only; video streams untouched).
/// - Resumable queue persisted in SQLite (`scan_queue`).
class TmdbScraper {
  TmdbScraper({
    required this.apiKey,
    this.apiBaseUrl = 'https://api.themoviedb.org/3',
    this.imageBaseUrl = 'https://image.tmdb.org/t/p',
    this.language = 'zh-CN',
    http.Client? client,
  }) : _client = client ?? http.Client();

  final String apiKey;
  final String apiBaseUrl;
  final String imageBaseUrl;
  final String language;
  final http.Client _client;
  final _random = Random();

  Stream<ScrapeProgress> scanSource(MediaSource source) async* {
    final db = MediaDatabase.instance;
    final isRemote = source.config.type != SourceType.local;

    await db.enqueueScanFolder(source.config.id, '');
    int scanned = 0;
    int matched = 0;

    while (true) {
      final folderId = await db.dequeueScanFolder(source.config.id);
      if (folderId == null) break;

      if (isRemote) {
        // Anti-rate-limit pacing for cloud drives / WebDAV.
        final delayMs = source is CloudDriveProvider
            ? source.rateLimitInterval.inMilliseconds
            : 350;
        await Future<void>.delayed(
          Duration(milliseconds: delayMs + _random.nextInt(180)),
        );
      }

      List<MediaNode> children;
      try {
        children = await source.listChildren(folderId);
      } catch (_) {
        continue;
      }

      for (final node in children) {
        if (node.isDirectory) {
          await db.enqueueScanFolder(source.config.id, node.nodeId);
          continue;
        }
        if (!node.isVideo) continue;

        scanned++;
        final parsed = FilenameParser.parse(node.name);
        final itemId = await _resolveMetadataItem(parsed);
        if (itemId != null) matched++;

        await db.upsertMediaFile(
          itemId: itemId,
          node: node,
          season: parsed.season,
          episode: parsed.episode,
          resolution: parsed.resolution,
          hdrType: parsed.hdrTag,
        );

        yield ScrapeProgress(
          scannedFiles: scanned,
          matchedItems: matched,
          currentPath: node.path,
        );
      }
    }

    yield ScrapeProgress(
      scannedFiles: scanned,
      matchedItems: matched,
      currentPath: '',
      isDone: true,
    );
  }

  Future<int?> _resolveMetadataItem(ParsedMediaName parsed) async {
    final db = MediaDatabase.instance;
    final mediaType = parsed.isSeries ? 'tv' : 'movie';

    if (apiKey.trim().isEmpty) {
      // Offline / no-key graceful fallback: still groups by parsed title.
      return db.upsertMediaItem(
        tmdbId: null,
        mediaType: mediaType,
        title: parsed.cleanTitle,
        year: parsed.year,
      );
    }

    try {
      final queryParams = <String, String>{
        'api_key': apiKey.trim(),
        'language': language,
        'query': parsed.cleanTitle,
        if (parsed.year != null && !parsed.isSeries)
          'year': parsed.year.toString(),
        if (parsed.year != null && parsed.isSeries)
          'first_air_date_year': parsed.year.toString(),
      };
      final uri = Uri.parse('$apiBaseUrl/search/$mediaType')
          .replace(queryParameters: queryParams);
      final res = await _client.get(uri).timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        final json = jsonDecode(res.body) as Map<String, dynamic>;
        final results = (json['results'] as List<dynamic>? ?? []);
        if (results.isNotEmpty) {
          final top = results.first as Map<String, dynamic>;
          final posterPath = top['poster_path'] as String?;
          final backdropPath = top['backdrop_path'] as String?;
          final dateStr =
              (top['release_date'] ?? top['first_air_date']) as String?;

          return db.upsertMediaItem(
            tmdbId: top['id'] as int?,
            mediaType: mediaType,
            title: (top['title'] ?? top['name'] ?? parsed.cleanTitle) as String,
            originalTitle:
                (top['original_title'] ?? top['original_name']) as String?,
            year: dateStr != null && dateStr.length >= 4
                ? int.tryParse(dateStr.substring(0, 4))
                : parsed.year,
            overview: top['overview'] as String?,
            posterUrl:
                posterPath != null ? '$imageBaseUrl/w342$posterPath' : null,
            backdropUrl:
                backdropPath != null ? '$imageBaseUrl/w780$backdropPath' : null,
            rating: (top['vote_average'] as num?)?.toDouble(),
          );
        }
      }
    } catch (_) {}

    return db.upsertMediaItem(
      tmdbId: null,
      mediaType: mediaType,
      title: parsed.cleanTitle,
      year: parsed.year,
    );
  }
}
