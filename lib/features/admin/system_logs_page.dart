import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/api/errors.dart';
import '../../ui/components/components.dart';
import '../../ui/downloads.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/page.dart';
import '../session/session.dart';

/// "System logs" (the full administrator only): the last lines of the
/// panel's own parts, API server or Operator
/// (`GET /admin/system-logs/{api|operator}?tailLines=500`, read again every
/// 5 seconds while following), search, pause and download. A panel without
/// Kubernetes (Docker Compose) has no log stream: the page shows the
/// command that reads its logs.
class SystemLogsPage extends StatefulWidget {
  const SystemLogsPage({super.key});

  @override
  State<SystemLogsPage> createState() => _SystemLogsPageState();
}

class _SystemLogsPageState extends State<SystemLogsPage> {
  static const _components = ['api', 'operator'];
  int _component = 0;
  String? _text;
  Object? _error;
  bool _standalone = false;
  bool _paused = false;
  Timer? _timer;
  final TextEditingController _search = TextEditingController();
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _search.addListener(() {
      if (mounted) setState(() {});
    });
    unawaited(_load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _search.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted) return;
    _timer?.cancel();
    final session = SessionScope.read(context);
    final component = _components[_component];
    try {
      final text = await session.client.text(
        '/admin/system-logs/$component',
        query: {'tailLines': '500'},
      );
      if (!mounted || component != _components[_component]) return;
      setState(() {
        _text = text;
        _error = null;
        _standalone = false;
      });
    } on ApiError catch (e) {
      await session.handle(e);
      if (!mounted || component != _components[_component]) return;
      setState(() {
        _error = e;
        _standalone = e.status == 404 || e.status == 501 || e.status == 503;
      });
    } on PanelException catch (e) {
      await session.handle(e);
      if (!mounted || component != _components[_component]) return;
      setState(() => _error = e);
    }
    if (mounted && !_paused) {
      // An overlapping load may have set a timer meanwhile.
      _timer?.cancel();
      _timer = Timer(const Duration(seconds: 5), () => unawaited(_load()));
    }
  }

  void _select(int i) {
    setState(() {
      _component = i;
      _text = null;
      _error = null;
      _standalone = false;
    });
    unawaited(_load());
  }

  Future<void> _download() async {
    final text = _text;
    if (text == null) return;
    await runDownload(
      context,
      'gameplane-${_components[_component]}.log',
      (out) => out.writeAsString(text),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    final text = _text;
    final error = _error;
    final q = _search.text.trim().toLowerCase();
    final lines = text == null
        ? const <GpLogLine>[]
        : [
            for (final l in text.split('\n'))
              if (l.isNotEmpty && (q.isEmpty || l.toLowerCase().contains(q)))
                GpLogLine(l),
          ];
    Widget body;
    if (_standalone) {
      body = GpListBody(
        top: 16,
        children: [
          GpNoticeCard(
            icon: GpIcons.terminal,
            title: t.text('mobile.syslogs.standalone.title'),
            body: t.text('mobile.syslogs.standalone.body'),
          ),
          GpCodeBlock(
            text:
                'docker compose logs --tail 500 -f '
                '${_components[_component]}',
          ),
        ],
      );
    } else if (text == null && error != null) {
      body = GpErrorState(error: error, onRetry: () => unawaited(_load()));
    } else if (text == null) {
      body = GpListBody(children: const [GpListSkeleton()]);
    } else {
      body = Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: GpLogView(lines: lines),
      );
    }
    return GpPage(
      title: t.text('mobile.syslogs.title'),
      action: GpBarAction(
        icon: GpIcons.download,
        label: t.text('mobile.common.download'),
        onPressed: () => unawaited(_download()),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
            child: GpSegmented(
              labels: [
                t.text('mobile.syslogs.api'),
                t.text('mobile.syslogs.operator'),
              ],
              selected: _component,
              onSelected: _select,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Row(
              children: [
                Expanded(
                  child: GpSearchField(
                    controller: _search,
                    focusNode: _focus,
                    placeholder: t.text('mobile.syslogs.search'),
                  ),
                ),
                const SizedBox(width: 8),
                GpIconButton(
                  icon: _paused ? GpIcons.play : GpIcons.pause,
                  label: _paused
                      ? t.text('mobile.syslogs.follow')
                      : t.text('mobile.syslogs.pause'),
                  onPressed: () {
                    setState(() => _paused = !_paused);
                    if (_paused) {
                      _timer?.cancel();
                    } else {
                      unawaited(_load());
                    }
                  },
                ),
              ],
            ),
          ),
          Expanded(child: body),
        ],
      ),
    );
  }
}
