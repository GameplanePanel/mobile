import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../core/api/client.dart';
import '../../../core/api/errors.dart';
import '../../../ui/components/components.dart';
import '../../../ui/i18n_scope.dart';
import '../../../ui/page.dart';
import '../../../ui/theme/theme.dart';
import '../../servers/servers_controller.dart';
import '../../session/session.dart';

/// "Danger zone" of a server's Settings: three cards. Transfer ownership
/// (`POST :transfer` with `userId`, the user chosen from `GET /users`,
/// which needs `users:read`), Wipe world data (`POST :wipe-data` with the
/// server's name, after a tick box) and Delete server (`DELETE
/// /servers/{name}`, after a confirm; then back to the list with a toast).
class DangerZonePage extends StatelessWidget {
  const DangerZonePage({
    required this.target,
    required this.ownerName,
    required this.canTransfer,
    required this.canWipe,
    required this.canDelete,
    super.key,
  });

  final ServerTarget target;
  final String? ownerName;
  final bool canTransfer;
  final bool canWipe;
  final bool canDelete;

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    final c = context.colors;
    final usersRight = SessionScope.of(context).perms.global('users:read');
    Widget card(String key, String button, VoidCallback? onPressed) => GpCard(
      borderColor: c.danger,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            t.text('mobile.danger.$key.title'),
            style: GpText.rowTitle.copyWith(color: c.foreground),
          ),
          const SizedBox(height: 6),
          Text(
            t.text('mobile.danger.$key.body', args: {'name': target.name}),
            style: GpText.caption.copyWith(color: c.muted),
          ),
          const SizedBox(height: 12),
          GpButton(
            label: button,
            kind: GpButtonKind.danger,
            onPressed: onPressed,
          ),
        ],
      ),
    );
    return GpPage(
      title: t.text('mobile.settings.section.danger'),
      body: GpListBody(
        top: 16,
        children: [
          if (canTransfer)
            card(
              'transfer',
              t.text('mobile.danger.transfer.action'),
              usersRight ? () => unawaited(_transfer(context)) : null,
            ),
          if (canTransfer && !usersRight)
            Text(
              t.text('mobile.danger.transfer.needs_users'),
              style: GpText.caption.copyWith(color: c.muted),
            ),
          if (canWipe)
            card(
              'wipe',
              t.text('mobile.danger.wipe.action'),
              () => unawaited(_wipe(context)),
            ),
          if (canDelete)
            card(
              'delete',
              t.text('mobile.danger.delete.action'),
              () => unawaited(_delete(context)),
            ),
        ],
      ),
    );
  }

  Future<void> _transfer(BuildContext context) async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    List<J> users;
    try {
      users = (await session.client.call('GET', '/users')).items;
    } on PanelException catch (e) {
      await session.handle(e);
      if (context.mounted && e is! SignedOut) showErrorToast(context, e);
      return;
    }
    if (!context.mounted) return;
    final me = session.user?.id;
    final picked = await pickOption<J>(
      context,
      title: t.text('mobile.danger.transfer.choose'),
      body: ownerName == null
          ? null
          : t.text('mobile.danger.transfer.current', args: {'name': ownerName}),
      options: [
        for (final u in users)
          if (u['id'].i != me && u['username'].s != ownerName)
            GpOption(
              value: u,
              title: u['displayName'].os?.isNotEmpty ?? false
                  ? u['displayName'].s
                  : u['username'].s,
              subtitle: u['username'].s,
              icon: GpIcons.user,
            ),
      ],
    );
    if (picked == null || !context.mounted) return;
    final name = picked['username'].s;
    final ok = await showConfirmSheet(
      context,
      title: t.text(
        'mobile.danger.transfer.confirm_title',
        args: {'name': name},
      ),
      body: t.text('mobile.danger.transfer.confirm_body'),
      confirmLabel: t.text('mobile.danger.transfer.action'),
    );
    if (!ok || !context.mounted) return;
    final done = await runCall(
      context,
      () => session.client.onServer(
        target,
        'POST',
        ':transfer',
        body: {'userId': picked['id'].i},
      ),
      success: t.text('mobile.danger.transfer.done', args: {'name': name}),
    );
    if (done && context.mounted && !PaneEmbed.of(context)) {
      Navigator.of(context).pop<void>();
    }
  }

  Future<void> _wipe(BuildContext context) async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    var ticked = false;
    final ok = await showFormSheet<bool>(
      context,
      title: t.text('mobile.danger.wipe.confirm_title'),
      body: t.text(
        'mobile.danger.wipe.confirm_body',
        args: {'name': target.name},
      ),
      submitLabel: t.text('mobile.danger.wipe.action'),
      danger: true,
      canSubmit: () => ticked,
      fields: (context, refresh) => [
        GpCheckRow(
          title: t.text('mobile.danger.wipe.tick'),
          value: ticked,
          onChanged: (v) {
            ticked = v;
            refresh();
          },
        ),
      ],
      onSubmit: () async {
        await session.client.onServer(
          target,
          'POST',
          ':wipe-data',
          body: {'confirm': target.name},
        );
        return true;
      },
    );
    if (ok == true && context.mounted) {
      showToast(context, t.text('mobile.danger.wipe.done'));
    }
  }

  Future<void> _delete(BuildContext context) async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    final ok = await showConfirmSheet(
      context,
      title: t.text(
        'mobile.danger.delete.confirm_title',
        args: {'name': target.name},
      ),
      body: t.text('mobile.danger.delete.confirm_body'),
      confirmLabel: t.text('mobile.danger.delete.action'),
    );
    if (!ok || !context.mounted) return;
    final toast = AppToastScope.maybeOf(context);
    final navigator = Navigator.of(context);
    final done = await runCall(
      context,
      () => session.client.onServer(target, 'DELETE', ''),
    );
    if (!done) return;
    ServersController.reloadOpen();
    navigator.popUntil((route) => route.isFirst);
    toast?.show(
      GpToastData(
        message: t.text(
          'mobile.danger.delete.done',
          args: {'name': target.name},
        ),
      ),
    );
  }
}
