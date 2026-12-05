import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../theme/theme.dart';
import 'button.dart';
import 'icons.dart';
import 'pressable.dart';

/// A toast: a short result message, optionally with one action ("Retry").
class GpToastData {
  const GpToastData({
    required this.message,
    this.error = false,
    this.actionLabel,
    this.onAction,
  });

  final String message;
  final bool error;
  final String? actionLabel;
  final VoidCallback? onAction;
}

/// Holds the toast of one screen and removes it after a few seconds.
class GpToastController extends ChangeNotifier {
  Timer? _timer;
  GpToastData? _data;
  bool _disposed = false;

  GpToastData? get data => _data;

  void show(GpToastData data) {
    _timer?.cancel();
    _data = data;
    _timer = Timer(const Duration(seconds: 4), dismiss);
    notifyListeners();
  }

  void dismiss() {
    _timer?.cancel();
    _timer = null;
    if (_data == null || _disposed) return;
    _data = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}

/// Shows the toast of [controller] over [child], above [bottomInset].
class GpToastLayer extends StatelessWidget {
  const GpToastLayer({
    required this.controller,
    required this.child,
    this.bottomInset = 12,
    super.key,
  });

  final GpToastController controller;
  final Widget child;
  final double bottomInset;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(child: child),
      Positioned(
        left: 24,
        right: 24,
        bottom: bottomInset,
        child: ListenableBuilder(
          listenable: controller,
          builder: (context, _) {
            final data = controller.data;
            if (data == null) return const SizedBox.shrink();
            return _Toast(
              data: data,
              onAction: () {
                controller.dismiss();
                data.onAction?.call();
              },
            );
          },
        ),
      ),
    ],
  );
}

class _Toast extends StatelessWidget {
  const _Toast({required this.data, required this.onAction});

  final GpToastData data;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
        constraints: const BoxConstraints(minHeight: 52),
        decoration: BoxDecoration(
          color: c.overlay,
          borderRadius: BorderRadius.circular(GpSpace.cardRadius),
          border: Border.all(color: c.border),
        ),
        child: Row(
          children: [
            GpIcon(
              data.error ? GpIcons.xCircle : GpIcons.check,
              color: data.error ? c.dangerSoftForeground : c.success,
              size: 22,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                data.message,
                style: GpText.bodySmall.copyWith(color: c.foreground),
              ),
            ),
            if (data.actionLabel != null)
              GpPressable(
                label: data.actionLabel!,
                onPressed: onAction,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 14,
                  ),
                  child: Text(
                    data.actionLabel!,
                    style: GpText.button.copyWith(color: c.accent),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Pulsing placeholder block of the loading skeletons.
class GpSkeleton extends StatefulWidget {
  const GpSkeleton({this.height = 16, this.width, this.radius = 8, super.key});

  final double height;
  final double? width;
  final double radius;

  @override
  State<GpSkeleton> createState() => _GpSkeletonState();
}

class _GpSkeletonState extends State<GpSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void initState() {
    super.initState();
    unawaited(_controller.repeat(reverse: true));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) =>
            Opacity(opacity: 0.45 + 0.55 * _controller.value, child: child),
        child: Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            color: c.defaultFill,
            borderRadius: BorderRadius.circular(widget.radius),
          ),
        ),
      ),
    );
  }
}

/// Thin usage bar: [fraction] from 0 to 1 in [color].
class GpGauge extends StatelessWidget {
  const GpGauge({
    required this.fraction,
    required this.color,
    this.height = 6,
    super.key,
  });

  final double fraction;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final f = fraction.clamp(0.0, 1.0);
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: c.defaultFill,
        borderRadius: BorderRadius.circular(height / 2),
      ),
      alignment: AlignmentDirectional.centerStart,
      child: FractionallySizedBox(
        widthFactor: f < 0.03 ? 0.03 : f,
        child: Container(
          height: height,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(height / 2),
          ),
        ),
      ),
    );
  }
}

/// Colour of a usage gauge: accent, warning from 75 %, danger from 90 %.
Color gaugeColor(GpColors colors, double fraction) => fraction >= 0.9
    ? colors.danger
    : fraction >= 0.75
    ? colors.warning
    : colors.accent;

/// Centred empty state: a tile with an icon, a title, a body and an
/// optional button.
class GpEmptyState extends StatelessWidget {
  const GpEmptyState({
    required this.icon,
    required this.title,
    this.body,
    this.actionLabel,
    this.onAction,
    super.key,
  });

  final GpIcons icon;
  final String title;
  final String? body;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            width: 64,
            height: 64,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: c.defaultSoft,
              borderRadius: BorderRadius.circular(20),
            ),
            child: GpIcon(icon, color: c.defaultSoftForeground, size: 28),
          ),
        ),
        const SizedBox(height: 12),
        Semantics(
          header: true,
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: GpText.sheetTitle.copyWith(color: c.foreground),
          ),
        ),
        if (body != null) ...[
          const SizedBox(height: 12),
          Text(
            body!,
            textAlign: TextAlign.center,
            style: GpText.bodySmall.copyWith(color: c.muted),
          ),
        ],
        if (actionLabel != null) ...[
          const SizedBox(height: 12),
          GpButton(
            label: actionLabel!,
            kind: GpButtonKind.secondary,
            onPressed: onAction,
          ),
        ],
      ],
    );
  }
}

/// "Notice" card: an icon, a bold title and a muted body ("Done in the
/// dashboard").
class GpNoticeCard extends StatelessWidget {
  const GpNoticeCard({
    required this.icon,
    required this.title,
    required this.body,
    super.key,
  });

  final GpIcons icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      container: true,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: c.surfaceSecondary,
          borderRadius: BorderRadius.circular(GpSpace.cardRadius),
          border: Border.all(color: c.border),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GpIcon(icon, color: c.muted, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    title,
                    style: GpText.bannerTitle.copyWith(color: c.foreground),
                  ),
                  const SizedBox(height: 2),
                  Text(body, style: GpText.caption.copyWith(color: c.muted)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Status strip of the live views: a coloured dot, the state in bold and a
/// muted note on the right ("Live · Last 500 lines").
class GpStatusStrip extends StatelessWidget {
  const GpStatusStrip({
    required this.label,
    required this.dot,
    this.note,
    super.key,
  });

  final String label;
  final Color dot;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        color: c.surface,
        child: Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(shape: BoxShape.circle, color: dot),
            ),
            const SizedBox(width: 10),
            Text(label, style: GpText.rowTitle.copyWith(color: c.foreground)),
            if (note != null) ...[
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  note!,
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GpText.caption.copyWith(color: c.muted),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
