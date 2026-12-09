import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'database/media_database.dart';
import 'proxy/local_stream_proxy.dart';
import 'scraper/tmdb_scraper.dart';
import 'storage/poster_cache.dart';
import 'vfs/local_media_source.dart';
import 'vfs/media_node.dart';
import 'vfs/media_source.dart';
import 'vfs/webdav_media_source.dart';

/// Central application state coordinator holding sources, settings, proxy,
/// and poster cache.
class AppController extends ChangeNotifier {
  AppController({
    required this.proxy,
    required this.posterCache,
  });

  final LocalStreamProxy proxy;
  final PosterCache posterCache;

  ThemeMode themeMode = ThemeMode.dark;
  String tmdbApiKey = '';
  String tmdbApiBaseUrl = 'https://api.themoviedb.org/3';
  String tmdbImageBaseUrl = 'https://image.tmdb.org/t/p';

  List<SourceConfig> sources = [];
  List<LibraryItemRecord> libraryItems = [];
  List<MediaFileRecord> continueWatching = [];
  ScrapeProgress? activeScrape;

  Future<void> loadInitialState() async {
    final prefs = await SharedPreferences.getInstance();
    final isLight = prefs.getBool('koma_light_theme') ?? false;
    themeMode = isLight ? ThemeMode.light : ThemeMode.dark;
    tmdbApiKey = prefs.getString('koma_tmdb_key') ?? '';
    tmdbApiBaseUrl =
        prefs.getString('koma_tmdb_base') ?? 'https://api.themoviedb.org/3';
    tmdbImageBaseUrl =
        prefs.getString('koma_tmdb_img') ?? 'https://image.tmdb.org/t/p';
    final cacheMb = prefs.getInt('koma_cache_mb') ?? 500;
    posterCache.maxBytes = cacheMb * 1024 * 1024;

    await refreshAll();
  }

  Future<void> refreshAll() async {
    sources = await MediaDatabase.instance.listSources();
    libraryItems = await MediaDatabase.instance.listLibraryItems();
    continueWatching = await MediaDatabase.instance.listContinueWatching();
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    themeMode = mode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('koma_light_theme', mode == ThemeMode.light);
    notifyListeners();
  }

  Future<void> saveTmdbConfig({
    required String apiKey,
    required String apiBase,
    required String imageBase,
  }) async {
    tmdbApiKey = apiKey.trim();
    tmdbApiBaseUrl =
        apiBase.trim().isEmpty ? 'https://api.themoviedb.org/3' : apiBase.trim();
    tmdbImageBaseUrl = imageBase.trim().isEmpty
        ? 'https://image.tmdb.org/t/p'
        : imageBase.trim();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('koma_tmdb_key', tmdbApiKey);
    await prefs.setString('koma_tmdb_base', tmdbApiBaseUrl);
    await prefs.setString('koma_tmdb_img', tmdbImageBaseUrl);
    notifyListeners();
  }

  Future<void> setCacheLimitMb(int mb) async {
    posterCache.maxBytes = mb * 1024 * 1024;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('koma_cache_mb', mb);
    await posterCache.evictIfNeeded();
    notifyListeners();
  }

  MediaSource? buildSource(String sourceId) {
    final cfg = sources.where((s) => s.id == sourceId).firstOrNull;
    if (cfg == null) return null;
    return buildSourceFromConfig(cfg);
  }

  MediaSource buildSourceFromConfig(SourceConfig cfg) {
    return switch (cfg.type) {
      SourceType.local => LocalMediaSource(cfg),
      SourceType.webdav => WebDavMediaSource(cfg),
      SourceType.cloudDrive => WebDavMediaSource(cfg),
    };
  }

  Future<void> addSource(SourceConfig cfg) async {
    await MediaDatabase.instance.upsertSource(cfg);
    await refreshAll();
  }

  Future<void> removeSource(String sourceId) async {
    await MediaDatabase.instance.deleteSource(sourceId);
    await refreshAll();
  }

  Future<void> triggerScrape(SourceConfig cfg) async {
    final source = buildSourceFromConfig(cfg);
    final scraper = TmdbScraper(
      apiKey: tmdbApiKey,
      apiBaseUrl: tmdbApiBaseUrl,
      imageBaseUrl: tmdbImageBaseUrl,
    );
    await for (final progress in scraper.scanSource(source)) {
      activeScrape = progress.isDone ? null : progress;
      notifyListeners();
    }
    await refreshAll();
  }

  /// Resolves a playable URI (direct local path or localhost proxy URL)
  /// plus auto-discovered sibling subtitles.
  Future<({String uri, List<String> subtitles})> preparePlayback(
    MediaNode node,
  ) async {
    if (node.sourceType == SourceType.local) {
      final src = buildSource(node.sourceId);
      final subs = src != null
          ? (await src.findSiblingSubtitles(node)).map((s) => s.path).toList()
          : <String>[];
      return (uri: node.path, subtitles: subs);
    }

    final src = buildSource(node.sourceId);
    if (src == null) {
      throw StateError('Source ${node.sourceId} is no longer mounted.');
    }
    final proxyUrl = proxy.registerStream(src, node);
    return (uri: proxyUrl.toString(), subtitles: <String>[]);
  }
}
