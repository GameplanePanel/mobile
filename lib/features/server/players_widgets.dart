part of 'players_tab.dart';

/// The muted line above a list: "14 of 20 online" in bold and "Updated
/// just now".
class _ListMeta extends StatelessWidget {
  const _ListMeta({required this.start, this.end});

  final String start;
  final String? end;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
      child: Row(
        children: [
          Expanded(
            child: Text(
              start,
              style: GpText.chip.copyWith(
                color: c.muted,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (end != null)
            Text(end!, style: GpText.small.copyWith(color: c.muted)),
        ],
      ),
    );
  }
}

/// The Players stat tile of the Overview, for an access that shows only
/// the count.
class _CountTile extends StatelessWidget {
  const _CountTile({required this.value});

  final String value;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final label = context.t('mobile.server.players');
    final sub = context.t('mobile.server.players_online');
    return StatCard(
      label: label,
      value: value,
      sub: sub,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GpIcon(GpIcons.users, color: c.muted, size: 16),
              const SizedBox(width: 6),
              Text(label, style: GpText.chip.copyWith(color: c.muted)),
            ],
          ),
          const SizedBox(height: 6),
          Text(value, style: GpText.statValue.copyWith(color: c.foreground)),
          const SizedBox(height: 6),
          Text(sub, style: GpText.tiny.copyWith(color: c.muted)),
        ],
      ),
    );
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) => const Column(
    children: [
      GpSkeleton(height: 56, radius: 12),
      SizedBox(height: 12),
      GpSkeleton(height: 56, radius: 12),
      SizedBox(height: 12),
      GpSkeleton(height: 56, radius: 12),
    ],
  );
}

class _Card extends StatelessWidget {
  const _Card({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(GpSpace.cardRadius),
        border: Border.all(color: c.border),
      ),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) Container(height: 1, color: c.separator),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _PlayerRow extends StatelessWidget {
  const _PlayerRow({
    required this.name,
    required this.detail,
    required this.busy,
    required this.menuLabel,
    required this.onMenu,
    this.actionText,
  });

  final String name;
  final String? detail;
  final bool busy;
  final String? menuLabel;
  final VoidCallback? onMenu;

  /// A text button ("Unban") in place of the ⋮ button.
  final String? actionText;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final initials = initialsOf('', name);
    final trailing = busy || onMenu != null;
    return Container(
      constraints: BoxConstraints(minHeight: trailing ? 68 : 60),
      padding: EdgeInsets.fromLTRB(16, 10, trailing ? 4 : 16, 10),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: c.defaultSoft,
              shape: BoxShape.circle,
            ),
            child: ExcludeSemantics(
              child: Text(
                initials,
                style: GpText.chip.copyWith(
                  color: c.defaultSoftForeground,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GpText.rowTitle.copyWith(color: c.foreground),
                ),
                if (detail != null && detail!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    detail!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GpText.small.copyWith(color: c.muted),
                  ),
                ],
              ],
            ),
          ),
          if (busy)
            const Padding(padding: EdgeInsets.all(12), child: _Spinner())
          else if (onMenu != null && actionText != null)
            GpPressable(
              label: menuLabel ?? actionText!,
              onPressed: onMenu,
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  actionText!,
                  style: GpText.bannerTitle.copyWith(
                    color: c.accentSoftForeground,
                  ),
                ),
              ),
            )
          else if (onMenu != null)
            GpIconButton(
              icon: GpIcons.more,
              label: menuLabel ?? name,
              onPressed: onMenu,
            ),
        ],
      ),
    );
  }
}

class _Spinner extends StatelessWidget {
  const _Spinner();

  @override
  Widget build(BuildContext context) => GpSpin(
    child: GpIcon(GpIcons.refresh, color: context.colors.muted, size: 22),
  );
}

class _ActionsSheet extends StatelessWidget {
  const _ActionsSheet({
    required this.player,
    required this.canKick,
    required this.canBan,
  });

  final OnlinePlayer player;
  final bool canKick;
  final bool canBan;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return GpSheetFrame(
      children: [
        Row(
          children: [
            Container(
              width: 48,
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: c.defaultSoft,
                shape: BoxShape.circle,
              ),
              child: Text(
                initialsOf('', player.name),
                style: GpText.bannerTitle.copyWith(
                  color: c.defaultSoftForeground,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  player.name,
                  style: GpText.sheetTitle.copyWith(color: c.foreground),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        GpOptionList<ModerationAction>(
          options: [
            if (canKick)
              GpOption(
                value: ModerationAction.kick,
                title: context.t('mobile.players.kick'),
                subtitle: context.t('mobile.players.kick_hint'),
                icon: GpIcons.userX,
              ),
            if (canBan)
              GpOption(
                value: ModerationAction.ban,
                title: context.t('mobile.players.ban'),
                subtitle: context.t('mobile.players.ban_hint'),
                icon: GpIcons.ban,
              ),
          ],
        ),
        const SizedBox(height: 16),
        GpButton(
          label: context.t('mobile.common.cancel'),
          kind: GpButtonKind.secondary,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}
