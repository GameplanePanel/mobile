import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../core/api/client.dart';
import '../../../core/api/errors.dart';
import '../../../ui/components/components.dart';
import '../../../ui/i18n_scope.dart';
import '../../../ui/page.dart';
import '../../session/session.dart';

enum _MemberAction { role, remove }

/// "Access" of a server's Settings (spec 039 members): the owner, the
/// members (`GET /servers/{name}/access/members`) with their role, and
/// who has access through a role elsewhere (`.../members/options`). Add by
/// username with a role, change a member's role, remove: each change is
/// previewed first (`POST .../members/preview`) and then sent with the
/// preview's token (`POST .../members`, `PUT` or `DELETE
/// .../members/{userId}`). Buttons follow `members.invite|edit|remove`
/// and the options' `management`.
class AccessPage extends StatefulWidget {
  const AccessPage({required this.target, required this.can, super.key});

  final ServerTarget target;
  final bool Function(String action) can;

  @override
  State<AccessPage> createState() => _AccessPageState();
}

class _AccessPageState extends State<AccessPage> {
  List<J>? _members;
  J _options = J.none;
  Object? _loadError;
  final TextEditingController _username = TextEditingController();
  bool _adding = false;

  @override
  void initState() {
    super.initState();
    _username.addListener(() {
      if (mounted) setState(() {});
    });
    unawaited(_load());
  }

  @override
  void dispose() {
    _username.dispose();
    super.dispose();
  }

  PanelSession get _session => SessionScope.read(context);
  ServerTarget get _t => widget.target;

  Future<void> _load() async {
    final client = _session.client;
    try {
      final members = await client.onServer(_t, 'GET', '/access/members');
      var options = J.none;
      try {
        options = await client.onServer(_t, 'GET', '/access/members/options');
      } on ApiError catch (e) {
        if (!e.isForbidden && !e.isNotFoundOrHidden) rethrow;
      }
      if (!mounted) return;
      setState(() {
        _members = members.items;
        _options = options;
        _loadError = null;
      });
    } on PanelException catch (e) {
      await _session.handle(e);
      if (mounted) setState(() => _loadError = e);
    }
  }

  bool _may(String verb, String action) =>
      widget.can(action) && _options['management'][verb].b;

  List<J> get _roles => _options['roles'].list;

  String _roleNames(J member) {
    final ids = member.at('assignment.roleIds').strings;
    if (ids.isEmpty) {
      return member.at('assignment.grants').list.isEmpty
          ? ''
          : I18nScope.of(context).text('mobile.access.custom_grants');
    }
    return [
      for (final id in ids)
        _roles.where((r) => r['id'].s == id).firstOrNull?['name'].os ?? id,
    ].join(', ');
  }

  Future<String?> _pickRole({String? current}) {
    final t = I18nScope.of(context);
    return pickOption<String>(
      context,
      title: t.text('mobile.access.role'),
      options: [
        for (final r in _roles)
          GpOption(
            value: r['id'].s,
            title: r['name'].s,
            icon: GpIcons.shield,
            selected: r['id'].s == current,
          ),
      ],
    );
  }

  /// Previews [change] and sends it with the preview's token.
  Future<void> _send(
    String method,
    String path,
    Map<String, Object?> change,
  ) async {
    final client = _session.client;
    final preview = await client.onServer(
      _t,
      'POST',
      '/access/members/preview',
      body: change,
    );
    await client.onServer(
      _t,
      method,
      path,
      body: {...change, 'preview': preview['preview'].s},
    );
  }

  Future<void> _add() async {
    final t = I18nScope.of(context);
    final name = _username.text.trim();
    if (name.isEmpty) return;
    final role = _roles.length == 1 ? _roles.first['id'].s : await _pickRole();
    if (role == null || !mounted) return;
    setState(() => _adding = true);
    final ok = await runCall(
      context,
      () => _send('POST', '/access/members', {
        'operation': 'invite',
        'subject': name,
        'roleIds': [role],
      }),
      success: t.text('mobile.access.added', args: {'name': name}),
    );
    if (!mounted) return;
    setState(() => _adding = false);
    if (ok) {
      _username.clear();
      await _load();
    }
  }

