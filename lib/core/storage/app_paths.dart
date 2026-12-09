import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Strict zero-pollution path manager.
///
/// Guarantees:
/// - Never writes .nfo, .jpg, or temp files into user media directories.
/// - On Windows, automatically enters Portable Mode if a `portable` file sits
///   beside the executable, storing everything under `./data/`.
/// - On iOS & Android, strictly confines data to private App Support & Caches.
class AppPaths {
  AppPaths._({
    required this.dataDir,
    required this.cacheDir,
    required this.isPortableMode,
  });

  final Directory dataDir;
  final Directory cacheDir;
  final bool isPortableMode;

  static AppPaths? _instance;
  static AppPaths get instance {
    final i = _instance;
    if (i == null) {
      throw StateError('AppPaths.initialize() must be called before access.');
    }
    return i;
  }

  String get databasePath => p.join(dataDir.path, 'koma_library.db');
  Directory get posterCacheDir => Directory(p.join(cacheDir.path, 'posters'));

  static Future<AppPaths> initialize() async {
    if (_instance != null) return _instance!;

    bool portable = false;
    late Directory dataDir;
    late Directory cacheDir;

    if (Platform.isWindows) {
      final exeDir = File(Platform.resolvedExecutable).parent;
      final marker = File(p.join(exeDir.path, 'portable'));
      if (await marker.exists()) {
        portable = true;
        dataDir = Directory(p.join(exeDir.path, 'data', 'db'));
        cacheDir = Directory(p.join(exeDir.path, 'data', 'cache'));
      } else {
        final support = await getApplicationSupportDirectory();
        dataDir = Directory(p.join(support.path, 'data'));
        cacheDir = Directory(p.join(support.path, 'cache'));
      }
    } else {
      final support = await getApplicationSupportDirectory();
      final tempCache = await getTemporaryDirectory();
      dataDir = Directory(p.join(support.path, 'koma_data'));
      cacheDir = Directory(p.join(tempCache.path, 'koma_cache'));
    }

    await dataDir.create(recursive: true);
    await cacheDir.create(recursive: true);
    final instance = AppPaths._(
      dataDir: dataDir,
      cacheDir: cacheDir,
      isPortableMode: portable,
    );
    await instance.posterCacheDir.create(recursive: true);
    _instance = instance;
    return instance;
  }
}
