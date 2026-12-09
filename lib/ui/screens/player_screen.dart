import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/app_controller.dart';
import '../../core/database/media_database.dart';
import '../../core/player/mpv_player_engine.dart';
import '../../core/player/player_engine.dart';
import '../../core/theme/koma_theme.dart';
import '../../core/vfs/media_node.dart';

/// Dieter Rams functionalist cinema player.
///
/// Architectural note:
/// The video surface is strictly isolated as the bottom stack layer via
/// `engine.buildVideoSurface()` so Phase 2 can swap it to a 10-bit native HDR
/// view without rewriting a single HUD widget or gesture handler.
class PlayerScreen extends StatefulWidget {
  const PlayerScreen({
    super.key,
    required this.controller,
    required this.title,
    required this.node,
    this.startPosition = Duration.zero,
  });

  final AppController controller;
  final String title;
  final MediaNode node;
  final Duration startPosition;

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> with WidgetsBindingObserver {
  final PlayerEngine _engine = MpvPlayerEngine();
  final FocusNode _focusNode = FocusNode();

  bool _hudVisible = true;
  bool _showTechHud = false;
  Timer? _hideTimer;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _boot();
  }

  Future<void> _boot() async {
    try {
      await _engine.initialize();
      final prepared = await widget.controller.preparePlayback(widget.node);
      await _engine.open(
        prepared.uri,
        startPosition: widget.startPosition,
        externalSubtitles: prepared.subtitles,
      );
      _scheduleHudHide();
    } catch (e) {
      if (mounted) {
        setState(() => _errorMessage = e.toString());
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _engine.pause();
      _persistProgress();
    }
  }

  Future<void> _persistProgress() async {
    final snap = _engine.currentState;
    if (snap.duration.inSeconds <= 0) return;
    await MediaDatabase.instance.updatePlaybackProgress(
      sourceId: widget.node.sourceId,
      nodeId: widget.node.nodeId,
      positionSeconds: snap.position.inSeconds,
      durationSeconds: snap.duration.inSeconds,
      resolution: snap.probeInfo?.resolutionLabel,
      hdrType: snap.probeInfo?.hdrType,
      videoCodec: snap.probeInfo?.videoCodec,
      audioCodec: snap.probeInfo?.audioCodec,
    );
  }

  void _scheduleHudHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && _engine.currentState.isPlaying) {
        setState(() => _hudVisible = false);
      }
    });
  }

  void _toggleHud() {
    setState(() => _hudVisible = !_hudVisible);
    if (_hudVisible) _scheduleHudHide();
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final snap = _engine.currentState;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.space:
        _engine.playOrPause();
        _scheduleHudHide();
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowRight:
        _engine.seek(snap.position + const Duration(seconds: 10));
        _scheduleHudHide();
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowLeft:
        final target = snap.position - const Duration(seconds: 10);
        _engine.seek(target.isNegative ? Duration.zero : target);
        _scheduleHudHide();
        return KeyEventResult.handled;
      case LogicalKeyboardKey.escape:
        Navigator.of(context).maybePop();
        return KeyEventResult.handled;
      default:
        return KeyEventResult.ignored;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _hideTimer?.cancel();
    _persistProgress();
    _engine.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: _handleKey,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // Layer 1: Pluggable video surface (SDR Texture in V1, 10-bit HDR in Phase 2)
            GestureDetector(
              onTap: _toggleHud,
              onDoubleTap: _engine.playOrPause,
              onLongPressStart: (_) => _engine.setRate(2.0),
              onLongPressEnd: (_) => _engine.setRate(1.0),
              child: _engine.buildVideoSurface(),
            ),

            // Layer 2: Error state if stream failed
            if (_errorMessage != null)
              Center(
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: KomaColors.sumiSurface,
                    border: Border.all(color: KomaColors.sumiHairline),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('PLAYBACK ERROR',
                          style: KomaTheme.monoMetric(context,
                              color: KomaColors.signalOrange)),
                      const SizedBox(height: 12),
                      Text(_errorMessage!,
                          style: const TextStyle(color: KomaColors.sumiInkPrimary)),
                      const SizedBox(height: 16),
                      OutlinedButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('RETURN'),
                      ),
                    ],
                  ),
                ),
              ),

            // Layer 3: Functionalist Bauhaus HUD overlay
            StreamBuilder<PlaybackSnapshot>(
              stream: _engine.stateStream,
              initialData: _engine.currentState,
              builder: (context, snapshot) {
                final snap = snapshot.data ?? const PlaybackSnapshot();
                return IgnorePointer(
                  ignoring: !_hudVisible,
                  child: AnimatedOpacity(
                    opacity: _hudVisible ? 1.0 : 0.0,
                    duration: const Duration(milliseconds: 180),
                    child: _buildHud(context, snap),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHud(BuildContext context, PlaybackSnapshot snap) {
    final totalMs = snap.duration.inMilliseconds.clamp(1, 1 << 30);
    final posMs = snap.position.inMilliseconds.clamp(0, totalMs);

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xB8000000),
            Colors.transparent,
            Colors.transparent,
            Color(0xD9000000),
          ],
          stops: [0.0, 0.22, 0.72, 1.0],
        ),
      ),
      child: SafeArea(
        child: Column(
          children: [
            // Top bar
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back, color: KomaColors.sumiInkPrimary),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KomaTheme.serifDisplay(context, size: 22)
                          .copyWith(color: KomaColors.sumiInkPrimary),
                    ),
                  ),
                  _pillBadge(
                    widget.node.sourceType == SourceType.local ? 'LOCAL' : 'PROXY',
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'Technical HUD',
                    icon: Icon(
                      Icons.tune,
                      color: _showTechHud
                          ? KomaColors.signalOrange
                          : KomaColors.sumiInkSecondary,
                    ),
                    onPressed: () => setState(() => _showTechHud = !_showTechHud),
                  ),
                ],
              ),
            ),

            if (_showTechHud && snap.probeInfo != null)
              Align(
                alignment: Alignment.topRight,
                child: Container(
                  margin: const EdgeInsets.only(right: 24),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xCC121210),
                    border: Border.all(color: KomaColors.sumiHairline),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${snap.probeInfo!.width ?? 0}x${snap.probeInfo!.height ?? 0} · ${snap.probeInfo!.videoCodec ?? 'HW'}',
                        style: KomaTheme.monoMetric(context, size: 11),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'AUDIO ${snap.probeInfo!.audioCodec ?? 'PCM'} · STEREO DOWNMIX',
                        style: KomaTheme.monoMetric(context, size: 11),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        snap.probeInfo!.hdrType != null
                            ? '${snap.probeInfo!.hdrType} -> SDR TONE MAP (BT.2446A)'
                            : 'SDR NATIVE',
                        style: KomaTheme.monoMetric(
                          context,
                          size: 11,
                          color: KomaColors.signalOrange,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            const Spacer(),

            if (snap.isBuffering)
              const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 1.5,
                  color: KomaColors.signalOrange,
                ),
              ),

            const Spacer(),

            // Bottom precision control deck
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
              child: Column(
                children: [
                  SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 2.0,
                      activeTrackColor: KomaColors.signalOrange,
                      inactiveTrackColor: const Color(0x55ECE9E2),
                      thumbColor: KomaColors.signalOrange,
                      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
                      overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                    ),
                    child: Slider(
                      value: posMs.toDouble(),
                      max: totalMs.toDouble(),
                      onChanged: (v) {
                        _engine.seek(Duration(milliseconds: v.round()));
                        _scheduleHudHide();
                      },
                    ),
                  ),
                  Row(
                    children: [
                      IconButton(
                        icon: Icon(
                          snap.isPlaying ? Icons.pause : Icons.play_arrow,
                          color: KomaColors.sumiInkPrimary,
                        ),
                        onPressed: () {
                          _engine.playOrPause();
                          _scheduleHudHide();
                        },
                      ),
                      IconButton(
                        icon: const Icon(Icons.replay_10, color: KomaColors.sumiInkSecondary),
                        onPressed: () {
                          final t = snap.position - const Duration(seconds: 10);
                          _engine.seek(t.isNegative ? Duration.zero : t);
                        },
                      ),
                      IconButton(
                        icon: const Icon(Icons.forward_10, color: KomaColors.sumiInkSecondary),
                        onPressed: () =>
                            _engine.seek(snap.position + const Duration(seconds: 10)),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${_fmt(snap.position)} / ${_fmt(snap.duration)}',
                        style: KomaTheme.monoMetric(
                          context,
                          size: 12,
                          color: KomaColors.sumiInkPrimary,
                        ),
                      ),
                      const Spacer(),
                      TextButton(
                        onPressed: () =>
                            _engine.setDialogueNormalization(!snap.dialogueNormEnabled),
                        child: Text(
                          snap.dialogueNormEnabled ? 'VOICE+' : 'VOICE',
                          style: KomaTheme.monoMetric(
                            context,
                            size: 11,
                            color: snap.dialogueNormEnabled
                                ? KomaColors.signalOrange
                                : KomaColors.sumiInkSecondary,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          final next = snap.rate >= 2.0 ? 1.0 : snap.rate + 0.25;
                          _engine.setRate(next);
                        },
                        child: Text(
                          '${snap.rate.toStringAsFixed(2)}x',
                          style: KomaTheme.monoMetric(context, size: 11),
                        ),
                      ),
                      if (snap.audioTracks.isNotEmpty)
                        IconButton(
                          tooltip: 'Audio Tracks',
                          icon: const Icon(Icons.audiotrack_outlined,
                              size: 18, color: KomaColors.sumiInkSecondary),
                          onPressed: () => _pickTrack(
                            context,
                            title: 'AUDIO TRACK',
                            tracks: snap.audioTracks,
                            activeId: snap.activeAudioTrackId,
                            onSelected: (id) => id != null ? _engine.setAudioTrack(id) : null,
                          ),
                        ),
                      if (snap.subtitleTracks.isNotEmpty)
                        IconButton(
                          tooltip: 'Subtitles',
                          icon: const Icon(Icons.subtitles_outlined,
                              size: 18, color: KomaColors.sumiInkSecondary),
                          onPressed: () => _pickTrack(
                            context,
                            title: 'SUBTITLE TRACK',
                            tracks: snap.subtitleTracks,
                            activeId: snap.activeSubtitleTrackId,
                            allowOff: true,
                            onSelected: _engine.setSubtitleTrack,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pillBadge(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        border: Border.all(color: KomaColors.sumiHairline),
      ),
      child: Text(label, style: KomaTheme.monoMetric(context, size: 10)),
    );
  }

  void _pickTrack(
    BuildContext context, {
    required String title,
    required List<MediaTrack> tracks,
    required String? activeId,
    required void Function(String?) onSelected,
    bool allowOff = false,
  }) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: KomaColors.sumiSurface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(20),
          children: [
            Text(title, style: KomaTheme.monoMetric(ctx, size: 11)),
            const Divider(height: 24),
            if (allowOff)
              ListTile(
                title: const Text('Off'),
                trailing: activeId == null
                    ? const Icon(Icons.check, color: KomaColors.signalOrange, size: 16)
                    : null,
                onTap: () {
                  onSelected(null);
                  Navigator.pop(ctx);
                },
              ),
            for (final t in tracks)
              ListTile(
                title: Text(t.title),
                subtitle: t.language != null ? Text(t.language!) : null,
                trailing: t.id == activeId
                    ? const Icon(Icons.check, color: KomaColors.signalOrange, size: 16)
                    : null,
                onTap: () {
                  onSelected(t.id);
                  Navigator.pop(ctx);
                },
              ),
          ],
        ),
      ),
    );
  }

  String _fmt(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '${h.toString().padLeft(2, '0')}:$m:$s' : '$m:$s';
  }
}