  Future<void> _actions(J member) async {
    final t = I18nScope.of(context);
    final name = member['username'].s;
    final id = member['userId'].i ?? 0;
    final action = await showActionsSheet<_MemberAction>(
      context,
      title: name,
      actions: [
        if (_may('edit', ServerActions.membersEdit) && _roles.isNotEmpty)
          GpOption(
            value: _MemberAction.role,
            title: t.text('mobile.access.change_role'),
            icon: GpIcons.shield,
          ),
        if (_may('remove', ServerActions.membersRemove))
          GpOption(
            value: _MemberAction.remove,
            title: t.text('mobile.common.remove'),
            icon: GpIcons.userX,
            danger: true,
          ),
      ],
    );
    if (action == null || !mounted) return;
    switch (action) {
      case _MemberAction.role:
        final ids = member.at('assignment.roleIds').strings;
        final role = await _pickRole(current: ids.firstOrNull);
        if (role == null || !mounted) return;
        final ok = await runCall(
          context,
          () => _send('PUT', '/access/members/$id', {
            'operation': 'edit',
            'userId': id,
            'roleIds': [role],
          }),
          success: t.text('mobile.settings.saved'),
        );
        if (ok) await _load();
      case _MemberAction.remove:
        final ok = await showConfirmSheet(
          context,
          title: t.text('mobile.access.remove_title', args: {'name': name}),
          body: t.text('mobile.access.remove_body'),
          confirmLabel: t.text('mobile.common.remove'),
        );
        if (!ok || !mounted) return;
        final done = await runCall(
          context,
          () => _send('DELETE', '/access/members/$id', {
            'operation': 'remove',
            'userId': id,
          }),
          success: t.text('mobile.access.removed', args: {'name': name}),
        );
        if (done) await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    final members = _members;
    final loadError = _loadError;
    Widget body;
    if (members == null) {
      body = loadError != null
          ? GpErrorState(error: loadError, onRetry: () => unawaited(_load()))
          : GpListBody(children: const [GpListSkeleton()]);
    } else {
      final owner = _options['owner'];
      final inherited = _options['inherited'].list;
      final canAdd =
          _may('invite', ServerActions.membersInvite) && _roles.isNotEmpty;
      final canChange =
          _may('edit', ServerActions.membersEdit) ||
          _may('remove', ServerActions.membersRemove);
      body = GpListBody(
        onRefresh: _load,
        children: [
          if (!owner.isNull) ...[
            GpSectionLabel(t.text('mobile.access.owner')),
            GpGroup(
              children: [
                GpListRow(
                  leading: GpLeadingTile(
                    initials: initialsFor(owner['username'].s),
                    tone: GpTone.accent,
                  ),
                  title: owner['username'].s,
                  subtitle: owner['role'].os,
                ),
              ],
            ),
          ],
          GpSectionLabel(t.text('mobile.access.members')),
          if (members.isEmpty)
            GpEmptyState(
              icon: GpIcons.users,
              title: t.text('mobile.access.empty'),
            )
          else
            GpGroup(
              children: [
                for (final m in members)
                  GpListRow(
                    leading: GpLeadingTile(
                      initials: initialsFor(m['username'].s),
                    ),
                    title: m['username'].s,
                    subtitle: _roleNames(m),
                    onMore: canChange ? () => unawaited(_actions(m)) : null,
                    moreLabel: m['username'].s,
                  ),
              ],
            ),
          if (canAdd) ...[
            GpTextField(
              label: t.text('mobile.access.add_label'),
              controller: _username,
              placeholder: t.text('mobile.access.add_placeholder'),
              autofillHints: const [AutofillHints.username],
              onSubmitted: (_) => unawaited(_add()),
            ),
            GpButton(
              label: t.text('mobile.access.add'),
              kind: GpButtonKind.secondary,
              busy: _adding,
              onPressed: _username.text.trim().isEmpty || _adding
                  ? null
                  : () => unawaited(_add()),
            ),
          ],
          if (inherited.isNotEmpty) ...[
            GpSectionLabel(t.text('mobile.access.inherited')),
            GpGroup(
              children: [
                for (final s in inherited)
                  GpListRow(
                    leading: GpLeadingTile(
                      initials: initialsFor(s['username'].s),
                    ),
                    title: s['username'].s,
                    subtitle: [
                      ?s['role'].os,
                      s['scope'].s,
                    ].where((v) => v.isNotEmpty).join(' · '),
                  ),
              ],
            ),
          ],
          if (!canAdd && !canChange)
            GpNoticeCard(
              icon: GpIcons.eye,
              title: t.text('mobile.settings.read_only.title'),
              body: t.text('mobile.access.read_only'),
            ),
        ],
      );
    }
    return GpPage(title: t.text('mobile.settings.section.access'), body: body);
  }
}
