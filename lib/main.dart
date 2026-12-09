import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'core/app_controller.dart';
import 'core/database/media_database.dart';
import 'core/proxy/local_stream_proxy.dart';
import 'core/storage/app_paths.dart';
import 'core/storage/poster_cache.dart';
import 'core/theme/koma_theme.dart';
import 'ui/app_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();

  await AppPaths.initialize();
  await MediaDatabase.initialize();

  final proxy = LocalStreamProxy();
  await proxy.start();

  final controller = AppController(
    proxy: proxy,
    posterCache: PosterCache(),
  );
  await controller.loadInitialState();

  runApp(KomaApp(controller: controller));
}

class KomaApp extends StatelessWidget {
  const KomaApp({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        return MaterialApp(
          title: 'KOMA',
          debugShowCheckedModeBanner: false,
          themeMode: controller.themeMode,
          theme: KomaTheme.light(),
          darkTheme: KomaTheme.dark(),
          home: AppShell(controller: controller),
        );
      },
    );
  }
}
