import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/api/client.dart';
import '../../ui/components/components.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/messages.dart';
import '../../ui/navigation.dart';
import '../../ui/page.dart';
import '../session/session.dart';
import 'admin_common.dart';
import 'user_admin_pages.dart';

enum _UserAction { edit, password, sftp, tokens, delete }

/// "Users and roles": Users (`users:read`; `GET /users` with search; with
/// `users:manage` Create user `POST /users`, and per user Edit
/// ([UserEditPage], `PATCH /users/{id}`), Reset password
/// `POST /users/{id}/reset-password` for local accounts, Delete
/// `DELETE /users/{id}`) and Roles
/// (`roles:read`; `GET /roles`; with `roles:manage` New role, Edit with
/// the permission catalog `GET /roles/permissions` as tick boxes, and
/// Delete for custom roles).
class UsersPage extends StatefulWidget {
  const UsersPage({super.key});

  @override
  State<UsersPage> createState() => _UsersPageState();
}

class _UsersPageState extends State<UsersPage> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    final perms = SessionScope.of(context).perms;
    final tabs = [
      if (perms.global('users:read')) 0,
      if (perms.global('roles:read')) 1,
      if (perms.global('users:read')) ...[2, 3],
    ];
    final tab = tabs.contains(_tab) ? _tab : tabs.firstOrNull ?? 0;
    return GpPage(
      title: t.text('mobile.users.title'),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (tabs.length > 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
              child: GpSegmented(
                labels: [
                  for (final i in tabs)
                    switch (i) {
                      0 => t.text('mobile.users.users'),
                      1 => t.text('mobile.users.roles'),
                      2 => t.text('mobile.users.service.tab'),
                      _ => t.text('mobile.users.providers.tab'),
                    },
                ],
                selected: tabs.indexOf(tab),
                onSelected: (i) => setState(() => _tab = tabs[i]),
              ),
            ),
          Expanded(
            child: switch (tab) {
              0 => _UsersList(manage: perms.global('users:manage')),
              1 => _RolesList(manage: perms.global('roles:manage')),
              2 => const ServiceAccountsList(),
              _ => const SignInProvidersList(),
            },
          ),
        ],
      ),
    );
  }
}

class _UsersList extends StatefulWidget {
  const _UsersList({required this.manage});

  final bool manage;

  @override
  State<_UsersList> createState() => _UsersListState();
}

