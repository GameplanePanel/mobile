import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';

import '../../core/api/client.dart';
import '../../core/api/errors.dart';
import '../../ui/components/components.dart';
import '../../ui/format.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/navigation.dart';
import '../../ui/page.dart';
import '../session/session.dart';
import 'admin_common.dart';

/// The sections of Panel settings, in the order they show.
const List<String> _sections = [
  'general',
  'auth',
  'destinations',
  'modRegistries',
  'notifications',
  'telemetry',
  'about',
];

/// "Panel settings" (`config:read`; backup destinations with
/// `destinations:read`): the admin settings as a list of sections. General
/// is edited here (`PUT /admin/config/general`, with `config:manage`);
/// Backup destinations are listed, added and deleted
/// (`/backup-destinations`); About shows the versions
/// (`GET /cluster/info`). Authentication, mod registries, notifications
/// and telemetry are shown read-only, as the panel sends them
/// (`GET /admin/config`).
class PanelSettingsPage extends StatelessWidget {
  const PanelSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    final perms = SessionScope.of(context).perms;
    final config = perms.global('config:read');
    final destinations = perms.any('destinations:read');
    final shown = [
      for (final s in _sections)
        if (s == 'destinations' ? destinations : config) s,
    ];
    return GpPage(
      title: t.text('mobile.panel.title'),
      body: GpListBody(
        top: 16,
        children: [
          GpGroup(
            children: [
              for (final s in shown)
                GpRow(
                  icon: switch (s) {
                    'general' => GpIcons.settings,
                    'auth' => GpIcons.lock,
                    'destinations' => GpIcons.database,
                    'modRegistries' => GpIcons.puzzle,
                    'notifications' => GpIcons.bell,
                    'telemetry' => GpIcons.activity,
                    _ => GpIcons.info,
                  },
                  title: t.text('mobile.panel.section.$s'),
                  chevron: true,
                  onPressed: () => unawaited(
                    pushScreen<void>(context, switch (s) {
                      'general' => GeneralSettingsPage(
                        manage: perms.global('config:manage'),
                      ),
                      'destinations' => DestinationsPage(
                        manage: perms.any('destinations:manage'),
                      ),
                      'about' => const _AboutPage(),
                      _ => _ConfigSectionPage(section: s),
                    }),
                  ),
                ),
            ],
          ),
          Text(t.text('mobile.panel.dashboard_note')),
        ],
      ),
    );
  }
}

/// General: instance name, external address and default namespace.
class GeneralSettingsPage extends StatefulWidget {
  const GeneralSettingsPage({required this.manage, super.key});

  final bool manage;

  @override
  State<GeneralSettingsPage> createState() => _GeneralSettingsPageState();
}

class _GeneralSettingsPageState extends State<GeneralSettingsPage> {
  static const _fields = ['instanceName', 'externalURL', 'defaultNamespace'];
  final Map<String, TextEditingController> _text = {
    for (final f in _fields) f: TextEditingController(),
  };
  Map<String, String> _saved = const {};
  bool _loaded = false;
  Object? _error;
  bool _saving = false;
  bool _conflict = false;

