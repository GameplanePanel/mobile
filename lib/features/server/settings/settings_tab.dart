import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../core/api/client.dart';
import '../../../core/api/errors.dart';
import '../../../core/i18n/translator.dart';
import '../../../ui/components/components.dart';
import '../../../ui/i18n_scope.dart';
import '../../../ui/navigation.dart';
import '../../../ui/page.dart';
import '../../../ui/theme/theme.dart';
import '../../session/session.dart';
import '../server_controller.dart';
import 'access_page.dart';
import 'capture_page.dart';
import 'danger_page.dart';
import 'schedules_page.dart';
import 'section_page.dart';
import 'server_object_pages.dart';
import 'settings_shared.dart';
import 'share_links_page.dart';
import 'tunnel_credentials.dart';

/// One row of the Settings tab.
enum SettingsEntry {
  general,
  version,
  game,
  resources,
  networking,
  environment,
  lifecycle,
  schedules,
  capture,
  placement,
  security,
  access,
  shareLinks,
  danger;

  String get messageId => 'mobile.settings.section.$name';

  /// The typed section of `GET /servers/{name}/settings/{section}`, or null
  /// for the rows with their own screen.
  String? get section => switch (this) {
    general ||
    version ||
    game ||
    resources ||
    networking ||
    environment ||
    lifecycle ||
    placement ||
    security => name,
    _ => null,
  };

  GpIcons get icon => switch (this) {
    general => GpIcons.settings,
    version => GpIcons.tag,
    game => GpIcons.sliders,
    resources => GpIcons.cpu,
    networking => GpIcons.network,
    environment => GpIcons.braces,
    lifecycle => GpIcons.power,
    schedules => GpIcons.calendar,
    capture => GpIcons.activity,
    placement => GpIcons.mapPin,
    security => GpIcons.shield,
    access => GpIcons.users,
    shareLinks => GpIcons.link,
    danger => GpIcons.alert,
  };
}

/// The groups of rows, in the order of the design.
const List<List<SettingsEntry>> _groups = [
  [
    SettingsEntry.general,
    SettingsEntry.version,
    SettingsEntry.game,
    SettingsEntry.resources,
  ],
  [
    SettingsEntry.networking,
    SettingsEntry.environment,
    SettingsEntry.lifecycle,
    SettingsEntry.schedules,
    SettingsEntry.capture,
  ],
  [
    SettingsEntry.placement,
    SettingsEntry.security,
    SettingsEntry.access,
    SettingsEntry.shareLinks,
  ],
  [SettingsEntry.danger],
];

/// What the signed-in user may do with one server outside the per-server
/// action ids (spec 039 has none for these): owner checks read the
/// server's `gameplane.local/owner-id` annotation; the panel checks again.
class ServerRights {
  ServerRights(this.session, this.controller);

  final PanelSession session;
  final ServerController controller;

  ServerTarget get _t => controller.target;

  bool _scope(String perm) =>
      session.perms.inScope(perm, cluster: _t.cluster, namespace: _t.namespace);

  /// The signed-in user owns the server.
  bool get owner {
    final id = controller.server?.ownerId;
    final me = session.user?.id;
    return id != null && me != null && id == me;
  }

  /// Share links: the owner only (`MountShareLinks`).
  bool get shareLinks => owner;

  /// Network capture: `captures:manage` where the server runs.
  bool get capture => _scope('captures:manage');

  /// Transfer ownership and wipe: the owner or an admin of the namespace
  /// (`requireOwnerOrAdmin`).
  bool get transfer => owner || _scope('*');
  bool get wipe => owner || _scope('*');

  /// Delete: `servers:write` or the owner.
  bool get delete => owner || _scope('servers:write');

  bool get danger => transfer || wipe || delete;
}

