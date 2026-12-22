part of 'panel_config_pages.dart';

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
        if (manage) ..._editDeleteOptions(t),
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
    bool validName() => isDnsLabel(name.text.trim());
    // Credentials are typed again to change them; on Edit, empty keeps the
    // stored ones.
    bool credsGiven() => kind == 'smtp'
        ? host.text.trim().isNotEmpty
        : url.text.trim().isNotEmpty;
    // Something typed that would be dropped without the host or the URL.
    bool credsPartial() =>
        !credsGiven() &&
        switch (kind) {
          'smtp' =>
            tls != 'starttls' ||
                [
                  port,
                  user,
                  password,
                  from,
                  to,
                ].any((c) => c.text.trim().isNotEmpty),
          'ntfy' || 'webhook' => authz.text.trim().isNotEmpty,
          _ => false,
        };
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
            !credsPartial() &&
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
              error: credsPartial()
                  ? t.text('mobile.dns.credentials_missing')
                  : null,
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
              error: !credsPartial() && (url.text.isEmpty || credsValid())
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

          await _saveNamedRow(
            session.client,
            'notifications',
            'sinks',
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
}
