import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../core/api/client.dart';
import '../../../core/api/errors.dart';
import '../../../ui/components/components.dart';
import '../../../ui/format.dart';
import '../../../ui/i18n_scope.dart';
import '../../../ui/page.dart';
import '../../session/session.dart';

enum _LinkState { active, expired, revoked }

enum _LinkAction { allowStart, stopStart, revoke }

/// The expiry choices of a new link, in days; null never expires.
const List<int?> _expiries = [15, 30, 60, 90, null];

/// "Share links" of a server (the owner's): the links (`GET
/// /servers/{name}:shares`) with their state, expiry and whether they may
/// start the server; New link (`POST :shares` with `expiresAt` or
/// `neverExpires` and `canStart`), whose address is shown once with Copy;
/// for an active link allow or stop starting (`PATCH
/// /servers/{name}/shares/{id}`) and Revoke (`DELETE`).
class ShareLinksPage extends StatefulWidget {
  const ShareLinksPage({required this.target, super.key});

  final ServerTarget target;

  @override
  State<ShareLinksPage> createState() => _ShareLinksPageState();
}

class _ShareLinksPageState extends State<ShareLinksPage> {
  List<J>? _links;
  Object? _loadError;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  PanelSession get _session => SessionScope.read(context);
  ServerTarget get _t => widget.target;

  Future<void> _load() async {
    try {
      final j = await _session.client.onServer(_t, 'GET', ':shares');
      if (!mounted) return;
      setState(() {
        _links = j.items
          ..sort(
            (a, b) => (b['createdAt'].time ?? DateTime(0)).compareTo(
              a['createdAt'].time ?? DateTime(0),
            ),
          );
        _loadError = null;
      });
    } on PanelException catch (e) {
      await _session.handle(e);
      if (mounted) setState(() => _loadError = e);
    }
  }

  static _LinkState _state(J link) {
    if (!link['revokedAt'].isNull) return _LinkState.revoked;
    final expires = link['expiresAt'].time;
    if (expires != null && expires.isBefore(DateTime.now())) {
      return _LinkState.expired;
    }
    return _LinkState.active;
  }

  /// The web address a share link opens: the panel's `/share/{token}`.
  String _url(String token) {
    final base = _session.connection.address.replaceAll(RegExp(r'/+$'), '');
    return '$base/share/$token';
  }

  Future<void> _create() async {
    final t = I18nScope.of(context);
    int? days = 30;
    var canStart = false;
    final link = await showFormSheet<J>(
      context,
      title: t.text('mobile.share.create_title'),
      body: t.text('mobile.share.create_body'),
      submitLabel: t.text('mobile.share.create'),
      fields: (context, refresh) => [
        GpGroup(
          children: [
            for (final d in _expiries)
              GpRow(
                title: d == null
                    ? t.text('mobile.share.never')
                    : t.text('mobile.share.days', args: {'n': d}),
                checked: d == days,
                onPressed: () {
                  days = d;
                  refresh();
                },
              ),
          ],
        ),
        GpGroup(
          children: [
            GpSwitchRow(
              title: t.text('mobile.share.can_start'),
              subtitle: t.text('mobile.share.can_start_body'),
              value: canStart,
              onChanged: (v) {
                canStart = v;
                refresh();
              },
            ),
          ],
        ),
      ],
      onSubmit: () {
        final d = days;
        return _session.client.onServer(
          _t,
          'POST',
          ':shares',
          body: {
            'canStart': canStart,
            if (d == null)
              'neverExpires': true
            else
              'expiresAt': DateTime.now()
                  .toUtc()
                  .add(Duration(days: d))
                  .toIso8601String(),
          },
        );
      },
    );
    if (link == null) return;
    // The link is shown once: show it first, reload the list after.
    final token = link['token'].os;
    if (token != null && mounted) await _showCreated(_url(token));
    if (mounted) await _load();
  }

  Future<void> _showCreated(String url) => showGpSheet<void>(
    context,
    builder: (context) {
      final t = I18nScope.of(context);
      return GpScrollSheet(
        title: t.text('mobile.share.created_title'),
        body: t.text('mobile.share.created_body'),
        children: [
          GpCodeBlock(text: url),
          const SizedBox(height: 16),
          GpButton(
            label: t.text('mobile.share.copy'),
            onPressed: () {
              copyText(context, url, message: t.text('mobile.share.copied'));
              Navigator.of(context).pop<void>();
            },
          ),
        ],
      );
    },
  );