  @override
  void initState() {
    super.initState();
    for (final c in _text.values) {
      c.addListener(() {
        if (mounted) setState(() {});
      });
    }
    unawaited(_load());
  }

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final session = SessionScope.read(context);
    try {
      final all = await session.client.call('GET', '/admin/config');
      if (!mounted) return;
      final g = all['general'];
      setState(() {
        _saved = {for (final f in _fields) f: g[f].os ?? ''};
        for (final f in _fields) {
          _text[f]!.text = _saved[f]!;
        }
        _loaded = true;
        _error = null;
        _conflict = false;
      });
    } on PanelException catch (e) {
      await session.handle(e);
      if (mounted) setState(() => _error = e);
    }
  }

  bool get _dirty => _fields.any((f) => _text[f]!.text != _saved[f]);

  String? _check(String f) {
    final v = _text[f]!.text.trim();
    final t = I18nScope.of(context);
    if (f == 'defaultNamespace' &&
        !RegExp(r'^[a-z0-9]([-a-z0-9]*[a-z0-9])?$').hasMatch(v)) {
      return t.text('mobile.panel.namespace_invalid');
    }
    if (f == 'externalURL' && v.isNotEmpty) {
      final u = Uri.tryParse(v);
      if (u == null || !(u.scheme == 'http' || u.scheme == 'https')) {
        return t.text('mobile.panel.url_invalid');
      }
    }
    return null;
  }

  Future<void> _save() async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    setState(() => _saving = true);
    try {
      await session.client.call(
        'PUT',
        '/admin/config/general',
        body: {for (final f in _fields) f: _text[f]!.text.trim()},
      );
      if (!mounted) return;
      showToast(context, t.text('mobile.settings.saved'));
      await _load();
    } on PanelException catch (e) {
      await session.handle(e);
      if (!mounted) return;
      if (e is ApiError && e.status == 409) {
        setState(() => _conflict = true);
      } else if (e is! SignedOut) {
        showErrorToast(context, e, retry: () => unawaited(_save()));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    final error = _error;
    final valid = _fields.every((f) => _check(f) == null);
    return GpPage(
      title: t.text('mobile.panel.section.general'),
      bottom: _loaded && widget.manage
          ? GpSaveBar(
              dirty: _dirty,
              busy: _saving,
              onDiscard: () {
                for (final f in _fields) {
                  _text[f]!.text = _saved[f]!;
                }
              },
              onSave: valid && !_conflict ? () => unawaited(_save()) : null,
            )
          : null,
      body: !_loaded
          ? (error != null
                ? GpErrorState(error: error, onRetry: () => unawaited(_load()))
                : GpListBody(children: const [GpListSkeleton()]))
          : GpListBody(
              top: 16,
              children: [
                if (_conflict) ...[
                  GpBanner(
                    kind: GpBannerKind.warning,
                    title: t.text('mobile.settings.changed_elsewhere.title'),
                    body: t.text('mobile.settings.changed_elsewhere.body'),
                  ),
                  GpButton(
                    label: t.text('mobile.settings.reload'),
                    kind: GpButtonKind.secondary,
                    onPressed: () => unawaited(_load()),
                  ),
                ],
                for (final f in _fields)
                  GpTextField(
                    label: t.text('mobile.panel.field.$f'),
                    controller: _text[f]!,
                    placeholder: '',
                    enabled: widget.manage,
                    error: _check(f),
                    helper: t.text('mobile.panel.help.$f'),
                  ),
                if (!widget.manage)
                  ReadOnlyNotice(
                    title: t.text('mobile.settings.read_only.title'),
                    body: t.text('mobile.settings.read_only.body'),
                  ),
              ],
            ),
    );
  }
}

/// A section the app shows read-only: the values the panel sends.
class _ConfigSectionPage extends StatelessWidget {
  const _ConfigSectionPage({required this.section});

  final String section;

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    return LoadedPage(
      title: t.text('mobile.panel.section.$section'),
      fetch: (c) => c.call('GET', '/admin/config'),
      builder: (context, data, reload) {
        final value = data[section];
        return GpListBody(
          top: 16,
          onRefresh: reload,
          children: [
            GpNoticeCard(
              icon: GpIcons.monitor,
              title: t.text('mobile.panel.in_dashboard.title'),
              body: t.text('mobile.panel.in_dashboard.body'),
            ),
            if (value.isMap)
              GpGroup(
                children: [
                  for (final e in value.map.entries)
                    GpInfoRow(
                      label: e.key,
                      value: e.value.isMap || e.value.isList
                          ? const JsonEncoder.withIndent('  ')
                                .convert(e.value.raw)
                          : e.value.s,
                      mono: e.value.isMap || e.value.isList,
                    ),
                ],
              )
            else
              Text(t.text('mobile.panel.not_set')),
          ],
        );
      },
    );
  }
}

/// About: the versions of the panel and of Kubernetes.
class _AboutPage extends StatelessWidget {
  const _AboutPage();

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    return LoadedPage(
      title: t.text('mobile.panel.section.about'),
      fetch: (c) => c.call('GET', '/cluster/info'),
      builder: (context, data, reload) => GpListBody(
        top: 16,
        children: [
          GpGroup(
            children: [
              GpInfoRow(
                label: t.text('mobile.panel.gameplane_version'),
                value: data['gameplaneVersion'].os ?? '–',
              ),
              GpInfoRow(
                label: t.text('mobile.clusters.version'),
                value: data['version'].os ?? '–',
              ),
              if (data['updateChannel'].os != null)
                GpInfoRow(
                  label: t.text('mobile.panel.update_channel'),
                  value: data['updateChannel'].s,
                ),
              GpInfoRow(
                label: t.text('mobile.panel.licence'),
                value: 'AGPL-3.0',
              ),
            ],
          ),
          Text(t.text('mobile.panel.update_how')),
        ],
      ),
    );
  }
}

