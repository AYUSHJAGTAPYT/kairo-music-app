import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../services/sleep_timer_service.dart';

class SleepTimerModal extends StatefulWidget {
  const SleepTimerModal({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => const SleepTimerModal(),
    );
  }

  @override
  State<SleepTimerModal> createState() => _SleepTimerModalState();
}

class _SleepTimerModalState extends State<SleepTimerModal> {
  final SleepTimerService _service = SleepTimerService();

  @override
  Widget build(BuildContext context) {
    final activeOption = _service.activeOption;
    final isActive = _service.isActive;

    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFF181818),
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Drag handle
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFF595959),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  "Stop audio in",
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'Montserrat',
                  ),
                ),
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                  icon: const Icon(Icons.close, color: Colors.white, size: 24),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Options List
            ...SleepTimerOption.values.map((opt) {
              final isSelected = activeOption == opt;
              final label = _service.getOptionLabel(opt);

              return InkWell(
                onTap: () {
                  HapticFeedback.selectionClick();
                  _service.startTimer(opt);
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      backgroundColor: const Color(0xFF282828),
                      content: Row(
                        children: [
                          const Icon(Icons.bedtime_outlined, color: Color(0xFF1ED760), size: 20),
                          const SizedBox(width: 10),
                          Text(
                            opt == SleepTimerOption.endOfTrack
                                ? "Audio will stop at end of track"
                                : "Sleep timer set for $label",
                            style: const TextStyle(color: Colors.white, fontSize: 13),
                          ),
                        ],
                      ),
                      duration: const Duration(seconds: 3),
                    ),
                  );
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        label,
                        style: TextStyle(
                          color: isSelected ? const Color(0xFF1ED760) : Colors.white,
                          fontSize: 16,
                          fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                        ),
                      ),
                      if (isSelected)
                        const Icon(Icons.check, color: Color(0xFF1ED760), size: 20),
                    ],
                  ),
                ),
              );
            }),

            if (isActive) ...[
              const Divider(color: Colors.white12, height: 24),
              InkWell(
                onTap: () {
                  _service.cancelTimer();
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      backgroundColor: Color(0xFF282828),
                      content: Text("Sleep timer turned off", style: TextStyle(color: Colors.white)),
                    ),
                  );
                },
                child: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    "Turn off timer",
                    style: TextStyle(
                      color: Colors.redAccent,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
