import 'package:material_ui/material_ui.dart';
import '../services/download_manager_service.dart';

class TrackDownloadIndicator extends StatelessWidget {
  final String title;
  final String artist;
  final double size;

  const TrackDownloadIndicator({
    super.key,
    required this.title,
    required this.artist,
    this.size = 14,
  });

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DownloadManagerState>(
      stream: DownloadManagerService.instance.stateStream,
      initialData: DownloadManagerService.instance.currentState,
      builder: (context, snapshot) {
        final state = snapshot.data;
        if (state == null) return const SizedBox.shrink();

        final id = DownloadManagerService.generateTrackId(title, artist);

        // 1. Is it currently downloading?
        if (state.currentTrack?.id == id) {
          final progress = state.currentTrack!.progress;
          return Tooltip(
            message: 'Downloading ${(progress * 100).toInt()}%',
            child: SizedBox(
              width: size,
              height: size,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  CircularProgressIndicator(
                    value: progress > 0.05 ? progress : null,
                    strokeWidth: 2.0,
                    valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF1ED760)),
                    backgroundColor: Colors.white12,
                  ),
                  Icon(
                    Icons.arrow_downward_rounded,
                    size: size * 0.65,
                    color: const Color(0xFF1ED760),
                  ),
                ],
              ),
            ),
          );
        }

        // 2. Is it queued in active batch?
        if (state.activeDownloads.containsKey(id)) {
          return Tooltip(
            message: 'Queued for download',
            child: SizedBox(
              width: size,
              height: size,
              child: const Icon(
                Icons.schedule_rounded,
                size: 13,
                color: Colors.white54,
              ),
            ),
          );
        }

        // 3. Is it completed and saved offline?
        if (state.completedDownloads.containsKey(id)) {
          return Tooltip(
            message: 'Downloaded for offline listening',
            child: Icon(
              Icons.arrow_circle_down_rounded,
              size: size,
              color: const Color(0xFF1ED760),
            ),
          );
        }

        return const SizedBox.shrink();
      },
    );
  }
}
