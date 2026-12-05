import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/api/client.dart';
import '../../core/api/errors.dart';
import '../../ui/components/components.dart';
import '../../ui/format.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/page.dart';
import '../session/session.dart';
import 'admin_common.dart';

/// "Edit user" (`users:manage`): the role on the panel (`PATCH
/// /users/{id} {role}`) and the extra roles for one cluster and namespace
/// (`GET /users/{id}/bindings`, the `workload` ones). Grant a role picks a
/// cluster (`GET /clusters`), a namespace (`*` for all) and a role; the
/// panel shows what it changes first (`POST /users/{id}/bindings/preview`),
/// then the grant is sent with that preview (`POST /users/{id}/bindings`).
/// Removing an extra role does the same with `operation: revoke` and
/// `DELETE /users/{id}/bindings/{role}/{namespace}?cluster&kind&preview`.
class UserEditPage extends StatefulWidget {
  const UserEditPage({required this.user, required this.roles, super.key});

  final J user;
  final List<J> roles;

  @override
  State<UserEditPage> createState() => _UserEditPageState();
}

class _UserEditPageState extends State<UserEditPage> {
  late final Loadable<J> _bindings;
  late String _role = widget.user['role'].s;

  int get _id => widget.user['id'].i ?? 0;
  String get _path => '/users/$_id';

  @override
  void initState() {
    super.initState();
    final session = SessionScope.read(context);
    _bindings = Loadable<J>(
      () => session.client.call('GET', '$_path/bindings'),
      session: session,
    );
    unawaited(_bindings.load());
  }

  @override
  void dispose() {
    _bindings.dispose();
    super.dispose();
  }

  Future<String?> _pickRole(String title, String? current) =>
      pickOption<String>(
        context,
        title: title,
        options: [
          for (final r in widget.roles)
            GpOption(
              value: r['name'].s,
              title: r['name'].s,
              subtitle: r['description'].os,
              icon: GpIcons.shield,
              selected: r['name'].s == current,
            ),
        ],
      );