class _UsersListState extends State<_UsersList> {
  Loadable<J>? _users;
  List<J> _roles = const [];
  final TextEditingController _search = TextEditingController();
  final FocusNode _focus = FocusNode();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_users == null) {
      final session = SessionScope.read(context);
      _users = Loadable<J>(
        () => session.client.call('GET', '/users'),
        session: session,
      );
      unawaited(_users!.load());
      if (widget.manage) unawaited(_loadRoles(session));
    }
  }

  Future<void> _loadRoles(PanelSession session) async {
    try {
      final r = await session.client.call('GET', '/roles');
      if (mounted) setState(() => _roles = rowsOf(r, 'roles'));
    } on Exception {
      // Without the roles the role is typed by name.
    }
  }

  @override
  void initState() {
    super.initState();
    _search.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _users?.dispose();
    _search.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<String?> _pickRole(String? current) {
    final t = I18nScope.of(context);
    return pickOption<String>(
      context,
      title: t.text('mobile.users.role'),
      options: [
        for (final r in _roles)
          GpOption(
            value: r['name'].s,
            title: r['name'].s,
            subtitle: r['description'].os,
            icon: GpIcons.shield,
            selected: r['name'].s == current,
          ),
      ],
    );
  }

  Future<void> _create() async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    final username = TextEditingController();
    final password = TextEditingController();
    var role =
        _roles.where((r) => r['name'].s == 'viewer').firstOrNull?['name'].os ??
        _roles.firstOrNull?['name'].os ??
        'viewer';
    try {
      final ok = await showFormSheet<bool>(
        context,
        title: t.text('mobile.users.create'),
        submitLabel: t.text('mobile.users.create'),
        listen: [username, password],
        canSubmit: () =>
            username.text.trim().isNotEmpty && password.text.length >= 8,
        fields: (context, refresh) => [
          GpTextField(
            label: t.text('mobile.users.username'),
            controller: username,
            placeholder: 'kai',
            autofillHints: const [AutofillHints.newUsername],
          ),
          GpTextField(
            label: t.text('mobile.users.first_password'),
            controller: password,
            placeholder: '',
            obscureText: true,
            helper: t.text('mobile.users.password_helper'),
          ),
          GpSelectField(
            label: t.text('mobile.users.role'),
            value: role,
            onPressed: _roles.isEmpty
                ? null
                : () async {
                    final picked = await _pickRole(role);
                    if (picked != null) {
                      role = picked;
                      refresh();
                    }
                  },
          ),
        ],
        onSubmit: () async {
          await session.client.call(
            'POST',
            '/users',
            body: {
              'username': username.text.trim(),
              'password': password.text,
              'role': role,
            },
          );
          return true;
        },
      );
      if (ok == true && mounted) {
        showToast(
          context,
          t.text('mobile.users.created', args: {'name': username.text.trim()}),
        );
        await _users!.load();
      }
    } finally {
      username.dispose();
      password.dispose();
    }
  }

  Future<void> _actions(J u) async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    final name = u['username'].s;
    final id = u['id'].i ?? 0;
    final local = (u['provider'].os ?? 'local') != 'oidc';
    final me = session.user?.id == id;
    final action = await showActionsSheet<_UserAction>(
      context,
      title: name,
      actions: [
        GpOption(
          value: _UserAction.edit,
          title: t.text('mobile.common.edit'),
          icon: GpIcons.pencil,
        ),
        if (local)
          GpOption(
            value: _UserAction.password,
            title: t.text('mobile.users.reset_password'),
            icon: GpIcons.key,
          ),
        GpOption(
          value: _UserAction.sftp,
          title: t.text('mobile.sftp.title'),
          icon: GpIcons.folder,
        ),
        GpOption(
          value: _UserAction.tokens,
          title: t.text('mobile.mcp.title'),
          icon: GpIcons.key,
        ),
        if (!me)
          GpOption(
            value: _UserAction.delete,
            title: t.text('mobile.common.delete'),
            icon: GpIcons.trash,
            danger: true,
          ),
      ],
    );
    if (action == null || !mounted) return;
    final path = '/users/$id';
    switch (action) {
      case _UserAction.edit:
        await pushScreen<void>(context, UserEditPage(user: u, roles: _roles));
        await _users!.load();
      case _UserAction.sftp:
        await pushScreen<void>(
          context,
          UserSftpPage(user: u, manage: widget.manage),
        );
      case _UserAction.tokens:
        await pushScreen<void>(context, UserMcpTokensPage(user: u));
      case _UserAction.password:
        final password = TextEditingController();
        try {
          final ok = await showFormSheet<bool>(
            context,
            title: t.text('mobile.users.reset_password'),
            body: t.text('mobile.users.reset_body', args: {'name': name}),
            submitLabel: t.text('mobile.users.reset_password'),
            listen: [password],
            canSubmit: () => password.text.length >= 8,
            fields: (context, refresh) => [
              GpTextField(
                label: t.text('mobile.users.new_password'),
                controller: password,
                placeholder: '',
                obscureText: true,
                helper: t.text('mobile.users.password_helper'),
              ),
            ],
            onSubmit: () async {
              await session.client.call(
                'POST',
                '$path/reset-password',
                body: {'password': password.text},
              );
              return true;
            },
          );
          if (ok == true && mounted) {
            showToast(context, t.text('mobile.users.password_reset'));
          }
        } finally {
          password.dispose();
        }
      case _UserAction.delete:
        final ok = await showConfirmSheet(
          context,
          title: t.text('mobile.access.remove_title', args: {'name': name}),
          body: t.text('mobile.users.delete_body'),
          confirmLabel: t.text('mobile.common.delete'),
        );
        if (!ok || !mounted) return;
        final done = await runCall(
          context,
          () => session.client.call('DELETE', path),
          success: t.text('mobile.users.deleted', args: {'name': name}),
        );
        if (done) await _users!.load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    return Stack(
      children: [
        Positioned.fill(
          child: LoadView<J>(
            loadable: _users!,
            builder: (context, data) {
              final q = _search.text.trim().toLowerCase();
              final users = rowsOf(data, 'users')
                ..sort((a, b) => a['username'].s.compareTo(b['username'].s));
              final shown = [
                for (final u in users)
                  if (q.isEmpty ||
                      '${u['username'].s} ${u['displayName'].s} ${u['email'].s}'
                          .toLowerCase()
                          .contains(q))
                    u,
              ];
              return GpListBody(
                onRefresh: _users!.load,
                fab: widget.manage,
                children: [
                  GpSearchField(
                    controller: _search,
                    focusNode: _focus,
                    placeholder: t.text('mobile.users.search'),
                  ),
                  if (shown.isEmpty)
                    GpEmptyState(
                      icon: GpIcons.users,
                      title: t.text('mobile.users.none'),
                    )
                  else
                    GpGroup(
                      children: [
                        for (final u in shown)
                          GpListRow(
                            leading: GpLeadingTile(
                              initials: initialsFor(u['username'].s),
                            ),
                            title: u['displayName'].os?.isNotEmpty ?? false
                                ? u['displayName'].s
                                : u['username'].s,
                            subtitle: [
                              u['username'].s,
                              u['role'].s,
                              t.text(
                                'mobile.users.provider.${u['provider'].os ?? 'local'}',
                                fallback: u['provider'].os ?? 'local',
                              ),
                            ].join(' · '),
                            tag: u['disabled'].b
                                ? GpTag(
                                    label: t.text('mobile.users.disabled'),
                                    tone: GpTone.warning,
                                  )
                                : null,
                            onMore: widget.manage
                                ? () => unawaited(_actions(u))
                                : null,
                            moreLabel: u['username'].s,
                          ),
                      ],
                    ),
                ],
              );
            },
          ),
        ),
        if (widget.manage)
          _cornerFab(
            context,
            GpFab(
              label: t.text('mobile.users.create'),
              icon: GpIcons.userPlus,
              onPressed: () => unawaited(_create()),
            ),
          ),
      ],
    );
  }
}

