import 'package:flutter/widgets.dart';

import '../../core/api/client.dart';
import '../../ui/components/components.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/theme/theme.dart';
import 'console_controller.dart';
import 'live_stream.dart';

/// The Console tab: a live stream of the game's console, a command field
/// and the states around it: reconnecting, reconnected, access changed
/// (closed by the panel, no reconnect) and not running. Shown only with
/// `console.send`.
class ConsoleTab extends StatefulWidget {
  const ConsoleTab({required this.controller, super.key});

  final ConsoleController controller;

  @override
  State<ConsoleTab> createState() => _ConsoleTabState();
}

class _ConsoleTabState extends State<ConsoleTab> {
  final TextEditingController _input = TextEditingController();
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _input.addListener(widget.controller.clearProblem);
  }

  @override
  void dispose() {
    _input.removeListener(widget.controller.clearProblem);
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _send() {
    final problem = widget.controller.send(_input.text);
    if (problem == null) {
      _input.removeListener(widget.controller.clearProblem);
      _input.clear();
      _input.addListener(widget.controller.clearProblem);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final ctl = widget.controller;
      if (ctl.mode == ConsoleMode.none) {
        return _Message(
          icon: GpIcons.server,
          title: context.t('mobile.console.none.title'),
          body: context.t('mobile.console.none.body'),
        );
      }
      if (!ctl.serverRunning) {
        final c = context.colors;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GpStatusStrip(
              label: context.t('mobile.stream.offline'),
              dot: c.muted,
              note: context.t('mobile.console.not_running.note'),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(24, 96, 24, 24),
                children: [
                  GpEmptyState(
                    icon: GpIcons.server,
                    title: context.t('mobile.console.not_running.title'),
                    body: context.t('mobile.console.not_running.body'),
                  ),
                ],
              ),
            ),
          ],
        );
      }
      final closed = ctl.status == LiveStatus.accessChanged;
      final c = context.colors;
      final (label, dot, note) = switch (ctl.status) {
        LiveStatus.live => (
          context.t('mobile.stream.live'),
          c.success,
          context.t('mobile.console.last_lines', {
            'n': ConsoleController.maxLines,
          }),
        ),
        LiveStatus.reconnected => (
          context.t('mobile.stream.live'),
          c.success,
          context.t('mobile.console.last_lines', {
            'n': ConsoleController.maxLines,
          }),
        ),
        LiveStatus.reconnecting => (
          context.t('mobile.stream.reconnecting'),
          c.warning,
          context.t('mobile.stream.lines_missed'),
        ),
        LiveStatus.accessChanged => (
          context.t('mobile.stream.closed'),
          c.danger,
          context.t('mobile.stream.not_reconnecting'),
        ),
        LiveStatus.connecting || LiveStatus.idle => (
          context.t('mobile.stream.connecting'),
          c.warning,
          null,
        ),
      };
      final problem = ctl.problem;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GpStatusStrip(label: label, dot: dot, note: note),
          if (closed)
            Container(
              color: c.background,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              child: GpBanner(
                kind: GpBannerKind.warning,
                title: context.t('mobile.stream.access_changed.title'),
                body: context.t('mobile.stream.access_changed.console'),
              ),
            ),
          Expanded(child: GpLogView(lines: ctl.lines, bottomPadding: 8)),
          GpCommandField(
            controller: _input,
            focusNode: _focus,
            placeholder: context.t('mobile.console.placeholder'),
            sendLabel: context.t('mobile.console.send'),
            enabled: ctl.canSend,
            error: switch (problem) {
              CommandProblem.refused => context.t('mobile.console.refused'),
              CommandProblem.notConnected => context.t(
                'mobile.console.not_connected',
              ),
              null => null,
            },
            onSend: _send,
          ),
        ],
      );
    },
  );
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.title, required this.body});

  final GpIcons icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 40),
      child: GpEmptyState(icon: icon, title: title, body: body),
    ),
  );
}
