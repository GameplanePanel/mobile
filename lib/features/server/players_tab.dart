import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/api/client.dart';
import '../../core/api/errors.dart';
import '../../ui/components/components.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/messages.dart';
import '../../ui/theme/theme.dart';
import '../servers/server_item.dart';
import 'players_controller.dart';
import 'panel_error_banner.dart';
import 'stat_card.dart';

part 'players_widgets.dart';
part 'players_whitelist.dart';

/// The Players tab: who is online with kick and ban, and the ban list with
/// unban, each only with the matching access (`players.roster`,
/// `players.count`, `players.kick`, `players.ban`, `players.bans`,
/// `players.unban`).
class PlayersTab extends StatelessWidget {
  const PlayersTab({
    required this.controller,
    required this.toast,
    required this.serverName,
    super.key,
  });

  final PlayersController controller;
  final GpToastController toast;

  /// Named in the confirm sheets ("Alex is disconnected from mc-survival").
  final String serverName;

  Future<void> _moderate(
    BuildContext context,
    ModerationAction action,
    OnlinePlayer player, {
    bool confirm = true,
    String? reason,
  }) async {
    final key = action.name;
    var why = reason;
    if (confirm) {
      final reasonField = action == ModerationAction.ban
          ? TextEditingController()
          : null;
      try {
        final ok = await showConfirmSheet(
          context,
          title: context.t('mobile.players.confirm_$key.title', {
            'name': player.name,
          }),
          body: context.t('mobile.players.confirm_$key.body', {
            'name': player.name,
            'server': serverName,
          }),
          confirmLabel: context.t('mobile.players.confirm_$key.action'),
          confirmKind: action == ModerationAction.unban
              ? GpButtonKind.primary
              : GpButtonKind.danger,
          extra: reasonField == null
              ? null
              : GpTextField(
                  label: context.t('mobile.players.ban_reason'),
                  placeholder: context.t('mobile.players.ban_reason_hint'),
                  controller: reasonField,
                ),
        );
        if (!ok || !context.mounted) return;
        final text = reasonField?.text.trim() ?? '';
        why = text.isEmpty ? null : text;
      } finally {
        // The sheet still draws the field while it slides away.
        if (reasonField != null) {
          unawaited(
            Future<void>.delayed(
              const Duration(milliseconds: 500),
              reasonField.dispose,
            ),
          );
        }
      }
    }
    final outcome = await controller.moderate(action, player, reason: why);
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
            ? () => unawaited(
                _moderate(context, action, player, confirm: false, reason: why),
              )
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
      final ctl = controller;
      if (ctl.notSupported) {
        return ListView(
          padding: const EdgeInsets.fromLTRB(24, 88, 24, 24),
          children: [
            GpEmptyState(
              icon: GpIcons.users,
              title: context.t('mobile.players.not_supported.title'),
              body: context.t('mobile.players.not_supported.body'),
            ),
          ],
        );
      }
      if (!ctl.serverRunning) {
        return ListView(
          padding: const EdgeInsets.fromLTRB(24, 88, 24, 24),
          children: [
            GpEmptyState(
              icon: GpIcons.users,
              title: context.t('mobile.players.not_running.title'),
              body: context.t('mobile.players.not_running.body'),
            ),
          ],
        );
      }
      final error = ctl.error;
      final list = ctl.list;
      final children = <Widget>[
        if (ctl.views.length > 1)
          GpSegmented(
            labels: [for (final v in ctl.views) context.t(v.messageId)],
            selected: ctl.views.indexOf(ctl.view),
            onSelected: (i) => ctl.select(ctl.views[i]),
          ),
        if (error != null) PanelErrorBanner(error: error),
        if (ctl.loading)
          const _Skeleton()
        else
          ...switch (ctl.view) {
            PlayersView.banned => _banned(context),
            PlayersView.operators => _operators(context),
            PlayersView.whitelist => _whitelist(context),
            PlayersView.online =>
              list == null ? const <Widget>[] : _online(context, list),
          },
      ];
      final readOnly =
          ctl.view == PlayersView.online &&
          ctl.canRoster &&
          !(ctl.canKick || ctl.canBan) &&
          controller.online.isNotEmpty;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
              itemCount: children.length,
              itemBuilder: (context, i) => children[i],
              separatorBuilder: (context, i) => const SizedBox(height: 12),
            ),
          ),
          if (readOnly)
            GpNoticeBar(text: context.t('mobile.players.read_only')),
        ],
      );
    },
  );

  List<Widget> _online(BuildContext context, PlayerList list) {
    final t = I18nScope.of(context);
    final count = list.onlineKnown
        ? (list.maxKnown
              ? context.t('mobile.players.count_of', {
                  'n': list.online,
                  'max': list.max,
                })
              : context.t('mobile.players.count', {'n': list.online}))
        : context.t('mobile.players.count_unknown');
    final updated = controller.fetchedAt == null
        ? null
        : updatedAgo(t, controller.fetchedAt!);
    if (!controller.canRoster) {
      return [
        _CountTile(
          value: list.onlineKnown
              ? playersText(list.online, list.maxKnown ? list.max : null)
              : '–',
        ),
        const SizedBox(height: 28),
        GpEmptyState(
          icon: GpIcons.eye,
          title: context.t('mobile.players.count_only.title'),
          body: context.t('mobile.players.count_only.body'),
        ),
      ];
    }
    final players = controller.online;
    if (players.isEmpty) {
      return [
        const SizedBox(height: 44),
        GpEmptyState(
          icon: GpIcons.users,
          title: context.t('mobile.players.empty.title'),
          body: context.t('mobile.players.empty.body'),
        ),
      ];
    }
    final moderate = controller.canKick || controller.canBan;
    return [
      _ListMeta(start: count, end: updated),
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
    ];
  }

  List<Widget> _operators(BuildContext context) {
    final c = context.colors;
    final ops = controller.operators;
    if (ops == null) return const [_Skeleton()];
    if (ops.isEmpty) {
      return [
        const SizedBox(height: 44),
        GpEmptyState(
          icon: GpIcons.shield,
          title: context.t('mobile.players.no_operators.title'),
          body: context.t('mobile.players.no_operators.body'),
        ),
      ];
    }
    return [
      _ListMeta(
        start: context.t('mobile.players.operators_count', {'n': ops.length}),
      ),
      _Card(
        children: [
          for (final o in ops)
            _PlayerRow(
              name: o.name,
              detail: o.detail,
              busy: false,
              menuLabel: null,
              onMenu: null,
            ),
        ],
      ),
      Text(
        context.t('mobile.players.operators_note'),
        style: GpText.small.copyWith(color: c.muted),
      ),
    ];
  }

  List<Widget> _whitelist(BuildContext context) {
    final list = controller.whitelist;
    return [
      if (controller.canWhitelistAdd)
        _WhitelistAdd(controller: controller, toast: toast),
      if (list == null)
        const _Skeleton()
      else if (list.isEmpty) ...[
        const SizedBox(height: 32),
        GpEmptyState(
          icon: GpIcons.users,
          title: context.t('mobile.players.whitelist_empty.title'),
          body: context.t('mobile.players.whitelist_empty.body'),
        ),
      ] else ...[
        _ListMeta(
          start: context.t('mobile.players.whitelist_count', {
            'n': list.length,
          }),
        ),
        _Card(
          children: [
            for (final p in list)
              _PlayerRow(
                name: p.name,
                detail: context.t('mobile.players.whitelisted'),
                busy: controller.busyPlayer == p.name,
                menuLabel: controller.canWhitelistRemove
                    ? context.t('mobile.players.whitelist_remove_label', {
                        'name': p.name,
                      })
                    : null,
                actionText: context.t('mobile.common.remove'),
                onMenu: controller.canWhitelistRemove
                    ? () => unawaited(_removeFromWhitelist(context, p))
                    : null,
              ),
          ],
        ),
      ],
    ];
  }

  Future<void> _removeFromWhitelist(
    BuildContext context,
    ListedPlayer player,
  ) async {
    final ok = await showConfirmSheet(
      context,
      title: context.t('mobile.players.confirm_unwhitelist.title', {
        'name': player.name,
      }),
      body: context.t('mobile.players.confirm_unwhitelist.body', {
        'name': player.name,
        'server': serverName,
      }),
      confirmLabel: context.t('mobile.common.remove'),
    );
    if (!ok || !context.mounted) return;
    try {
      await controller.removeFromWhitelist(player);
      if (!context.mounted) return;
      toast.show(
        GpToastData(
          message: context.t('mobile.players.toast_unwhitelisted', {
            'name': player.name,
          }),
        ),
      );
    } on PanelException catch (e) {
      if (!context.mounted || e is SignedOut) return;
      toast.show(
        GpToastData(
          message: panelErrorText(I18nScope.of(context), e).title,
          error: true,
        ),
      );
    }
  }

  List<Widget> _banned(BuildContext context) {
    final banned = controller.banned;
    if (banned == null) return const [_Skeleton()];
    if (banned.isEmpty) {
      return [
        const SizedBox(height: 44),
        GpEmptyState(
          icon: GpIcons.ban,
          title: context.t('mobile.players.nobody_banned.title'),
          body: context.t('mobile.players.nobody_banned.body'),
        ),
      ];
    }
    return [
      _ListMeta(
        start: context.t('mobile.players.banned_count', {'n': banned.length}),
      ),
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
              actionText: context.t('mobile.players.unban'),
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
            ),
        ],
      ),
    ];
  }
}
