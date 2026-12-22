import 'dart:async';

import 'package:flutter/widgets.dart';

/// The scrolling column of a page: 24 side padding, 12 between items, room
/// for a floating button at the end when [fab].
class GpListBody extends StatelessWidget {
  const GpListBody({
    required this.children,
    this.fab = false,
    this.top = 8,
    this.controller,
    this.onRefresh,
    super.key,
  });

  final List<Widget> children;
  final bool fab;
  final double top;
  final ScrollController? controller;

  /// Pull down past the top to call it.
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    final list = ListView.separated(
      controller: controller,
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(24, top, 24, 24 + bottom + (fab ? 72 : 0)),
      itemCount: children.length,
      itemBuilder: (context, i) => children[i],
      separatorBuilder: (context, i) => const SizedBox(height: 12),
    );
    final refresh = onRefresh;
    if (refresh == null) return list;
    return _PullToRefresh(onRefresh: refresh, child: list);
  }
}

class _PullToRefresh extends StatefulWidget {
  const _PullToRefresh({required this.onRefresh, required this.child});

  final Future<void> Function() onRefresh;
  final Widget child;

  @override
  State<_PullToRefresh> createState() => _PullToRefreshState();
}

class _PullToRefreshState extends State<_PullToRefresh> {
  bool _armed = false;

  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0) return false;
    if (n is ScrollUpdateNotification) {
      if (n.dragDetails != null) {
        _armed = n.metrics.pixels <= -72;
      } else if (_armed) {
        _armed = false;
        unawaited(widget.onRefresh());
      }
    } else if (n is ScrollEndNotification && _armed) {
      _armed = false;
      unawaited(widget.onRefresh());
    }
    return false;
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: widget.child,
      );
}
