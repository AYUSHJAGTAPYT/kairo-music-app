import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../services/download_manager_service.dart';

class DownloadQueueModal extends StatelessWidget {
  const DownloadQueueModal({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const DownloadQueueModal(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DownloadManagerState>(
      stream: DownloadManagerService.instance.stateStream,
      initialData: DownloadManagerService.instance.currentState,
      builder: (context, snapshot) {
        final state = snapshot.data ?? DownloadManagerService.instance.currentState;
        final current = state.currentTrack;
        final activeList = state.activeDownloads.values.toList();
        final failedList = state.failedDownloads.values.toList();
        final completedList = state.completedDownloads.values.toList();

        return Container(
          height: MediaQuery.of(context).size.height * 0.75,
          decoration: const BoxDecoration(
            color: Color(0xFF181818),
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            boxShadow: [
              BoxShadow(
                color: Colors.black54,
                blurRadius: 20,
                offset: Offset(0, -5),
              ),
            ],
          ),
          child: Column(
            children: [
              // Drag Handle
              Center(
                child: Container(
                  margin: const EdgeInsets.only(top: 10, bottom: 8),
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),

              // Header
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                child: Row(
                  children: [
                    const Icon(Icons.arrow_circle_down_rounded, color: Color(0xFF1ED760), size: 24),
                    const SizedBox(width: 10),
                    const Text(
                      'Download Queue',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'Montserrat',
                      ),
                    ),
                    const Spacer(),
                    if (state.isDownloading)
                      TextButton(
                        onPressed: () {
                          DownloadManagerService.instance.cancelAll();
                          Navigator.pop(context);
                        },
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white70,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        ),
                        child: const Text('Cancel All', style: TextStyle(fontSize: 13, color: Colors.redAccent)),
                      ),
                  ],
                ),
              ),

              // Batch Progress Summary Card
              if (state.isDownloading)
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFF242424),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.white10),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            'Downloading ${state.batchCompletedCount + 1} of ${state.batchTotalCount > 0 ? state.batchTotalCount : activeList.length}',
                            style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold),
                          ),
                          const Spacer(),
                          Text(
                            '${(state.overallProgress * 100).toInt()}%',
                            style: const TextStyle(
                              color: Color(0xFF1ED760),
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: state.overallProgress,
                          backgroundColor: Colors.white10,
                          valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF1ED760)),
                          minHeight: 5,
                        ),
                      ),
                    ],
                  ),
                ),

              // Queue List
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  children: [
                    // Actively Downloading Track
                    if (current != null) ...[
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                        child: Text(
                          'NOW DOWNLOADING',
                          style: TextStyle(
                            color: Color(0xFF1ED760),
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.0,
                          ),
                        ),
                      ),
                      Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFF282828),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFF1ED760).withValues(alpha: 0.3)),
                        ),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 36,
                              height: 36,
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  CircularProgressIndicator(
                                    value: current.progress > 0.05 ? current.progress : null,
                                    strokeWidth: 3,
                                    valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF1ED760)),
                                    backgroundColor: Colors.white12,
                                  ),
                                  const Icon(Icons.arrow_downward_rounded, color: Color(0xFF1ED760), size: 16),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    current.title,
                                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${current.artist} • ${(current.progress * 100).toInt()}% (${DownloadManagerService.formatBytes(current.receivedBytes)} / ${DownloadManagerService.formatBytes(current.totalBytes)})',
                                    style: const TextStyle(
                                      color: Colors.white60,
                                      fontSize: 12,
                                      fontFeatures: [FontFeature.tabularFigures()],
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.close_rounded, color: Colors.white60, size: 20),
                              onPressed: () => DownloadManagerService.instance.cancelDownload(current.id),
                            ),
                          ],
                        ),
                      ),
                    ],

                    // Queued Tracks
                    if (activeList.where((t) => t.id != current?.id).isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                        child: Text(
                          'UP NEXT IN QUEUE (${activeList.where((t) => t.id != current?.id).length})',
                          style: const TextStyle(
                            color: Colors.white54,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.0,
                          ),
                        ),
                      ),
                      ...activeList.where((t) => t.id != current?.id).map((track) {
                        return ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
                          leading: const Icon(Icons.schedule_rounded, color: Colors.white38, size: 20),
                          title: Text(
                            track.title,
                            style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w500),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            track.artist,
                            style: const TextStyle(color: Colors.white54, fontSize: 12),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: IconButton(
                            icon: const Icon(Icons.close_rounded, color: Colors.white38, size: 18),
                            onPressed: () => DownloadManagerService.instance.cancelDownload(track.id),
                          ),
                        );
                      }),
                    ],

                    // Failed Downloads Section (Retry Support)
                    if (failedList.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                        child: Text(
                          'FAILED (${failedList.length})',
                          style: const TextStyle(
                            color: Colors.redAccent,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.0,
                          ),
                        ),
                      ),
                      ...failedList.map((track) {
                        return ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
                          leading: const Icon(Icons.error_outline_rounded, color: Colors.redAccent, size: 20),
                          title: Text(
                            track.title,
                            style: const TextStyle(color: Colors.white, fontSize: 14),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            track.error ?? track.artist,
                            style: const TextStyle(color: Colors.white54, fontSize: 12),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: IconButton(
                            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                            tooltip: 'Retry download',
                            icon: const Icon(Icons.refresh_rounded, color: Color(0xFF1ED760), size: 20),
                            onPressed: () {
                              HapticFeedback.selectionClick();
                              DownloadManagerService.instance.downloadTrack(
                                title: track.title,
                                artist: track.artist,
                                album: track.album,
                                artworkUrl: track.artworkUrl,
                                duration: track.duration.inSeconds > 0 ? track.duration : const Duration(seconds: 180),
                                directStreamUrl: track.directStreamUrl,
                              );
                            },
                          ),
                        );
                      }),
                    ],

                    // Completed Downloads Section
                    if (completedList.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                            child: Text(
                              'DOWNLOADED (${completedList.length}) • ${DownloadManagerService.formatBytes(state.totalStorageBytes)}',
                              style: const TextStyle(
                                color: Colors.white54,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 1.0,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                        ],
                      ),
                      ...completedList.reversed.take(15).map((track) {
                        return ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
                          leading: const Icon(Icons.arrow_circle_down_rounded, color: Color(0xFF1ED760), size: 20),
                          title: Text(
                            track.title,
                            style: const TextStyle(color: Colors.white, fontSize: 14),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            '${track.artist} • ${DownloadManagerService.formatBytes(track.totalBytes)}',
                            style: const TextStyle(
                              color: Colors.white54,
                              fontSize: 12,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: IconButton(
                            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                            icon: const Icon(Icons.delete_outline_rounded, color: Colors.white38, size: 18),
                            onPressed: () => DownloadManagerService.instance.deleteDownload(track.title, track.artist),
                          ),
                        );
                      }),
                    ],

                    if (!state.isDownloading && completedList.isEmpty && failedList.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 40),
                        child: Center(
                          child: Column(
                            children: [
                              Icon(Icons.download_done_rounded, color: Colors.white24, size: 48),
                              SizedBox(height: 12),
                              Text(
                                'No active downloads',
                                style: TextStyle(color: Colors.white70, fontSize: 16, fontWeight: FontWeight.bold),
                              ),
                              SizedBox(height: 4),
                              Text(
                                'Tap download on any playlist or song to listen offline.',
                                style: TextStyle(color: Colors.white38, fontSize: 13),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
