import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/api/client.dart';
import '../../ui/components/components.dart';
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
