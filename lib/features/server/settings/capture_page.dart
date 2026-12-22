import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../core/api/client.dart';
import '../../../core/api/errors.dart';
import '../../../ui/components/components.dart';
import '../../../ui/downloads.dart';
import '../../../ui/format.dart';
import '../../../ui/i18n_scope.dart';
import '../../../ui/page.dart';
import '../../session/session.dart';

enum _CaptureAction { stop, download, delete }

/// "Network capture" of a server's Settings (role permission
/// `captures:manage`): capture on or off (`spec.capture.enabled` of the
/// server; `POST :capture-enable` / `:capture-disable`), Start capture
/// (`POST :capture-start` with a packet filter, longest duration and
/// largest size), the captures (`GET :captures`, polled while one runs),
/// and for each Stop (`POST :capture-stop`), Download (`GET :capture-file`,
/// a PCAPNG file) and Delete (`DELETE :capture`). A `501` means the
/// cluster has no capture support. Reading packets stays in the
/// dashboard.
class CapturePage extends StatefulWidget {
  const CapturePage({required this.target, super.key});

  final ServerTarget target;

  @override
  State<CapturePage> createState() => _CapturePageState();
}

class _CapturePageState extends State<CapturePage> {
  bool _loaded = false;
  Object? _loadError;
  bool _enabled = false;
  bool _ready = false;
  bool _unavailable = false;
  List<J> _captures = const [];
  bool _busy = false;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  PanelSession get _session => SessionScope.read(context);
  ServerTarget get _t => widget.target;

  static bool _running(J c) => const {
    'Pending',
    'Running',
    'Starting',
    'Stopping',
  }.contains(c['phase'].s);

  Future<void> _load() async {
    final session = _session;
    final client = session.client;
    try {
      final server = await client.onServer(_t, 'GET', '');
      var captures = const <J>[];
      var unavailable = false;
      try {
        captures = (await client.onServer(
          _t,
          'GET',
          ':captures',
        ))['captures'].list;
      } on ApiError catch (e) {
        if (e.status != 501) rethrow;
        unavailable = true;
      }
      if (!mounted) return;
      setState(() {
        _loaded = true;
        _loadError = null;
        _enabled = server.at('spec.capture.enabled').b;
        _ready = server.at('status.capture.ready').b;
        _unavailable = unavailable;
        _captures = captures;
      });
      _schedulePoll();
    } on PanelException catch (e) {
      await session.handle(e);
      if (!mounted) return;
      setState(() => _loadError = e);
      // Read again, more slowly, until it works; signed out, a refusal or a
      // removed server ends it.
      if (e is SignedOut ||
          (e is ApiError && (e.isForbidden || e.status == 404))) {
        _poll?.cancel();
      } else if (_loaded) {
        _schedulePoll(retry: true);
      }
    }
  }

  void _schedulePoll({bool retry = false}) {
    _poll?.cancel();
    if (retry || _captures.any(_running) || (_enabled && !_ready)) {
      _poll = Timer(Duration(seconds: retry ? 15 : 3), () {
        if (mounted) unawaited(_load());
      });
    }
  }

