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

  /// Pulling the history down past this distance reads the newest lines
  /// again.
  static const double _pullDistance = 72;
  bool _armed = false;

  bool _onScroll(ScrollNotification n) {
    final ctl = widget.controller;
    if (n.depth != 0 || ctl.liveMode) return false;
    // The list is reversed: the top of the screen is the end of the scroll.
    final over = n.metrics.pixels - n.metrics.maxScrollExtent;
    if (n is ScrollUpdateNotification) {
      if (n.dragDetails != null) {
        _armed = over >= _pullDistance;
      } else if (_armed) {
        _armed = false;
        unawaited(ctl.reloadHistory());
      }
    } else if (n is ScrollEndNotification && _armed) {
      _armed = false;
      unawaited(ctl.reloadHistory());
    }
    return false;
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
      final matches = searching ? ctl.matchCount : 0;
      final closed = ctl.status == LiveStatus.accessChanged;
      final live = ctl.liveMode && !closed;
      final searchNote = matches == 0
          ? context.t('mobile.logs.no_match_note')
          : context.t('mobile.logs.matches', {'n': matches});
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
              searching
                  ? searchNote
                  : context.t(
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
                ctl.paused ? c.muted : c.success,
                searching
                    ? searchNote
                    : ctl.paused
                    ? (ctl.newLines > 0
                          ? context.t('mobile.logs.new_lines', {
                              'n': ctl.newLines,
                            })
                          : context.t('mobile.logs.paused_note'))
                    : context.t('mobile.logs.following', {
                        'n': LogsController.maxLines,
                      }),
              ),
              LiveStatus.reconnecting => (
                context.t('mobile.stream.reconnecting'),
                c.warning,
                context.t('mobile.stream.lines_missed'),
              ),
              _ => (context.t('mobile.stream.connecting'), c.warning, null),
            };
      final error = ctl.error;
      final bottom = MediaQuery.paddingOf(context).bottom;
      final Widget output;
      if (lines.isEmpty || (searching && matches == 0)) {
        output = ColoredBox(
          color: c.fieldBackground,
          child: ListView(
            padding: EdgeInsets.fromLTRB(24, 72, 24, 24 + bottom),
            children: [
              GpEmptyState(
                icon: searching ? GpIcons.search : GpIcons.fileText,
                title: context.t(
                  searching
                      ? 'mobile.logs.no_matches.title'
                      : 'mobile.logs.empty.title',
                ),
                body: searching
                    ? context.t('mobile.logs.no_matches.body', {
                        'query': ctl.query.trim(),
                        'n': lines.length,
                      })
                    : context.t(
                        live
                            ? 'mobile.logs.empty.body_live'
                            : 'mobile.logs.empty.body',
                      ),
              ),
              if (searching) ...[
                const SizedBox(height: 16),
                GpButton(
                  label: context.t('mobile.servers.clear_search'),
                  kind: GpButtonKind.secondary,
                  onPressed: _search.clear,
                ),
              ],
            ],
          ),
        );
      } else {
        output = NotificationListener<ScrollNotification>(
          onNotification: _onScroll,
          child: GpLogView(
            lines: lines,
            marked: searching ? ctl.matches : null,
            bottomPadding: 6 + bottom,
            physics: live
                ? null
                : const AlwaysScrollableScrollPhysics(
                    parent: BouncingScrollPhysics(),
                  ),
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
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                GpSegmented(
                  labels: [
                    context.t('mobile.logs.source_game'),
                    context.t('mobile.logs.source_pod'),
                  ],
                  selected: ctl.source == LogSource.game ? 0 : 1,
                  onSelected: (i) =>
                      ctl.setSource(i == 0 ? LogSource.game : LogSource.pod),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: GpSearchField(
                        controller: _search,
                        focusNode: _focus,
                        placeholder: context.t(
                          'mobile.logs.search_placeholder',
                        ),
                      ),
                    ),
                    if (live) ...[
                      const SizedBox(width: 4),
                      GpIconButton(
                        icon: ctl.paused ? GpIcons.play : GpIcons.pause,
                        label: context.t(
                          ctl.paused
                              ? 'mobile.logs.follow'
                              : 'mobile.logs.pause',
                        ),
                        onPressed: ctl.togglePaused,
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          GpStatusStrip(label: label, dot: dot, note: note),
          if (error != null)
            Container(
              color: c.background,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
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
            child: Stack(
              children: [
                Positioned.fill(child: output),
                if (closed)
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 0,
                    child: Container(
                      color: c.background,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 12,
                      ),
                      child: GpBanner(
                        kind: GpBannerKind.warning,
                        title: context.t('mobile.stream.access_changed.title'),
                        body: context.t('mobile.stream.access_changed.logs'),
                      ),
                    ),
                  ),
                if (live && ctl.paused && ctl.newLines > 0)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 16 + bottom,
                    child: Center(
                      child: _LatestButton(
                        label: context.t('mobile.logs.new_lines', {
                          'n': ctl.newLines,
                        }),
                        onPressed: ctl.togglePaused,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      );
    },
  );
}

/// "24 new lines": jumps to the newest line and follows again.
class _LatestButton extends StatelessWidget {
  const _LatestButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return GpPressable(
      label: label,
      onPressed: onPressed,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsetsDirectional.fromSTEB(14, 0, 18, 0),
        decoration: BoxDecoration(
          color: c.accent,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            GpIcon(GpIcons.arrowDown, color: c.accentForeground, size: 18),
            const SizedBox(width: 8),
            Text(
              label,
              style: GpText.label.copyWith(
                color: c.accentForeground,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