  Future<void> _actions(J link) async {
    final t = I18nScope.of(context);
    final id = link['id'].s;
    final start = link['canStart'].b;
    final action = await showActionsSheet<_LinkAction>(
      context,
      title: t.text('mobile.share.link'),
      actions: [
        GpOption(
          value: start ? _LinkAction.stopStart : _LinkAction.allowStart,
          title: start
              ? t.text('mobile.share.stop_start')
              : t.text('mobile.share.allow_start'),
          icon: GpIcons.power,
        ),
        GpOption(
          value: _LinkAction.revoke,
          title: t.text('mobile.share.revoke'),
          icon: GpIcons.xCircle,
          danger: true,
        ),
      ],
    );
    if (action == null || !mounted) return;
    final client = _session.client;
    final path = '/shares/${Uri.encodeComponent(id)}';
    switch (action) {
      case _LinkAction.allowStart || _LinkAction.stopStart:
        final ok = await runCall(
          context,
          () => client.onServer(
            _t,
            'PATCH',
            path,
            body: {'canStart': action == _LinkAction.allowStart},
          ),
          success: t.text('mobile.settings.saved'),
        );
        if (ok) await _load();
      case _LinkAction.revoke:
        final ok = await showConfirmSheet(
          context,
          title: t.text('mobile.share.revoke_title'),
          body: t.text('mobile.share.revoke_body'),
          confirmLabel: t.text('mobile.share.revoke'),
        );
        if (!ok || !mounted) return;
        final done = await runCall(
          context,
          () => client.onServer(_t, 'DELETE', path),
          success: t.text('mobile.share.revoked'),
        );
        if (done) await _load();
    }
  }

  Widget _row(BuildContext context, J link) {
    final t = I18nScope.of(context);
    final state = _state(link);
    final expires = link['expiresAt'].time;
    final lines = [
      if (expires == null)
        t.text('mobile.share.never')
      else
        t.text('mobile.share.expires', args: {'date': formatDate(expires)}),
      if (link['canStart'].b) t.text('mobile.share.may_start'),
    ];
    return GpListRow(
      leading: GpLeadingTile(
        icon: GpIcons.link,
        tone: state == _LinkState.active ? GpTone.accent : GpTone.neutral,
      ),
      title: t.text(
        'mobile.share.created',
        args: {'date': formatDate(link['createdAt'].time ?? DateTime.now())},
      ),
      subtitle: lines.join(' · '),
      tag: GpTag(
        label: t.text('mobile.share.state.${state.name}'),
        tone: switch (state) {
          _LinkState.active => GpTone.success,
          _LinkState.expired => GpTone.warning,
          _LinkState.revoked => GpTone.neutral,
        },
      ),
      onMore: state == _LinkState.active
          ? () => unawaited(_actions(link))
          : null,
      moreLabel: t.text('mobile.share.link'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    final links = _links;
    final loadError = _loadError;
    Widget body;
    if (links == null) {
      body = loadError != null
          ? GpErrorState(error: loadError, onRetry: () => unawaited(_load()))
          : GpListBody(children: const [GpListSkeleton()]);
    } else if (links.isEmpty) {
      body = GpListBody(
        top: 16,
        children: [
          GpEmptyState(
            icon: GpIcons.link,
            title: t.text('mobile.share.empty.title'),
            body: t.text('mobile.share.empty.body'),
            actionLabel: t.text('mobile.share.create'),
            onAction: () => unawaited(_create()),
          ),
        ],
      );
    } else {
      body = GpListBody(
        onRefresh: _load,
        fab: true,
        children: [
          GpGroup(children: [for (final l in links) _row(context, l)]),
        ],
      );
    }
    return GpPage(
      title: t.text('mobile.settings.section.shareLinks'),
      fab: links != null && links.isNotEmpty
          ? GpFab(
              icon: GpIcons.plus,
              label: t.text('mobile.share.create'),
              onPressed: () => unawaited(_create()),
            )
          : null,
      body: body,
    );
  }
}
