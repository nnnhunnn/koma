import 'package:flutter/widgets.dart';

/// Reserved rendering pipeline mode for Phase 2 true HDR support.
enum VideoSurfaceMode {
  /// V1 default: Flutter texture + libmpv SDR tone-mapping (bt.2446a).
  flutterTextureSdr,

  /// Phase 2 path: Native 10-bit PlatformView / Swapchain (DXGI / CAMetalLayer EDR / Android HDR SurfaceView).
  nativePlatformViewHdr,
}

class HdrRenderingConfig {
  const HdrRenderingConfig({
    this.surfaceMode = VideoSurfaceMode.flutterTextureSdr,
    this.toneMappingAlgorithm = 'bt.2446a',
    this.enablePassthroughHdr = false,
  });

  final VideoSurfaceMode surfaceMode;
  final String toneMappingAlgorithm;
  final bool enablePassthroughHdr;
}

class MediaTrack {
  const MediaTrack({
    required this.id,
    required this.title,
    this.language,
  });

  final String id;
  final String title;
  final String? language;
}

/// Exact technical metadata read lazily from the decoder upon playback start.
/// Backfilled into SQLite so cloud scraping stays strictly zero-download.
class MediaProbeInfo {
  const MediaProbeInfo({
    this.width,
    this.height,
    this.videoCodec,
    this.audioCodec,
    this.hdrType,
    this.bitDepth,
    this.durationSeconds,
  });

  final int? width;
  final int? height;
  final String? videoCodec;
  final String? audioCodec;
  final String? hdrType;
  final int? bitDepth;
  final int? durationSeconds;

  String get resolutionLabel {
    final h = height ?? 0;
    if (h >= 2000) return '4K';
    if (h >= 1000) return '1080P';
    if (h >= 700) return '720P';
    return h > 0 ? '${h}P' : '';
  }
}

class PlaybackSnapshot {
  const PlaybackSnapshot({
    this.isPlaying = false,
    this.isBuffering = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.rate = 1.0,
    this.volume = 100.0,
    this.dialogueNormEnabled = false,
    this.audioTracks = const [],
    this.subtitleTracks = const [],
    this.activeAudioTrackId,
    this.activeSubtitleTrackId,
    this.probeInfo,
  });

  final bool isPlaying;
  final bool isBuffering;
  final Duration position;
  final Duration duration;
  final double rate;
  final double volume;
  final bool dialogueNormEnabled;
  final List<MediaTrack> audioTracks;
  final List<MediaTrack> subtitleTracks;
  final String? activeAudioTrackId;
  final String? activeSubtitleTrackId;
  final MediaProbeInfo? probeInfo;
}

/// Abstract playback engine contract.
///
/// Keeping all UI controls coupled strictly to this interface allows future
/// replacement of the video surface or backend (e.g., native AVSampleBufferDisplayLayer
/// or libmpv gpu-next 10-bit HDR swapchain) without touching UI or library logic.
abstract class PlayerEngine {
  Stream<PlaybackSnapshot> get stateStream;
  PlaybackSnapshot get currentState;

  Future<void> initialize({HdrRenderingConfig hdrConfig = const HdrRenderingConfig()});
  Future<void> open(String uriOrPath, {Duration? startPosition, List<String> externalSubtitles = const []});
  Future<void> playOrPause();
  Future<void> pause();
  Future<void> seek(Duration position);
  Future<void> setRate(double rate);
  Future<void> setVolume(double volume);
  Future<void> setAudioTrack(String trackId);
  Future<void> setSubtitleTrack(String? trackId);
  Future<void> setDialogueNormalization(bool enabled);

  /// Pluggable video surface widget rendered beneath the Bauhaus HUD overlay.
  Widget buildVideoSurface({BoxFit fit = BoxFit.contain});

  Future<void> dispose();
}
