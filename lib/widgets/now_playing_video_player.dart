import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';
import '../services/audio_player_service.dart';
import '../services/video_stream_service.dart';

class NowPlayingVideoPlayer extends StatefulWidget {
  final VideoStreamInfo videoInfo;
  final VoidCallback? onToggleFullscreen;

  const NowPlayingVideoPlayer({
    super.key,
    required this.videoInfo,
    this.onToggleFullscreen,
  });

  @override
  State<NowPlayingVideoPlayer> createState() => _NowPlayingVideoPlayerState();
}

class _NowPlayingVideoPlayerState extends State<NowPlayingVideoPlayer> {
  VideoPlayerController? _controller;
  bool _isInitialized = false;
  bool _hasError = false;
  String _errorMessage = '';
  StreamSubscription? _posSub;
  StreamSubscription? _stateSub;
  final AudioPlayerService _audioService = AudioPlayerService();
  bool _showControls = false;
  Timer? _hideControlsTimer;

  @override
  void initState() {
    super.initState();
    _initPlayer();
  }

  @override
  void didUpdateWidget(covariant NowPlayingVideoPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.videoInfo.videoUrl != widget.videoInfo.videoUrl) {
      _disposePlayer();
      _initPlayer();
    }
  }

  Future<void> _initPlayer() async {
    setState(() {
      _isInitialized = false;
      _hasError = false;
      _errorMessage = '';
    });

    try {
      final controller = VideoPlayerController.networkUrl(
        Uri.parse(widget.videoInfo.videoUrl),
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
      );

      _controller = controller;
      await controller.initialize();
      // Mute the video stream so primary high-fidelity lossless audio engine plays without echo
      await controller.setVolume(0.0);
      await controller.setLooping(false);

      if (!mounted) return;

      // Sync initial position with audio player
      final currentPos = _audioService.player.position;
      if (currentPos > Duration.zero) {
        await controller.seekTo(currentPos);
      }

      if (_audioService.player.playing) {
        await controller.play();
      }

      setState(() {
        _isInitialized = true;
      });

      // Synchronize video playback with audio player state
      _stateSub = _audioService.player.playerStateStream.listen((state) {
        if (!mounted || _controller == null || !_controller!.value.isInitialized) return;
        if (state.playing && !_controller!.value.isPlaying) {
          _controller!.play();
        } else if (!state.playing && _controller!.value.isPlaying) {
          _controller!.pause();
        }
      });

      // Drift correction: if video drift from audio position is > 500ms, gently seek
      _posSub = _audioService.player.positionStream.listen((audioPos) {
        if (!mounted || _controller == null || !_controller!.value.isInitialized) return;
        final videoPos = _controller!.value.position;
        final drift = (videoPos.inMilliseconds - audioPos.inMilliseconds).abs();
        if (drift > 600) {
          _controller!.seekTo(audioPos);
        }
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _hasError = true;
          _errorMessage = e.toString();
        });
      }
    }
  }

  void _disposePlayer() {
    _posSub?.cancel();
    _stateSub?.cancel();
    _hideControlsTimer?.cancel();
    _controller?.pause();
    _controller?.dispose();
    _controller = null;
  }

  @override
  void dispose() {
    _disposePlayer();
    super.dispose();
  }

  void _handleTap() {
    setState(() => _showControls = !_showControls);
    if (_showControls) {
      _hideControlsTimer?.cancel();
      _hideControlsTimer = Timer(const Duration(seconds: 3), () {
        if (mounted) setState(() => _showControls = false);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_hasError) {
      return Container(
        color: const Color(0xFF181818),
        padding: const EdgeInsets.all(20),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.videocam_off_outlined, color: Colors.white38, size: 40),
              const SizedBox(height: 12),
              const Text(
                "Video unavailable",
                style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(
                _errorMessage.isNotEmpty ? _errorMessage : "Could not load video stream",
                style: const TextStyle(color: Colors.white38, fontSize: 11),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: _initPlayer,
                child: const Text("Retry", style: TextStyle(color: Color(0xFF1ED760), fontSize: 13)),
              ),
            ],
          ),
        ),
      );
    }

    if (!_isInitialized || _controller == null) {
      return Container(
        color: const Color(0xFF121212),
        child: const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 32,
                height: 32,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF1ED760)),
                ),
              ),
              SizedBox(height: 12),
              Text(
                "Loading video stream...",
                style: TextStyle(color: Colors.white54, fontSize: 12),
              ),
            ],
          ),
        ),
      );
    }

    return GestureDetector(
      onTap: _handleTap,
      child: Stack(
        alignment: Alignment.center,
        fit: StackFit.expand,
        children: [
          // Video Surface
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: FittedBox(
              fit: BoxFit.cover,
              clipBehavior: Clip.hardEdge,
              child: SizedBox(
                width: _controller!.value.size.width > 0 ? _controller!.value.size.width : 1280,
                height: _controller!.value.size.height > 0 ? _controller!.value.size.height : 720,
                child: VideoPlayer(_controller!),
              ),
            ),
          ),

          // Quality Badge / Controls Overlay
          if (_showControls) ...[
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                color: Colors.black38,
              ),
            ),
            Positioned(
              top: 12,
              left: 12,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.hd_outlined, color: Color(0xFF1ED760), size: 14),
                    const SizedBox(width: 4),
                    Text(
                      widget.videoInfo.qualityLabel.isNotEmpty ? widget.videoInfo.qualityLabel : "HD",
                      style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            ),
            if (widget.onToggleFullscreen != null)
              Positioned(
                bottom: 12,
                right: 12,
                child: GestureDetector(
                  onTap: widget.onToggleFullscreen,
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.6),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.fullscreen, color: Colors.white, size: 20),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