  Future<void> _changeRole() async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    final role = await _pickRole(t.text('mobile.users.role'), _role);
    if (role == null || role == _role || !mounted) return;
    final done = await runCall(
      context,
      () => session.client.call('PATCH', _path, body: {'role': role}),
      success: t.text('mobile.settings.saved'),
    );
    if (done && mounted) setState(() => _role = role);
  }

  /// Asks the panel for the preview of [body], shows it, and returns its
  /// token once the user agrees.
  Future<String?> _preview(Map<String, Object?> body, String confirm) async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    J answer;
    try {
      answer = await session.client.call(
        'POST',
        '$_path/bindings/preview',
        body: body,
      );
    } on PanelException catch (e) {
      await session.handle(e);
      if (mounted && e is! SignedOut) showErrorToast(context, e);
      return null;
    }
    if (!mounted) return null;
    final add = answer['add']['permissions'].strings;
    final remove = answer['remove']['permissions'].strings;
    final ok = await showConfirmSheet(
      context,
      title: confirm,
      body: [
        t.text(
          'mobile.users.grant.scope',
          args: {
            'cluster': answer.at('scope.cluster').os ?? body['cluster'],
            'namespace': answer.at('scope.namespace').os ?? body['namespace'],
          },
        ),
        if (add.isNotEmpty)
          t.text('mobile.users.grant.adds', args: {'list': add.join(', ')}),
        if (remove.isNotEmpty)
          t.text(
            'mobile.users.grant.removes',
            args: {'list': remove.join(', ')},
          ),
      ].join('\n'),
      confirmLabel: confirm,
      confirmKind: body['operation'] == 'revoke'
          ? GpButtonKind.danger
          : GpButtonKind.primary,
    );
    if (!ok) return null;
    return answer['preview'].os ?? '';
  }

  Future<void> _grant() async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    List<String> clusters;
    try {
      clusters = [
        for (final c in rowsOf(await session.client.call('GET', '/clusters')))
          c['name'].s,
      ];
    } on PanelException {
      clusters = const ['local'];
    }
    if (!mounted) return;
    var cluster = clusters.firstOrNull ?? 'local';
    String? role;
    final namespace = TextEditingController(text: '*');
    final picked = await showFormSheet<Map<String, Object?>>(
      context,
      title: t.text('mobile.users.grant.title'),
      body: t.text('mobile.users.grant.body'),
      submitLabel: t.text('mobile.users.grant.next'),
      listen: [namespace],
      canSubmit: () => role != null && namespace.text.trim().isNotEmpty,
      fields: (context, refresh) => [
        GpSelectField(
          label: t.text('mobile.dns.cluster'),
          value: cluster,
          onPressed: clusters.length < 2
              ? null
              : () async {
                  final c = await pickOption<String>(
                    context,
                    title: t.text('mobile.dns.cluster'),
                    options: [
                      for (final c in clusters)
                        GpOption(value: c, title: c, selected: c == cluster),
                    ],
                  );
                  if (c != null) {
                    cluster = c;
                    refresh();
                  }
                },
        ),
        GpTextField(
          label: t.text('mobile.users.grant.namespace'),
          controller: namespace,
          placeholder: '*',
          helper: t.text('mobile.users.grant.namespace_helper'),
          mono: true,
        ),
        GpSelectField(
          label: t.text('mobile.users.role'),
          value: role,
          placeholder: t.text('mobile.common.choose'),
          onPressed: () async {
            final r = await _pickRole(t.text('mobile.users.role'), role);
            if (r != null) {
              role = r;
              refresh();
            }
          },
        ),
      ],
      onSubmit: () async => {
        'roleName': role,
        'cluster': cluster,
        'namespace': namespace.text.trim(),
        'kind': 'workload',
        'operation': 'assign',
      },
    );
    namespace.dispose();
    if (picked == null || !mounted) return;
    final token = await _preview(picked, t.text('mobile.users.grant.action'));
    if (token == null || !mounted) return;
    final done = await runCall(
      context,
      () => session.client.call(
        'POST',
        '$_path/bindings',
        body: {...picked, 'preview': token},
      ),
      success: t.text('mobile.users.grant.done'),
    );
    if (done) await _bindings.load();
  }

  Future<void> _revoke(J b) async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    final body = {
      'roleName': b['roleName'].s,
      'cluster': b['cluster'].s,
      'namespace': b['namespace'].s,
      'kind': 'workload',
      'operation': 'revoke',
    };
    final token = await _preview(body, t.text('mobile.users.grant.revoke'));
    if (token == null || !mounted) return;
    final done = await runCall(
      context,
      () => session.client.call(
        'DELETE',
        '$_path/bindings/${Uri.encodeComponent(b['roleName'].s)}/'
            '${Uri.encodeComponent(b['namespace'].s)}',
        query: {
          'cluster': b['cluster'].s,
          'kind': 'workload',
          'preview': token,
        },
      ),
      success: t.text('mobile.users.grant.revoked'),
    );
    if (done) await _bindings.load();
  }

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    final u = widget.user;
    return GpPage(
      title: u['username'].s,
      body: ListenableBuilder(
        listenable: _bindings,
        builder: (context, _) {
          final extra = [
            for (final b in _bindings.data?.list ?? const <J>[])
              if (b['kind'].s == 'workload') b,
          ];
          return GpListBody(
            top: 16,
            onRefresh: _bindings.load,
            children: [
              GpGroup(
                children: [
                  GpSelectField(
                    label: t.text('mobile.users.panel_role'),
                    value: _role,
                    helper: t.text('mobile.users.panel_role_helper'),
                    onPressed: widget.roles.isEmpty
                        ? null
                        : () => unawaited(_changeRole()),
                  ),
                ],
              ),
              GpSectionLabel(t.text('mobile.users.extra_roles')),
              if (_bindings.firstLoad)
                const GpListSkeleton()
              else
                GpGroup(
                  children: [
                    for (final b in extra)
                      GpListRow(
                        leading: const GpLeadingTile(icon: GpIcons.shield),
                        title: b['roleName'].s,
                        subtitle:
                            '${b['cluster'].s} / '
                            '${b['namespace'].s == '*' ? t.text('mobile.users.grant.all_namespaces') : b['namespace'].s}',
                        onMore: () => unawaited(_revoke(b)),
                        moreLabel: b['roleName'].s,
                      ),
                    if (widget.roles.isNotEmpty)
                      GpRow(
                        icon: GpIcons.plus,
                        title: t.text('mobile.users.grant.title'),
                        onPressed: () => unawaited(_grant()),
                      ),
                  ],
                ),
              Text(t.text('mobile.users.extra_roles_body')),
            ],
          );
        },
      ),
    );
  }
}

