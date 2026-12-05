import 'package:flutter/widgets.dart';

import '../../ui/components/components.dart';
import '../account/mcp_tokens_page.dart';
import '../account/sftp_page.dart';
import '../admin/audit_page.dart';
import '../admin/clusters_page.dart';
import '../admin/dns_page.dart';
import '../admin/modules_page.dart';
import '../admin/panel_config_pages.dart';
import '../admin/panel_settings_page.dart';
import '../admin/system_logs_page.dart';
import '../admin/users_page.dart';
import '../session/session.dart';

/// The groups of More, in the order they show.
enum MoreGroup {
  panel('mobile.more.group.panel'),
  admin('mobile.more.group.admin'),
  account('mobile.more.group.account'),
  app('mobile.more.group.app');

  const MoreGroup(this.labelId);

  final String labelId;
}

/// One row of More and the page it opens.
class MoreEntry {
  const MoreEntry({
    required this.id,
    required this.group,
    required this.icon,
    required this.titleId,
    required this.build,
    this.value,
  });

  final String id;
  final MoreGroup group;
  final GpIcons icon;
  final String titleId;

  /// The muted value at the end of the row ("6 installed").
  final String? Function(BuildContext context)? value;
  final WidgetBuilder build;
}

/// The rows of Modules, the admin pages and "Your account" the signed-in
/// user may open (README "Who sees what").
List<MoreEntry> adminEntries(PanelSession session) {
  final p = session.perms;
  if (!p.known) return const [];
  return [
    if (p.any('modules:read'))
      MoreEntry(
        id: 'modules',
        group: MoreGroup.panel,
        icon: GpIcons.package,
        titleId: 'mobile.modules.title',
        build: (_) => const ModulesPage(),
      ),
    if (p.any('cluster:read'))
      MoreEntry(
        id: 'clusters',
        group: MoreGroup.admin,
        icon: GpIcons.server,
        titleId: 'mobile.clusters.title',
        build: (_) => const ClustersPage(),
      ),
    if (p.any('cluster:read'))
      MoreEntry(
        id: 'nodes',
        group: MoreGroup.admin,
        icon: GpIcons.hardDrive,
        titleId: 'mobile.nodes.title',
        build: (_) => const NodesPage(),
      ),
    if (p.global('users:read') || p.global('roles:read'))
      MoreEntry(
        id: 'users',
        group: MoreGroup.admin,
        icon: GpIcons.users,
        titleId: 'mobile.users.title',
        build: (_) => const UsersPage(),
      ),
    if (p.global('audit:read'))
      MoreEntry(
        id: 'audit',
        group: MoreGroup.admin,
        icon: GpIcons.history,
        titleId: 'mobile.audit.title',
        build: (_) => const AuditPage(),
      ),
    if (p.fullAdmin)
      MoreEntry(
        id: 'system-logs',
        group: MoreGroup.admin,
        icon: GpIcons.terminal,
        titleId: 'mobile.syslogs.title',
        build: (_) => const SystemLogsPage(),
      ),
    if (const [
          'general',
          'auth',
          'notifications',
          'telemetry',
          'modRegistries',
        ].any((s) => sectionAllowed(p, s, 'read')) ||
        p.any('destinations:read'))
      MoreEntry(
        id: 'panel-settings',
        group: MoreGroup.admin,
        icon: GpIcons.sliders,
        titleId: 'mobile.panel.title',
        build: (_) => const PanelSettingsPage(),
      ),
    // The panel guards every /dns route with `*` cluster-wide on the
    // cluster asked about.
    if (p.anyClusterWide('*'))
      MoreEntry(
        id: 'dns',
        group: MoreGroup.admin,
        icon: GpIcons.globe,
        titleId: 'mobile.dns.title',
        build: (_) => const DnsZonesPage(),
      ),
    // Your account: every signed-in user. The panel has no list-level
    // answer for `sftp.connect`, so SFTP access shows for everyone, as in
    // the dashboard; the page says when SFTP is off.
    MoreEntry(
      id: 'sftp',
      group: MoreGroup.account,
      icon: GpIcons.folder,
      titleId: 'mobile.sftp.title',
      build: (_) => const SftpAccessPage(),
    ),
    MoreEntry(
      id: 'mcp-tokens',
      group: MoreGroup.account,
      icon: GpIcons.key,
      titleId: 'mobile.mcp.title',
      build: (_) => const McpTokensPage(),
    ),
  ];
}
