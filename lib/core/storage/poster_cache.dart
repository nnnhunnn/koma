import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'app_paths.dart';

/// Bounded LRU disk cache for TMDB posters and backdrops.
/// Prevents unbounded storage growth on phones and laptops.
class PosterCache {
  PosterCache({this.maxBytes = 500 * 1024 * 1024});

  int maxBytes;

  Future<File?> getOrFetch(String url) async {
    if (url.isEmpty) return null;
    final key = sha1.convert(utf8.encode(url)).toString();
    final dir = AppPaths.instance.posterCacheDir;
    final file = File(p.join(dir.path, '$key.img'));

    if (await file.exists()) {
      // Touch modified timestamp for LRU tracking.
      try {
        await file.setLastModified(DateTime.now());
      } catch (_) {}
      return file;
    }

    try {
      final response = await http.get(Uri.parse(url)).timeout(
            const Duration(seconds: 12),
          );
      if (response.statusCode == 200 && response.bodyBytes.isNotEmpty) {
        await file.writeAsBytes(response.bodyBytes, flush: true);
        // Run async eviction without blocking UI.
        evictIfNeeded();
        return file;
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  Future<int> currentSizeBytes() async {
    final dir = AppPaths.instance.posterCacheDir;
    if (!await dir.exists()) return 0;
    int total = 0;
    await for (final entity in dir.list(followLinks: false)) {
      if (entity is File) {
        total += await entity.length();
      }
    }
    return total;
  }

  Future<void> evictIfNeeded() async {
    final dir = AppPaths.instance.posterCacheDir;
    if (!await dir.exists()) return;
    final entries = <(File, DateTime, int)>[];
    int total = 0;

    await for (final entity in dir.list(followLinks: false)) {
      if (entity is File) {
        final stat = await entity.stat();
        entries.add((entity, stat.modified, stat.size));
        total += stat.size;
      }
    }

    if (total <= maxBytes) return;

    // Sort oldest modified first (LRU) and delete until under 85% budget.
    entries.sort((a, b) => a.$2.compareTo(b.$2));
    final target = (maxBytes * 0.85).round();
    for (final item in entries) {
      if (total <= target) break;
      try {
        await item.$1.delete();
        total -= item.$3;
      } catch (_) {}
    }
  }

  Future<void> clearAll() async {
    final dir = AppPaths.instance.posterCacheDir;
    if (!await dir.exists()) return;
    await for (final entity in dir.list(followLinks: false)) {
      try {
        await entity.delete(recursive: true);
      } catch (_) {}
    }
  }
}
