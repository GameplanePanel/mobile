import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';

import '../../core/api/client.dart';
import '../../core/api/errors.dart';
import '../../core/i18n/translator.dart';
import '../../ui/components/components.dart';
import '../../ui/format.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/page.dart';
import '../session/session.dart';
import 'admin_common.dart';

/// Whether the signed-in user may [effect] (`read`, `manage`, `test`,
/// `replaceCredential`, `removeCredential`) the Panel settings [section],
/// as the panel's `rbac.SectionAllowed` decides it: `config:read` or the
/// section's own `config:<section>:read` to see it; `config:manage` or
/// `config:<section>:<effect>` for the rest. Authentication is changed
/// only by the primary administrator.
bool sectionAllowed(Perms perms, String section, String effect) {
  final view =
      perms.global('config:read') || perms.global('config:$section:read');
  if (effect == 'read') return view;
  if (section == 'auth') return view && perms.fullAdmin;
  return view &&
      (perms.global('config:manage') ||
          perms.global('config:$section:$effect'));
}

final RegExp _dnsLabel = RegExp(r'^[a-z0-9]([-a-z0-9]*[a-z0-9])?$');

/// The rows of a list section ([group] of [section]) as editable maps.
List<Map<String, Object?>> _rows(J section, String group) => [
  for (final r in section[group].list)
    if (r.isMap) r.copy()! as Map<String, Object?>,
];

/// Reads the configuration again, lets [change] edit the rows of [group]
/// and saves the section (`PUT /admin/config/{section}`). The auth section
/// keeps its `helmOverride` unless [helmOverride] replaces it.
Future<void> _saveRows(
  PanelClient client,
  String section,
  String group,
  List<Map<String, Object?>> Function(List<Map<String, Object?>> rows) change, {
  Object? helmOverride,
  bool replaceOverride = false,
}) async {
  final all = await client.call('GET', '/admin/config');
  var rows = _rows(all[section], group);
  if (section == 'auth' && rows.isEmpty) rows = [_localProvider()];
  final body = <String, Object?>{group: change(rows)};
  if (section == 'auth') {
    final keep = replaceOverride
        ? helmOverride
        : all['auth']['helmOverride'].copy();
    if (keep != null) body['helmOverride'] = keep;
  }
  await client.call('PUT', '/admin/config/$section', body: body);
}

Map<String, Object?> _localProvider() => {
  'name': 'Local accounts',
  'kind': 'local',
  'enabled': true,
};

/// The row has a credential reference: `configRef` for a configuration
/// reader, `credentialReferenceConfigured` for a delegated editor.
bool _hasCredential(J row) =>
    (row['configRef'].os ?? '').isNotEmpty ||
    row['credentialReferenceConfigured'].b;

GpTag _onOff(Translator t, bool on) => GpTag(
  label: t.text(on ? 'mobile.settings.value.on' : 'mobile.settings.value.off'),
  tone: on ? GpTone.success : GpTone.neutral,
);

/// `group=role` lines to rules and back.
List<Map<String, String>> _parseRules(String text) => [
  for (final line in text.split('\n'))
    if (line.contains('=') &&
        line.substring(0, line.indexOf('=')).trim().isNotEmpty &&
        line.substring(line.indexOf('=') + 1).trim().isNotEmpty)
      {
        'group': line.substring(0, line.indexOf('=')).trim(),
        'role': line.substring(line.indexOf('=') + 1).trim(),
      },
];

String _rulesText(J rules) =>
    [for (final r in rules.list) '${r['group'].s}=${r['role'].s}'].join('\n');

