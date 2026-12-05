import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../core/api/client.dart';
import '../../../core/api/errors.dart';
import '../../../ui/components/components.dart';
import '../../../ui/i18n_scope.dart';
import '../../../ui/navigation.dart';
import '../../../ui/page.dart';
import '../../session/session.dart';
import '../server_controller.dart';
import 'access_page.dart';
import 'capture_page.dart';
import 'danger_page.dart';
import 'schedule_page.dart';
import 'section_page.dart';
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
  if (section != null) return c.can(ServerActions.settingsView(section));
  return switch (entry) {
    SettingsEntry.schedules => c.can(ServerActions.schedulesView),
    SettingsEntry.capture => rights.capture,
    SettingsEntry.access => c.can(ServerActions.membersView),
    SettingsEntry.shareLinks => rights.shareLinks,
    SettingsEntry.danger => rights.danger,
    _ => false,
  };
}

/// The Settings tab of a server: every section the user may see as a row,
/// grouped as in the design; each opens its own screen.
class SettingsTab extends StatelessWidget {
  const SettingsTab({required this.controller, super.key});

  final ServerController controller;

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
    return GpListBody(
      top: 16,
      children: [
        for (final g in groups)
          GpGroup(
            children: [
              for (final e in g)
                GpRow(
                  icon: e.icon,
                  title: t.text(e.messageId),
                  chevron: true,
                  onPressed: () => unawaited(_open(context, e, rights)),
                ),
            ],
          ),
      ],
    );
  }

  Future<void> _open(
    BuildContext context,
    SettingsEntry e,
    ServerRights rights,
  ) async {
    final t = I18nScope.of(context);
    final target = controller.target;
    final title = t.text(e.messageId);
    final section = e.section;
    if (section != null) {
      var versions = const <J>[];
      if (e == SettingsEntry.version) {
        final session = SessionScope.read(context);
        try {
          final template = await session.client.onServer(
            target,
            'GET',
            '/template',
          );
          versions = template.at('spec.versions').list;
        } on PanelException catch (err) {
          await session.handle(err);
          if (err is SignedOut) return;
          // Without the catalog the version is edited as text.
        }
        if (!context.mounted) return;
      }
      await pushScreen<void>(
        context,
        SettingsSectionPage(
          target: target,
          section: section,
          title: title,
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
        ),
      );
      return;
    }
    final Widget page = switch (e) {
      SettingsEntry.schedules => SchedulePage(
        target: target,
        can: controller.can,
      ),
      SettingsEntry.capture => CapturePage(target: target),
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
    await pushScreen<void>(context, page);
  }
}
