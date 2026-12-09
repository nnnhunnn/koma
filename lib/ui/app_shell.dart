import 'package:flutter/material.dart';
import '../core/app_controller.dart';
import '../core/theme/koma_theme.dart';
import 'screens/files_screen.dart';
import 'screens/library_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/sources_screen.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.controller});

  final AppController controller;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 760;
    final pages = [
      LibraryScreen(controller: widget.controller),
      FilesScreen(controller: widget.controller),
      SourcesScreen(controller: widget.controller),
      SettingsScreen(controller: widget.controller),
    ];

    if (isWide) {
      return Scaffold(
        body: Row(
          children: [
            Container(
              width: 210,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerLow,
                border: Border(
                  right: BorderSide(
                    color: Theme.of(context).colorScheme.outline,
                    width: 1,
                  ),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('KOMA',
                            style: KomaTheme.serifDisplay(context, size: 28)),
                        const SizedBox(height: 2),
                        Text('間・駒 PLAYER',
                            style: KomaTheme.monoMetric(context, size: 10)),
                      ],
                    ),
                  ),
                  const Divider(),
                  const SizedBox(height: 12),
                  _navItem(context, 0, Icons.grid_view_outlined, 'Library'),
                  _navItem(context, 1, Icons.folder_outlined, 'Files'),
                  _navItem(context, 2, Icons.cloud_outlined, 'Sources'),
                  _navItem(context, 3, Icons.tune, 'Settings'),
                ],
              ),
            ),
            Expanded(child: pages[_index]),
          ],
        ),
      );
    }

    return Scaffold(
      body: SafeArea(child: pages[_index]),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(
              color: Theme.of(context).colorScheme.outline,
              width: 1,
            ),
          ),
        ),
        child: NavigationBar(
          height: 64,
          selectedIndex: _index,
          onDestinationSelected: (i) => setState(() => _index = i),
          destinations: const [
            NavigationDestination(
                icon: Icon(Icons.grid_view_outlined), label: 'Library'),
            NavigationDestination(
                icon: Icon(Icons.folder_outlined), label: 'Files'),
            NavigationDestination(
                icon: Icon(Icons.cloud_outlined), label: 'Sources'),
            NavigationDestination(icon: Icon(Icons.tune), label: 'Settings'),
          ],
        ),
      ),
    );
  }

  Widget _navItem(BuildContext context, int idx, IconData icon, String label) {
    final active = _index == idx;
    final color = active
        ? Theme.of(context).colorScheme.primary
        : Theme.of(context).colorScheme.onSurfaceVariant;

    return InkWell(
      onTap: () => setState(() => _index = idx),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 13),
        decoration: BoxDecoration(
          border: Border(
            left: BorderSide(
              color: active ? color : Colors.transparent,
              width: 2,
            ),
          ),
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 12),
            Text(
              label,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: active
                        ? Theme.of(context).colorScheme.onSurface
                        : color,
                    fontWeight: active ? FontWeight.w500 : FontWeight.w400,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}