/// Whether [entry] shows for the user.
bool settingsEntryVisible(SettingsEntry entry, ServerRights rights) {
  final c = rights.controller;
  final section = entry.section;
  if (entry == SettingsEntry.environment && c.access?.fullSettings == true) {
    return true;
  }
  if (section != null) return c.can(ServerActions.settingsView(section));
  return switch (entry) {
    SettingsEntry.schedules => c.can(ServerActions.schedulesView),
    // Shown to everyone with the tab: without `captures:manage` it opens
    // the "admins only" screen.
    SettingsEntry.capture => true,
    SettingsEntry.access => c.can(ServerActions.membersView),
    SettingsEntry.shareLinks => rights.shareLinks,
    SettingsEntry.danger => rights.danger,
    _ => false,
  };
}

/// The Settings tab of a server: every section the user may see as a row,
/// grouped as in the design; each opens its own screen. On a tablet
/// (from 640 dp for the tab) the chosen section opens beside the list.
class SettingsTab extends StatefulWidget {
  const SettingsTab({required this.controller, super.key});

  final ServerController controller;

  @override
  State<SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<SettingsTab> {
  static const _twoPaneWidth = 640.0;

  SettingsEntry? _open;
  List<J> _versions = const [];

  /// The unsaved changes of the section beside the list, and which section
  /// that is. Another section shown there starts with a new draft.
  SettingsDraft _draft = SettingsDraft();
  SettingsEntry? _draftEntry;

  ServerController get controller => widget.controller;

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    final rights = ServerRights(SessionScope.of(context), controller);
    final groups = [
      for (final g in _groups)
        [
          for (final e in g)
            if (settingsEntryVisible(e, rights)) e,
        ],
    ].where((g) => g.isNotEmpty).toList();
    if (groups.isEmpty) {
      return GpListBody(
        top: 16,
        children: [
          GpEmptyState(
            icon: GpIcons.lock,
            title: t.text('mobile.settings.none.title'),
            body: t.text('mobile.settings.none.body'),
          ),
        ],
      );
    }
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= _twoPaneWidth;
        final visible = [for (final g in groups) ...g];
        final open = wide
            ? (visible.contains(_open) ? _open : visible.first)
            : null;
        if (open != _draftEntry) {
          _draftEntry = open;
          _draft = SettingsDraft();
        }
        final list = GpListBody(
          top: 16,
          children: [
            for (final g in groups)
              GpGroup(
                children: [
                  for (final e in g)
                    GpRow(
                      icon: e.icon,
                      title: t.text(e.messageId),
                      value: _value(t, e),
                      chevron: !wide,
                      selected: e == open,
                      onPressed: () =>
                          unawaited(_choose(context, e, rights, wide: wide)),
                    ),
                ],
              ),
          ],
        );
        if (open == null) return list;
        return Row(
          children: [
            SizedBox(width: 320, child: list),
            Container(width: 1, color: context.colors.separator),
            Expanded(
              child: PaneEmbed(
                child: KeyedSubtree(
                  key: ValueKey(open),
                  child: SettingsDraftScope(
                    draft: _draft,
                    child: _page(
                      context,
                      open,
                      rights,
                      open == SettingsEntry.version ? _versions : const [],
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  /// The value at the end of a row, from the server read last.
  String? _value(Translator t, SettingsEntry e) {
    final server = controller.server;
    if (server == null) return null;
    final spec = J(server.spec);
    String? text(J v) => v.isNull ? null : (v.os ?? '${v.raw}');
    final vars = spec['env'].list.length;
    final limits = [
      ?text(spec.at('resources.limits.cpu')),
      ?text(spec.at('resources.limits.memory')),
    ];
    return switch (e) {
      SettingsEntry.version => spec['version'].os,
      SettingsEntry.resources => limits.isEmpty ? null : limits.join(' · '),
      SettingsEntry.networking =>
        spec.at('tunnel.enabled').b
            ? t.text('mobile.settings.value.tunnel')
            : spec.at('networking.expose').os,
      SettingsEntry.lifecycle =>
        server.suspended
            ? t.text('mobile.state.stopped')
            : spec.at('idle.enabled').b
            ? t.text('mobile.settings.value.sleeps')
            : t.text('mobile.settings.value.always_on'),
      SettingsEntry.capture =>
        spec.at('capture.enabled').b
            ? t.text('mobile.settings.value.on')
            : t.text('mobile.settings.value.off'),
      SettingsEntry.environment =>
        vars == 0
            ? null
            : t.text('mobile.settings.value.vars', args: {'n': vars}),
      _ => null,
    };
  }

  /// The version catalog of the server's module, for the Version section.
  /// Without it the version is edited as text.
  Future<List<J>?> _loadVersions(BuildContext context) async {
    final session = SessionScope.read(context);
    try {
      final template = await session.client.onServer(
        controller.target,
        'GET',
        '/template',
      );
      return template.at('spec.versions').list;
    } on PanelException catch (err) {
      await session.handle(err);
      if (err is SignedOut) return null;
      return const [];
    }
  }

  Future<void> _choose(
    BuildContext context,
    SettingsEntry e,
    ServerRights rights, {
    required bool wide,
  }) async {
    var versions = const <J>[];
    if (e == SettingsEntry.version) {
      final loaded = await _loadVersions(context);
      if (loaded == null || !context.mounted) return;
      versions = loaded;
    }
    if (wide) {
      // Another section replaces the open one and its edits. Asked after
      // the load, so what was typed meanwhile counts.
      if (e != _draftEntry && _draft.dirty) {
        final ok = await confirmDiscardSettings(context);
        if (!ok || !context.mounted) return;
      }
      setState(() {
        _open = e;
        _versions = versions;
      });
      return;
    }
    await pushScreen<void>(context, _page(context, e, rights, versions));
  }

  Widget _page(
    BuildContext context,
    SettingsEntry e,
    ServerRights rights,
    List<J> versions,
  ) {
    final t = I18nScope.of(context);
    final target = controller.target;
    final section = e.section;
    final full = controller.access?.fullSettings == true;
    if (e == SettingsEntry.environment && full) {
      return EnvironmentPage(
        target: target,
        title: t.text(e.messageId),
        schemaSection: controller.can(
          ServerActions.settingsView('environment'),
        ),
      );
    }
    if (section != null) {
      return SettingsSectionPage(
        fullSettings: full,
        target: target,
        section: section,
        title: t.text(e.messageId),
        versions: versions,
        tunnelCredentials: e == SettingsEntry.networking
            ? TunnelCredentialRights(
                canReplace: controller.can(
                  ServerActions.tunnelCredentialsReplace,
                ),
                canRemove: controller.can(
                  ServerActions.tunnelCredentialsRemove,
                ),
              )
            : null,
      );
    }
    return switch (e) {
      SettingsEntry.schedules => SchedulesPage(
        target: target,
        can: controller.can,
      ),
      SettingsEntry.capture =>
        rights.capture ? CapturePage(target: target) : const _AdminsOnlyPage(),
      SettingsEntry.access => AccessPage(target: target, can: controller.can),
      SettingsEntry.shareLinks => ShareLinksPage(target: target),
      _ => DangerZonePage(
        target: target,
        ownerName: controller.server?.ownerName,
        canTransfer: rights.transfer,
        canWipe: rights.wipe,
        canDelete: rights.delete,
      ),
    };
  }
}

/// Network capture for a user without `captures:manage`: what it is, and
/// that only an administrator of the cluster can use it.
class _AdminsOnlyPage extends StatelessWidget {
  const _AdminsOnlyPage();

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    return GpPage(
      title: t.text('mobile.settings.section.capture'),
      body: GpListBody(
        top: 16,
        children: [
          GpEmptyState(
            icon: GpIcons.lock,
            title: t.text('mobile.capture.admins_only.title'),
            body: t.text('mobile.capture.admins_only.body'),
          ),
        ],
      ),
    );
  }
}
