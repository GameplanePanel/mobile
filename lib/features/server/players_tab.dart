import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/api/client.dart';
import '../../ui/components/components.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/messages.dart';
import '../../ui/theme/theme.dart';
import '../servers/server_item.dart';
import 'players_controller.dart';

/// The Players tab: who is online with kick and ban, and the ban list with
/// unban, each only with the matching access (`players.roster`,
/// `players.count`, `players.kick`, `players.ban`, `players.bans`,
/// `players.unban`).
class PlayersTab extends StatelessWidget {
  const PlayersTab({required this.controller, required this.toast, super.key});

  final PlayersController controller;
  final GpToastController toast;

  Future<void> _moderate(
    BuildContext context,
    ModerationAction action,
    OnlinePlayer player, {
    bool confirm = true,
  }) async {
    final key = action.name;
    if (confirm) {
      final ok = await showConfirmSheet(
        context,
        title: context.t('mobile.players.confirm_$key.title', {
          'name': player.name,
        }),
        body: context.t('mobile.players.confirm_$key.body'),
        confirmLabel: context.t('mobile.players.confirm_$key.action'),
        confirmKind: action == ModerationAction.unban
            ? GpButtonKind.primary
            : GpButtonKind.danger,
      );
      if (!ok || !context.mounted) return;
    }
    final outcome = await controller.moderate(action, player);
    if (!context.mounted) return;
    final failed = outcome.error != null;
    toast.show(
      GpToastData(
        message: context.t(
          failed
              ? 'mobile.players.toast_${key}_failed'
              : 'mobile.players.toast_$key',
          {'name': player.name},
        ),
        error: failed,
        actionLabel: failed ? context.t('mobile.common.retry') : null,
        onAction: failed
            ? () =>
                  unawaited(_moderate(context, action, player, confirm: false))
            : null,
      ),
    );
  }

  Future<void> _openActions(BuildContext context, OnlinePlayer player) async {
    final action = await showGpSheet<ModerationAction>(
      context,
      builder: (context) => _ActionsSheet(
        player: player,
        canKick: controller.canKick,
        canBan: controller.canBan,
      ),
    );
    if (action == null || !context.mounted) return;
    await _moderate(context, action, player);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final t = I18nScope.of(context);
      final ctl = controller;
      if (!ctl.serverRunning) {
        return _Centered(
          child: GpEmptyState(
            icon: GpIcons.users,
            title: context.t('mobile.players.not_running.title'),
            body: context.t('mobile.players.not_running.body'),
          ),
        );
      }
      final error = ctl.error;
      final list = ctl.list;
      final children = <Widget>[
        if (ctl.canSeeBans && (ctl.canRoster || ctl.canCount))
          GpSegmented(
            labels: [
              context.t('mobile.players.online'),
              context.t('mobile.players.banned'),
            ],
            selected: ctl.showBanned ? 1 : 0,
            onSelected: (i) => ctl.showSegment(banned: i == 1),
          ),
        if (error != null)
          Builder(
            builder: (context) {
              final text = panelErrorText(t, error);
              return GpBanner(
                kind: GpBannerKind.error,
                title: text.title,
                body: text.body,
              );
            },
          ),
        if (ctl.loading)
          const _Skeleton()
        else if (ctl.showBanned)
          ..._banned(context)
        else if (list != null)
          ..._online(context, list),
      ];
      return ListView.separated(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
        itemCount: children.length,
        itemBuilder: (context, i) => children[i],
        separatorBuilder: (context, i) => const SizedBox(height: 12),
      );
    },
  );

  List<Widget> _online(BuildContext context, PlayerList list) {
    final t = I18nScope.of(context);
    final c = context.colors;
    final count = list.onlineKnown
        ? (list.maxKnown
              ? context.t('mobile.players.count_of', {
                  'n': list.online,
                  'max': list.max,
                })
              : context.t('mobile.players.count', {'n': list.online}))
        : context.t('mobile.players.count_unknown');
    final updated = controller.fetchedAt == null
        ? ''
        : updatedAgo(t, controller.fetchedAt!);
    final header = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          Text(count, style: GpText.caption.copyWith(color: c.muted)),
          const Spacer(),
          Text(updated, style: GpText.caption.copyWith(color: c.muted)),
        ],
      ),
    );
    if (!controller.canRoster) {
      return [
        header,
        GpNoticeCard(
          icon: GpIcons.eye,
          title: context.t('mobile.players.count_only.title'),
          body: context.t('mobile.players.count_only.body'),
        ),
      ];
    }
    final players = controller.online;
    if (players.isEmpty) {
      return [
        header,
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 32, 16, 0),
          child: GpEmptyState(
            icon: GpIcons.users,
            title: context.t('mobile.players.empty.title'),
            body: context.t('mobile.players.empty.body'),
          ),
        ),
      ];
    }
    final moderate = controller.canKick || controller.canBan;
    return [
      header,
      _Card(
        children: [
          for (final p in players)
            _PlayerRow(
              name: p.name,
              detail: p.detail,
              busy: controller.busyPlayer == p.name,
              menuLabel: moderate
                  ? context.t('mobile.players.actions_for', {'name': p.name})
                  : null,
              onMenu: moderate
                  ? () => unawaited(_openActions(context, p))
                  : null,
            ),
        ],
      ),
      if (!moderate)
        Text(
          context.t('mobile.players.read_only'),
          style: GpText.small.copyWith(color: c.muted),
        ),
    ];
  }

  List<Widget> _banned(BuildContext context) {
    final banned = controller.banned;
    final c = context.colors;
    if (banned == null) return const [_Skeleton()];
    if (banned.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 32, 16, 0),
          child: GpEmptyState(
            icon: GpIcons.ban,
            title: context.t('mobile.players.nobody_banned.title'),
            body: context.t('mobile.players.nobody_banned.body'),
          ),
        ),
      ];
    }
    return [
      _Card(
        children: [
          for (final b in banned)
            _PlayerRow(
              name: b.name,
              detail: b.reason,
              busy: controller.busyPlayer == b.name,
              menuLabel: controller.canUnban
                  ? context.t('mobile.players.unban_player', {'name': b.name})
                  : null,
              onMenu: controller.canUnban
                  ? () => unawaited(
                      _moderate(
                        context,
                        ModerationAction.unban,
                        OnlinePlayer(
                          name: b.name,
                          entry: PlayerEntry(name: b.name, targets: b.targets),
                        ),
                      ),
                    )
                  : null,
              menuIcon: GpIcons.userX,
              menuColor: c.accent,
            ),
        ],
      ),
    ];
  }
}

class _Centered extends StatelessWidget {
  const _Centered({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 40),
      child: child,
    ),
  );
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
    this.menuIcon = GpIcons.more,
    this.menuColor,
  });

  final String name;
  final String? detail;
  final bool busy;
  final String? menuLabel;
  final VoidCallback? onMenu;
  final GpIcons menuIcon;
  final Color? menuColor;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final initials = initialsOf('', name);
    return Container(
      constraints: const BoxConstraints(minHeight: 68),
      padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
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
                style: GpText.chip.copyWith(color: c.defaultSoftForeground),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GpText.rowTitle.copyWith(
                    color: c.foreground,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (detail != null && detail!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    detail!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GpText.caption.copyWith(color: c.muted),
                  ),
                ],
              ],
            ),
          ),
          if (busy)
            const Padding(padding: EdgeInsets.all(12), child: _Spinner())
          else if (onMenu != null)
            GpIconButton(
              icon: menuIcon,
              color: menuColor,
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
