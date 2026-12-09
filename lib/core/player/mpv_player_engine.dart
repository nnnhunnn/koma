import 'dart:async';
import 'dart:io';
import 'package:flutter/widgets.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'player_engine.dart';

/// Concrete libmpv implementation via media_kit.
///
/// V1 behavior:
/// - Hardware decoding enabled (`hwdec=auto-safe`) across Windows/iOS/Android.
/// - HDR sources are tone-mapped cleanly to SDR (`tone-mapping=bt.2446a`) so
///   4K HDR files never look washed out.
/// - Multi-channel audio is downmixed cleanly to stereo PCM, with optional
///   dynamic range / dialogue normalization (`dynaudnorm`).
/// - Platform-tuned memory cache (64 MB mobile / 150 MB Windows) to stay lean.
class MpvPlayerEngine extends PlayerEngine {
  late final Player _player;
  late final VideoController _videoController;
  final _stateController = StreamController<PlaybackSnapshot>.broadcast();
  final List<StreamSubscription<dynamic>> _subs = [];

  PlaybackSnapshot _snapshot = const PlaybackSnapshot();
  bool _initialized = false;
  bool _dialogueNorm = false;

  @override
  Stream<PlaybackSnapshot> get stateStream => _stateController.stream;

  @override
  PlaybackSnapshot get currentState => _snapshot;

  @override
  Future<void> initialize({
    HdrRenderingConfig hdrConfig = const HdrRenderingConfig(),
  }) async {
    if (_initialized) return;

    final maxCacheBytes =
        Platform.isWindows ? 150 * 1024 * 1024 : 64 * 1024 * 1024;

    _player = Player(
      configuration: PlayerConfiguration(
        bufferSize: maxCacheBytes,
        title: 'KOMA',
      ),
    );

    // Apply low-level mpv properties for SDR tone-mapping, stereo downmix,
    // and clean HDR evolution hooks.
    final native = _player.platform;
    if (native is NativePlayer) {
      await native.setProperty('hwdec', 'auto-safe');
      await native.setProperty('audio-channels', 'stereo');

      if (!hdrConfig.enablePassthroughHdr) {
        await native.setProperty('tone-mapping', hdrConfig.toneMappingAlgorithm);
        await native.setProperty('tone-mapping-mode', 'auto');
        await native.setProperty('target-colorspace-hint', 'no');
      } else {
        // Phase 2 HDR hook: pair with native 10-bit PlatformView surface.
        await native.setProperty('vo', 'gpu-next');
        await native.setProperty('target-colorspace-hint', 'yes');
      }
    }

    _videoController = VideoController(_player);
    _bindStreams();
    _initialized = true;
  }

  void _bindStreams() {
    _subs.addAll([
      _player.stream.playing.listen((v) => _emit(_copy(isPlaying: v))),
      _player.stream.buffering.listen((v) => _emit(_copy(isBuffering: v))),
      _player.stream.position.listen((v) => _emit(_copy(position: v))),
      _player.stream.duration.listen((v) {
        _emit(_copy(duration: v));
        if (v > Duration.zero) {
          _probeActiveMedia(v);
        }
      }),
      _player.stream.rate.listen((v) => _emit(_copy(rate: v))),
      _player.stream.volume.listen((v) => _emit(_copy(volume: v))),
      _player.stream.tracks.listen((tracks) {
        final audio = tracks.audio
            .where((t) => t.id != 'auto' && t.id != 'no')
            .map((t) => MediaTrack(
                  id: t.id,
                  title: t.title ?? t.language ?? 'Track ${t.id}',
                  language: t.language,
                ))
            .toList();
        final subs = tracks.subtitle
            .where((t) => t.id != 'auto' && t.id != 'no')
            .map((t) => MediaTrack(
                  id: t.id,
                  title: t.title ?? t.language ?? 'Sub ${t.id}',
                  language: t.language,
                ))
            .toList();
        _emit(_copy(audioTracks: audio, subtitleTracks: subs));
      }),
      _player.stream.track.listen((track) {
        _emit(_copy(
          activeAudioTrackId: track.audio.id,
          activeSubtitleTrackId:
              track.subtitle.id == 'no' ? null : track.subtitle.id,
        ));
      }),
    ]);
  }

