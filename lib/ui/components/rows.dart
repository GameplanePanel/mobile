import 'package:flutter/widgets.dart';

import '../i18n_scope.dart';
import '../theme/theme.dart';
import 'button.dart';
import 'feedback.dart';
import 'icons.dart';
import 'pressable.dart';
import 'state_chip.dart';

/// Rounded tile with the initials of a game ("Game tile").
class GpGameTile extends StatelessWidget {
  const GpGameTile({
    required this.initials,
    this.size = 44,
    this.radius = 12,
    this.textStyle,
    super.key,
  });

  final String initials;
  final double size;
  final double radius;
  final TextStyle? textStyle;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: c.defaultSoft,
          borderRadius: BorderRadius.circular(radius),
        ),
        child: Text(
          initials,
          style: (textStyle ?? GpText.bannerTitle).copyWith(
            color: c.defaultSoftForeground,
          ),
        ),
      ),
    );
  }
}

/// "Server row" component: game tile, name, game, players and cluster, and
/// the state chip. The whole row is one button.
class GpServerRow extends StatelessWidget {
  const GpServerRow({
    required this.name,
    required this.game,
    required this.initials,
    required this.players,
    required this.cluster,
    required this.state,
    required this.onPressed,
    this.cpu,
    this.memory,
    this.selected = false,
    super.key,
  });

  final String name;

  /// Game line; hidden when empty.
  final String game;
  final String initials;

  /// "14/20", or a dash when unknown.
  final String players;
  final String cluster;
  final ServerState state;
  final VoidCallback? onPressed;

  /// CPU and memory use from 0 to 1; no bars when both are null.
  final double? cpu;
  final double? memory;

  /// The row of the server open in the second pane: accent border.
  final bool selected;

  /// Text at 130 % or more: the lines stack ("Server row (large text)").
  static bool largeText(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(10) >= 13;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final meta = GpText.chip.copyWith(color: c.muted);
    final large = largeText(context);
    return GpPressable(
      label: context.t('mobile.servers.row_label', {
        'name': name,
        'game': game,
        'state': context.t(state.messageId),
        'players': players,
        'cluster': cluster,
      }),
      onPressed: onPressed,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(GpSpace.cardRadius),
          border: Border.all(
            color: selected ? c.accent : c.border,
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _top(context, meta, large: large),
            if ((cpu != null || memory != null) && large) ...[
              const SizedBox(height: 12),
              _Usage(
                label: context.t('mobile.server.cpu'),
                fraction: cpu,
                barWidth: 64,
              ),
              const SizedBox(height: 6),
              _Usage(
                label: context.t('mobile.server.memory'),
                fraction: memory,
                barWidth: 64,
              ),
            ] else if (cpu != null || memory != null) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _Usage(
                      label: context.t('mobile.server.cpu'),
                      fraction: cpu,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: _Usage(
                      label: context.t('mobile.server.memory'),
                      fraction: memory,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _top(BuildContext context, TextStyle meta, {required bool large}) {
    final c = context.colors;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GpGameTile(initials: initials),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                maxLines: large ? 2 : 1,
                overflow: TextOverflow.ellipsis,
                style: GpText.rowTitle.copyWith(color: c.foreground),
              ),
              if (game.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  game,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GpText.caption.copyWith(color: c.muted),
                ),
              ],
              const SizedBox(height: 6),
              if (large) ...[
                _MetaLine(icon: GpIcons.users, text: players, style: meta),
                const SizedBox(height: 4),
                _MetaLine(
                  icon: GpIcons.server,
                  text: cluster,
                  style: GpText.small.copyWith(color: c.muted),
                ),
              ] else
                Wrap(
                  spacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    GpIcon(GpIcons.users, color: c.muted, size: 14),
                    Text(players, style: meta),
                    Text('·', style: GpText.small.copyWith(color: c.muted)),
                    GpIcon(GpIcons.server, color: c.muted, size: 14),
                    Text(cluster, style: GpText.small.copyWith(color: c.muted)),
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        GpStateChip(state: state),
      ],
    );
  }
}

class _MetaLine extends StatelessWidget {
  const _MetaLine({
    required this.icon,
    required this.text,
    required this.style,
  });

  final GpIcons icon;
  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      GpIcon(icon, color: context.colors.muted, size: 14),
      const SizedBox(width: 6),
      Flexible(child: Text(text, style: style)),
    ],
  );
}

class _Usage extends StatelessWidget {
  const _Usage({required this.label, required this.fraction, this.barWidth});

  final String label;
  final double? fraction;

  /// A fixed bar width (large text); the bar fills the room when null.
  final double? barWidth;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final f = fraction;
    final bar = f == null
        ? Container(
            height: 6,
            decoration: BoxDecoration(
              color: c.defaultFill,
              borderRadius: BorderRadius.circular(3),
            ),
          )
        : GpGauge(fraction: f, color: gaugeColor(c, f));
    final width = barWidth;
    if (width != null) {
      return Row(
        children: [
          Text(label, style: GpText.small.copyWith(color: c.muted)),
          const SizedBox(width: 8),
          SizedBox(width: width, child: bar),
          const SizedBox(width: 8),
          Text(
            f == null ? '–' : '${(f * 100).round()}%',
            style: GpText.chip.copyWith(color: c.foreground),
          ),
        ],
      );
    }
    return Row(
      children: [
        Text(label, style: GpText.small.copyWith(color: c.muted)),
        const SizedBox(width: 8),
        Expanded(child: bar),
        const SizedBox(width: 8),
        SizedBox(
          width: 34,
          child: Text(
            f == null ? '–' : '${(f * 100).round()}%',
            textAlign: TextAlign.end,
            style: GpText.chip.copyWith(color: c.foreground),
          ),
        ),
      ],
    );
  }
}

/// "Panel row" component: panel tile, address (with a check when
/// [current]), account line and a remove button. The current panel has a
/// 2 px accent border.
class GpPanelRow extends StatelessWidget {
  const GpPanelRow({
    required this.address,
    required this.account,
    required this.current,
    required this.onPressed,
    required this.onRemove,
    super.key,
  });

  final String address;
  final String account;
  final bool current;
  final VoidCallback? onPressed;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(GpSpace.cardRadius),
        border: Border.all(
          color: current ? c.accent : c.border,
          width: current ? 2 : 1,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: GpPressable(
              label: context.t(
                current
                    ? 'mobile.panels.row_label_current'
                    : 'mobile.panels.row_label',
                {'address': address, 'account': account},
              ),
              onPressed: onPressed,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 0, 12),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: c.defaultSoft,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: GpIcon(
                        GpIcons.shield,
                        color: c.defaultSoftForeground,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  address,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GpText.rowTitle.copyWith(
                                    color: c.foreground,
                                  ),
                                ),
                              ),
                              if (current) ...[
                                const SizedBox(width: 6),
                                GpIcon(
                                  GpIcons.check,
                                  color: c.accent,
                                  size: 18,
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            account,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GpText.caption.copyWith(color: c.muted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          GpIconButton(
            icon: GpIcons.trash,
            color: c.dangerSoftForeground,
            label: context.t('mobile.panels.remove', {'address': address}),
            onPressed: onRemove,
          ),
          const SizedBox(width: 4),
        ],
      ),
    );
  }
}
