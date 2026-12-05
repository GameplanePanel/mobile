import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../core/api/client.dart';
import '../../../ui/components/components.dart';
import '../../../ui/i18n_scope.dart';
import '../../../ui/navigation.dart';
import '../../../ui/page.dart';
import '../../session/session.dart';
import 'cron_text.dart';
import 'schedule_page.dart';

/// "Scheduled backups" of a server's Settings: every backup schedule of the
/// server (`GET /schedules`, by `spec.serverRef.name`) with its time in
/// words, destination and whether it is paused. A row opens it
/// ([SchedulePage]); New schedule (`schedules.create`) makes another.
class SchedulesPage extends StatefulWidget {
  const SchedulesPage({required this.target, required this.can, super.key});

  final ServerTarget target;
  final bool Function(String action) can;

  @override
  State<SchedulesPage> createState() => _SchedulesPageState();
}

class _SchedulesPageState extends State<SchedulesPage> {
  late final Loadable<J> _data;

  @override
  void initState() {
    super.initState();
    final session = SessionScope.read(context);
    _data = Loadable<J>(
      () =>
          session.client.call('GET', '/schedules', query: widget.target.query),
      session: session,
    );
    unawaited(_data.load());
  }

  @override
  void dispose() {
    _data.dispose();
    super.dispose();
  }

  Future<void> _open({String? name}) async {
    await pushScreen<void>(
      context,
      SchedulePage(
        target: widget.target,
        can: widget.can,
        scheduleName: name,
        createNew: name == null,
      ),
    );
    await _data.load();
  }

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    final canCreate = widget.can(ServerActions.schedulesCreate);
    return ListenableBuilder(
      listenable: _data,
      builder: (context, _) {
        final rows = [
          for (final s in _data.data?.items ?? const <J>[])
            if (s.at('spec.serverRef.name').s == widget.target.name) s,
        ];
        return GpPage(
          title: t.text('mobile.settings.section.schedules'),
          fab: canCreate && rows.isNotEmpty
              ? GpFab(
                  icon: GpIcons.plus,
                  label: t.text('mobile.schedule.new'),
                  onPressed: () => unawaited(_open()),
                )
              : null,
          body: LoadView<J>(
            loadable: _data,
            builder: (context, _) {
              if (rows.isEmpty) {
                return GpListBody(
                  top: 16,
                  onRefresh: _data.load,
                  children: [
                    GpEmptyState(
                      icon: GpIcons.calendar,
                      title: t.text('mobile.schedule.none.title'),
                      body: t.text('mobile.schedule.none.body'),
                      actionLabel: canCreate
                          ? t.text('mobile.schedule.new')
                          : null,
                      onAction: canCreate ? () => unawaited(_open()) : null,
                    ),
                  ],
                );
              }
              return GpListBody(
                fab: canCreate,
                onRefresh: _data.load,
                children: [
                  GpGroup(
                    children: [
                      for (final s in rows)
                        GpListRow(
                          leading: const GpLeadingTile(icon: GpIcons.calendar),
                          title:
                              describeCron(t, s.at('spec.schedule').s) ??
                              s.at('spec.schedule').s,
                          subtitle: [
                            s.at('spec.repoRef.name').os ??
                                t.text('mobile.schedule.snapshot'),
                            t.text(
                              'mobile.schedule.keeps',
                              args: {
                                'n': s.at('spec.retention.keepLast').i ?? 0,
                              },
                            ),
                          ].join(' · '),
                          tag: s.at('spec.suspend').b
                              ? GpTag(
                                  label: t.text('mobile.schedule.paused'),
                                  tone: GpTone.warning,
                                )
                              : null,
                          chevron: true,
                          onPressed: () =>
                              unawaited(_open(name: s.at('metadata.name').s)),
                        ),
                    ],
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}