/// [fab] in the corner of a list that sits under the tabs.
Widget _cornerFab(BuildContext context, GpFab fab) => PositionedDirectional(
  end: 24,
  bottom: 24 + MediaQuery.paddingOf(context).bottom,
  child: fab,
);

class _RolesList extends StatefulWidget {
  const _RolesList({required this.manage});

  final bool manage;

  @override
  State<_RolesList> createState() => _RolesListState();
}

class _RolesListState extends State<_RolesList> {
  Loadable<J>? _roles;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_roles == null) {
      final session = SessionScope.read(context);
      _roles = Loadable<J>(
        () => session.client.call('GET', '/roles'),
        session: session,
      );
      unawaited(_roles!.load());
    }
  }

  @override
  void dispose() {
    _roles?.dispose();
    super.dispose();
  }

  Future<void> _edit(J? role) async {
    await pushScreen<void>(
      context,
      RoleEditPage(role: role, manage: widget.manage),
    );
    await _roles!.load();
  }

  Future<void> _delete(J role) async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    final name = role['name'].s;
    final ok = await showConfirmSheet(
      context,
      title: t.text('mobile.roles.delete_title', args: {'name': name}),
      body: t.text('mobile.roles.delete_body'),
      confirmLabel: t.text('mobile.common.delete'),
    );
    if (!ok || !mounted) return;
    final done = await runCall(
      context,
      () =>
          session.client.call('DELETE', '/roles/${Uri.encodeComponent(name)}'),
      success: t.text('mobile.roles.deleted', args: {'name': name}),
    );
    if (done) await _roles!.load();
  }

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    return Stack(
      children: [
        Positioned.fill(
          child: LoadView<J>(
            loadable: _roles!,
            builder: (context, data) {
              final roles = rowsOf(data, 'roles');
              return GpListBody(
                onRefresh: _roles!.load,
                fab: widget.manage,
                children: [
                  GpGroup(
                    children: [
                      for (final r in roles)
                        GpListRow(
                          leading: const GpLeadingTile(icon: GpIcons.shield),
                          title: r['name'].s,
                          subtitle: [
                            if (r['description'].os?.isNotEmpty ?? false)
                              r['description'].s,
                            t.text(
                              'mobile.roles.permissions',
                              args: {'n': r['permissions'].list.length},
                            ),
                          ].join(' · '),
                          tag: r['builtin'].b
                              ? GpTag(label: t.text('mobile.roles.builtin'))
                              : null,
                          chevron: true,
                          onPressed: () => unawaited(_edit(r)),
                          onMore: widget.manage && !r['builtin'].b
                              ? () => unawaited(_delete(r))
                              : null,
                          moreLabel: r['name'].s,
                        ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
        if (widget.manage)
          _cornerFab(
            context,
            GpFab(
              label: t.text('mobile.roles.new'),
              onPressed: () => unawaited(_edit(null)),
            ),
          ),
      ],
    );
  }
}

/// A role: name, description and its permissions as tick boxes in the
/// groups of `GET /roles/permissions`. New (`POST /roles`) or Save
/// (`PATCH /roles/{name}`); built-in roles and a user without
/// `roles:manage` see it read-only.
class RoleEditPage extends StatefulWidget {
  const RoleEditPage({required this.role, required this.manage, super.key});

  final J? role;
  final bool manage;

  @override
  State<RoleEditPage> createState() => _RoleEditPageState();
}

class _RoleEditPageState extends State<RoleEditPage> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _description = TextEditingController();
  late Set<String> _perms;
  Loadable<List<J>>? _catalog;
  bool _saving = false;

  bool get _editable => widget.manage && !(widget.role?['builtin'].b ?? false);

  @override
  void initState() {
    super.initState();
    final r = widget.role;
    _name.text = r?['name'].s ?? '';
    _description.text = r?['description'].s ?? '';
    _perms = {...?r?['permissions'].strings};
    _name.addListener(_changed);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_catalog == null) {
      final session = SessionScope.read(context);
      _catalog = Loadable<List<J>>(
        () async => (await session.client.call(
          'GET',
          '/roles/permissions',
        ))['groups'].list,
        session: session,
      );
      // Listen after the first notification, which comes before the build.
      unawaited(_catalog!.load());
      _catalog!.addListener(_changed);
    }
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _catalog?.dispose();
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    setState(() => _saving = true);
    final fresh = widget.role == null;
    final done = await runCall(
      context,
      () => session.client.call(
        fresh ? 'POST' : 'PATCH',
        fresh
            ? '/roles'
            : '/roles/${Uri.encodeComponent(widget.role!['name'].s)}',
        body: {
          if (fresh) 'name': _name.text.trim(),
          'description': _description.text.trim(),
          'permissions': _perms.toList()..sort(),
        },
      ),
      success: t.text('mobile.settings.saved'),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (done) Navigator.of(context).pop<void>();
  }

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    final catalog = _catalog!;
    final groups = catalog.data;
    final error = catalog.loading ? null : catalog.error;
    final fresh = widget.role == null;
    return GpPage(
      title: fresh ? t.text('mobile.roles.new') : widget.role!['name'].s,
      bottom: _editable
          ? GpActionBar(
              separator: true,
              children: [
                GpButton(
                  label: t.text('mobile.common.save'),
                  busy: _saving,
                  onPressed:
                      _saving ||
                          groups == null ||
                          _perms.isEmpty ||
                          (fresh && _name.text.trim().isEmpty)
                      ? null
                      : () => unawaited(_save()),
                ),
              ],
            )
          : null,
      body: GpListBody(
        top: 16,
        children: [
          if (fresh)
            GpTextField(
              label: t.text('mobile.roles.name'),
              controller: _name,
              placeholder: 'support',
            ),
          GpTextField(
            label: t.text('mobile.roles.description'),
            controller: _description,
            placeholder: '',
            enabled: _editable,
          ),
          if (groups == null && error != null) ...[
            const SizedBox(height: 56),
            GpEmptyState(
              icon: GpIcons.alert,
              title: t.text('mobile.roles.permissions_failed'),
              body:
                  panelErrorText(t, error).body ??
                  panelErrorText(t, error).title,
              actionLabel: t.text('mobile.common.retry'),
              onAction: () => unawaited(catalog.load()),
            ),
          ] else if (groups == null)
            const GpListSkeleton()
          else
            for (final g in groups) ...[
              GpSectionLabel(g['label'].os ?? g['resource'].s),
              GpGroup(
                children: [
                  for (final p in g['permissions'].list)
                    GpCheckRow(
                      title: p['label'].os ?? p['key'].s,
                      subtitle: p['key'].s,
                      value: _perms.contains(p['key'].s),
                      onChanged: _editable
                          ? (v) => setState(() {
                              if (v) {
                                _perms.add(p['key'].s);
                              } else {
                                _perms.remove(p['key'].s);
                              }
                            })
                          : null,
                    ),
                ],
              ),
            ],
          if (!_editable)
            ReadOnlyNotice(
              title: t.text('mobile.settings.read_only.title'),
              body: t.text('mobile.roles.read_only'),
            ),
        ],
      ),
    );
  }
}