/// Backup destinations (`GET /backup-destinations`): address, stored
/// secrets and creation; with `destinations:manage` Add
/// (`POST /backup-destinations` with name, restic address, repository
/// password and storage credentials as key=value lines) and Delete (the
/// backups themselves stay).
class DestinationsPage extends StatelessWidget {
  const DestinationsPage({required this.manage, super.key});

  final bool manage;

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    return LoadedPage(
      title: t.text('mobile.panel.section.destinations'),
      fetch: (c) => c.call('GET', '/backup-destinations'),
      fab: (context, data, reload) => manage
          ? GpFab(
              label: t.text('mobile.destinations.add'),
              onPressed: () => unawaited(_add(context, reload)),
            )
          : null,
      builder: (context, data, reload) {
        final list = rowsOf(data);
        return GpListBody(
          onRefresh: reload,
          fab: manage,
          children: [
            if (list.isEmpty)
              GpEmptyState(
                icon: GpIcons.database,
                title: t.text('mobile.destinations.empty'),
              )
            else
              GpGroup(
                children: [
                  for (final d in list)
                    GpListRow(
                      leading: const GpLeadingTile(icon: GpIcons.database),
                      title: d['name'].s,
                      subtitle: [
                        d['url'].s,
                        if (d['createdAt'].time != null)
                          formatWhen(t, d['createdAt'].time),
                      ].join(' · '),
                      mono: true,
                      tag: d['hasPassword'].b
                          ? null
                          : GpTag(
                              label: t.text('mobile.destinations.no_password'),
                              tone: GpTone.warning,
                            ),
                      onMore: manage
                          ? () => unawaited(_delete(context, d, reload))
                          : null,
                      moreLabel: d['name'].s,
                    ),
                ],
              ),
          ],
        );
      },
    );
  }

  Future<void> _add(
    BuildContext context,
    Future<void> Function() reload,
  ) async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    final name = TextEditingController();
    final url = TextEditingController();
    final password = TextEditingController();
    final credentials = TextEditingController();
    try {
      final ok = await showFormSheet<bool>(
        context,
        title: t.text('mobile.destinations.add'),
        submitLabel: t.text('mobile.destinations.add'),
        listen: [name, url, password],
        canSubmit: () =>
            RegExp(r'^[a-z0-9]([-a-z0-9]*[a-z0-9])?$').hasMatch(name.text) &&
            url.text.trim().isNotEmpty &&
            password.text.isNotEmpty,
        fields: (context, refresh) => [
          GpTextField(
            label: t.text('mobile.destinations.name'),
            controller: name,
            placeholder: 'offsite',
          ),
          GpTextField(
            label: t.text('mobile.destinations.url'),
            controller: url,
            placeholder: 's3:https://s3.example.com/bucket',
            mono: true,
            helper: t.text('mobile.destinations.url_help'),
          ),
          GpTextField(
            label: t.text('mobile.destinations.password'),
            controller: password,
            placeholder: '',
            obscureText: true,
          ),
          GpTextField(
            label: t.text('mobile.destinations.credentials'),
            controller: credentials,
            placeholder: 'AWS_ACCESS_KEY_ID=…',
            mono: true,
            maxLines: 4,
            minLines: 2,
            helper: t.text('mobile.destinations.credentials_help'),
          ),
        ],
        onSubmit: () async {
          final creds = <String, String>{
            for (final line in credentials.text.split('\n'))
              if (line.contains('='))
                line.substring(0, line.indexOf('=')).trim(): line
                    .substring(line.indexOf('=') + 1)
                    .trim(),
          };
          await session.client.call(
            'POST',
            '/backup-destinations',
            body: {
              'name': name.text.trim(),
              'url': url.text.trim(),
              'password': password.text,
              if (creds.isNotEmpty) 'credentials': creds,
            },
          );
          return true;
        },
      );
      if (ok == true && context.mounted) {
        showToast(context, t.text('mobile.destinations.added'));
        await reload();
      }
    } finally {
      name.dispose();
      url.dispose();
      password.dispose();
      credentials.dispose();
    }
  }

  Future<void> _delete(
    BuildContext context,
    J d,
    Future<void> Function() reload,
  ) async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    final name = d['name'].s;
    final ok = await showConfirmSheet(
      context,
      title: t.text('mobile.destinations.delete_title', args: {'name': name}),
      body: t.text('mobile.destinations.delete_body'),
      confirmLabel: t.text('mobile.common.delete'),
    );
    if (!ok || !context.mounted) return;
    final done = await runCall(
      context,
      () => session.client.call(
        'DELETE',
        '/backup-destinations/${Uri.encodeComponent(name)}',
      ),
      success: t.text('mobile.destinations.deleted'),
    );
    if (done) await reload();
  }
}
