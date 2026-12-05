import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../ui/components/components.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/messages.dart';
import '../../ui/theme/theme.dart';
import 'live_stream.dart';
import 'logs_controller.dart';

/// The Logs tab: the game or pod log, live (`logs.live`) or as history
/// (`logs.history`), with search and a pause button.
class LogsTab extends StatefulWidget {
  const LogsTab({required this.controller, super.key});

  final LogsController controller;

  @override
  State<LogsTab> createState() => _LogsTabState();
}

class _LogsTabState extends State<LogsTab> {
  late final TextEditingController _search = TextEditingController(
    text: widget.controller.query,
  );
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _search.addListener(() => widget.controller.setQuery(_search.text));
  }

  @override
  void dispose() {
    _search.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final ctl = widget.controller;
      final c = context.colors;
      final t = I18nScope.of(context);
      final lines = ctl.visible;
      final searching = ctl.query.trim().isNotEmpty;
      final closed = ctl.status == LiveStatus.accessChanged;
      final live = ctl.liveMode && !closed;
      final (label, dot, note) = closed
          ? (
              context.t('mobile.stream.closed'),
              c.danger,
              context.t('mobile.stream.not_reconnecting'),
            )
          : !live
          ? (
              context.t('mobile.logs.history_only'),
              c.muted,
              context.t(
                ctl.canLive
                    ? 'mobile.logs.history_note_stopped'
                    : 'mobile.logs.history_note',
              ),
            )
          : switch (ctl.status) {
              LiveStatus.live || LiveStatus.reconnected => (
                ctl.paused
                    ? context.t('mobile.logs.paused')
                    : context.t('mobile.stream.live'),
                ctl.paused ? c.warning : c.success,
                ctl.paused
                    ? context.t('mobile.logs.paused_note')
                    : context.t('mobile.logs.following', {
                        'n': LogsController.maxLines,
                      }),
              ),
              LiveStatus.reconnecting => (
                context.t('mobile.stream.reconnecting'),
                c.warning,
                null,
              ),
              _ => (context.t('mobile.stream.connecting'), c.warning, null),
            };
      final error = ctl.error;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
            child: GpSegmented(
              labels: [
                context.t('mobile.logs.source_game'),
                context.t('mobile.logs.source_pod'),
              ],
              selected: ctl.source == LogSource.game ? 0 : 1,
              onSelected: (i) =>
                  ctl.setSource(i == 0 ? LogSource.game : LogSource.pod),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 12, 12),
            child: Row(
              children: [
                Expanded(
                  child: GpSearchField(
                    controller: _search,
                    focusNode: _focus,
                    placeholder: context.t('mobile.logs.search_placeholder'),
                  ),
                ),
                if (live)
                  GpIconButton(
                    icon: ctl.paused ? GpIcons.play : GpIcons.pause,
                    label: context.t(
                      ctl.paused ? 'mobile.logs.follow' : 'mobile.logs.pause',
                    ),
                    onPressed: ctl.togglePaused,
                  )
                else
                  const SizedBox(width: 12),
              ],
            ),
          ),
          GpStatusStrip(label: label, dot: dot, note: note),
          if (closed)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
              child: GpBanner(
                kind: GpBannerKind.warning,
                title: context.t('mobile.stream.access_changed.title'),
                body: context.t('mobile.stream.access_changed.logs'),
              ),
            ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
              child: Builder(
                builder: (context) {
                  final text = panelErrorText(t, error);
                  return GpBanner(
                    kind: GpBannerKind.error,
                    title: text.title,
                    body: text.body,
                  );
                },
              ),
            ),
          Expanded(
            child: lines.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 40),
                      child: GpEmptyState(
                        icon: searching ? GpIcons.search : GpIcons.server,
                        title: context.t(
                          searching
                              ? 'mobile.logs.no_matches.title'
                              : 'mobile.logs.empty.title',
                        ),
                        body: searching
                            ? context.t('mobile.logs.no_matches.body', {
                                'query': ctl.query.trim(),
                              })
                            : context.t(
                                live
                                    ? 'mobile.logs.empty.body_live'
                                    : 'mobile.logs.empty.body',
                              ),
                      ),
                    ),
                  )
                : GpLogView(
                    lines: lines,
                    header: !live && ctl.hasOlder
                        ? Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: GpButton(
                              label: context.t('mobile.logs.load_older'),
                              kind: GpButtonKind.secondary,
                              busy: ctl.historyBusy,
                              onPressed: () => unawaited(ctl.loadOlder()),
                            ),
                          )
                        : null,
                  ),
          ),
        ],
      );
    },
  );
}
