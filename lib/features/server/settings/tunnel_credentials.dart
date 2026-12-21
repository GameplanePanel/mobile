import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../core/api/client.dart';
import '../../../core/api/errors.dart';
import '../../../ui/components/components.dart';
import '../../../ui/i18n_scope.dart';
import '../../../ui/page.dart';
import '../../session/session.dart';

/// The name under which `:tunnel-credentials` takes [provider]'s secret.
String tunnelSecretKey(String provider) => switch (provider) {
  'tailscale' => 'authKey',
  'playit' => 'secretKey',
  _ => 'token',
};

/// What the user may do with the tunnel credential
/// (`tunnelCredentials.replace`, `tunnelCredentials.remove`).
class TunnelCredentialRights {
  const TunnelCredentialRights({
    required this.canReplace,
    required this.canRemove,
  });

  final bool canReplace;
  final bool canRemove;
}

enum _CredentialAction { replace, remove }

/// The credential row of Networking: whether a credential is stored
/// (`GET /servers/{name}:tunnel-credentials`, never the value), and a sheet
/// with Replace (`PUT`, saved at once, apart from the form) and Remove
/// (`DELETE`, after a confirm).
class TunnelCredentialRow extends StatefulWidget {
  const TunnelCredentialRow({
    required this.target,
    required this.rights,
    required this.provider,
    super.key,
  });

  final ServerTarget target;
  final TunnelCredentialRights? rights;
  final String? provider;

  @override
  State<TunnelCredentialRow> createState() => _TunnelCredentialRowState();
}

class _TunnelCredentialRowState extends State<TunnelCredentialRow> {
  bool? _configured;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final session = SessionScope.read(context);
    try {
      final j = await session.client.onServer(
        widget.target,
        'GET',
        ':tunnel-credentials',
      );
      if (mounted) setState(() => _configured = j['configured'].b);
    } on PanelException catch (e) {
      await session.handle(e);
    }
  }

  String get _provider => widget.provider ?? 'frp';

  Future<void> _actions() async {
    final t = I18nScope.of(context);
    final rights = widget.rights;
    if (rights == null) return;
    final action = await showActionsSheet<_CredentialAction>(
      context,
      title: t.text('mobile.tunnel.credential'),
      actions: [
        if (rights.canReplace)
          GpOption(
            value: _CredentialAction.replace,
            title: t.text('mobile.tunnel.replace'),
            icon: GpIcons.key,
          ),
        if (rights.canRemove && (_configured ?? false))
          GpOption(
            value: _CredentialAction.remove,
            title: t.text('mobile.common.remove'),
            icon: GpIcons.trash,
            danger: true,
          ),
      ],
    );
    if (action == null || !mounted) return;
    final session = SessionScope.read(context);
    switch (action) {
      case _CredentialAction.replace:
        final value = TextEditingController();
        try {
          final ok = await showFormSheet<bool>(
            context,
            title: t.text('mobile.tunnel.replace_title'),
            body: t.text('mobile.tunnel.replace_body'),
            submitLabel: t.text('mobile.common.save'),
            listen: [value],
            canSubmit: () => value.text.isNotEmpty,
            fields: (context, refresh) => [
              GpTextField(
                label: t.text('mobile.tunnel.secret_$_provider'),
                controller: value,
                placeholder: '',
                obscureText: true,
              ),
            ],
            onSubmit: () async {
              final key = tunnelSecretKey(_provider);
              await session.client.onServer(
                widget.target,
                'PUT',
                ':tunnel-credentials',
                body: {
                  'provider': _provider,
                  'values': {key: value.text},
                },
              );
              return true;
            },
          );
          if (ok == true && mounted) {
            showToast(context, t.text('mobile.tunnel.saved'));
            await _load();
          }
        } finally {
          value.dispose();
        }
      case _CredentialAction.remove:
        final ok = await showConfirmSheet(
          context,
          title: t.text('mobile.tunnel.remove_title'),
          body: t.text('mobile.tunnel.remove_body'),
          confirmLabel: t.text('mobile.common.remove'),
        );
        if (!ok || !mounted) return;
        final done = await runCall(
          context,
          () => session.client.onServer(
            widget.target,
            'DELETE',
            ':tunnel-credentials',
          ),
          success: t.text('mobile.tunnel.removed'),
        );
        if (done) await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    final configured = _configured;
    final rights = widget.rights;
    final can = rights != null && (rights.canReplace || rights.canRemove);
    return GpGroup(
      children: [
        GpListRow(
          leading: const GpLeadingTile(icon: GpIcons.key),
          title: t.text('mobile.tunnel.credential'),
          subtitle: configured == null
              ? t.text('mobile.common.loading')
              : configured
              ? t.text('mobile.tunnel.credential_set')
              : t.text('mobile.tunnel.credential_missing'),
          onMore: can ? () => unawaited(_actions()) : null,
          moreLabel: t.text('mobile.tunnel.credential'),
        ),
      ],
    );
  }
}
