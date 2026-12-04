import 'package:flutter/widgets.dart';

/// A tappable area: handles tap, keyboard activation (Enter, Space) and
/// focus, dims while pressed and tells screen readers it is a button with
/// [label]. A null [onPressed] disables it.
class GpPressable extends StatefulWidget {
  const GpPressable({
    required this.label,
    required this.onPressed,
    required this.child,
    this.pressedOpacity = 0.7,
    this.excludeChildSemantics = true,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final Widget child;
  final double pressedOpacity;

  /// When true the [label] replaces whatever the child would read out.
  final bool excludeChildSemantics;

  @override
  State<GpPressable> createState() => _GpPressableState();
}

class _GpPressableState extends State<GpPressable> {
  bool _down = false;

  @override
  void didUpdateWidget(GpPressable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.onPressed == null) _down = false;
  }

  late final Map<Type, Action<Intent>> _actions = <Type, Action<Intent>>{
    ActivateIntent: CallbackAction<ActivateIntent>(
      onInvoke: (_) {
        widget.onPressed?.call();
        return null;
      },
    ),
  };

  void _set(bool down) {
    if (_down != down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.label,
      onTap: widget.onPressed,
      excludeSemantics: widget.excludeChildSemantics,
      child: FocusableActionDetector(
        enabled: enabled,
        actions: _actions,
        mouseCursor: enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onPressed,
          onTapDown: enabled ? (_) => _set(true) : null,
          onTapUp: enabled ? (_) => _set(false) : null,
          onTapCancel: enabled ? () => _set(false) : null,
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 90),
            opacity: _down ? widget.pressedOpacity : 1,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}
