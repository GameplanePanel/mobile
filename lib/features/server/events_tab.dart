import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../ui/components/components.dart';
import '../../ui/format.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/page.dart';
import '../../ui/theme/theme.dart';
import 'events_controller.dart';
import 'overview_tab.dart';

/// The Events tab (`events.view`): every Kubernetes event about the server,
/// newest first, with All / Info / Warnings.
class EventsTab extends StatefulWidget {
  const EventsTab({required this.controller, super.key});

  final EventsController controller;

  @override
  State<EventsTab> createState() => _EventsTabState();
}

class _EventsTabState extends State<EventsTab> {
  int _filter = 0;

  @override
  void initState() {
    super.initState();
    unawaited(widget.controller.refresh());
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final t = I18nScope.of(context);
      final c = context.colors;
      final ctl = widget.controller;
      final all = ctl.all;
      final shown = [
        for (final e in all)
          if (_filter == 0 ||
              (_filter == 1 && !e.warning) ||
              (_filter == 2 && e.warning))
            e,
      ];
      return GpListBody(
        onRefresh: ctl.refresh,
        children: [
          GpSegmented(
            labels: [
              t.text('mobile.events.filter.all'),
              t.text('mobile.events.filter.info'),
              t.text('mobile.events.filter.warnings'),
            ],
            selected: _filter,
            onSelected: (i) => setState(() => _filter = i),
          ),
          if (!ctl.loaded)
            const GpListSkeleton()
          else if (ctl.failed && all.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 40),
              child: GpEmptyState(
                icon: GpIcons.alert,
                title: t.text('mobile.events.failed'),
                actionLabel: t.text('mobile.common.try_again'),
                onAction: () => unawaited(ctl.refresh()),
              ),
            )
          else if (shown.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 40),
              child: GpEmptyState(
                icon: _filter == 2 ? GpIcons.checkCircle : GpIcons.activity,
                title: _filter == 2
                    ? t.text('mobile.events.no_warnings.title')
                    : t.text('mobile.events.none.title'),
                body: _filter == 2
                    ? t.text('mobile.events.no_warnings.body')
                    : t.text('mobile.events.none.body'),
              ),
            )
          else
            GpCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < shown.length; i++)
                    EventRow(
                      title: t.text(
                        'mobile.events.reason.${shown[i].reason}',
                        fallback: shown[i].reason,
                      ),
                      detail: shown[i].message.isEmpty
                          ? whenText(t, shown[i].time)
                          : '${whenText(t, shown[i].time)} · '
                                '${shown[i].message}',
                      dot: eventTone(c, shown[i]),
                      last: i == shown.length - 1,
                    ),
                ],
              ),
            ),
        ],
      );
    },
  );
}
