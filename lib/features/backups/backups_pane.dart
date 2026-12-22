import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/api/client.dart';
import '../../core/api/errors.dart';
import '../../ui/components/components.dart';
import '../../ui/format.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/navigation.dart';
import '../../ui/page.dart';
import '../../ui/theme/theme.dart';
import '../home/home_pane.dart' show backupPhase;
import '../server/settings/cron_text.dart';
import '../server/settings/schedule_page.dart';
import '../session/session.dart';
import 'backup_details.dart';

enum _List { backups, schedules, restores }

enum _ScheduleAction { edit, pause, resume, delete }

/// A fleet item (`GET /fleet/{kind}`): where it is, the object and the
/// role permissions the user holds there.
extension on J {
  String get cluster => at('target.cluster').s;
  String get namespace => at('target.namespace').s;
  J get resource => this['resource'];
  bool may(String perm) {
    final p = this['permissions'].strings;
    return p.contains('*') || p.contains(perm);
  }

  String get serverName => resource.at('spec.serverRef.name').s;
}

/// "Backups" (the third root screen; role permission `backups:read` or
/// `schedules:read` somewhere): Backups, Schedules and Restores of every
/// server the user can see (`GET /fleet/backups|schedules|restores`), a
/// Server filter, Back up now (a server where the user has
/// `backups:write`, its destination, `POST /backups`) and New schedule
/// (`schedules:write`). A backup opens its details; a schedule's sheet
/// has Edit, Pause or Resume and Delete. A cluster that did not answer
/// shows a warning above the rest.
class BackupsPane extends StatefulWidget {
  const BackupsPane({required this.active, this.wide = false, super.key});

  /// The tab is on show (it refreshes only then).
  final bool active;
  final bool wide;

  @override
  State<BackupsPane> createState() => _BackupsPaneState();
}

class _BackupsPaneState extends State<BackupsPane> {
  _List _list = _List.backups;
  final Map<_List, Loadable<J>> _data = {};
  String? _server;
  PanelSession? _session;

  /// A tablet shows the chosen backup ([_openBackup], a uid) beside the
  /// list; set by [build] from the width it gets.
  bool _twoPane = false;
  String? _openBackup;

  /// The backup on show beside the list: the chosen one, else the newest
  /// of the list as filtered.
  String? get _shownBackup {
    final server = _server;
    final rows = [
      for (final i in _current?.data?.items ?? const <J>[])
        if (server == null || i.serverName == server) i,
    ];
    if (rows.any((i) => i.resource.at('metadata.uid').s == _openBackup)) {
      return _openBackup;
    }
    rows.sort((a, b) => _time(b).compareTo(_time(a)));
    return rows.firstOrNull?.resource.at('metadata.uid').s;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final session = SessionScope.of(context);
    if (!identical(session, _session)) {
      _session = session;
      for (final l in _data.values) {
        l.dispose();
      }
      _data.clear();
    }
  }

