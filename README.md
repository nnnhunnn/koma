# KOMA (間・駒) — Cross-Platform Local & Cloud Media Player

A cross-platform media player for **Windows, iOS, and Android** combining instant local playback with cloud-drive mounting and metadata scraping.

## Design Philosophy

- **Bauhaus & Dieter Rams Functionalism** (*Weniger, aber besser*): Strict 8pt geometric grid, crisp `1px` hairlines, restrained 2px radii, zero decorative shadows, and a single functional accent (**Braun Signal Orange `#D9531E`**) reserved strictly for active playheads and primary state.
- **Japanese Zen Minimalism (*Ma* / 間)**: Generous negative space, calm **Sumi Dark** (cinema default) and **Washi Light** (daytime library) palettes, zero visual clutter.
- **Classical Typography & Craft**: Editorial serif display titles (`Cormorant Garamond` / `Noto Serif SC`) paired with crisp sans-serif UI text and tabular monospace (`JetBrains Mono`) for timecodes, resolutions, and file metrics.

## Architecture Highlights

1. **Zero-Pollution Storage (`lib/core/storage/app_paths.dart`)**
   - **Never writes `.nfo` or `.jpg` into your media folders or cloud drives.**
   - **Windows Portable Mode**: Place an empty file named `portable` beside `koma_player.exe` to store all databases, configs, and poster caches inside `./data/`. Deleting the folder removes 100% of traces.
   - **Bounded LRU Poster Cache**: Default 500 MB cap with automatic eviction and one-click purge.

2. **Future-Proof HDR Evolution Path (`lib/core/player/`)**
   - All UI and playback controls depend strictly on the abstract `PlayerEngine` interface, never directly on `media_kit`.
   - **V1**: Hardware-accelerated decoding (`hwdec=auto-safe`) + `libmpv` SDR tone-mapping (`tone-mapping=bt.2446a`) so 4K HDR files render with natural colors on SDR displays, plus stereo downmix + optional dialogue normalization.
   - **Phase 2 (True HDR)**: Swap only the `buildVideoSurface()` layer from Flutter Texture to a native 10-bit surface (`DXGI_FORMAT_R10G10B10A2` on Windows, `CAMetalLayer` EDR on iOS, HDR `SurfaceView` on Android) and toggle `target-colorspace-hint=yes` in `MpvPlayerEngine`. Metadata columns (`hdr_type`, `bit_depth`, `color_space`) are already built into SQLite.

3. **Dual-Track Playback & Dual-Speed Scraping**
   - **Local files**: Direct path pass-through to `libmpv` for instant start, plus automatic sibling subtitle discovery (`.srt`, `.ass`, `.vtt`).
   - **Cloud / WebDAV**: Routed through `LocalStreamProxy` (`127.0.0.1:<ephemeral_port>`) supporting HTTP Range seeking, custom header injection, and transparent 401/403 expired-link refresh.
   - **Anti-Rate-Limit Cloud Scraping**: Cloud sources are rate-limited with strict concurrency (1–2 workers + jitter) and **zero video downloads** during scraping (filename + TMDB only; exact resolution/codec/HDR tags are backfilled lazily when you play the file).

## Quick Start

```bash
# 1. Generate platform runners (Windows / iOS / Android) in this directory
flutter create --platforms=windows,ios,android .

# 2. Fetch packages
flutter pub get

# 3. Run on your target device
flutter run -d windows
# or: flutter run -d android / flutter run -d ios
```

## Project Layout

```text
lib/
├── main.dart
├── core/
│   ├── database/media_database.dart     # SQLite schema (movies, episodes, media_files, scan_queue)
│   ├── player/
│   │   ├── player_engine.dart           # Abstract PlayerEngine & HDR config contract
│   │   └── mpv_player_engine.dart       # libmpv implementation (SDR tone-map + lazy probe)
│   ├── proxy/local_stream_proxy.dart    # Localhost HTTP Range proxy with auto-refresh
│   ├── scraper/
│   │   ├── filename_parser.dart         # Pure Dart media filename parser
│   │   └── tmdb_scraper.dart            # Dual-speed local/cloud TMDB scraper
│   ├── storage/
│   │   ├── app_paths.dart               # Zero-pollution paths & Windows Portable mode
│   │   └── poster_cache.dart            # Bounded LRU disk poster cache
│   ├── theme/koma_theme.dart            # Bauhaus + Zen + Classical Typography design system
│   └── vfs/
│       ├── media_node.dart              # Dual-mode node (Path + Native file_id)
│       ├── media_source.dart            # MediaSource & CloudDriveProvider contracts
│       ├── local_media_source.dart      # Local filesystem source
│       ├── webdav_media_source.dart     # WebDAV (Alist/OpenList/NAS) source
│       └── cloud_provider_stub.dart     # Drop-in template for native cloud drives
└── ui/
    ├── app_shell.dart                   # Responsive Desktop Rail / Mobile Bar shell
    └── screens/
        ├── library_screen.dart          # Editorial Zen poster wall & multi-version sheet
        ├── files_screen.dart            # Instant local player & directory browser
        ├── player_screen.dart           # Dieter Rams cinema HUD & gesture/keyboard controls
        ├── sources_screen.dart          # Mount local folders / WebDAV & trigger scans
        └── settings_screen.dart         # Theme, TMDB proxy, storage & LRU cache controls
```

## One-Click Cloud Build via GitHub Actions (No Local SDK Needed)

This repository includes `.github/workflows/build.yml` to build Windows, Android, and iOS automatically in the cloud:

1. Create a new GitHub repository (Public = unlimited free; Private = free within GitHub's monthly allowance).
2. Upload/push the contents of `koma_player/` (including `.github/workflows/build.yml`) to the `main` branch.
3. Open the **Actions** tab -> select **Build KOMA (Windows / Android / iOS)** -> click **Run workflow**.
4. Wait ~10 minutes and download the built artifacts directly from the workflow summary:
   - `KOMA-Windows-x64-Portable.zip` (unzip and run `koma_player.exe`, Portable Mode pre-enabled)
   - `KOMA-Android-arm64.apk` (install directly on Android)
   - `KOMA-iOS-Unsigned.ipa` (sideload with AltStore / SideStore / TrollStore)

