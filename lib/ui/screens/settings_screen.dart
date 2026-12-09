import 'package:flutter/material.dart';
import '../../core/app_controller.dart';
import '../../core/storage/app_paths.dart';
import '../../core/theme/koma_theme.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.controller});

  final AppController controller;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _keyCtrl;
  late final TextEditingController _apiCtrl;
  late final TextEditingController _imgCtrl;
  int _cacheBytes = 0;

  @override
  void initState() {
    super.initState();
    _keyCtrl = TextEditingController(text: widget.controller.tmdbApiKey);
    _apiCtrl = TextEditingController(text: widget.controller.tmdbApiBaseUrl);
    _imgCtrl = TextEditingController(text: widget.controller.tmdbImageBaseUrl);
    _loadCacheSize();
  }

  Future<void> _loadCacheSize() async {
    final bytes = await widget.controller.posterCache.currentSizeBytes();
    if (mounted) setState(() => _cacheBytes = bytes);
  }

  @override
  void dispose() {
    _keyCtrl.dispose();
    _apiCtrl.dispose();
    _imgCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final paths = AppPaths.instance;
    final cacheMb = (_cacheBytes / (1024 * 1024)).toStringAsFixed(1);

    return ListView(
      padding: const EdgeInsets.all(32),
      children: [
        Text('CONFIGURATION', style: KomaTheme.monoMetric(context, size: 11)),
        const SizedBox(height: 6),
        Text('Settings', style: KomaTheme.serifDisplay(context, size: 36)),
        const Divider(height: 36),

        // Theme
        Text('APPEARANCE', style: KomaTheme.monoMetric(context, size: 11)),
        const SizedBox(height: 12),
        SegmentedButton<ThemeMode>(
          segments: const [
            ButtonSegment(value: ThemeMode.dark, label: Text('Sumi Dark')),
            ButtonSegment(value: ThemeMode.light, label: Text('Washi Light')),
          ],
          selected: {widget.controller.themeMode},
          onSelectionChanged: (s) => widget.controller.setThemeMode(s.first),
        ),
        const Divider(height: 40),

        // TMDB & Proxy
        Text('TMDB SCRAPER & PROXY',
            style: KomaTheme.monoMetric(context, size: 11)),
        const SizedBox(height: 12),
        TextField(
          controller: _keyCtrl,
          decoration: const InputDecoration(labelText: 'TMDB API Key (v3)'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _apiCtrl,
          decoration:
              const InputDecoration(labelText: 'TMDB API Base URL (Proxy)'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _imgCtrl,
          decoration:
              const InputDecoration(labelText: 'TMDB Image Base URL (Proxy)'),
        ),
        const SizedBox(height: 14),
        Align(
          alignment: Alignment.centerLeft,
          child: ElevatedButton(
            onPressed: () async {
              await widget.controller.saveTmdbConfig(
                apiKey: _keyCtrl.text,
                apiBase: _apiCtrl.text,
                imageBase: _imgCtrl.text,
              );
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('TMDB configuration saved.')),
                );
              }
            },
            child: const Text('Save TMDB Settings'),
          ),
        ),
        const Divider(height: 40),

        // Storage Hygiene
        Text('STORAGE HYGIENE (ZERO POLLUTION)',
            style: KomaTheme.monoMetric(context, size: 11)),
        const SizedBox(height: 12),
        Text(
          'MODE: ${paths.isPortableMode ? 'WINDOWS PORTABLE' : 'SANDBOXED APP SUPPORT'}',
          style: KomaTheme.monoMetric(context, size: 11),
        ),
        const SizedBox(height: 6),
        Text(
          'DATA: ${paths.dataDir.path}',
          style: KomaTheme.monoMetric(context, size: 11),
        ),
        const SizedBox(height: 6),
        Text(
          'POSTER CACHE: $cacheMb MB / ${(widget.controller.posterCache.maxBytes / (1024 * 1024)).round()} MB',
          style: KomaTheme.monoMetric(context, size: 11),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 12,
          children: [
            OutlinedButton(
              onPressed: () async {
                await widget.controller.posterCache.clearAll();
                await _loadCacheSize();
              },
              child: const Text('Clear Poster Cache'),
            ),
            OutlinedButton(
              onPressed: () => widget.controller.setCacheLimitMb(300),
              child: const Text('Cap 300 MB'),
            ),
            OutlinedButton(
              onPressed: () => widget.controller.setCacheLimitMb(500),
              child: const Text('Cap 500 MB'),
            ),
          ],
        ),
      ],
    );
  }
}
