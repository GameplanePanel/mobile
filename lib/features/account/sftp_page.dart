import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/api/client.dart';
import '../../core/i18n/translator.dart';
import '../../ui/components/components.dart';
import '../../ui/format.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/page.dart';
import '../admin/admin_common.dart';
import '../home/home_shell.dart';
import '../session/session.dart';

enum _PasswordAction { regenerate, revoke }

/// "SFTP access" (Your account): the signed-in user's own SFTP sign-in for
/// server files (`GET /users/me/sftp`). The address with copy; "Sign in
/// as" with the SFTP username (change: `PUT /users/me/sftp/login-name`)
/// and the `<username>+<server>` form that opens one server; the password
/// (Generate or Regenerate: `POST /users/me/sftp/password`, shown once;
/// Revoke: `DELETE`); SSH keys (add: `POST /users/me/sftp/keys`, remove:
/// `DELETE /users/me/sftp/keys/{id}`). Without an endpoint SFTP is off for
/// the cluster.
class SftpAccessPage extends StatelessWidget {
  const SftpAccessPage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    return LoadedPage(
      title: t.text('mobile.sftp.title'),
      fetch: (c) => c.call('GET', '/users/me/sftp'),
      builder: (context, data, reload) => _SftpBody(data: data, reload: reload),
    );
  }
}

class _SftpBody extends StatelessWidget {
  const _SftpBody({required this.data, required this.reload});

  final J data;
  final Future<void> Function() reload;

  static String _keyType(J key) {
    final parts = key['publicKey'].s.trim().split(RegExp(r'\s+'));
    final type = parts.isEmpty ? '' : parts.first;
    return type.startsWith('ssh-') ? type.substring(4) : type;
  }

  static String _shortFingerprint(String fp) {
    final i = fp.indexOf(':');
    final body = i < 0 ? fp : fp.substring(i + 1);
    if (body.length <= 12) return fp;
    final head = i < 0 ? '' : fp.substring(0, i + 1);
    return '$head${body.substring(0, 4)}…${body.substring(body.length - 4)}';
  }

