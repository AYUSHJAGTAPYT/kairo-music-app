import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../theme.dart';

/// Shared scroll & tab action registry so tapping active nav tabs scrolls smoothly to top
class KairoNavActions {
  static final Map<int, VoidCallback> _tabReselectCallbacks = {};
  static ValueChanged<int>? switchTab;
  static ValueChanged<String>? setLibraryFilter;

  static void registerTabReselect(int index, VoidCallback callback) {
    _tabReselectCallbacks[index] = callback;
  }

  static void unregisterTabReselect(int index) {
    _tabReselectCallbacks.remove(index);
  }

  static void triggerTabReselect(int index) {
    _tabReselectCallbacks[index]?.call();
  }
}

/// Tactile press-scale wrapper providing crisp Spotify-style 0.96 micro-bounce and optional haptics
class PressableScale extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double pressedScale;
  final bool enableHaptic;
  final BorderRadius? borderRadius;

  const PressableScale({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.pressedScale = 0.96,
    this.enableHaptic = false,
    this.borderRadius,
  });

  @override
  State<PressableScale> createState() => _PressableScaleState();
}

class _PressableScaleState extends State<PressableScale> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed != value && mounted) {
      setState(() => _pressed = value);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: widget.onTap != null || widget.onLongPress != null ? (_) => _setPressed(true) : null,
      onTapUp: widget.onTap != null || widget.onLongPress != null ? (_) => _setPressed(false) : null,
      onTapCancel: () => _setPressed(false),
      onTap: widget.onTap == null
          ? null
          : () {
              if (widget.enableHaptic) {
                HapticFeedback.lightImpact();
              }
              widget.onTap!();
            },
      onLongPress: widget.onLongPress,
      child: AnimatedScale(
        scale: _pressed ? widget.pressedScale : 1.0,
        duration: Duration(milliseconds: _pressed ? 85 : 130),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

/// Shared artwork widget with 220ms fade-in, shimmer skeleton placeholder, DPR-aware decoding, and 1px neutral inset edge
class KairoArtworkImage extends StatelessWidget {
  final String? networkUrl;
  final String? assetPath;
  final double width;
  final double height;
  final BorderRadius borderRadius;
  final BoxShape shape;
  final IconData fallbackIcon;
  final bool showInsetOutline;

  const KairoArtworkImage({
    super.key,
    this.networkUrl,
    this.assetPath,
    required this.width,
    required this.height,
    this.borderRadius = const BorderRadius.all(Radius.circular(6)),
    this.shape = BoxShape.rectangle,
    this.fallbackIcon = Icons.music_note,
    this.showInsetOutline = true,
  });

  Widget _placeholder() {
    return Container(
      width: width,
      height: height,
      color: AppTheme.surfaceCard,
      child: Center(
        child: Icon(fallbackIcon, color: Colors.white30, size: (width * 0.42).clamp(16.0, 64.0)),
      ),
    );
  }

  Widget _localFallback() {
    final asset = assetPath;
    if (asset != null && asset.isNotEmpty) {
      if (asset.startsWith('http://') || asset.startsWith('https://')) {
        return _placeholder();
      }
      return Image.asset(
        asset,
        width: width,
        height: height,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _placeholder(),
      );
    }
    return _placeholder();
  }

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.maybeOf(context)?.devicePixelRatio ?? 2.0;
    final decodeW = (width * dpr).round().clamp(48, 1200);
    final url = networkUrl?.trim();
    final asset = assetPath?.trim();
    final effectiveNetwork = (url != null && (url.startsWith('http://') || url.startsWith('https://')))
        ? url
        : (asset != null && (asset.startsWith('http://') || asset.startsWith('https://')) ? asset : null);

    Widget img;
    if (effectiveNetwork != null) {
      img = Image.network(
        effectiveNetwork,
        width: width,
        height: height,
        fit: BoxFit.cover,
        cacheWidth: decodeW,
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          if (wasSynchronouslyLoaded) return child;
          return AnimatedOpacity(
            opacity: frame == null ? 0.0 : 1.0,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            child: child,
          );
        },
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) return child;
          return Stack(
            fit: StackFit.passthrough,
            children: [
              Container(width: width, height: height, color: AppTheme.surfaceCard),
              child,
            ],
          );
        },
        errorBuilder: (_, _, _) => _localFallback(),
      );
    } else {
      img = _localFallback();
    }

    final clipped = shape == BoxShape.circle
        ? ClipOval(child: SizedBox(width: width, height: height, child: img))
        : ClipRRect(borderRadius: borderRadius, child: SizedBox(width: width, height: height, child: img));

    if (!showInsetOutline) return clipped;

    return Container(
      width: width,
      height: height,
      foregroundDecoration: BoxDecoration(
        shape: shape,
        borderRadius: shape == BoxShape.circle ? null : borderRadius,
        border: Border.all(color: Colors.white.withValues(alpha: 0.08), width: 1),
      ),
      child: clipped,
    );
  }
}