  @override
  void didUpdateWidget(BackupsPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) unawaited(_reload());
  }

  @override
  void dispose() {
    for (final l in _data.values) {
      l.dispose();
    }
    super.dispose();
  }

  Perms get _perms => _session!.perms;
  bool get _canBackups => _perms.any('backups:read');
  bool get _canSchedules => _perms.any('schedules:read');

  List<_List> get _lists => [
    if (_canBackups) _List.backups,
    if (_canSchedules) _List.schedules,
    if (_canBackups) _List.restores,
  ];

  Loadable<J>? get _current {
    final lists = _lists;
    if (lists.isEmpty) return null;
    final list = lists.contains(_list) ? _list : lists.first;
    return _data.putIfAbsent(list, () {
      final session = _session!;
      return Loadable<J>(
        () => session.client.call('GET', '/fleet/${list.name}'),
        session: session,
      );
    });
  }

  Future<void> _reload() async => _current?.load();

  void _select(_List list) {
    setState(() {
      _list = list;
      _server = null;
    });
  }

  static DateTime _time(J item) =>
      item.resource.at('status.startTime').time ??
      item.resource.at('metadata.creationTimestamp').time ??
      DateTime.fromMillisecondsSinceEpoch(0);

  // ---- Back up now and New schedule ----

  Future<J?> _pickServer(String perm, String title) async {
    final t = I18nScope.of(context);
    final session = _session!;
    J servers;
    try {
      servers = await session.client.call('GET', '/fleet/servers');
    } on PanelException catch (e) {
      await session.handle(e);
      if (mounted && e is! SignedOut) showErrorToast(context, e);
      return null;
    }
    if (!mounted) return null;
    final allowed = [
      for (final s in servers.items)
        if (s.may(perm)) s,
    ]..sort((a, b) => a.at('target.name').s.compareTo(b.at('target.name').s));
    if (allowed.isEmpty) {
      showToast(context, t.text('mobile.backups.no_server'), error: true);
      return null;
    }
    return pickOption<J>(
      context,
      title: title,
      options: [
        for (final s in allowed)
          GpOption(
            value: s,
            title: s.at('target.name').s,
            subtitle: s.cluster,
            icon: GpIcons.server,
          ),
      ],
    );
  }

  ServerTarget _target(J server) => ServerTarget(
    cluster: server.cluster,
    namespace: server.namespace,
    name: server.at('target.name').s,
    uid: server.at('target.uid').s,
  );

  Future<void> _backUpNow() async {
    final t = I18nScope.of(context);
    final session = _session!;
    final server = await _pickServer(
      'backups:write',
      t.text('mobile.backups.choose_server'),
    );
    if (server == null || !mounted) return;
    final target = _target(server);
    List<String> destinations;
    try {
      final d = await session.client.call(
        'GET',
        '/backup-destinations',
        query: target.query,
      );
      destinations = [for (final j in d.items) j['name'].s];
    } on PanelException catch (e) {
      await session.handle(e);
      if (mounted && e is! SignedOut) showErrorToast(context, e);
      return;
    }
    if (!mounted) return;
    if (destinations.isEmpty) {
      showToast(
        context,
        t.text('mobile.backups.no_destination.title'),
        error: true,
      );
      return;
    }
    final destination = destinations.length == 1
        ? destinations.first
        : await pickOption<String>(
            context,
            title: t.text('mobile.backups.choose_destination'),
            options: [
              for (final d in destinations)
                GpOption(value: d, title: d, icon: GpIcons.database),
            ],
          );
    if (destination == null || !mounted) return;
    final ok = await showConfirmSheet(
      context,
      title: t.text(
        'mobile.backups.confirm.title',
        args: {'name': target.name},
      ),
      body: t.text(
        'mobile.backups.confirm.body_destination',
        args: {'destination': destination},
      ),
      confirmLabel: t.text('mobile.backups.confirm.action'),
      confirmKind: GpButtonKind.primary,
    );
    if (!ok || !mounted) return;
    final done = await runCall(
      context,
      () => session.client.createBackup(target, destination: destination),
      success: t.text('mobile.backups.toast_started'),
    );
    if (done) await _reload();
  }

  Future<void> _newSchedule() async {
    final t = I18nScope.of(context);
    final server = await _pickServer(
      'schedules:write',
      t.text('mobile.backups.choose_server'),
    );
    if (server == null || !mounted) return;
    await pushScreen<void>(
      context,
      SchedulePage(target: _target(server), can: (_) => true, createNew: true),
    );
    await _reload();
  }

  // ---- schedules ----

  Future<void> _scheduleActions(J item) async {
    final t = I18nScope.of(context);
    final session = _session!;
    final write = item.may('schedules:write');
    final s = item.resource;
    final paused = s.at('spec.suspend').b;
    final action = await showActionsSheet<_ScheduleAction>(
      context,
      title: item.serverName,
      actions: [
        GpOption(
          value: _ScheduleAction.edit,
          title: write
              ? t.text('mobile.schedule.edit')
              : t.text('mobile.schedule.view'),
          icon: GpIcons.pencil,
        ),
        if (write)
          GpOption(
            value: paused ? _ScheduleAction.resume : _ScheduleAction.pause,
            title: paused
                ? t.text('mobile.schedule.resume')
                : t.text('mobile.schedule.pause'),
            icon: paused ? GpIcons.play : GpIcons.pause,
          ),
        if (write)
          GpOption(
            value: _ScheduleAction.delete,
            title: t.text('mobile.common.delete'),
            icon: GpIcons.trash,
            danger: true,
          ),
      ],
    );
    if (action == null || !mounted) return;
    final name = s.at('metadata.name').s;
    final path = '/schedules/${Uri.encodeComponent(name)}';
    final query = scopeQuery(item.cluster, item.namespace);
    switch (action) {
      case _ScheduleAction.edit:
        await pushScreen<void>(
          context,
          SchedulePage(
            target: ServerTarget(
              cluster: item.cluster,
              namespace: item.namespace,
              name: item.serverName,
              uid: '',
            ),
            can: (a) => write || a == ServerActions.schedulesView,
            scheduleName: name,
          ),
        );
        await _reload();
      case _ScheduleAction.pause || _ScheduleAction.resume:
        final done = await runCall(context, () async {
          final current = await session.client.call('GET', path, query: query);
          final next = current.copy()! as Map<String, Object?>;
          final spec = Map<String, Object?>.from(
            (next['spec'] ?? const <String, Object?>{}) as Map<String, Object?>,
          );
          spec['suspend'] = action == _ScheduleAction.pause;
          next['spec'] = spec;
          await session.client.call('PUT', path, query: query, body: next);
        }, success: t.text('mobile.settings.saved'));
        if (done) await _reload();
      case _ScheduleAction.delete:
        final ok = await showConfirmSheet(
          context,
          title: t.text('mobile.schedule.delete_one_title'),
          body: t.text('mobile.schedule.delete_body'),
          confirmLabel: t.text('mobile.common.delete'),
        );
        if (!ok || !mounted) return;
        final done = await runCall(
          context,
          () => session.client.call(
            'DELETE',
            path,
            query: {
              ...query,
              'expectedUID': s.at('metadata.uid').s,
              'expectedResourceVersion': s.at('metadata.resourceVersion').s,
            },
          ),
          success: t.text('mobile.schedule.deleted'),
        );
        if (done) await _reload();
    }
  }

  // ---- rows ----

  Widget _backupRow(BuildContext context, J item) {
    final t = I18nScope.of(context);
    final b = item.resource;
    final phase = b.at('status.phase').s;
    final (label, tone) = backupPhase(t, phase);
    final size = b.at('status.size').os;
    final repo = b.at('spec.repoRef.name').os;
    return GpListRow(
      leading: GpLeadingTile(initials: initialsFor(item.serverName)),
      title: item.serverName,
      subtitle: [
        whenText(t, _time(item)),
        if (phase == 'Succeeded' && size != null && size.isNotEmpty)
          sizeText(size),
        ?repo,
      ].join(' · '),
      tag: GpTag(label: label, tone: tone),
      chevron: !_twoPane,
      selected: _twoPane && _shownBackup == b.at('metadata.uid').s,
      onPressed: () {
        if (_twoPane) {
          setState(() => _openBackup = b.at('metadata.uid').s);
        } else {
          unawaited(pushScreen<void>(context, _details(item)));
        }
      },
    );
  }

  /// The page of one backup: pushed on a phone, beside the list on a
  /// tablet.
  Widget _details(J item) => BackupDetailsScreen(
    key: ValueKey(item.resource.at('metadata.uid').s),
    backup: item.resource,
    cluster: item.cluster,
    rights: BackupRights(
      restoreExisting: item.may('backups:restore'),
      restoreNew: item.may('backups:restore'),
      download: item.may('backups:read'),
      delete: item.may('backups:write'),
    ),
    onChanged: () => unawaited(_reload()),
  );

  Widget _scheduleRow(BuildContext context, J item) {
    final t = I18nScope.of(context);
    final s = item.resource;
    final cron = s.at('spec.schedule').s;
    final paused = s.at('spec.suspend').b;
    final next = s.at('status.nextScheduleTime').time;
    return GpListRow(
      leading: const GpLeadingTile(icon: GpIcons.calendar),
      title: item.serverName,
      subtitle: [
        describeCron(t, cron) ?? cron,
        if (!paused && next != null)
          t.text(
            'mobile.backups.next_run',
            args: {'when': formatWhen(t, next)},
          ),
        ?s.at('spec.repoRef.name').os,
      ].join(' · '),
      tag: GpTag(
        label: paused
            ? t.text('mobile.schedule.paused')
            : t.text('mobile.schedule.active'),
        tone: paused ? GpTone.warning : GpTone.success,
      ),
      onMore: () => unawaited(_scheduleActions(item)),
      moreLabel: item.serverName,
    );
  }

  Widget _restoreRow(BuildContext context, J item) {
    final t = I18nScope.of(context);
    final r = item.resource;
    final phase = r.at('status.phase').os ?? 'Pending';
    final source =
        r.at('spec.backupRef.name').os ?? r.at('spec.upload.fileName').os ?? '';
    final message = r.at('status.message').os;
    final when =
        r.at('status.completionTime').time ??
        r.at('status.startTime').time ??
        r.at('metadata.creationTimestamp').time;
    final (label, tone) = switch (phase) {
      'Succeeded' => (t.text('mobile.restore.phase.done'), GpTone.success),
      'Failed' => (t.text('mobile.restore.phase.failed'), GpTone.danger),
      'AwaitingConfirmation' => (
        t.text('mobile.restore.phase.waiting'),
        GpTone.warning,
      ),
      _ => (t.text('mobile.restore.phase.running'), GpTone.accent),
    };
    return GpListRow(
      leading: const GpLeadingTile(icon: GpIcons.restore),
      title: item.serverName,
      subtitle: [
        if (when != null) whenText(t, when),
        if (source.isNotEmpty) source,
        if (phase == 'Failed' && message != null && message.isNotEmpty) message,
      ].join(' · '),
      tag: GpTag(label: label, tone: tone),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final lists = _lists;
      final list = lists.contains(_list) ? _list : lists.firstOrNull;
      _twoPane = widget.wide && box.maxWidth >= 720 && list == _List.backups;
      final page = _page(context);
      if (!_twoPane) return page;
      final loadable = _current!;
      return Row(
        children: [
          SizedBox(width: 420, child: page),
          Container(width: 1, color: context.colors.separator),
          Expanded(
            child: ListenableBuilder(
              listenable: loadable,
              builder: (context, _) {
                final server = _server;
                final rows = [
                  for (final i in loadable.data?.items ?? const <J>[])
                    if (server == null || i.serverName == server) i,
                ]..sort((a, b) => _time(b).compareTo(_time(a)));
                final open =
                    rows
                        .where(
                          (i) => i.resource.at('metadata.uid').s == _openBackup,
                        )
                        .firstOrNull ??
                    rows.firstOrNull;
                if (open == null) return const SizedBox.shrink();
                return PaneEmbed(child: _details(open));
              },
            ),
          ),
        ],
      );
    },
  );

  Widget _page(BuildContext context) {
    final t = I18nScope.of(context);
    final lists = _lists;
    final title = t.text('mobile.backups.title');
    if (lists.isEmpty) {
      return GpPage(
        large: true,
        back: false,
        title: title,
        body: GpListBody(
          top: 16,
          children: [
            GpEmptyState(
              icon: GpIcons.lock,
              title: t.text('mobile.backups.no_access.title'),
              body: t.text('mobile.backups.no_access.body'),
            ),
          ],
        ),
      );
    }
    final list = lists.contains(_list) ? _list : lists.first;
    final loadable = _current!;
    if (widget.active && loadable.firstLoad && !loadable.loading) {
      unawaited(Future<void>.microtask(loadable.load));
    }
    final canWrite = switch (list) {
      _List.backups => _perms.any('backups:write'),
      _List.schedules => _perms.any('schedules:write'),
      _List.restores => false,
    };
    return GpPage(
      large: true,
      back: false,
      title: title,
      fab: canWrite
          ? GpFab(
              label: list == _List.backups
                  ? t.text('mobile.backups.back_up_now')
                  : t.text('mobile.schedule.new'),
              icon: list == _List.backups ? GpIcons.archive : GpIcons.plus,
              onPressed: () => unawaited(
                list == _List.backups ? _backUpNow() : _newSchedule(),
              ),
            )
          : null,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (lists.length > 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
              child: GpSegmented(
                labels: [
                  for (final l in lists)
                    t.text('mobile.backups.list.${l.name}'),
                ],
                selected: lists.indexOf(list),
                onSelected: (i) => _select(lists[i]),
              ),
            ),
          Expanded(
            child: LoadView<J>(
              loadable: loadable,
              // [_body] puts it under the filter.
              banner: false,
              builder: (context, data) => _body(context, list, data, canWrite),
            ),
          ),
        ],
      ),
    );
  }

  Widget _body(BuildContext context, _List list, J data, bool fab) {
    final t = I18nScope.of(context);
    final all = [...data.items]..sort((a, b) => _time(b).compareTo(_time(a)));
    final servers = {for (final i in all) i.serverName}.toList()..sort();
    final server = _server;
    final shown = server == null
        ? all
        : [
            for (final i in all)
              if (i.serverName == server) i,
          ];
    final issues = data['issues'].list;
    final noun = t.text('mobile.backups.list.${list.name}');
    return GpListBody(
      fab: fab,
      onRefresh: _reload,
      children: [
        if (data['partial'].b || issues.isNotEmpty)
          GpBanner(
            kind: GpBannerKind.warning,
            title: t.text('mobile.backups.partial.title'),
            body: [
              for (final i in issues)
                '${i['cluster'].s}: ${i['message'].os ?? i['code'].s}',
            ].join('\n'),
          ),
        if (servers.length > 1)
          Row(
            children: [
              GpFilterChip(
                label: server ?? t.text('mobile.backups.filter.server'),
                active: server != null,
                clearLabel: t.text(
                  'mobile.servers.filter.clear',
                  args: {'name': t.text('mobile.backups.filter.server')},
                ),
                onPressed: () => unawaited(_pickFilter(servers)),
                onClear: () => setState(() => _server = null),
              ),
              const Spacer(),
              if (server != null)
                Text(
                  t.text(
                    'mobile.backups.filter.count',
                    args: {
                      'n': shown.length,
                      'total': all.length,
                      'what': noun,
                    },
                  ),
                ),
            ],
          ),
        if (_current?.error case final error?) GpErrorBanner(error: error),
        if (shown.isEmpty)
          GpEmptyState(
            icon: list == _List.schedules ? GpIcons.calendar : GpIcons.archive,
            title: t.text('mobile.backups.empty_${list.name}.title'),
            body: t.text('mobile.backups.empty_${list.name}.body'),
          )
        else
          GpGroup(
            children: [
              for (final i in shown)
                switch (list) {
                  _List.backups => _backupRow(context, i),
                  _List.schedules => _scheduleRow(context, i),
                  _List.restores => _restoreRow(context, i),
                },
            ],
          ),
      ],
    );
  }

  Future<void> _pickFilter(List<String> servers) async {
    final t = I18nScope.of(context);
    final picked = await pickOption<String>(
      context,
      title: t.text('mobile.backups.filter.server'),
      options: [
        for (final s in servers)
          GpOption(
            value: s,
            title: s,
            icon: GpIcons.server,
            selected: s == _server,
          ),
      ],
    );
    if (picked != null && mounted) setState(() => _server = picked);
  }
}