  static String _used(Translator t, DateTime? when) => when == null
      ? t.text('mobile.sftp.never_used')
      : t.text('mobile.sftp.used', args: {'when': whenText(t, when)});

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    final endpoint = data['endpoint'];
    if (endpoint.isNull || endpoint['address'].s.isEmpty) {
      return GpListBody(
        top: 16,
        onRefresh: reload,
        children: [
          GpEmptyState(
            icon: GpIcons.folder,
            title: t.text('mobile.sftp.not_enabled.title'),
            body: t.text('mobile.sftp.not_enabled.body'),
          ),
        ],
      );
    }
    final port = endpoint['port'].i;
    final address = port == null
        ? endpoint['address'].s
        : '${endpoint['address'].s}:$port';
    final login = data['loginName'].os ?? data['username'].s;
    final servers = ShellScope.maybeOf(context)?.servers.items ?? const [];
    final example = servers.isEmpty
        ? t.text('mobile.sftp.server_placeholder')
        : servers.first.target.name;
    final password = data['password'];
    final keys = data['keys'].list;
    final fingerprint = endpoint['hostKeyFingerprint'].os;
    return GpListBody(
      top: 16,
      onRefresh: reload,
      children: [
        GpGroup(
          children: [
            GpInfoRow(
              label: t.text('mobile.sftp.address'),
              value: address,
              mono: true,
              copyLabel: t.text('mobile.common.copy'),
              onCopy: () => copyText(context, address),
            ),
            if (fingerprint != null && fingerprint.isNotEmpty)
              GpInfoRow(
                label: t.text('mobile.sftp.host_key'),
                value: fingerprint,
                mono: true,
                copyLabel: t.text('mobile.common.copy'),
                onCopy: () => copyText(context, fingerprint),
              ),
          ],
        ),
        GpSectionLabel(t.text('mobile.sftp.sign_in_as')),
        GpGroup(
          children: [
            GpListRow(
              leading: const GpLeadingTile(icon: GpIcons.user),
              title: login,
              subtitle: t.text('mobile.sftp.login_all'),
              mono: true,
              onMore: () => unawaited(_changeLogin(context, login)),
              moreLabel: login,
            ),
            GpListRow(
              leading: const GpLeadingTile(icon: GpIcons.server),
              title: '$login+$example',
              subtitle: t.text('mobile.sftp.login_one'),
              mono: true,
            ),
          ],
        ),
        GpSectionLabel(t.text('mobile.sftp.password')),
        GpGroup(
          children: [
            if (password.isNull)
              GpListRow(
                leading: const GpLeadingTile(icon: GpIcons.lock),
                title: t.text('mobile.sftp.password_none'),
                subtitle: t.text('mobile.sftp.password_none_body'),
                trailing: GpButton(
                  label: t.text('mobile.sftp.generate'),
                  kind: GpButtonKind.secondary,
                  onPressed: () => unawaited(_generate(context)),
                ),
              )
            else
              GpListRow(
                leading: const GpLeadingTile(icon: GpIcons.lock),
                title: t.text('mobile.sftp.password_set'),
                subtitle: [
                  if (password['createdAt'].time != null)
                    t.text(
                      'mobile.sftp.created',
                      args: {'when': formatDate(password['createdAt'].time!)},
                    ),
                  _used(t, password['lastUsedAt'].time),
                ].join(' · '),
                onMore: () => unawaited(_passwordActions(context)),
                moreLabel: t.text('mobile.sftp.password'),
              ),
          ],
        ),
        GpSectionLabel(t.text('mobile.sftp.keys')),
        GpGroup(
          children: [
            for (final k in keys)
              GpListRow(
                leading: const GpLeadingTile(icon: GpIcons.key),
                title: k['name'].s,
                subtitle: [
                  _keyType(k),
                  _shortFingerprint(k['fingerprint'].s),
                  _used(t, k['lastUsedAt'].time),
                ].where((v) => v.isNotEmpty).join(' · '),
                onMore: () => unawaited(_removeKey(context, k)),
                moreLabel: k['name'].s,
              ),
            GpRow(
              icon: GpIcons.plus,
              title: t.text('mobile.sftp.add_key'),
              onPressed: () => unawaited(_addKey(context)),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _changeLogin(BuildContext context, String current) async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    final name = TextEditingController(
      text: data['customLoginName'].b ? current : '',
    );
    final done = await showFormSheet<bool>(
      context,
      title: t.text('mobile.sftp.username_title'),
      body: t.text('mobile.sftp.username_body'),
      submitLabel: t.text('mobile.common.save'),
      fields: (context, refresh) => [
        GpTextField(
          label: t.text('mobile.sftp.username'),
          controller: name,
          placeholder: data['username'].s,
          helper: t.text('mobile.sftp.username_helper'),
          mono: true,
        ),
      ],
      onSubmit: () async {
        await session.client.call(
          'PUT',
          '/users/me/sftp/login-name',
          body: {'loginName': name.text.trim()},
        );
        return true;
      },
    );
    name.dispose();
    if (done == true) await reload();
  }

  Future<void> _generate(BuildContext context) async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    String? password;
    // No Retry: it would make a new password that is never shown.
    final ok = await runCall(context, () async {
      final answer = await session.client.call(
        'POST',
        '/users/me/sftp/password',
        body: const <String, Object>{},
      );
      password = answer['password'].os;
    }, retry: false);
    if (!ok || !context.mounted) return;
    final shown = password;
    if (shown != null) {
      await showGpSheet<void>(
        context,
        builder: (context) => GpScrollSheet(
          title: t.text('mobile.sftp.generated_title'),
          body: t.text('mobile.sftp.generated_body'),
          children: [
            GpCodeBlock(text: shown),
            const SizedBox(height: 16),
            GpButton(
              label: t.text('mobile.common.copy'),
              onPressed: () {
                copySecret(context, shown);
                Navigator.of(context).pop<void>();
              },
            ),
          ],
        ),
      );
    }
    await reload();
  }

  Future<void> _passwordActions(BuildContext context) async {
    final t = I18nScope.of(context);
    final action = await showActionsSheet<_PasswordAction>(
      context,
      title: t.text('mobile.sftp.password'),
      actions: [
        GpOption(
          value: _PasswordAction.regenerate,
          title: t.text('mobile.sftp.regenerate'),
          icon: GpIcons.refresh,
        ),
        GpOption(
          value: _PasswordAction.revoke,
          title: t.text('mobile.sftp.revoke'),
          icon: GpIcons.ban,
          danger: true,
        ),
      ],
    );
    if (action == null || !context.mounted) return;
    if (action == _PasswordAction.regenerate) {
      final ok = await showConfirmSheet(
        context,
        title: t.text('mobile.sftp.regenerate_title'),
        body: t.text('mobile.sftp.regenerate_body'),
        confirmLabel: t.text('mobile.sftp.regenerate'),
        confirmKind: GpButtonKind.primary,
      );
      if (ok && context.mounted) await _generate(context);
      return;
    }
    final session = SessionScope.read(context);
    final ok = await showConfirmSheet(
      context,
      title: t.text('mobile.sftp.revoke_title'),
      body: t.text('mobile.sftp.revoke_body'),
      confirmLabel: t.text('mobile.sftp.revoke'),
    );
    if (!ok || !context.mounted) return;
    final done = await runCall(
      context,
      () => session.client.call('DELETE', '/users/me/sftp/password'),
      success: t.text('mobile.sftp.revoked'),
    );
    if (done) await reload();
  }

  Future<void> _addKey(BuildContext context) async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    final name = TextEditingController();
    final key = TextEditingController();
    final added = await showFormSheet<bool>(
      context,
      title: t.text('mobile.sftp.add_key_title'),
      body: t.text('mobile.sftp.add_key_body'),
      submitLabel: t.text('mobile.sftp.add_key'),
      listen: [name, key],
      canSubmit: () =>
          name.text.trim().isNotEmpty && key.text.trim().isNotEmpty,
      fields: (context, refresh) => [
        GpTextField(
          label: t.text('mobile.sftp.key_name'),
          controller: name,
          placeholder: t.text('mobile.sftp.key_name_placeholder'),
        ),
        GpTextField(
          label: t.text('mobile.sftp.public_key'),
          controller: key,
          placeholder: 'ssh-ed25519 AAAA…',
          helper: t.text('mobile.sftp.public_key_helper'),
          mono: true,
          minLines: 3,
          maxLines: 6,
        ),
      ],
      onSubmit: () async {
        await session.client.call(
          'POST',
          '/users/me/sftp/keys',
          body: {'name': name.text.trim(), 'publicKey': key.text.trim()},
        );
        return true;
      },
    );
    name.dispose();
    key.dispose();
    if (added == true) await reload();
  }

  Future<void> _removeKey(BuildContext context, J k) async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    final ok = await showConfirmSheet(
      context,
      title: t.text(
        'mobile.sftp.remove_key_title',
        args: {'name': k['name'].s},
      ),
      body: t.text('mobile.sftp.remove_key_body'),
      confirmLabel: t.text('mobile.common.remove'),
    );
    if (!ok || !context.mounted) return;
    final done = await runCall(
      context,
      () => session.client.call(
        'DELETE',
        '/users/me/sftp/keys/${k['id'].i ?? 0}',
      ),
      success: t.text('mobile.sftp.key_removed', args: {'name': k['name'].s}),
    );
    if (done) await reload();
  }
}