/// Optically centered animated Play / Pause icon (+2dp horizontal shift for triangle center of mass)
class PlayPauseAnimatedIcon extends StatelessWidget {
  final bool isPlaying;
  final double size;
  final Color color;

  const PlayPauseAnimatedIcon({
    super.key,
    required this.isPlaying,
    this.size = 28,
    this.color = Colors.black,
  });

  @override
  Widget build(BuildContext context) {
    final offset = size >= 34 ? 2.5 : 1.5;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 160),
      switchInCurve: Curves.easeOutBack,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (child, anim) => ScaleTransition(scale: anim, child: child),
      child: isPlaying
          ? Icon(Icons.pause_rounded, key: const ValueKey('pause'), color: color, size: size)
          : Padding(
              key: const ValueKey('play'),
              padding: EdgeInsets.only(left: offset),
              child: Icon(Icons.play_arrow_rounded, color: color, size: size),
            ),
    );
  }
}

/// Pulsing shimmer box for track rows, cards, and lyric skeleton placeholders
class KairoShimmerBox extends StatefulWidget {
  final double width;
  final double height;
  final BorderRadius borderRadius;
  final bool isCircle;

  const KairoShimmerBox({
    super.key,
    required this.width,
    required this.height,
    this.borderRadius = const BorderRadius.all(Radius.circular(6)),
    this.isCircle = false,
  });

  @override
  State<KairoShimmerBox> createState() => _KairoShimmerBoxState();
}

class _KairoShimmerBoxState extends State<KairoShimmerBox> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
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
      builder: (context, _) {
        final color = Color.lerp(
          const Color(0xFF1F1F1F),
          const Color(0xFF2D2D2D),
          _controller.value,
        )!;
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            color: color,
            shape: widget.isCircle ? BoxShape.circle : BoxShape.rectangle,
            borderRadius: widget.isCircle ? null : widget.borderRadius,
          ),
        );
      },
    );
  }
}

/// Skeleton track row loader replacing raw spinners
class KairoTrackSkeletonList extends StatelessWidget {
  final int itemCount;
  const KairoTrackSkeletonList({super.key, this.itemCount = 7});

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      itemCount: itemCount,
      itemBuilder: (context, index) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(
          children: [
            const KairoShimmerBox(width: 48, height: 48, borderRadius: BorderRadius.all(Radius.circular(4))),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  KairoShimmerBox(width: 160 + (index % 3) * 35.0, height: 14),
                  const SizedBox(height: 6),
                  KairoShimmerBox(width: 100 + (index % 2) * 30.0, height: 11),
                ],
              ),
            ),
            const SizedBox(width: 12),
            const KairoShimmerBox(width: 24, height: 10, borderRadius: BorderRadius.all(Radius.circular(4))),
          ],
        ),
      ),
    );
  }
}

/// Offline indicator banner with quick jump to Downloaded library
class KairoOfflineBanner extends StatelessWidget {
  final VoidCallback? onViewDownloads;
  const KairoOfflineBanner({super.key, this.onViewDownloads});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF202020),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white12),
      ),
      child: Row(
        children: [
          const Icon(Icons.wifi_off_rounded, color: AppTheme.textSecondary, size: 18),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "You're offline",
                  style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                ),
                Text(
                  "Only downloaded music can be played right now.",
                  style: TextStyle(color: AppTheme.textSecondary, fontSize: 11),
                ),
              ],
            ),
          ),
          if (onViewDownloads != null)
            TextButton(
              onPressed: onViewDownloads,
              style: TextButton.styleFrom(
                backgroundColor: AppTheme.vividGreen.withValues(alpha: 0.14),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                minimumSize: const Size(44, 32),
              ),
              child: const Text(
                "Downloads",
                style: TextStyle(color: AppTheme.vividGreen, fontSize: 11, fontWeight: FontWeight.bold),
              ),
            ),
        ],
      ),
    );
  }
}
