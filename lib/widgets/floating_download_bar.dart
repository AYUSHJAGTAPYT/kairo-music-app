import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../services/download_manager_service.dart';
import 'download_queue_modal.dart';
import 'kairo_ui.dart';

class FloatingDownloadBar extends StatelessWidget {
  const FloatingDownloadBar({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DownloadManagerState>(
      stream: DownloadManagerService.instance.stateStream,
      initialData: DownloadManagerService.instance.currentState,
      builder: (context, snapshot) {
        final state = snapshot.data;
        if (state == null || !state.isDownloading) {
          return const SizedBox.shrink();
        }

        final current = state.currentTrack;
        final currentTitle = current?.title ?? 'Song';
        final currentArtist = current?.artist ?? '';
        final progressPct = (state.overallProgress * 100).toInt();
        final currentTrackPct = current != null ? (current.progress * 100).toInt() : progressPct;

        return PressableScale(
          enableHaptic: true,
          pressedScale: 0.98,
          borderRadius: BorderRadius.circular(10),
          onTap: () => DownloadQueueModal.show(context),
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFF242424),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: const Color(0xFF1ED760).withValues(alpha: 0.35),
                width: 0.8,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.4),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    // Circular Progress Icon
                    SizedBox(
                      width: 26,
                      height: 26,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          CircularProgressIndicator(
                            value: current != null && current.progress > 0.05 ? current.progress : null,
                            strokeWidth: 2.4,
                            valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF1ED760)),
                            backgroundColor: Colors.white12,
                          ),
                          const Icon(
                            Icons.arrow_downward_rounded,
                            size: 13,
                            color: Color(0xFF1ED760),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),

                    // Progress Details
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                'Downloading ${state.batchCompletedCount + 1} of ${state.batchTotalCount > 0 ? state.batchTotalCount : state.activeDownloads.length}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  fontFamily: 'Montserrat',
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF1ED760).withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  '$progressPct%',
                                  style: const TextStyle(
                                    color: Color(0xFF1ED760),
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    fontFeatures: [FontFeature.tabularFigures()],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '$currentTitle ${currentArtist.isNotEmpty ? '• $currentArtist' : ''} ($currentTrackPct%)',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 11,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),

                    // Queue Inspector Button
                    IconButton(
                      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                      icon: const Icon(Icons.playlist_play_rounded, color: Colors.white70, size: 22),
                      tooltip: 'View Download Queue',
                      onPressed: () => DownloadQueueModal.show(context),
                      padding: EdgeInsets.zero,
                    ),

                    // Cancel All Button
                    IconButton(
                      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                      icon: const Icon(Icons.close_rounded, color: Colors.white54, size: 18),
                      tooltip: 'Cancel Downloads',
                      onPressed: () {
                        HapticFeedback.selectionClick();
                        DownloadManagerService.instance.cancelAll();
                      },
                      padding: EdgeInsets.zero,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    value: state.overallProgress,
                    backgroundColor: Colors.white10,
                    valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF1ED760)),
                    minHeight: 2.5,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
