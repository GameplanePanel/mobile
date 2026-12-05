import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../ui/components/components.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/navigation.dart';
import '../../ui/page.dart';
import '../../ui/theme/theme.dart';
import '../panels/panels_pane.dart';
import '../panels/panels_scope.dart';
import '../session/session.dart';
import '../settings/settings_pane.dart';
import 'more_entries.dart';

/// "More" (`Screen / More` in `mobile.fig`): the account, Modules, the admin
/// pages, "Your account" and "This app" (Panels, App settings). A row shows
/// only with the right for its page; a user without any admin right sees
/// no Admin group. On a wide screen the chosen page opens beside the list.
class MorePane extends StatefulWidget {
  const MorePane({this.wide = false, super.key});

  final bool wide;

  @override
  State<MorePane> createState() => _MorePaneState();
}

class _MorePaneState extends State<MorePane> {
  String? _open;

  List<MoreEntry> _entries(BuildContext context) {
    final session = SessionScope.of(context);
    final panels = PanelsScope.of(context);
    return [
      ...adminEntries(session),
      MoreEntry(
        id: 'panels',
        group: MoreGroup.app,
        icon: GpIcons.layers,
        titleId: 'mobile.more.panels',
        value: (_) => '${panels.panels.length}',
        build: (_) => const PanelsPane(pushed: true),
      ),
      MoreEntry(
        id: 'app-settings',
        group: MoreGroup.app,
        icon: GpIcons.settings,
        titleId: 'mobile.more.app_settings',
        build: (_) => const SettingsPane(pushed: true),
      ),
    ];
  }

  void _show(MoreEntry entry, bool wide) {
    if (wide) {
      setState(() => _open = entry.id);
    } else {
      unawaited(pushScreen<void>(context, entry.build(context)));
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final wide = widget.wide && box.maxWidth >= 720;
      final entries = _entries(context);
      final list = GpScreen(
        topBar: GpTopBar.large(title: context.t('mobile.more.title')),
        body: _list(context, entries, wide),
      );
      if (!wide) return list;
      final open =
          entries.where((e) => e.id == _open).firstOrNull ??
          entries.firstOrNull;
      return Row(
        children: [
          SizedBox(width: 380, child: list),
          Container(width: 1, color: context.colors.separator),
          Expanded(
            child: open == null
                ? const SizedBox.shrink()
                : PaneEmbed(
                    child: KeyedSubtree(
                      key: ValueKey(open.id),
                      child: open.build(context),
                    ),
                  ),
          ),
        ],
      );
    },
  );

  Widget _list(BuildContext context, List<MoreEntry> entries, bool wide) {
    final session = SessionScope.of(context);
    final openId = wide ? (_open ?? entries.firstOrNull?.id) : null;
    final children = <Widget>[_AccountCard(session: session)];
    for (final group in MoreGroup.values) {
      final rows = entries.where((e) => e.group == group).toList();
      if (rows.isEmpty) continue;
      children.add(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GpSectionLabel(context.t(group.labelId)),
            GpGroup(
              children: [
                for (final e in rows)
                  GpRow(
                    icon: e.icon,
                    title: context.t(e.titleId),
                    value: e.value?.call(context),
                    chevron: true,
                    selected: e.id == openId,
                    onPressed: () => _show(e, wide),
                  ),
              ],
            ),
          ],
        ),
      );
    }
    return GpListBody(onRefresh: session.loadUser, children: children);
  }
}

/// The signed-in account: initials, name, panel and role.
class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.session});

  final PanelSession session;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final conn = session.connectionOrNull;
    final user = session.user;
    final name = user?.displayName.isNotEmpty == true
        ? user!.displayName
        : user?.username ??
              ((conn?.accountName.isNotEmpty ?? false)
                  ? conn!.accountName
                  : conn?.username ?? '');
    final role = user?.role ?? '';
    return Semantics(
      container: true,
      child: GpCard(
        child: Row(
          children: [
            GpAvatar(initials: initialsFor(name)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GpText.navTitle.copyWith(color: c.foreground),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    session.host,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GpText.caption.copyWith(color: c.muted),
                  ),
                ],
              ),
            ),
            if (role.isNotEmpty && !role.startsWith('@')) ...[
              const SizedBox(width: 8),
              GpTag(label: role, tone: GpTone.accent),
            ],
          ],
        ),
      ),
    );
  }
}
