import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';

import '../../core/api/client.dart';
import '../../core/api/errors.dart';
import '../../ui/components/components.dart';
import '../../ui/downloads.dart';
import '../../ui/format.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/page.dart';
import '../../ui/theme/theme.dart';
import '../audit/audit_text.dart';
import '../session/session.dart';

/// The result of an audit event, from its HTTP status.
enum _Result { ok, refused, failed }

_Result _resultOf(J e) {
  final s = e['status'].i ?? 0;
  if (s == 401 || s == 403 || s == 404 || s == 429) return _Result.refused;
  if (s >= 400) return _Result.failed;
  return _Result.ok;
}

/// "Audit log" (`audit:read`): who changed what, newest first
/// (`GET /admin/audit?limit=&before=`, more on scroll), the integrity line
/// (`GET /admin/audit/verify`; a red banner where the chain breaks),
/// filters by person, result, method and source, a sheet with every field
/// of one event, and Export (`GET /admin/audit/export?format=csv` with the
/// person, method and status filters) saved to the phone.
class AuditPage extends StatefulWidget {
  const AuditPage({super.key});

  @override
  State<AuditPage> createState() => _AuditPageState();
}

class _AuditPageState extends State<AuditPage> {
  static const _page = 100;
  final List<J> _events = [];
  bool _loading = false;
  bool _end = false;
  Object? _error;
  J? _verify;
  String? _actor;
  _Result? _result;
  String? _method;
  String? _source;

  @override
  void initState() {
    super.initState();
    unawaited(_load(reset: true));
  }

  PanelSession get _session => SessionScope.read(context);

