import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/audio_player_service.dart';
import '../services/comments_service.dart';
import '../services/video_stream_service.dart';
import 'kairo_ui.dart';

class CommentsSheet extends ConsumerStatefulWidget {
  final TrackMetadata track;

  const CommentsSheet({super.key, required this.track});

  static Future<void> show(BuildContext context, TrackMetadata track) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (context) => CommentsSheet(track: track),
    );
  }

  @override
  ConsumerState<CommentsSheet> createState() => _CommentsSheetState();
}

class _CommentsSheetState extends ConsumerState<CommentsSheet> {
  bool _isLoading = true;
  List<SongComment> _comments = [];
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadComments();
  }

  Future<void> _loadComments() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      // 1. Get video ID
      String? videoId = VideoStreamService().getCachedVideoId(widget.track.title, widget.track.artist);
      if (videoId == null) {
        final videoInfo = await VideoStreamService().resolveVideoStream(
          title: widget.track.title,
          artist: widget.track.artist,
        );
        videoId = videoInfo?.videoId;
      }

      if (videoId == null || videoId.isEmpty) {
        if (mounted) {
          setState(() {
            _isLoading = false;
            _error = "No comments available for this track.";
          });
        }
        return;
      }

      final comments = await CommentsService().getComments(videoId);
      if (mounted) {
        setState(() {
          _isLoading = false;
          _comments = comments;
          if (comments.isEmpty) {
            _error = "No comments found on YouTube for this song.";
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _error = "Could not load comments right now.";
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.75,
      decoration: const BoxDecoration(
        color: Color(0xFF181818),
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: SafeArea(
        child: Column(
          children: [
            // Top Grab handle
            const SizedBox(height: 12),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 12),

            // Header Row
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20.0),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          "Comments",
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            fontFamily: 'Montserrat',
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          "${widget.track.title} • Top Community Discussions",
                          style: const TextStyle(
                            color: Colors.white54,
                            fontSize: 12,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white70),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            const Divider(color: Colors.white12, height: 16),

            // Content
            Expanded(
              child: _isLoading
                  ? const KairoTrackSkeletonList(itemCount: 6)
                  : _error != null
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.forum_outlined, color: Colors.white38, size: 48),
                              const SizedBox(height: 12),
                              Text(
                                _error!,
                                style: const TextStyle(color: Colors.white70, fontSize: 14),
                              ),
                              const SizedBox(height: 16),
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF1ED760),
                                  foregroundColor: Colors.black,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                                ),
                                onPressed: _loadComments,
                                child: const Text("Retry", style: TextStyle(fontWeight: FontWeight.bold)),
                              ),
                            ],
                          ),
                        )
                      : ListView.separated(
                          physics: const BouncingScrollPhysics(),
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          itemCount: _comments.length,
                          separatorBuilder: (context, index) => const Divider(color: Colors.white10, height: 16),
                          itemBuilder: (context, index) {
                            final comment = _comments[index];
                            return _buildCommentTile(comment);
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCommentTile(SongComment comment) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 16,
            backgroundColor: const Color(0xFF282828),
            child: Text(
              () {
                final clean = comment.author.replaceFirst('@', '').trim();
                return clean.isNotEmpty ? clean.characters.first.toUpperCase() : 'U';
              }(),
              style: const TextStyle(color: Color(0xFF1ED760), fontWeight: FontWeight.bold, fontSize: 13),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        comment.author,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      comment.commentedTime,
                      style: const TextStyle(
                        color: Colors.white38,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  comment.text,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    height: 1.35,
                  ),
                ),
                if (comment.timestamps.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: comment.timestamps.map((ts) {
                      return GestureDetector(
                        onTap: () {
                          AudioPlayerService().seek(ts.position);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              backgroundColor: const Color(0xFF1ED760),
                              duration: const Duration(seconds: 2),
                              content: Text(
                                "Seeked to ${ts.display}",
                                style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
                              ),
                            ),
                          );
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1ED760).withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFF1ED760).withValues(alpha: 0.6), width: 1),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.play_arrow, size: 12, color: Color(0xFF1ED760)),
                              const SizedBox(width: 3),
                              Text(
                                ts.display,
                                style: const TextStyle(
                                  color: Color(0xFF1ED760),
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(Icons.thumb_up_outlined, color: Colors.white38, size: 14),
                    const SizedBox(width: 4),
                    Text(
                      comment.formattedLikes,
                      style: const TextStyle(color: Colors.white38, fontSize: 11),
                    ),
                    if (comment.replyCount > 0) ...[
                      const SizedBox(width: 16),
                      const Icon(Icons.reply_outlined, color: Colors.white38, size: 14),
                      const SizedBox(width: 4),
                      Text(
                        "${comment.replyCount} replies",
                        style: const TextStyle(color: Colors.white38, fontSize: 11),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