/// An administrator's view of one user's MCP tokens (`GET
/// /users/{id}/mcp-tokens`, `userTokens:read` or `users:read`): name,
/// state, last use and expiry; Revoke (`DELETE
/// /users/{id}/mcp-tokens/{tokenId}`) when the answer says `editable`.
class UserMcpTokensPage extends StatelessWidget {
  const UserMcpTokensPage({required this.user, super.key});

  final J user;

  String get _path => '/users/${user['id'].i ?? 0}/mcp-tokens';

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    return LoadedPage(
      title: t.text(
        'mobile.users.tokens_of',
        args: {'name': user['username'].s},
      ),
      fetch: (c) => c.call('GET', _path),
      builder: (context, data, reload) {
        final tokens = rowsOf(data);
        final editable = data['editable'].b;
        if (tokens.isEmpty) {
          return GpListBody(
            top: 16,
            onRefresh: reload,
            children: [
              GpEmptyState(
                icon: GpIcons.key,
                title: t.text('mobile.users.no_tokens'),
              ),
            ],
          );
        }
        return GpListBody(
          top: 16,
          onRefresh: reload,
          children: [
            GpGroup(
              children: [
                for (final tok in tokens)
                  GpListRow(
                    leading: const GpLeadingTile(icon: GpIcons.key),
                    title: tok['name'].s,
                    subtitle: [
                      if (tok['prefix'].os != null) '${tok['prefix'].s}…',
                      if (tok['lastUsedAt'].time != null)
                        t.text(
                          'mobile.mcp.used',
                          args: {'when': whenText(t, tok['lastUsedAt'].time!)},
                        )
                      else
                        t.text('mobile.mcp.never_used'),
                      if (tok['expiresAt'].time != null)
                        t.text(
                          'mobile.mcp.expires',
                          args: {'date': formatDate(tok['expiresAt'].time!)},
                        ),
                    ].join(' · '),
                    tag: tok['revokedAt'].isNull
                        ? null
                        : GpTag(label: t.text('mobile.share.state.revoked')),
                    onMore: editable && tok['revokedAt'].isNull
                        ? () => unawaited(_revoke(context, tok, reload))
                        : null,
                    moreLabel: tok['name'].s,
                  ),
              ],
            ),
          ],
        );
      },
    );
  }

  Future<void> _revoke(
    BuildContext context,
    J tok,
    Future<void> Function() reload,
  ) async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    final ok = await showConfirmSheet(
      context,
      title: t.text('mobile.mcp.revoke_title', args: {'name': tok['name'].s}),
      body: t.text('mobile.mcp.revoke_body'),
      confirmLabel: t.text('mobile.share.revoke'),
    );
    if (!ok || !context.mounted) return;
    final done = await runCall(
      context,
      () => session.client.call('DELETE', '$_path/${tok['id'].i ?? 0}'),
      success: t.text('mobile.mcp.revoked', args: {'name': tok['name'].s}),
    );
    if (done) await reload();
  }
}

/// An administrator's view of one user's SFTP sign-in (`GET
/// /users/{id}/sftp`): whether a password is set and the SSH keys (type,
/// fingerprint, last use; never the key itself). Revoke the password
/// (`DELETE /users/{id}/sftp/password`) or remove a key (`DELETE
/// /users/{id}/sftp/keys/{keyId}`); the panel checks the right for each.
class UserSftpPage extends StatelessWidget {
  const UserSftpPage({required this.user, required this.manage, super.key});

  final J user;
  final bool manage;

