import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';

class AudioVisualizer extends StatefulWidget {
  final bool isPlaying;
  final int barCount;
  final double maxHeight;
  final double barWidth;
  final double barSpacing;
  final Color color;

  const AudioVisualizer({
    super.key,
    required this.isPlaying,
    this.barCount = 4,
    this.maxHeight = 16.0,
    this.barWidth = 3.0,
    this.barSpacing = 2.0,
    this.color = const Color(0xFF1ED760),
  });

  @override
  State<AudioVisualizer> createState() => _AudioVisualizerState();
}

class _AudioVisualizerState extends State<AudioVisualizer> with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );

    if (widget.isPlaying) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant AudioVisualizer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isPlaying != oldWidget.isPlaying) {
      if (widget.isPlaying) {
        _controller.repeat();
      } else {
        _controller.stop();
        _controller.value = 0.2;
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: List.generate(widget.barCount, (index) {
            final phase = (index * (2 * math.pi / widget.barCount));
            final animValue = widget.isPlaying
                ? (math.sin(_controller.value * 2 * math.pi + phase) + 1) / 2
                : 0.25;

            final minHeight = widget.maxHeight * 0.2;
            final currentHeight = (minHeight + (widget.maxHeight - minHeight) * animValue).clamp(3.0, widget.maxHeight);

            return Container(
              margin: EdgeInsets.only(right: index == widget.barCount - 1 ? 0 : widget.barSpacing),
              width: widget.barWidth,
              height: currentHeight,
              decoration: BoxDecoration(
                color: widget.color,
                borderRadius: BorderRadius.circular(widget.barWidth / 2),
              ),
            );
          }),
        );
      },
    );
  }
}
