import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/api/errors.dart';
import '../../core/validation/names.dart';
import '../../ui/components/components.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/navigation.dart';
import '../../ui/page.dart';
import '../session/session.dart';
import 'admin_common.dart';
import 'panel_destinations_page.dart';
import 'panel_config_pages.dart';

export 'panel_destinations_page.dart';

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
/// `destinations:read`; a section also with its own `config:<section>:read`):
/// the admin settings as a list of sections. General is edited here (`PUT
/// /admin/config/general`); Authentication, Mod registries, Notifications
/// and Telemetry open their own pages ([AuthSettingsPage],
/// [ModRegistriesPage], [NotificationsSettingsPage],
/// [TelemetrySettingsPage]); Backup destinations are listed, added and
/// deleted (`/backup-destinations`); About shows the versions (`GET
/// /cluster/info`).
class PanelSettingsPage extends StatelessWidget {
  const PanelSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    final perms = SessionScope.of(context).perms;
    final destinations = perms.any('destinations:read');
    final shown = [
      for (final s in _sections)
        if (switch (s) {
          'destinations' => destinations,
          'about' => perms.global('config:read'),
          _ => sectionAllowed(perms, s, 'read'),
        })
          s,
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
                        manage: sectionAllowed(perms, 'general', 'manage'),
                      ),
                      'auth' => const AuthSettingsPage(),
                      'notifications' => const NotificationsSettingsPage(),
                      'telemetry' => const TelemetrySettingsPage(),
                      'modRegistries' => const ModRegistriesPage(),
                      'destinations' => DestinationsPage(
                        manage: perms.any('destinations:manage'),
                      ),
                      _ => const _AboutPage(),
                    }),
                  ),
                ),
            ],
          ),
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
    if (f == 'defaultNamespace' && !isDnsLabel(v)) {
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
        showErrorToast(
          context,
          e,
          retry: () {
            if (!mounted) return;
            unawaited(_save());
          },
        );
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
