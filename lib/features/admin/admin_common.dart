import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/api/client.dart';
import '../../core/api/errors.dart';
import '../../ui/components/components.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/page.dart';
import '../session/session.dart';

/// The rows of a list answer: a JSON array, or the `items` (or [key]) of
/// an object.
List<J> rowsOf(J answer, [String key = 'items']) {
  if (answer.isList) return answer.list;
  final keyed = answer[key];
  return keyed.isList ? keyed.list : answer['items'].list;
}

/// A page that reads one panel answer ([fetch]) and builds its body from
/// it: a skeleton first, an error state with Try again, pull to refresh.
/// [builder] gets a `reload` to call after a change.
class LoadedPage extends StatefulWidget {
  const LoadedPage({
    required this.title,
    required this.fetch,
    required this.builder,
    this.fab,
    this.action,
    this.bottom,
    super.key,
  });

  final String title;
  final Future<J> Function(PanelClient client) fetch;
  final Widget Function(
    BuildContext context,
    J data,
    Future<void> Function() reload,
  )
  builder;

  /// The floating button, given the answer (null until read) and
  /// `reload`.
  final Widget? Function(
    BuildContext context,
    J? data,
    Future<void> Function() reload,
  )?
  fab;
  final GpBarAction? Function(
    BuildContext context,
    Future<void> Function() reload,
  )?
  action;
  final Widget? Function(BuildContext context, J? data)? bottom;

  @override
  State<LoadedPage> createState() => _LoadedPageState();
}

class _LoadedPageState extends State<LoadedPage> {
  Loadable<J>? _data;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_data == null) {
      final session = SessionScope.read(context);
      _data = Loadable<J>(() => widget.fetch(session.client), session: session);
      unawaited(_data!.load());
    }
  }

  @override
  void dispose() {
    _data?.dispose();
    super.dispose();
  }

  Future<void> _reload() async => _data?.load();

  @override
  Widget build(BuildContext context) {
    final data = _data!;
    return ListenableBuilder(
      listenable: data,
      builder: (context, _) => GpPage(
        title: widget.title,
        fab: widget.fab?.call(context, data.data, _reload),
        action: widget.action?.call(context, _reload),
        bottom: widget.bottom?.call(context, data.data),
        body: LoadView<J>(
          loadable: data,
          builder: (context, j) => widget.builder(context, j, _reload),
        ),
      ),
    );
  }
}

/// A notice for a page the user may read but not change.
class ReadOnlyNotice extends StatelessWidget {
  const ReadOnlyNotice({required this.title, required this.body, super.key});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) =>
      GpNoticeCard(icon: GpIcons.eye, title: title, body: body);
}

/// What an MCP token is now.
enum McpTokenState { active, expired, revoked }

/// The state of the MCP token [token]: revoked, past its expiry, or active.
McpTokenState mcpTokenState(J token) {
  if (!token['revokedAt'].isNull) return McpTokenState.revoked;
  final expires = token['expiresAt'].time;
  if (expires != null && expires.isBefore(DateTime.now())) {
    return McpTokenState.expired;
  }
  return McpTokenState.active;
}

/// Asks, then revokes the MCP token [tok] (`DELETE` [path]) and reads the
/// list again.
Future<void> revokeMcpToken(
  BuildContext context,
  J tok, {
  required String path,
  required Future<void> Function() reload,
}) async {
  final t = I18nScope.of(context);
  final session = SessionScope.read(context);
  final ok = await showConfirmSheet(
    context,
    title: t.text('mobile.mcp.revoke_title', args: {'name': tok['name'].s}),
    body: t.text('mobile.mcp.revoke_body'),
    confirmLabel: t.text('mobile.share.revoke'),
  );
  if (!ok || !context.mounted) return;
  final done = await runCall(
    context,
    () => session.client.call('DELETE', path),
    success: t.text('mobile.mcp.revoked', args: {'name': tok['name'].s}),
  );
  if (done) await reload();
}

/// The busy and error state of a form page that sends one request.
mixin SubmitState<T extends StatefulWidget> on State<T> {
  bool busy = false;
  Object? error;

  /// Runs [send] with [busy] set; a panel failure lands in [error].
  Future<void> submit(Future<void> Function() send) async {
    final session = SessionScope.read(context);
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await send();
    } on PanelException catch (e) {
      await session.handle(e);
      if (mounted) setState(() => error = e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
}
