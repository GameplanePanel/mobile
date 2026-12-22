import 'dart:async';

import 'package:flutter/widgets.dart';

import '../core/api/errors.dart';
import '../features/session/session.dart';
import 'components/components.dart';
import 'i18n_scope.dart';
import 'list_body.dart';
import 'messages.dart';

/// Data a screen reads from the panel: loads with [load], keeps the last
/// good answer when a refresh fails, and hands a `401` to the session.
class Loadable<T> extends ChangeNotifier {
  Loadable(this._fetch, {this.session});

  final Future<T> Function() _fetch;

  /// Gets a `401` (and other panel failures) to handle; null for none.
  final PanelSession? session;
  T? _data;
  Object? _error;
  bool _loading = false;
  bool _again = false;
  bool _disposed = false;
  DateTime? _fetchedAt;

  T? get data => _data;
  Object? get error => _error;
  bool get loading => _loading;
  DateTime? get fetchedAt => _fetchedAt;

  /// The first read is still running.
  bool get firstLoad => _data == null && _error == null;

  Future<void> load() async {
    if (_disposed) return;
    if (_loading) {
      _again = true;
      return;
    }
    _loading = true;
    _again = false;
    _notify();
    try {
      final value = await _fetch();
      _data = value;
      _error = null;
      _fetchedAt = DateTime.now();
    } on PanelException catch (e) {
      _error = e;
      await session?.handle(e);
    } finally {
      _loading = false;
      _notify();
      if (_again && !_disposed) {
        _again = false;
        unawaited(load());
      }
    }
  }

  /// Replaces the data without asking the panel (after a change the app
  /// made itself).
  set data(T? value) {
    _data = value;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Builds [builder] with the data of [loadable]: a skeleton while the first
/// answer is awaited, an error state with Retry when it failed, and the
/// content (with a banner for a failed refresh) otherwise.
class LoadView<T> extends StatelessWidget {
  const LoadView({
    required this.loadable,
    required this.builder,
    this.skeleton,
    this.errorTitle,
    this.banner = true,
    super.key,
  });

  final Loadable<T> loadable;
  final Widget Function(BuildContext context, T data) builder;
  final Widget? skeleton;

  /// Title of the error state ("Could not load mods"); the generic text
  /// when null.
  final String? errorTitle;

  /// Draws the banner of a failed refresh above the content; false when
  /// [builder] places it itself.
  final bool banner;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: loadable,
    builder: (context, _) {
      final data = loadable.data;
      final error = loadable.error;
      if (data != null) {
        if (!banner) return builder(context, data);
        // Always a column, so the content keeps its state (scroll, typed
        // text) when the banner comes and goes.
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (error != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 4),
                child: GpErrorBanner(error: error),
              ),
            Expanded(child: builder(context, data)),
          ],
        );
      }
      if (error != null && !loadable.loading) {
        return GpErrorState(
          error: error,
          title: errorTitle,
          onRetry: () => unawaited(loadable.load()),
        );
      }
      return skeleton ??
          GpListBody(top: 16, children: const [GpListSkeleton()]);
    },
  );
}

/// The whole screen when nothing could be loaded: what went wrong and Try
/// again.
class GpErrorState extends StatelessWidget {
  const GpErrorState({
    required this.error,
    required this.onRetry,
    this.title,
    super.key,
  });

  final Object error;
  final VoidCallback onRetry;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final text = panelErrorText(I18nScope.of(context), error);
    final offline = error is CannotReachPanel;
    return GpListBody(
      top: 88,
      children: [
        GpEmptyState(
          icon: offline ? GpIcons.offline : GpIcons.alert,
          title: title ?? text.title,
          body: title == null ? text.body : (text.body ?? text.title),
          actionLabel: context.t('mobile.common.try_again'),
          onAction: onRetry,
        ),
      ],
    );
  }
}

/// The banner of a failed refresh above content that did load.
class GpErrorBanner extends StatelessWidget {
  const GpErrorBanner({required this.error, super.key});

  final Object error;

  @override
  Widget build(BuildContext context) {
    final text = panelErrorText(I18nScope.of(context), error);
    if (error is CannotReachPanel) {
      return GpBanner(
        kind: GpBannerKind.info,
        icon: GpIcons.offline,
        title: context.t('mobile.common.offline.title'),
        body: context.t('mobile.common.offline.body'),
      );
    }
    return GpBanner(
      kind: GpBannerKind.error,
      title: text.title,
      body: text.body,
    );
  }
}
