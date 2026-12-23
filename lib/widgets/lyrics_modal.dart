import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers.dart';
import '../services/audio_player_service.dart';
import '../services/lyrics_service.dart';
import 'kairo_ui.dart';

class LyricsModal extends ConsumerStatefulWidget {
  final TrackMetadata track;
  final Color? backgroundColor;

  const LyricsModal({
    super.key,
    required this.track,
    this.backgroundColor,
  });

  static Future<void> show(BuildContext context, TrackMetadata track, {Color? backgroundColor}) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (context) => LyricsModal(track: track, backgroundColor: backgroundColor),
    );
  }

  @override
  ConsumerState<LyricsModal> createState() => _LyricsModalState();
}

class _LyricsModalState extends ConsumerState<LyricsModal> {
  final ScrollController _scrollController = ScrollController();
  final Map<int, GlobalKey> _lineKeys = {};
  SongLyrics? _lyrics;
  bool _isLoading = true;
  int _lastActiveIndex = -1;
  bool _userIsScrolling = false;
  Timer? _userScrollResetTimer;
  TrackMetadata? _lastLoadedTrack;

  @override
  void initState() {
    super.initState();
    _lastLoadedTrack = widget.track;
    _fetchLyrics(widget.track);
  }

  @override
  void didUpdateWidget(covariant LyricsModal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.track.title != widget.track.title || oldWidget.track.artist != widget.track.artist) {
      _lastActiveIndex = -1;
      _lineKeys.clear();
      _lastLoadedTrack = widget.track;
      _fetchLyrics(widget.track);
    }
  }

  @override
  void dispose() {
    _userScrollResetTimer?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  int _lyricsRequestId = 0;

  Future<void> _fetchLyrics(TrackMetadata targetTrack) async {
    final reqId = ++_lyricsRequestId;
    setState(() {
      _isLoading = true;
    });

    try {
      final result = await LyricsService.instance.getLyrics(
        title: targetTrack.title,
        artist: targetTrack.artist,
        duration: targetTrack.duration,
      );

      if (mounted && reqId == _lyricsRequestId) {
        setState(() {
          _lyrics = result;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted && reqId == _lyricsRequestId) {
        setState(() {
          _lyrics = null;
          _isLoading = false;
        });
      }
    }
  }

  void _onUserScrollStart() {
    if (!_userIsScrolling) {
      setState(() {
        _userIsScrolling = true;
      });
    }
    _userScrollResetTimer?.cancel();
    // After 3.5 seconds of user idle, resume automatic following of the singer
    _userScrollResetTimer = Timer(const Duration(milliseconds: 3500), () {
      if (mounted) {
        setState(() {
          _userIsScrolling = false;
        });
      }
    });
  }

  void _scrollToIndex(int index, int totalLines) {
    if (!mounted || !_scrollController.hasClients || _userIsScrolling || index < 0) return;

    final key = _lineKeys[index];
    if (key?.currentContext != null) {
      try {
        Scrollable.ensureVisible(
          key!.currentContext!,
          alignment: 0.42,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
        );
        return;
      } catch (_) {}
    }

    double cumulativeOffset = 28.0;
    final lines = _lyrics?.lines ?? [];
    for (int i = 0; i < index && i < lines.length; i++) {
      final textLen = lines[i].text.length;
      final approxWrap = (textLen / 26.0).ceil().clamp(1, 4);
      final itemH = (approxWrap * 33.0) + 24.0;
      cumulativeOffset += itemH;
    }

    final viewportHeight = MediaQuery.of(context).size.height * 0.75;
    final targetOffset = cumulativeOffset - (viewportHeight * 0.42);
    final clampedOffset = targetOffset.clamp(
      0.0,
      _scrollController.position.maxScrollExtent,
    );

    _scrollController.animateTo(
      clampedOffset,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  void _shareLyrics() {
    HapticFeedback.selectionClick();
    final activeTrack = _lastLoadedTrack ?? widget.track;
    if (_lyrics != null && _lyrics!.isNotEmpty) {
      final text = _lyrics!.lines.map((l) => l.text).join('\n');
      Clipboard.setData(ClipboardData(text: "${activeTrack.title} - ${activeTrack.artist}\n\n$text"));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Lyrics copied to clipboard!"),
          duration: Duration(seconds: 2),
          backgroundColor: Color(0xFF1ED760),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final positionAsync = ref.watch(positionProvider);
    final rawPos = positionAsync.value ?? Duration.zero;
    final currentTrack = ref.watch(currentTrackProvider);
    if (currentTrack == null || currentTrack.title.trim().isEmpty) {
      return const SizedBox.shrink();
    }

    // If the active track changes while lyrics modal is open, dynamically switch
    if (_lastLoadedTrack == null || _lastLoadedTrack!.title != currentTrack.title || _lastLoadedTrack!.artist != currentTrack.artist) {
      _lastLoadedTrack = currentTrack;
      _lastActiveIndex = -1;
      _lineKeys.clear();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _fetchLyrics(currentTrack);
      });
    }

    // High-precision vocal sync: 100ms compensation perfectly matches the singer's vocal onset
    final currentPos = rawPos + const Duration(milliseconds: 100);

    // Determine active line index based on playback timestamp
    int activeIndex = -1;
    final lines = _lyrics?.lines ?? [];
    if (lines.isNotEmpty) {
      for (int i = 0; i < lines.length; i++) {
        if (currentPos >= lines[i].time) {
          activeIndex = i;
        } else {
          break;
        }
      }
    }

    // Trigger auto-scroll when active line changes
    if (activeIndex != -1 && activeIndex != _lastActiveIndex) {
      _lastActiveIndex = activeIndex;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _scrollToIndex(activeIndex, lines.length);
      });
    }

    final activeTrack = _lastLoadedTrack ?? widget.track;
    final bg = widget.backgroundColor ?? const Color(0xFF6E0A10);

    return Container(
      height: MediaQuery.of(context).size.height * 0.95,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            bg,
            const Color(0xFF121212),
          ],
          stops: const [0.0, 0.6],
        ),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        child: Column(
          children: [
            // Drag Handle
            const SizedBox(height: 12),
            Container(
              width: 44,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white30,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 8),

            // Top Header: Dismiss arrow, Song Title, Artist, Share
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.keyboard_arrow_down, color: Colors.white, size: 30),
                    onPressed: () => Navigator.pop(context),
                  ),
                  Expanded(
                    child: Column(
                      children: [
                        Text(
                          activeTrack.title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            fontFamily: 'Montserrat',
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          activeTrack.artist,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.share_outlined, color: Colors.white, size: 22),
                    onPressed: _shareLyrics,
                  ),
                ],
              ),
            ),

            const Divider(color: Colors.white12, height: 1),

            // Content Area: Loading, Lyrics List, or Empty State
            Expanded(
              child: Stack(
                children: [
                  _isLoading
                      ? ListView.builder(
                          padding: const EdgeInsets.fromLTRB(24, 32, 24, 32),
                          itemCount: 8,
                          itemBuilder: (_, idx) => Padding(
                            padding: const EdgeInsets.only(bottom: 22),
                            child: KairoShimmerBox(
                              width: 180 + (idx % 3) * 55.0,
                              height: 24,
                              borderRadius: const BorderRadius.all(Radius.circular(8)),
                            ),
                          ),
                        )
                      : (lines.isEmpty)
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(32.0),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Icon(
                                      Icons.music_off_outlined,
                                      color: Colors.white38,
                                      size: 48,
                                    ),
                                    const SizedBox(height: 16),
                                    const Text(
                                      "Lyrics aren't available for this song yet",
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold,
                                        fontFamily: 'Montserrat',
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    const Text(
                                      "Enjoy the high-fidelity lossless audio stream",
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: Colors.white54,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : NotificationListener<ScrollNotification>(
                              onNotification: (notification) {
                                if (notification is ScrollStartNotification && notification.dragDetails != null) {
                                  _onUserScrollStart();
                                }
                                return false;
                              },
                              child: ShaderMask(
                                shaderCallback: (Rect bounds) {
                                  return const LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [Colors.transparent, Colors.white, Colors.white, Colors.transparent],
                                    stops: [0.0, 0.06, 0.88, 1.0],
                                  ).createShader(bounds);
                                },
                                blendMode: BlendMode.dstIn,
                                child: ListView.builder(
                                  controller: _scrollController,
                                  physics: const BouncingScrollPhysics(),
                                  padding: const EdgeInsets.fromLTRB(24, 28, 24, 140),
                                  itemCount: lines.length,
                                  itemBuilder: (context, index) {
                                    final line = lines[index];
                                    final isActive = index == activeIndex;
                                    final isPast = index < activeIndex;
                                    final key = _lineKeys.putIfAbsent(index, () => GlobalKey());

                                    return Container(
                                      key: key,
                                      child: GestureDetector(
                                        behavior: HitTestBehavior.opaque,
                                        onTap: () {
                                          HapticFeedback.selectionClick();
                                          setState(() {
                                            _userIsScrolling = false;
                                          });
                                          _userScrollResetTimer?.cancel();
                                          ref.read(audioPlayerServiceProvider).seek(line.time);
                                          WidgetsBinding.instance.addPostFrameCallback((_) {
                                            _scrollToIndex(index, lines.length);
                                          });
                                        },
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(vertical: 12.0),
                                          child: AnimatedDefaultTextStyle(
                                            duration: const Duration(milliseconds: 240),
                                            curve: Curves.easeOutCubic,
                                            style: TextStyle(
                                              color: isActive
                                                  ? Colors.white
                                                  : (isPast ? Colors.white54 : Colors.white24),
                                              fontSize: isActive ? 26 : 23,
                                              fontWeight: FontWeight.bold,
                                              fontFamily: 'Montserrat',
                                              height: 1.35,
                                              letterSpacing: -0.3,
                                            ),
                                            child: Text(line.text),
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ),

                  // Floating "Sync" Pill Button when user has scrolled away
                  if (_userIsScrolling && lines.isNotEmpty)
                    Positioned(
                      bottom: 24,
                      right: 24,
                      child: GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() {
                            _userIsScrolling = false;
                          });
                          _userScrollResetTimer?.cancel();
                          if (activeIndex >= 0) {
                            _scrollToIndex(activeIndex, lines.length);
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1ED760),
                            borderRadius: BorderRadius.circular(24),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.4),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.sync, color: Colors.black, size: 16),
                              SizedBox(width: 6),
                              Text(
                                "Sync",
                                style: TextStyle(
                                  color: Colors.black,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                  fontFamily: 'Montserrat',
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