  String get _path => '/users/${user['id'].i ?? 0}/sftp';

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    return LoadedPage(
      title: t.text('mobile.users.sftp_of', args: {'name': user['username'].s}),
      fetch: (c) => c.call('GET', _path),
      builder: (context, data, reload) {
        final password = data['password'];
        final keys = data['keys'].list;
        return GpListBody(
          top: 16,
          onRefresh: reload,
          children: [
            GpSectionLabel(t.text('mobile.sftp.password')),
            GpGroup(
              children: [
                GpListRow(
                  leading: const GpLeadingTile(icon: GpIcons.lock),
                  title: password.isNull
                      ? t.text('mobile.sftp.password_none')
                      : t.text('mobile.sftp.password_set'),
                  subtitle: password.isNull
                      ? null
                      : password['lastUsedAt'].time == null
                      ? t.text('mobile.sftp.never_used')
                      : t.text(
                          'mobile.sftp.used',
                          args: {
                            'when': whenText(t, password['lastUsedAt'].time!),
                          },
                        ),
                  onMore: manage && !password.isNull
                      ? () => unawaited(
                          _delete(
                            context,
                            '$_path/password',
                            t.text('mobile.sftp.revoke_title'),
                            reload,
                          ),
                        )
                      : null,
                  moreLabel: t.text('mobile.sftp.password'),
                ),
              ],
            ),
            GpSectionLabel(t.text('mobile.sftp.keys')),
            if (keys.isEmpty)
              Text(t.text('mobile.users.no_keys'))
            else
              GpGroup(
                children: [
                  for (final k in keys)
                    GpListRow(
                      leading: const GpLeadingTile(icon: GpIcons.key),
                      title: k['name'].s,
                      subtitle: [
                        k['type'].s,
                        k['fingerprint'].s,
                      ].where((v) => v.isNotEmpty).join(' · '),
                      mono: true,
                      onMore: manage
                          ? () => unawaited(
                              _delete(
                                context,
                                '$_path/keys/${k['id'].i ?? 0}',
                                t.text(
                                  'mobile.sftp.remove_key_title',
                                  args: {'name': k['name'].s},
                                ),
                                reload,
                              ),
                            )
                          : null,
                      moreLabel: k['name'].s,
                    ),
                ],
              ),
          ],
        );
      },
    );
  }

  Future<void> _delete(
    BuildContext context,
    String path,
    String title,
    Future<void> Function() reload,
  ) async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    final ok = await showConfirmSheet(
      context,
      title: title,
      body: t.text('mobile.users.sftp_revoke_body'),
      confirmLabel: t.text('mobile.share.revoke'),
    );
    if (!ok || !context.mounted) return;
    final done = await runCall(
      context,
      () => session.client.call('DELETE', path),
    );
    if (done) await reload();
  }
}

/// "Sign-in providers": the single sign-on providers of the panel
/// (`GET /auth/providers`), read-only; they are set in the installation
/// or in Panel settings, Authentication.
class SignInProvidersList extends StatelessWidget {
  const SignInProvidersList({super.key});

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    final session = SessionScope.of(context);
    return _Loaded(
      fetch: () => session.client.call('GET', '/auth/providers'),
      builder: (context, data, reload) {
        final providers = [
          for (final p in data['providers'].list)
            if (p['kind'].s != 'local') p,
        ];
        return GpListBody(
          top: 16,
          onRefresh: reload,
          children: [
            if (providers.isEmpty)
              GpEmptyState(
                icon: GpIcons.globe,
                title: t.text('mobile.users.providers.none.title'),
                body: t.text('mobile.users.providers.none.body'),
              )
            else
              GpGroup(
                children: [
                  for (final p in providers)
                    GpListRow(
                      leading: const GpLeadingTile(icon: GpIcons.globe),
                      title: p['label'].os ?? p['name'].s,
                      subtitle: [
                        p['name'].s,
                        p['kind'].s.toUpperCase(),
                      ].join(' · '),
                    ),
                ],
              ),
            Text(t.text('mobile.users.providers.body')),
          ],
        );
      },
    );
  }
}

/// "Service accounts": machine accounts. The panel has no list of them
/// yet (machine-to-machine tokens are planned), so the list says so.
class ServiceAccountsList extends StatelessWidget {
  const ServiceAccountsList({super.key});

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    return GpListBody(
      top: 16,
      children: [
        GpEmptyState(
          icon: GpIcons.terminal,
          title: t.text('mobile.users.service.title'),
          body: t.text('mobile.users.service.body'),
        ),
      ],
    );
  }
}

/// A body that reads one answer, with pull to refresh.
class _Loaded extends StatefulWidget {
  const _Loaded({required this.fetch, required this.builder});

  final Future<J> Function() fetch;
  final Widget Function(
    BuildContext context,
    J data,
    Future<void> Function() reload,
  )
  builder;

  @override
  State<_Loaded> createState() => _LoadedState();
}

class _LoadedState extends State<_Loaded> {
  late final Loadable<J> _data;

  @override
  void initState() {
    super.initState();
    _data = Loadable<J>(widget.fetch, session: SessionScope.read(context));
    unawaited(_data.load());
  }

  @override
  void dispose() {
    _data.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LoadView<J>(
    loadable: _data,
    builder: (context, data) => widget.builder(context, data, _data.load),
  );
}
