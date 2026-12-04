import 'package:flutter/widgets.dart';

import '../i18n_scope.dart';
import '../theme/theme.dart';

/// The states a server shows ("State chip" variants of `mobile.fig`).
enum ServerState {
  running,
  starting,
  stopping,
  stopped,
  sleeping,
  failed,
  unknown;

  /// Message id of the state's label.
  String get messageId => 'mobile.state.$name';

  /// Reads a stored [name]; unknown text gives [unknown].
  static ServerState parse(String? text) => ServerState.values.firstWhere(
    (s) => s.name == text,
    orElse: () => ServerState.unknown,
  );
}

/// Pill with a dot and the state name: 28 high, radius 14, label 13 medium.
class GpStateChip extends StatelessWidget {
  const GpStateChip({required this.state, super.key});

  final ServerState state;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (bg, fg, dot) = switch (state) {
      ServerState.running => (
        c.successSoft,
        c.successSoftForeground,
        c.success,
      ),
      ServerState.starting || ServerState.stopping => (
        c.warningSoft,
        c.warningSoftForeground,
        c.warning,
      ),
      ServerState.stopped => (c.defaultFill, c.muted, c.muted),
      ServerState.sleeping => (c.sleepSoft, c.sleep, c.sleep),
      ServerState.failed => (c.dangerSoft, c.dangerSoftForeground, c.danger),
      ServerState.unknown => (c.defaultFill, c.muted, null),
    };
    return Container(
      constraints: const BoxConstraints(minHeight: 28),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: dot,
              border: dot == null
                  ? Border.all(color: c.muted, width: 1.5)
                  : null,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            context.t(state.messageId),
            style: GpText.chip.copyWith(color: fg),
          ),
        ],
      ),
    );
  }
}