  Future<void> _probeActiveMedia(Duration duration) async {
    final native = _player.platform;
    if (native is! NativePlayer) return;
    try {
      final w = int.tryParse(await native.getProperty('width'));
      final h = int.tryParse(await native.getProperty('height'));
      final vCodec = await native.getProperty('video-codec');
      final aCodec = await native.getProperty('audio-codec-name');
      final primaries = await native.getProperty('video-params/primaries');
      final gamma = await native.getProperty('video-params/gamma');

      String? hdrTag;
      if (gamma.contains('pq') || primaries.contains('bt.2020')) {
        hdrTag = 'HDR10';
      } else if (gamma.contains('hlg')) {
        hdrTag = 'HLG';
      }

      _emit(_copy(
        probeInfo: MediaProbeInfo(
          width: w,
          height: h,
          videoCodec: vCodec.isEmpty ? null : vCodec,
          audioCodec: aCodec.isEmpty ? null : aCodec,
          hdrType: hdrTag,
          durationSeconds: duration.inSeconds,
        ),
      ));
    } catch (_) {}
  }

  @override
  Future<void> open(
    String uriOrPath, {
    Duration? startPosition,
    List<String> externalSubtitles = const [],
  }) async {
    await _player.open(Media(uriOrPath), play: true);
    if (startPosition != null && startPosition > Duration.zero) {
      await _player.seek(startPosition);
    }
    for (final subPath in externalSubtitles) {
      await _player.setSubtitleTrack(SubtitleTrack.uri(subPath));
    }
  }

  @override
  Future<void> playOrPause() => _player.playOrPause();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> setRate(double rate) => _player.setRate(rate);

  @override
  Future<void> setVolume(double volume) => _player.setVolume(volume.clamp(0, 100));

  @override
  Future<void> setAudioTrack(String trackId) async {
    final target = _player.state.tracks.audio
        .where((t) => t.id == trackId)
        .firstOrNull;
    if (target != null) {
      await _player.setAudioTrack(target);
    }
  }

  @override
  Future<void> setSubtitleTrack(String? trackId) async {
    if (trackId == null) {
      await _player.setSubtitleTrack(SubtitleTrack.no());
      return;
    }
    final target = _player.state.tracks.subtitle
        .where((t) => t.id == trackId)
        .firstOrNull;
    if (target != null) {
      await _player.setSubtitleTrack(target);
    }
  }

  @override
  Future<void> setDialogueNormalization(bool enabled) async {
    _dialogueNorm = enabled;
    final native = _player.platform;
    if (native is NativePlayer) {
      await native.setProperty('af', enabled ? 'lavfi=[dynaudnorm=f=150:g=15]' : '');
    }
    _emit(_copy(dialogueNormEnabled: enabled));
  }

  @override
  Widget buildVideoSurface({BoxFit fit = BoxFit.contain}) {
    return Video(
      controller: _videoController,
      fit: fit,
      controls: NoVideoControls,
    );
  }

  PlaybackSnapshot _copy({
    bool? isPlaying,
    bool? isBuffering,
    Duration? position,
    Duration? duration,
    double? rate,
    double? volume,
    bool? dialogueNormEnabled,
    List<MediaTrack>? audioTracks,
    List<MediaTrack>? subtitleTracks,
    String? activeAudioTrackId,
    String? activeSubtitleTrackId,
    MediaProbeInfo? probeInfo,
  }) {
    return PlaybackSnapshot(
      isPlaying: isPlaying ?? _snapshot.isPlaying,
      isBuffering: isBuffering ?? _snapshot.isBuffering,
      position: position ?? _snapshot.position,
      duration: duration ?? _snapshot.duration,
      rate: rate ?? _snapshot.rate,
      volume: volume ?? _snapshot.volume,
      dialogueNormEnabled: dialogueNormEnabled ?? _dialogueNorm,
      audioTracks: audioTracks ?? _snapshot.audioTracks,
      subtitleTracks: subtitleTracks ?? _snapshot.subtitleTracks,
      activeAudioTrackId: activeAudioTrackId ?? _snapshot.activeAudioTrackId,
      activeSubtitleTrackId:
          activeSubtitleTrackId ?? _snapshot.activeSubtitleTrackId,
      probeInfo: probeInfo ?? _snapshot.probeInfo,
    );
  }

  void _emit(PlaybackSnapshot next) {
    _snapshot = next;
    if (!_stateController.isClosed) {
      _stateController.add(next);
    }
  }

  @override
  Future<void> dispose() async {
    for (final s in _subs) {
      await s.cancel();
    }
    await _stateController.close();
    if (_initialized) {
      await _player.dispose();
    }
  }
}