  Future<void> _call(Future<void> Function() call, {String? success}) async {
    setState(() => _busy = true);
    try {
      await call();
      if (success != null && mounted) showToast(context, success);
    } on ApiError catch (e) {
      await _session.handle(e);
      if (!mounted) return;
      if (e.status == 501) {
        setState(() => _unavailable = true);
      } else {
        showErrorToast(context, e);
      }
    } on PanelException catch (e) {
      await _session.handle(e);
      if (mounted && e is! SignedOut) showErrorToast(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted) await _load();
  }

  Future<void> _toggle(bool on) async {
    final t = I18nScope.of(context);
    if (!on && _captures.any(_running)) {
      final ok = await showConfirmSheet(
        context,
        title: t.text('mobile.capture.off_title'),
        body: t.text('mobile.capture.off_body'),
        confirmLabel: t.text('mobile.capture.off_action'),
      );
      if (!ok || !mounted) return;
    }
    await _call(
      () => _session.client.onServer(
        _t,
        'POST',
        on ? ':capture-enable' : ':capture-disable',
      ),
    );
  }

  Future<void> _start() async {
    final t = I18nScope.of(context);
    final filter = TextEditingController();
    final duration = TextEditingController(text: '300');
    final size = TextEditingController(text: '100');
    try {
      final ok = await showFormSheet<bool>(
        context,
        title: t.text('mobile.capture.start_title'),
        body: t.text('mobile.capture.start_body'),
        submitLabel: t.text('mobile.capture.start'),
        listen: [duration, size],
        canSubmit: () =>
            (int.tryParse(duration.text) ?? 0) > 0 &&
            (int.tryParse(size.text) ?? 0) > 0,
        fields: (context, refresh) => [
          GpTextField(
            label: t.text('mobile.capture.filter'),
            controller: filter,
            placeholder: 'udp port 25565',
            mono: true,
            helper: t.text('mobile.capture.filter_help'),
          ),
          GpTextField(
            label: t.text('mobile.capture.duration'),
            controller: duration,
            placeholder: '300',
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          ),
          GpTextField(
            label: t.text('mobile.capture.size'),
            controller: size,
            placeholder: '100',
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          ),
        ],
        onSubmit: () async {
          await _session.client.onServer(
            _t,
            'POST',
            ':capture-start',
            body: {
              if (filter.text.trim().isNotEmpty) 'filter': filter.text.trim(),
              'maxDurationSeconds': int.parse(duration.text),
              'maxSizeBytes': int.parse(size.text) * 1024 * 1024,
            },
          );
          return true;
        },
      );
      if (ok == true && mounted) {
        showToast(context, t.text('mobile.capture.started'));
        await _load();
      }
    } finally {
      filter.dispose();
      duration.dispose();
      size.dispose();
    }
  }

  Future<void> _actions(J c) async {
    final t = I18nScope.of(context);
    final id = c['captureId'].s;
    final controls = c['controls'];
    final action = await showActionsSheet<_CaptureAction>(
      context,
      title: t.text('mobile.capture.capture'),
      actions: [
        if (controls['stop'].b)
          GpOption(
            value: _CaptureAction.stop,
            title: t.text('mobile.capture.stop'),
            icon: GpIcons.stop,
          ),
        if (controls['download'].b)
          GpOption(
            value: _CaptureAction.download,
            title: t.text('mobile.common.download'),
            icon: GpIcons.download,
          ),
        if (controls['delete'].b)
          GpOption(
            value: _CaptureAction.delete,
            title: t.text('mobile.common.delete'),
            icon: GpIcons.trash,
            danger: true,
          ),
      ],
    );
    if (action == null || !mounted) return;
    final client = _session.client;
    switch (action) {
      case _CaptureAction.stop:
        await _call(
          () => client.onServer(
            _t,
            'POST',
            ':capture-stop',
            body: {'captureId': id},
          ),
        );
      case _CaptureAction.download:
        await runDownload(
          context,
          '${_t.name}-$id.pcapng',
          (out) => client.downloadTo(
            client.serverPath(_t, ':capture-file'),
            out,
            query: <String, Object>{...client.serverQuery(_t), 'id': id},
            headers: client.serverHeaders(_t),
          ),
        );
      case _CaptureAction.delete:
        final ok = await showConfirmSheet(
          context,
          title: t.text('mobile.capture.delete_title'),
          body: t.text('mobile.capture.delete_body'),
          confirmLabel: t.text('mobile.common.delete'),
        );
        if (!ok || !mounted) return;
        await _call(
          () => client.onServer(_t, 'DELETE', ':capture', query: {'id': id}),
          success: t.text('mobile.capture.deleted'),
        );
    }
  }

  Widget _row(BuildContext context, J c) {
    final t = I18nScope.of(context);
    final running = _running(c);
    final when = c['startedAt'].time ?? c['createdAt'].time;
    final filter = c['filter'].os;
    final stats = t.text(
      'mobile.capture.stats',
      args: {
        'packets': c['packetsWritten'].i ?? 0,
        'size': formatBytes(c['bytesWritten'].i ?? 0),
      },
    );
    return GpListRow(
      leading: GpLeadingTile(
        icon: GpIcons.activity,
        tone: running ? GpTone.accent : GpTone.neutral,
      ),
      title: when == null ? c['captureId'].s : formatWhen(t, when),
      subtitle: filter == null || filter.isEmpty ? stats : '$filter · $stats',
      tag: GpTag(
        label: t.text(
          'mobile.capture.phase.${c['phase'].s.toLowerCase()}',
          fallback: c['phase'].s,
        ),
        tone: switch (c['phase'].s) {
          'Running' => GpTone.accent,
          'Succeeded' || 'Completed' => GpTone.success,
          'Failed' => GpTone.danger,
          _ => GpTone.neutral,
        },
      ),
      onMore: () => unawaited(_actions(c)),
      moreLabel: t.text('mobile.capture.capture'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    final loadError = _loadError;
    Widget body;
    if (!_loaded) {
      body = loadError != null
          ? GpErrorState(error: loadError, onRetry: () => unawaited(_load()))
          : GpListBody(children: const [GpListSkeleton()]);
    } else if (_unavailable && !_enabled) {
      body = GpListBody(
        top: 16,
        children: [
          if (loadError != null) GpErrorBanner(error: loadError),
          GpEmptyState(
            icon: GpIcons.activity,
            title: t.text('mobile.capture.unavailable.title'),
            body: t.text('mobile.capture.unavailable.body'),
          ),
        ],
      );
    } else {
      final running = _captures.any(_running);
      body = GpListBody(
        onRefresh: _load,
        children: [
          if (loadError != null) GpErrorBanner(error: loadError),
          GpGroup(
            children: [
              GpSwitchRow(
                title: t.text('mobile.capture.enabled'),
                subtitle: t.text('mobile.capture.enabled_body'),
                value: _enabled,
                onChanged: _busy ? null : (v) => unawaited(_toggle(v)),
              ),
            ],
          ),
          if (!_enabled)
            GpNoticeCard(
              icon: GpIcons.info,
              title: t.text('mobile.capture.off.title'),
              body: t.text('mobile.capture.off.body'),
            )
          else ...[
            if (!_ready)
              GpBanner(
                kind: GpBannerKind.info,
                title: t.text('mobile.capture.preparing'),
              ),
            GpButton(
              label: t.text('mobile.capture.start'),
              onPressed: _busy || running || !_ready
                  ? null
                  : () => unawaited(_start()),
            ),
            GpSectionLabel(t.text('mobile.capture.list')),
            if (_captures.isEmpty)
              GpEmptyState(
                icon: GpIcons.activity,
                title: t.text('mobile.capture.empty'),
              )
            else
              GpGroup(children: [for (final c in _captures) _row(context, c)]),
          ],
        ],
      );
    }
    return GpPage(title: t.text('mobile.settings.section.capture'), body: body);
  }
}