  Future<void> _load({bool reset = false}) async {
    if (_loading) return;
    final session = _session;
    setState(() => _loading = true);
    try {
      final before = reset || _events.isEmpty ? 0 : (_events.last['id'].i ?? 0);
      final page = await session.client.call(
        'GET',
        '/admin/audit',
        query: {'limit': '$_page', if (before > 0) 'before': '$before'},
      );
      if (!mounted) return;
      if (reset) {
        unawaited(_loadVerify());
      }
      setState(() {
        if (reset) _events.clear();
        final rows = page.isList ? page.list : page['items'].list;
        _events.addAll(rows);
        _end = rows.length < _page;
        _error = null;
      });
    } on PanelException catch (e) {
      await session.handle(e);
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadVerify() async {
    try {
      final v = await _session.client.call('GET', '/admin/audit/verify');
      if (mounted) setState(() => _verify = v);
    } on PanelException {
      // The integrity line is left out.
    }
  }

  List<J> get _shown => [
    for (final e in _events)
      if ((_actor == null || e['actor'].s == _actor) &&
          (_result == null || _resultOf(e) == _result) &&
          (_method == null || e['method'].s == _method) &&
          (_source == null || (e['source'].os ?? 'web') == _source))
        e,
  ];

  bool get _filtered =>
      _actor != null || _result != null || _method != null || _source != null;

  Future<void> _pick(String kind) async {
    final t = I18nScope.of(context);
    final values = switch (kind) {
      'actor' => {for (final e in _events) e['actor'].s}.toList()..sort(),
      'method' => {for (final e in _events) e['method'].s}.toList()..sort(),
      'source' => {
        for (final e in _events) e['source'].os ?? 'web',
      }.toList()..sort(),
      _ => [for (final r in _Result.values) r.name],
    };
    final picked = await pickOption<String>(
      context,
      title: t.text('mobile.audit.filter.$kind'),
      options: [
        for (final v in values)
          GpOption(
            value: v,
            title: kind == 'result' ? t.text('mobile.audit.result.$v') : v,
          ),
      ],
    );
    if (picked == null || !mounted) return;
    setState(() {
      switch (kind) {
        case 'actor':
          _actor = picked;
        case 'method':
          _method = picked;
        case 'source':
          _source = picked;
        default:
          _result = _Result.values.byName(picked);
      }
    });
  }

  Widget _chip(String kind, String? value) {
    final t = I18nScope.of(context);
    final name = t.text('mobile.audit.filter.$kind');
    return GpFilterChip(
      label: value == null
          ? name
          : kind == 'result'
          ? t.text('mobile.audit.result.$value')
          : value,
      active: value != null,
      clearLabel: t.text('mobile.servers.filter.clear', args: {'name': name}),
      onPressed: () => unawaited(_pick(kind)),
      onClear: () => setState(() {
        switch (kind) {
          case 'actor':
            _actor = null;
          case 'method':
            _method = null;
          case 'source':
            _source = null;
          default:
            _result = null;
        }
      }),
    );
  }

  Future<void> _export() async {
    final client = _session.client;
    await runDownload(
      context,
      'audit-log.csv',
      (out) => client.downloadTo(
        '/admin/audit/export',
        out,
        query: <String, Object>{
          'format': 'csv',
          'actor': ?_actor,
          'method': ?_method,
          'status': ?switch (_result) {
            _Result.ok => '2xx',
            _Result.refused => '4xx',
            _Result.failed => '5xx',
            null => null,
          },
        },
      ),
    );
  }

  Future<void> _show(J e) {
    final t = I18nScope.of(context);
    final c = context.colors;
    return showGpSheet<void>(
      context,
      builder: (context) => GpScrollSheet(
        title: auditSentence(t, e),
        children: [
          GpGroup(
            children: [
              GpInfoRow(
                label: t.text('mobile.audit.time'),
                value: e['ts'].time == null
                    ? e['ts'].s
                    : '${formatDate(e['ts'].time!)} ${clockTime(e['ts'].time!)}',
              ),
              GpInfoRow(
                label: t.text('mobile.audit.person'),
                value: e['actor'].s,
              ),
              GpInfoRow(
                label: t.text('mobile.audit.request'),
                value: '${e['method'].s} ${e['path'].s}',
                mono: true,
              ),
              GpInfoRow(
                label: t.text('mobile.audit.status'),
                value: '${e['status'].i ?? ''}',
              ),
              if (e['target'].os != null)
                GpInfoRow(
                  label: t.text('mobile.audit.target'),
                  value: e['target'].s,
                ),
              if (e['ip'].os != null)
                GpInfoRow(
                  label: t.text('mobile.audit.ip'),
                  value: e['ip'].s,
                  mono: true,
                ),
              GpInfoRow(
                label: t.text('mobile.audit.filter.source'),
                value: e['source'].os ?? 'web',
              ),
              GpInfoRow(label: 'ID', value: '${e['id'].i ?? ''}', mono: true),
            ],
          ),
          if (e['reason'].os != null) ...[
            const SizedBox(height: 12),
            Text(e['reason'].s, style: GpText.caption.copyWith(color: c.muted)),
          ],
          const SizedBox(height: 12),
          GpCodeBlock(text: const JsonEncoder.withIndent('  ').convert(e.raw)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    final error = _error;
    final verify = _verify;
    final shown = _shown;
    Widget body;
    if (_events.isEmpty && error != null) {
      body = GpErrorState(
        error: error,
        onRetry: () => unawaited(_load(reset: true)),
      );
    } else if (_events.isEmpty && _loading) {
      body = GpListBody(children: const [GpListSkeleton()]);
    } else {
      body = NotificationListener<ScrollNotification>(
        onNotification: (n) {
          // After a failure, scrolling does not ask again: pull to refresh.
          if (n.metrics.extentAfter < 400 &&
              !_end &&
              !_loading &&
              _error == null) {
            unawaited(_load());
          }
          return false;
        },
        child: GpListBody(
          onRefresh: () => _load(reset: true),
          children: [
            if (verify != null)
              verify['ok'].b
                  ? Text(
                      t.text(
                        'mobile.audit.intact',
                        args: {'n': verify['checked'].i ?? 0},
                      ),
                      style: GpText.caption.copyWith(
                        color: context.colors.muted,
                      ),
                    )
                  : GpBanner(
                      kind: GpBannerKind.error,
                      title: t.text(
                        'mobile.audit.broken',
                        args: {'id': verify['firstBadId'].i ?? 0},
                      ),
                      body: verify['message'].os,
                    ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final (kind, value) in [
                    ('actor', _actor),
                    ('result', _result?.name),
                    ('method', _method),
                    ('source', _source),
                  ]) ...[_chip(kind, value), const SizedBox(width: 8)],
                ],
              ),
            ),
            if (error != null) GpErrorBanner(error: error),
            if (shown.isEmpty)
              GpEmptyState(
                icon: GpIcons.history,
                title: t.text('mobile.audit.no_match'),
                actionLabel: _filtered ? t.text('mobile.audit.clear') : null,
                onAction: _filtered
                    ? () => setState(() {
                        _actor = null;
                        _result = null;
                        _method = null;
                        _source = null;
                      })
                    : null,
              )
            else
              GpGroup(
                children: [
                  for (final e in shown)
                    GpListRow(
                      title: auditSentence(t, e),
                      subtitle: [
                        formatWhen(t, e['ts'].time),
                        '${e['method'].s} ${e['status'].i ?? ''}',
                        ?e['source'].os,
                      ].join(' · '),
                      tag: switch (_resultOf(e)) {
                        _Result.ok => null,
                        _Result.refused => GpTag(
                          label: t.text('mobile.audit.result.refused'),
                          tone: GpTone.warning,
                        ),
                        _Result.failed => GpTag(
                          label: t.text('mobile.audit.result.failed'),
                          tone: GpTone.danger,
                        ),
                      },
                      onPressed: () => unawaited(_show(e)),
                    ),
                ],
              ),
            if (_loading) const GpListSkeleton(),
          ],
        ),
      );
    }
    return GpPage(
      title: t.text('mobile.audit.title'),
      action: GpBarAction(
        icon: GpIcons.download,
        label: t.text('mobile.audit.export'),
        onPressed: () => unawaited(_export()),
      ),
      body: body,
    );
  }
}
