part of 'panel_config_pages.dart';

/// "Authentication" (`GET /admin/config` `auth`): local accounts and the
/// identity providers, each on or off; Add identity provider (OIDC, Google
/// or GitHub through an OIDC bridge: the client secret goes to `PUT
/// /admin/auth/providers/{name}/secret`, its answer is the provider's
/// `configRef`), Edit and Delete. Roles from groups: the installation's
/// rules (`installTimeSettings.oidcHelmProvider`) or the panel's override
/// of them (`helmOverride`). Changes are for the primary administrator;
/// the panel refuses a save that leaves no way to sign in.
class AuthSettingsPage extends StatelessWidget {
  const AuthSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    final manage = sectionAllowed(
      SessionScope.of(context).perms,
      'auth',
      'manage',
    );
    return LoadedPage(
      title: t.text('mobile.panel.section.auth'),
      fetch: (c) => c.call('GET', '/admin/config'),
      builder: (context, data, reload) {
        final auth = data['auth'];
        final providers = auth['providers'].list.isEmpty
            ? [J(_localProvider())]
            : auth['providers'].list;
        final helm = data.at('installTimeSettings.oidcHelmProvider');
        final override = auth['helmOverride'];
        final rules = override['roleRules'].isList
            ? override['roleRules']
            : helm['roleRules'];
        final overridden = override['roleRules'].isList;
        final fallback =
            override['defaultRole'].os ?? helm['defaultRole'].os ?? '';
        return GpListBody(
          top: 16,
          onRefresh: reload,
          children: [
            Text(t.text('mobile.auth.intro')),
            GpGroup(
              children: [
                for (final p in providers)
                  _providerRow(context, p, providers, helm, manage, reload),
              ],
            ),
            if (manage)
              GpButton(
                label: t.text('mobile.auth.add'),
                kind: GpButtonKind.secondary,
                onPressed: () =>
                    unawaited(_editProvider(context, null, reload)),
              ),
            if (helm.isMap) ...[
              GpSectionLabel(t.text('mobile.auth.rules')),
              GpGroup(
                children: [
                  for (final (i, r) in rules.list.indexed)
                    GpListRow(
                      title: '${r['group'].s} → ${r['role'].s}',
                      subtitle: t.text(
                        overridden
                            ? 'mobile.auth.rule_here'
                            : 'mobile.auth.rule_install',
                        args: {'n': i + 1},
                      ),
                    ),
                  GpListRow(
                    title: t.text(
                      'mobile.auth.fallback_rule',
                      args: {'role': _fallbackName(t, fallback)},
                    ),
                    subtitle: t.text('mobile.auth.fallback'),
                  ),
                  if (manage)
                    GpRow(
                      icon: GpIcons.pencil,
                      title: t.text('mobile.auth.override'),
                      onPressed: () => unawaited(
                        _override(context, rules, fallback, overridden, reload),
                      ),
                    ),
                ],
              ),
            ],
            if (!manage)
              ReadOnlyNotice(
                title: t.text('mobile.settings.read_only.title'),
                body: t.text('mobile.auth.read_only'),
              ),
          ],
        );
      },
    );
  }

  static String _fallbackName(Translator t, String role) => switch (role) {
    '' => 'viewer',
    'deny' => t.text('mobile.auth.no_access'),
    _ => role,
  };

  Widget _providerRow(
    BuildContext context,
    J p,
    List<J> all,
    J helm,
    bool manage,
    Future<void> Function() reload,
  ) {
    final t = I18nScope.of(context);
    final local = p['kind'].s == 'local';
    final issuer = Uri.tryParse(p['issuer'].s)?.host ?? '';
    return GpListRow(
      leading: GpLeadingTile(icon: local ? GpIcons.user : GpIcons.shield),
      title: local
          ? t.text('mobile.auth.local')
          : (p['displayName'].os ?? p['name'].s),
      subtitle: local
          ? t.text('mobile.auth.local_body')
          : [
              t.text('mobile.auth.kind.${p['kind'].s}', fallback: p['kind'].s),
              if (issuer.isNotEmpty) issuer,
            ].join(' · '),
      tag: _onOff(t, p['enabled'].b),
      onMore: manage
          ? () => unawaited(_actions(context, p, all, helm, reload))
          : null,
      moreLabel: p['name'].s,
    );
  }

  Future<void> _actions(
    BuildContext context,
    J p,
    List<J> all,
    J helm,
    Future<void> Function() reload,
  ) async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    final name = p['name'].s;
    final local = p['kind'].s == 'local';
    final on = p['enabled'].b;
    final picked = await showActionsSheet<String>(
      context,
      title: local ? t.text('mobile.auth.local') : name,
      actions: [
        GpOption(
          value: 'toggle',
          title: t.text(on ? 'mobile.auth.turn_off' : 'mobile.auth.turn_on'),
          icon: GpIcons.power,
        ),
        if (!local) ..._editDeleteOptions(t),
      ],
    );
    if (picked == null || !context.mounted) return;
    // Leaving nothing to sign in with is refused by the panel too; say so
    // at once.
    final othersOn = all.any((o) => o['name'].s != name && o['enabled'].b);
    if ((picked == 'delete' || (picked == 'toggle' && on)) &&
        !othersOn &&
        !helm.isMap) {
      showToast(context, t.text('mobile.auth.last_one'), error: true);
      return;
    }
    switch (picked) {
      case 'toggle':
        final ok = await runCall(
          context,
          () => _saveRows(
            session.client,
            'auth',
            'providers',
            (rows) => [
              for (final r in rows)
                r['name'] == name ? {...r, 'enabled': !on} : r,
            ],
          ),
          success: t.text(
            on ? 'mobile.auth.turned_off' : 'mobile.auth.turned_on',
          ),
        );
        if (ok) await reload();
      case 'edit':
        await _editProvider(context, p, reload);
      case 'delete':
        final sure = await showConfirmSheet(
          context,
          title: t.text('mobile.auth.delete_title', args: {'name': name}),
          body: t.text('mobile.auth.delete_body'),
          confirmLabel: t.text('mobile.common.delete'),
        );
        if (!sure || !context.mounted) return;
        final ok = await runCall(context, () async {
          await _saveRows(
            session.client,
            'auth',
            'providers',
            (rows) => [
              for (final r in rows)
                if (r['name'] != name) r,
            ],
          );
          // The managed client secret goes with it; a Secret the panel
          // does not manage is left alone (the panel refuses it).
          try {
            await session.client.call(
              'DELETE',
              '/admin/auth/providers/${Uri.encodeComponent(name)}/secret',
            );
          } on ApiError {
            // Nothing to remove.
          }
        }, success: t.text('mobile.auth.deleted', args: {'name': name}));
        if (ok) await reload();
    }
  }

  Future<void> _editProvider(
    BuildContext context,
    J? p,
    Future<void> Function() reload,
  ) async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    final adding = p == null;
    var kind = p?['kind'].s ?? 'oidc';
    final name = TextEditingController(text: p?['name'].s ?? '');
    final display = TextEditingController(text: p?['displayName'].os ?? '');
    final issuer = TextEditingController(text: p?['issuer'].os ?? '');
    final clientId = TextEditingController(text: p?['clientID'].os ?? '');
    final secret = TextEditingController();
    final claim = TextEditingController(text: p?['groupsClaim'].os ?? '');
    final role = TextEditingController(text: p?['defaultRole'].os ?? '');
    final rules = TextEditingController(
      text: p == null ? '' : _rulesText(p['roleRules']),
    );
    final all = [name, display, issuer, clientId, secret, claim, role, rules];
    bool validName() =>
        isDnsLabel(name.text.trim()) && name.text.trim() != 'helm';
    bool validIssuer() {
      final u = Uri.tryParse(issuer.text.trim());
      return u != null && u.scheme == 'https' && u.host.isNotEmpty;
    }

    try {
      final done = await showFormSheet<bool>(
        context,
        title: t.text(adding ? 'mobile.auth.add' : 'mobile.auth.edit_title'),
        submitLabel: t.text('mobile.common.save'),
        listen: all,
        canSubmit: () =>
            validName() &&
            validIssuer() &&
            clientId.text.trim().isNotEmpty &&
            (!adding || secret.text.isNotEmpty),
        fields: (context, refresh) => [
          if (adding) ...[
            GpSelectField(
              label: t.text('mobile.auth.kind_label'),
              value: t.text('mobile.auth.kind.$kind'),
              onPressed: () => unawaited(() async {
                final picked = await pickOption<String>(
                  context,
                  title: t.text('mobile.auth.kind_label'),
                  options: [
                    for (final k in const ['oidc', 'google', 'github'])
                      GpOption(
                        value: k,
                        title: t.text('mobile.auth.kind.$k'),
                        selected: k == kind,
                      ),
                  ],
                );
                if (picked == null) return;
                kind = picked;
                if (picked == 'google' && issuer.text.isEmpty) {
                  issuer.text = 'https://accounts.google.com';
                }
                refresh();
              }()),
            ),
            GpTextField(
              label: t.text('mobile.auth.name'),
              controller: name,
              placeholder: 'corp-sso',
              mono: true,
              helper: t.text('mobile.auth.name_helper'),
              error: name.text.isEmpty || validName()
                  ? null
                  : t.text('mobile.modules.add_source.name_invalid'),
            ),
          ],
          GpTextField(
            label: t.text('mobile.auth.display_name'),
            controller: display,
            placeholder: 'Company sign-in',
          ),
          GpTextField(
            label: t.text('mobile.auth.issuer'),
            controller: issuer,
            placeholder: 'https://idp.example.com',
            mono: true,
            keyboardType: TextInputType.url,
            error: issuer.text.isEmpty || validIssuer()
                ? null
                : t.text('mobile.auth.issuer_invalid'),
          ),
          GpTextField(
            label: t.text('mobile.auth.client_id'),
            controller: clientId,
            placeholder: 'gameplane',
            mono: true,
          ),
          GpTextField(
            label: t.text('mobile.auth.client_secret'),
            controller: secret,
            placeholder: adding ? '' : t.text('mobile.auth.secret_keep'),
            obscureText: true,
            helper: t.text('mobile.auth.secret_helper'),
          ),
          GpTextField(
            label: t.text('mobile.auth.groups_claim'),
            controller: claim,
            placeholder: 'groups',
            mono: true,
          ),
          GpTextField(
            label: t.text('mobile.auth.rules_label'),
            controller: rules,
            placeholder: 'gameplane-admins=admin',
            mono: true,
            minLines: 2,
            maxLines: 6,
            helper: t.text('mobile.auth.rules_helper'),
          ),
          GpTextField(
            label: t.text('mobile.auth.default_role'),
            controller: role,
            placeholder: 'viewer',
            mono: true,
            helper: t.text('mobile.auth.default_role_helper'),
          ),
        ],
        onSubmit: () async {
          final key = name.text.trim();
          String? ref;
          if (secret.text.isNotEmpty) {
            final answer = await session.client.call(
              'PUT',
              '/admin/auth/providers/${Uri.encodeComponent(key)}/secret',
              body: {'clientSecret': secret.text},
            );
            ref = answer['name'].os;
          }
          final parsed = _parseRules(rules.text);
          Map<String, Object?> apply(Map<String, Object?> r) {
            final out = {...r}
              ..remove('roleMappings')
              ..['name'] = key
              ..['kind'] = kind
              ..['issuer'] = issuer.text.trim()
              ..['clientID'] = clientId.text.trim();
            void set(String k, String v) {
              if (v.isEmpty) {
                out.remove(k);
              } else {
                out[k] = v;
              }
            }

            set('displayName', display.text.trim());
            set('groupsClaim', claim.text.trim());
            set('defaultRole', role.text.trim());
            if (ref != null) out['configRef'] = ref;
            if (parsed.isEmpty) {
              out.remove('roleRules');
            } else {
              out['roleRules'] = parsed;
            }
            return out;
          }

          await _saveNamedRow(
            session.client,
            'auth',
            'providers',
            adding: adding,
            key: key,
            apply: apply,
          );
          return true;
        },
      );
      if (done == true && context.mounted) {
        showToast(context, t.text('mobile.settings.saved'));
        await reload();
      }
    } finally {
      for (final c in all) {
        c.dispose();
      }
    }
  }

  Future<void> _override(
    BuildContext context,
    J rules,
    String fallback,
    bool overridden,
    Future<void> Function() reload,
  ) async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    final text = TextEditingController(text: _rulesText(rules));
    final role = TextEditingController(text: fallback);
    var removing = false;
    try {
      final done = await showFormSheet<bool>(
        context,
        title: t.text('mobile.auth.override'),
        body: t.text('mobile.auth.override_body'),
        submitLabel: t.text('mobile.common.save'),
        fields: (context, refresh) => [
          GpTextField(
            label: t.text('mobile.auth.rules_label'),
            controller: text,
            placeholder: 'gameplane-admins=admin',
            mono: true,
            minLines: 3,
            maxLines: 8,
            helper: t.text('mobile.auth.rules_helper'),
          ),
          GpTextField(
            label: t.text('mobile.auth.default_role'),
            controller: role,
            placeholder: 'viewer',
            mono: true,
            helper: t.text('mobile.auth.default_role_helper'),
          ),
          if (overridden)
            GpButton(
              label: t.text('mobile.auth.use_install'),
              kind: GpButtonKind.secondary,
              onPressed: () => unawaited(() async {
                if (removing) return;
                removing = true;
                try {
                  final ok = await runCall(
                    context,
                    () => _saveRows(
                      session.client,
                      'auth',
                      'providers',
                      (rows) => rows,
                      replaceOverride: true,
                    ),
                    success: t.text('mobile.settings.saved'),
                  );
                  // Close only this sheet, and only while it is on top.
                  if (ok &&
                      context.mounted &&
                      (ModalRoute.of(context)?.isCurrent ?? false)) {
                    Navigator.of(context).pop(true);
                  }
                } finally {
                  removing = false;
                }
              }()),
            ),
        ],
        onSubmit: () async {
          await _saveRows(
            session.client,
            'auth',
            'providers',
            (rows) => rows,
            replaceOverride: true,
            helmOverride: {
              'roleRules': _parseRules(text.text),
              'defaultRole': role.text.trim(),
            },
          );
          return true;
        },
      );
      if (done == true) await reload();
    } finally {
      text.dispose();
      role.dispose();
    }
  }
}