// ---------------------------------------------------------------------------
// Authentication
// ---------------------------------------------------------------------------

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
        if (!local) ...[
          GpOption(
            value: 'edit',
            title: t.text('mobile.common.edit'),
            icon: GpIcons.pencil,
          ),
          GpOption(
            value: 'delete',
            title: t.text('mobile.common.delete'),
            icon: GpIcons.trash,
            danger: true,
          ),
        ],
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
        _dnsLabel.hasMatch(name.text.trim()) && name.text.trim() != 'helm';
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

          await _saveRows(
            session.client,
            'auth',
            'providers',
            (rows) => adding
                ? [
                    ...rows,
                    apply({'enabled': true}),
                  ]
                : [for (final r in rows) r['name'] == key ? apply(r) : r],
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
                if (ok && context.mounted) {
                  Navigator.of(context).pop(true);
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

// ---------------------------------------------------------------------------
// Notifications
// ---------------------------------------------------------------------------

const List<String> _sinkKinds = ['discord', 'slack', 'ntfy', 'smtp', 'webhook'];

/// The event types of `notify.AllEvents`, in display order.
const List<String> _events = [
  'server.unhealthy',
  'server.recovered',
  'backup.failed',
  'backup.succeeded',
  'restore.failed',
  'restore.succeeded',
];

/// What a sink with no event filter gets (`notify.DefaultOn`).
const Set<String> _defaultEvents = {
  'server.unhealthy',
  'server.recovered',
  'backup.failed',
  'restore.failed',
};

/// "Notifications" (`GET /admin/config` `notifications.sinks`): where the
/// panel sends server health and backup results. Each destination is on or
/// off, can be tested (`POST /admin/notifications/sinks/{name}/test`),
/// edited and deleted; Add destination writes the credentials first (`PUT
/// /admin/notifications/sinks/{name}/secret`, never shown again) and then
/// the row with that `configRef` (`PUT /admin/config/notifications`).
class NotificationsSettingsPage extends StatelessWidget {
  const NotificationsSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    final perms = SessionScope.of(context).perms;
    final manage = sectionAllowed(perms, 'notifications', 'manage');
    final test = sectionAllowed(perms, 'notifications', 'test');
    return LoadedPage(
      title: t.text('mobile.panel.section.notifications'),
      fetch: (c) => c.call('GET', '/admin/config'),
      builder: (context, data, reload) {
        final sinks = data['notifications']['sinks'].list;
        return GpListBody(
          top: 16,
          onRefresh: reload,
          children: [
            Text(t.text('mobile.notify.intro')),
            if (sinks.isEmpty)
              GpEmptyState(
                icon: GpIcons.bell,
                title: t.text('mobile.notify.none.title'),
                body: t.text('mobile.notify.none.body'),
              )
            else
              GpGroup(
                children: [
                  for (final s in sinks)
                    GpListRow(
                      leading: const GpLeadingTile(icon: GpIcons.bell),
                      title: s['name'].s,
                      subtitle: [
                        t.text('mobile.notify.kind.${s['kind'].s}'),
                        _eventsText(t, s['events'].strings),
                      ].join(' · '),
                      tag: !_hasCredential(s)
                          ? GpTag(
                              label: t.text('mobile.notify.no_credentials'),
                              tone: GpTone.warning,
                            )
                          : _onOff(t, s['enabled'].b),
                      onMore: manage || test
                          ? () => unawaited(
                              _actions(context, s, manage, test, reload),
                            )
                          : null,
                      moreLabel: s['name'].s,
                    ),
                ],
              ),
            if (manage)
              GpButton(
                label: t.text('mobile.notify.add'),
                kind: GpButtonKind.secondary,
                onPressed: () => unawaited(_edit(context, null, reload)),
              )
            else
              ReadOnlyNotice(
                title: t.text('mobile.settings.read_only.title'),
                body: t.text('mobile.settings.read_only.body'),
              ),
          ],
        );
      },
    );
  }

  static String _eventsText(Translator t, List<String> events) {
    if (events.isEmpty) return t.text('mobile.notify.events_default');
    if (events.length == _events.length) {
      return t.text('mobile.notify.events_all');
    }
    return t.text('mobile.notify.events_n', args: {'n': events.length});
  }

  Future<void> _actions(
    BuildContext context,
    J s,
    bool manage,
    bool test,
    Future<void> Function() reload,
  ) async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    final name = s['name'].s;
    final on = s['enabled'].b;
    final picked = await showActionsSheet<String>(
      context,
      title: name,
      actions: [
        if (manage)
          GpOption(
            value: 'toggle',
            title: t.text(on ? 'mobile.auth.turn_off' : 'mobile.auth.turn_on'),
            icon: GpIcons.power,
          ),
        if (test)
          GpOption(
            value: 'test',
            title: t.text('mobile.notify.test'),
            icon: GpIcons.send,
          ),
        if (manage) ...[
          GpOption(
            value: 'edit',
            title: t.text('mobile.common.edit'),
            icon: GpIcons.pencil,
          ),
          GpOption(
            value: 'delete',
            title: t.text('mobile.common.delete'),
            icon: GpIcons.trash,
            danger: true,
          ),
        ],
      ],
    );
    if (picked == null || !context.mounted) return;
    final path = '/admin/notifications/sinks/${Uri.encodeComponent(name)}';
    switch (picked) {
      case 'toggle':
        final ok = await runCall(
          context,
          () => _saveRows(
            session.client,
            'notifications',
            'sinks',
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
      case 'test':
        await runCall(
          context,
          () => session.client.call('POST', '$path/test'),
          success: t.text('mobile.notify.test_sent', args: {'name': name}),
        );
      case 'edit':
        await _edit(context, s, reload);
      case 'delete':
        final sure = await showConfirmSheet(
          context,
          title: t.text('mobile.notify.delete_title', args: {'name': name}),
          body: t.text('mobile.notify.delete_body'),
          confirmLabel: t.text('mobile.common.delete'),
        );
        if (!sure || !context.mounted) return;
        final ok = await runCall(context, () async {
          await _saveRows(
            session.client,
            'notifications',
            'sinks',
            (rows) => [
              for (final r in rows)
                if (r['name'] != name) r,
            ],
          );
          try {
            await session.client.call('DELETE', '$path/secret');
          } on ApiError {
            // Not a Secret the panel manages, or already gone.
          }
        }, success: t.text('mobile.auth.deleted', args: {'name': name}));
        if (ok) await reload();
    }
  }

  Future<void> _edit(
    BuildContext context,
    J? s,
    Future<void> Function() reload,
  ) async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    final adding = s == null;
    var kind = s?['kind'].s ?? 'discord';
    var tls = 'starttls';
    final events = <String>{...?s?['events'].strings};
    if (events.isEmpty) events.addAll(_defaultEvents);
    final name = TextEditingController(text: s?['name'].s ?? '');
    final url = TextEditingController();
    final authz = TextEditingController();
    final host = TextEditingController();
    final port = TextEditingController();
    final user = TextEditingController();
    final password = TextEditingController();
    final from = TextEditingController();
    final to = TextEditingController();
    final all = [name, url, authz, host, port, user, password, from, to];
    bool validName() => _dnsLabel.hasMatch(name.text.trim());
    // Credentials are typed again to change them; on Edit, empty keeps the
    // stored ones.
    bool credsGiven() => kind == 'smtp'
        ? host.text.trim().isNotEmpty
        : url.text.trim().isNotEmpty;
    bool credsValid() => kind == 'smtp'
        ? host.text.trim().isNotEmpty &&
              from.text.trim().isNotEmpty &&
              to.text.trim().isNotEmpty
        : url.text.trim().startsWith('https://');
    try {
      final done = await showFormSheet<bool>(
        context,
        title: t.text(
          adding ? 'mobile.notify.add_title' : 'mobile.notify.edit_title',
        ),
        submitLabel: t.text('mobile.common.save'),
        listen: all,
        canSubmit: () =>
            validName() &&
            (adding ? credsValid() : (!credsGiven() || credsValid())),
        fields: (context, refresh) => [
          if (adding) ...[
            GpSelectField(
              label: t.text('mobile.auth.kind_label'),
              value: t.text('mobile.notify.kind.$kind'),
              onPressed: () => unawaited(() async {
                final picked = await pickOption<String>(
                  context,
                  title: t.text('mobile.auth.kind_label'),
                  options: [
                    for (final k in _sinkKinds)
                      GpOption(
                        value: k,
                        title: t.text('mobile.notify.kind.$k'),
                        selected: k == kind,
                      ),
                  ],
                );
                if (picked == null) return;
                kind = picked;
                refresh();
              }()),
            ),
            GpTextField(
              label: t.text('mobile.auth.name'),
              controller: name,
              placeholder: 'team-alerts',
              mono: true,
              error: name.text.isEmpty || validName()
                  ? null
                  : t.text('mobile.modules.add_source.name_invalid'),
            ),
          ],
          if (kind == 'smtp') ...[
            GpTextField(
              label: t.text('mobile.notify.host'),
              controller: host,
              placeholder: adding
                  ? 'smtp.example.com'
                  : t.text('mobile.auth.secret_keep'),
              mono: true,
            ),
            GpTextField(
              label: t.text('mobile.notify.port'),
              controller: port,
              placeholder: '587',
              mono: true,
              keyboardType: TextInputType.number,
            ),
            GpTextField(
              label: t.text('mobile.notify.username'),
              controller: user,
              placeholder: '',
              mono: true,
            ),
            GpTextField(
              label: t.text('mobile.notify.password'),
              controller: password,
              placeholder: '',
              obscureText: true,
            ),
            GpTextField(
              label: t.text('mobile.notify.from'),
              controller: from,
              placeholder: 'gameplane@example.com',
              keyboardType: TextInputType.emailAddress,
            ),
            GpTextField(
              label: t.text('mobile.notify.to'),
              controller: to,
              placeholder: 'ops@example.com',
              keyboardType: TextInputType.emailAddress,
            ),
            GpSelectField(
              label: t.text('mobile.notify.tls'),
              value: t.text('mobile.notify.tls_$tls'),
              onPressed: () => unawaited(() async {
                final picked = await pickOption<String>(
                  context,
                  title: t.text('mobile.notify.tls'),
                  options: [
                    for (final k in const ['starttls', 'implicit', 'none'])
                      GpOption(
                        value: k,
                        title: t.text('mobile.notify.tls_$k'),
                        selected: k == tls,
                      ),
                  ],
                );
                if (picked == null) return;
                tls = picked;
                refresh();
              }()),
            ),
          ] else ...[
            GpTextField(
              label: t.text(
                kind == 'ntfy'
                    ? 'mobile.notify.topic_url'
                    : 'mobile.notify.webhook_url',
              ),
              controller: url,
              placeholder: adding
                  ? switch (kind) {
                      'discord' => 'https://discord.com/api/webhooks/…',
                      'slack' => 'https://hooks.slack.com/services/…',
                      'ntfy' => 'https://ntfy.sh/my-topic',
                      _ => 'https://example.com/hook',
                    }
                  : t.text('mobile.auth.secret_keep'),
              mono: true,
              keyboardType: TextInputType.url,
              helper: t.text('mobile.notify.secret_helper'),
              error: url.text.isEmpty || credsValid()
                  ? null
                  : t.text('mobile.notify.https_only'),
            ),
            if (kind == 'ntfy' || kind == 'webhook')
              GpTextField(
                label: t.text(
                  kind == 'ntfy'
                      ? 'mobile.notify.token'
                      : 'mobile.notify.authorization',
                ),
                controller: authz,
                placeholder: '',
                obscureText: true,
              ),
          ],
          GpSectionLabel(t.text('mobile.notify.events')),
          GpGroup(
            children: [
              for (final e in _events)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  child: GpCheckRow(
                    title: t.text(
                      'mobile.notify.event.${e.replaceAll('.', '_')}',
                    ),
                    value: events.contains(e),
                    onChanged: (v) {
                      if (v) {
                        events.add(e);
                      } else {
                        events.remove(e);
                      }
                      refresh();
                    },
                  ),
                ),
            ],
          ),
        ],
        onSubmit: () async {
          final key = name.text.trim();
          String? ref;
          if (credsGiven()) {
            final answer = await session.client.call(
              'PUT',
              '/admin/notifications/sinks/${Uri.encodeComponent(key)}/secret',
              body: {
                'kind': kind,
                if (kind == 'smtp') ...{
                  'host': host.text.trim(),
                  'port': port.text.trim(),
                  'username': user.text.trim(),
                  'password': password.text,
                  'from': from.text.trim(),
                  'to': to.text.trim(),
                  'tls': tls,
                } else ...{
                  'url': url.text.trim(),
                  if (kind == 'ntfy') 'token': authz.text.trim(),
                  if (kind != 'ntfy') 'authorization': authz.text.trim(),
                },
              },
            );
            ref = answer['name'].os;
          }
          // An event list equal to the default is saved as "no filter".
          final chosen = [
            for (final e in _events)
              if (events.contains(e)) e,
          ];
          final isDefault =
              chosen.length == _defaultEvents.length &&
              chosen.every(_defaultEvents.contains);
          Map<String, Object?> apply(Map<String, Object?> r) {
            final out = {...r, 'name': key, 'kind': kind};
            if (ref != null) out['configRef'] = ref;
            if (isDefault) {
              out.remove('events');
            } else {
              out['events'] = chosen;
            }
            return out;
          }

          await _saveRows(
            session.client,
            'notifications',
            'sinks',
            (rows) => adding
                ? [
                    ...rows,
                    apply({'enabled': true}),
                  ]
                : [for (final r in rows) r['name'] == key ? apply(r) : r],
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
}

// ---------------------------------------------------------------------------
// Telemetry
// ---------------------------------------------------------------------------

/// "Telemetry" (`GET /admin/telemetry`): the basic and extended switches
/// (`PUT /admin/config/telemetry` `{sendMetrics, extended}`; extended goes
/// off with basic), where reports go, the last report, the install ID with
/// Reset (`POST /admin/telemetry/install-id`) and exactly what the next
/// report contains. When the installation turned telemetry off the
/// switches are disabled.
class TelemetrySettingsPage extends StatelessWidget {
  const TelemetrySettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    final manage = sectionAllowed(
      SessionScope.of(context).perms,
      'telemetry',
      'manage',
    );
    return LoadedPage(
      title: t.text('mobile.panel.section.telemetry'),
      fetch: (c) => c.call('GET', '/admin/telemetry'),
      builder: (context, data, reload) {
        final off = data['operatorDisabled'].b;
        final basic = data.at('consent.basic').b;
        final extended = data.at('consent.extended').b;
        final id = data['installId'].os;
        final last = data.at('status.lastSuccessAt').time;
        final preview = data['preview'];
        final can = manage && !off;
        Future<void> save(bool b, bool e) async {
          final ok = await runCall(
            context,
            () => SessionScope.read(context).client.call(
              'PUT',
              '/admin/config/telemetry',
              body: {'sendMetrics': b, 'extended': b && e},
            ),
          );
          if (ok) await reload();
        }

        return GpListBody(
          top: 16,
          onRefresh: reload,
          children: [
            if (off)
              GpBanner(
                kind: GpBannerKind.info,
                title: t.text('mobile.telemetry.off_title'),
                body: t.text('mobile.telemetry.off_body'),
              ),
            GpGroup(
              children: [
                GpSwitchRow(
                  title: t.text('mobile.telemetry.basic'),
                  subtitle: t.text('mobile.telemetry.basic_body'),
                  value: basic,
                  onChanged: can ? (v) => unawaited(save(v, extended)) : null,
                ),
                GpSwitchRow(
                  title: t.text('mobile.telemetry.extended'),
                  subtitle: t.text('mobile.telemetry.extended_body'),
                  value: extended,
                  onChanged: can && basic
                      ? (v) => unawaited(save(basic, v))
                      : null,
                ),
              ],
            ),
            GpGroup(
              children: [
                GpInfoRow(
                  label: t.text('mobile.telemetry.sends_to'),
                  value:
                      data.at('destination.host').os ??
                      t.text('mobile.telemetry.nowhere'),
                ),
                GpInfoRow(
                  label: t.text('mobile.telemetry.last'),
                  value: last == null
                      ? t.text('mobile.telemetry.never')
                      : formatWhen(t, last),
                ),
                GpInfoRow(
                  label: t.text('mobile.telemetry.install_id'),
                  value: id ?? t.text('mobile.telemetry.none'),
                  mono: id != null,
                ),
                if (can && extended && id != null)
                  GpRow(
                    icon: GpIcons.refresh,
                    title: t.text('mobile.telemetry.reset'),
                    onPressed: () => unawaited(_reset(context, reload)),
                  ),
              ],
            ),
            if (!preview.isNull) ...[
              GpSectionLabel(t.text('mobile.telemetry.preview')),
              GpCodeBlock(
                text: const JsonEncoder.withIndent('  ').convert(preview.raw),
              ),
            ],
            if (!manage)
              ReadOnlyNotice(
                title: t.text('mobile.settings.read_only.title'),
                body: t.text('mobile.settings.read_only.body'),
              ),
          ],
        );
      },
    );
  }

  Future<void> _reset(
    BuildContext context,
    Future<void> Function() reload,
  ) async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    final ok = await showConfirmSheet(
      context,
      title: t.text('mobile.telemetry.reset_title'),
      body: t.text('mobile.telemetry.reset_body'),
      confirmLabel: t.text('mobile.telemetry.reset_action'),
    );
    if (!ok || !context.mounted) return;
    final done = await runCall(
      context,
      () => session.client.call('POST', '/admin/telemetry/install-id'),
      success: t.text('mobile.telemetry.reset_done'),
    );
    if (done) await reload();
  }
}

// ---------------------------------------------------------------------------
// Mod registries
// ---------------------------------------------------------------------------

/// Registries that need no key.
const List<String> _openRegistries = ['modrinth', 'thunderstore'];

/// Registries that need an API key (`registry.KeyedProviders`).
const List<String> _keyedRegistries = ['curseforge', 'steam', 'nexus'];

/// "Mod registries" (`GET /admin/config` `modRegistries.registries`): the
/// registries the Mods browser offers. Modrinth and Thunderstore are always
/// there; CurseForge, Steam and Nexus need a key: Set key writes it (`PUT
/// /admin/registries/{provider}/secret`) and saves the row with that
/// `configRef`; Remove key does the reverse. Share the CurseForge key with
/// servers (`GET|PUT /admin/registries/curseforge/share`) needs a key set
/// here (not one from the installation).
class ModRegistriesPage extends StatelessWidget {
  const ModRegistriesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    final perms = SessionScope.of(context).perms;
    final manage = sectionAllowed(perms, 'modRegistries', 'manage');
    final replace = sectionAllowed(perms, 'modRegistries', 'replaceCredential');
    final remove = sectionAllowed(perms, 'modRegistries', 'removeCredential');
    return LoadedPage(
      title: t.text('mobile.panel.section.modRegistries'),
      fetch: (c) async {
        final config = await c.call('GET', '/admin/config');
        Object? share;
        try {
          share = (await c.call(
            'GET',
            '/admin/registries/curseforge/share',
          )).raw;
        } on ApiError {
          // Not allowed or not available: the switch is left out.
        }
        return J({'config': config.raw, 'share': share});
      },
      builder: (context, data, reload) {
        final rows = data.at('config.modRegistries.registries').list;
        final share = data['share'];
        J? rowOf(String p) {
          for (final r in rows) {
            if (r['provider'].s == p) return r;
          }
          return null;
        }

        return GpListBody(
          top: 16,
          onRefresh: reload,
          children: [
            GpGroup(
              children: [
                for (final p in _openRegistries)
                  GpListRow(
                    leading: const GpLeadingTile(icon: GpIcons.puzzle),
                    title: t.text('mobile.registry.$p'),
                    subtitle: t.text('mobile.registries.always'),
                    tag: _onOff(t, true),
                  ),
                for (final p in _keyedRegistries)
                  () {
                    final row = rowOf(p);
                    final keyed = row != null && _hasCredential(row);
                    final fromInstall =
                        p == 'curseforge' &&
                        !keyed &&
                        share['keySource'].s == 'startup-flag';
                    return GpListRow(
                      leading: const GpLeadingTile(icon: GpIcons.puzzle),
                      title: t.text('mobile.registry.$p'),
                      subtitle: t.text(
                        keyed
                            ? 'mobile.registries.key_set'
                            : fromInstall
                            ? 'mobile.registries.key_install'
                            : 'mobile.registries.hidden',
                      ),
                      tag: keyed || fromInstall
                          ? _onOff(t, true)
                          : GpTag(
                              label: t.text('mobile.registries.no_key'),
                              tone: GpTone.warning,
                            ),
                      onMore: manage && (replace || (keyed && remove))
                          ? () => unawaited(
                              _actions(
                                context,
                                p,
                                keyed,
                                replace,
                                remove,
                                reload,
                              ),
                            )
                          : null,
                      moreLabel: t.text('mobile.registry.$p'),
                    );
                  }(),
              ],
            ),
            if (share.isMap)
              GpGroup(
                children: [
                  GpSwitchRow(
                    title: t.text('mobile.registries.share'),
                    subtitle: t.text(
                      share['managedKey'].b
                          ? 'mobile.registries.share_body'
                          : 'mobile.registries.share_needs_key',
                    ),
                    value: share['share'].b,
                    onChanged: manage && share['managedKey'].b
                        ? (v) => unawaited(() async {
                            final ok = await runCall(
                              context,
                              () => SessionScope.read(context).client.call(
                                'PUT',
                                '/admin/registries/curseforge/share',
                                body: {'share': v},
                              ),
                            );
                            if (ok) await reload();
                          }())
                        : null,
                  ),
                ],
              ),
            if (!manage)
              ReadOnlyNotice(
                title: t.text('mobile.settings.read_only.title'),
                body: t.text('mobile.settings.read_only.body'),
              ),
          ],
        );
      },
    );
  }

  Future<void> _actions(
    BuildContext context,
    String provider,
    bool keyed,
    bool replace,
    bool remove,
    Future<void> Function() reload,
  ) async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    final label = t.text('mobile.registry.$provider');
    final picked = await showActionsSheet<String>(
      context,
      title: label,
      actions: [
        if (replace)
          GpOption(
            value: 'set',
            title: t.text(
              keyed
                  ? 'mobile.registries.replace_key'
                  : 'mobile.registries.set_key',
            ),
            icon: GpIcons.key,
          ),
        if (keyed && remove)
          GpOption(
            value: 'remove',
            title: t.text('mobile.registries.remove_key'),
            icon: GpIcons.trash,
            danger: true,
          ),
      ],
    );
    if (picked == null || !context.mounted) return;
    final path = '/admin/registries/${Uri.encodeComponent(provider)}/secret';
    if (picked == 'remove') {
      final sure = await showConfirmSheet(
        context,
        title: t.text('mobile.registries.remove_title', args: {'name': label}),
        body: t.text('mobile.registries.remove_body'),
        confirmLabel: t.text('mobile.registries.remove_key'),
      );
      if (!sure || !context.mounted) return;
      final ok = await runCall(context, () async {
        await _saveRows(
          session.client,
          'modRegistries',
          'registries',
          (rows) => [
            for (final r in rows)
              if (r['provider'] != provider) r,
          ],
        );
        try {
          await session.client.call('DELETE', path);
        } on ApiError {
          // Not a Secret the panel manages.
        }
      });
      if (ok) await reload();
      return;
    }
    final key = TextEditingController();
    try {
      final done = await showFormSheet<bool>(
        context,
        title: t.text('mobile.registries.key_title', args: {'name': label}),
        body: t.text('mobile.registries.key_body'),
        submitLabel: t.text('mobile.common.save'),
        listen: [key],
        canSubmit: () => key.text.trim().isNotEmpty,
        fields: (context, refresh) => [
          GpTextField(
            label: t.text('mobile.registries.api_key'),
            controller: key,
            placeholder: '',
            obscureText: true,
            mono: true,
          ),
        ],
        onSubmit: () async {
          final answer = await session.client.call(
            'PUT',
            path,
            body: {'apiKey': key.text.trim()},
          );
          final ref = answer['name'].s;
          await _saveRows(
            session.client,
            'modRegistries',
            'registries',
            (rows) => [
              for (final r in rows)
                if (r['provider'] != provider) r,
              {'provider': provider, 'configRef': ref},
            ],
          );
          return true;
        },
      );
      if (done == true && context.mounted) {
        showToast(context, t.text('mobile.registries.key_saved'));
        await reload();
      }
    } finally {
      key.dispose();
    }
  }
}
