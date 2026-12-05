import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../core/api/errors.dart';
import '../core/security/secret_clipboard.dart';
import '../features/session/session.dart';
import 'components/components.dart';
import 'i18n_scope.dart';
import 'messages.dart';

/// The app-wide toast: one layer above every screen, so a toast survives
/// the screen that raised it (for example "mc-survival was deleted" on
/// Servers after the server's screen closed).
class AppToastScope extends InheritedWidget {
  const AppToastScope({
    required this.controller,
    required super.child,
    super.key,
  });

  final GpToastController controller;

  static GpToastController? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppToastScope>()?.controller;

  @override
  bool updateShouldNotify(AppToastScope oldWidget) =>
      oldWidget.controller != controller;
}

/// Shows [message] as the app's toast.
void showToast(
  BuildContext context,
  String message, {
  bool error = false,
  String? actionLabel,
  VoidCallback? onAction,
}) {
  AppToastScope.maybeOf(context)?.show(
    GpToastData(
      message: message,
      error: error,
      actionLabel: actionLabel,
      onAction: onAction,
    ),
  );
}

/// Shows the toast for a failed call: the panel's reason (or the generic
/// text), with Retry when [retry] is set and the call was not refused.
void showErrorToast(
  BuildContext context,
  Object error, {
  String? message,
  VoidCallback? retry,
}) {
  final t = I18nScope.of(context);
  final forbidden = error is ApiError && error.isForbidden;
  final text = panelErrorText(t, error);
  showToast(
    context,
    message ?? (forbidden ? text.title : (text.body ?? text.title)),
    error: true,
    actionLabel: retry == null || forbidden
        ? null
        : t.text('mobile.common.retry'),
    onAction: forbidden ? null : retry,
  );
}

/// Copies [text] and confirms it with a toast.
void copyText(BuildContext context, String text, {String? message}) {
  unawaited(Clipboard.setData(ClipboardData(text: text)));
  showToast(context, message ?? context.t('mobile.common.copied'));
}

/// Copies a secret (a password, a token, a join command): marked sensitive
/// on Android and cleared from the clipboard after a minute if it is still
/// there ([SecretClipboard]).
void copySecret(BuildContext context, String text, {String? message}) {
  unawaited(SecretClipboard.copy(text));
  showToast(context, message ?? context.t('mobile.common.copied_secret'));
}

/// Runs a panel call for a button: a toast says [success] when it worked;
/// a failure shows the panel's reason with Retry. Returns true on success.
/// A `401` shows the sign-in screen.
Future<bool> runCall(
  BuildContext context,
  Future<void> Function() call, {
  String? success,
  String? failure,
  bool retry = true,
}) async {
  final session = SessionScope.read(context);
  try {
    await call();
    if (success != null && context.mounted) showToast(context, success);
    return true;
  } on PanelException catch (e) {
    await session.handle(e);
    if (context.mounted && e is! SignedOut) {
      showErrorToast(
        context,
        e,
        message: failure,
        retry: retry
            ? () => unawaited(
                runCall(context, call, success: success, failure: failure),
              )
            : null,
      );
    }
    return false;
  }
}

/// Marks a page shown beside a list on a wide screen (the open page of More
/// or of a server's Settings): it has no back button.
class PaneEmbed extends InheritedWidget {
  const PaneEmbed({required super.child, super.key});

  static bool of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<PaneEmbed>() != null;

  @override
  bool updateShouldNotify(PaneEmbed oldWidget) => false;
}

/// A full screen of the round-3 design: compact top bar with a back button
/// and [title] (or the large title of a root screen), the [body], an
/// optional bar at the bottom and an optional floating button.
class GpPage extends StatelessWidget {
  const GpPage({
    required this.title,
    required this.body,
    this.subtitle,
    this.large = false,
    this.back = true,
    this.action,
    this.bottom,
    this.fab,
    this.onBack,
    this.close = false,
    super.key,
  });

  final String title;
  final String? subtitle;
  final bool large;

  /// Shows the back button (pushed screens).
  final bool back;

  /// The button at the end of the top bar (⋮, +, Save…).
  final GpBarAction? action;
  final Widget body;
  final Widget? bottom;
  final Widget? fab;

  /// Called instead of closing the screen (a draft asks first).
  final VoidCallback? onBack;

  /// The leading button is an X (a flow that is closed, not left).
  final bool close;

  @override
  Widget build(BuildContext context) {
    final leading = back && !PaneEmbed.of(context)
        ? GpBarAction(
            icon: close ? GpIcons.close : GpIcons.back,
            label: context.t(
              close ? 'mobile.common.close' : 'mobile.common.back',
            ),
            onPressed:
                onBack ??
                () => unawaited(Navigator.of(context).maybePop<void>()),
          )
        : null;
    final top = large
        ? GpTopBar.large(
            title: title,
            subtitle: subtitle,
            leading: leading,
            trailing: action,
          )
        : GpTopBar.compact(title: title, leading: leading, trailing: action);
    final f = fab;
    return GpScreen(
      topBar: top,
      bottomBar: bottom,
      body: f == null
          ? body
          : Stack(
              children: [
                Positioned.fill(child: body),
                PositionedDirectional(
                  end: 24,
                  bottom: 24 + MediaQuery.paddingOf(context).bottom,
                  child: f,
                ),
              ],
            ),
    );
  }
}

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
    super.key,
  });

  final Loadable<T> loadable;
  final Widget Function(BuildContext context, T data) builder;
  final Widget? skeleton;

  /// Title of the error state ("Could not load mods"); the generic text
  /// when null.
  final String? errorTitle;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: loadable,
    builder: (context, _) {
      final data = loadable.data;
      if (data != null) return builder(context, data);
      final error = loadable.error;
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

/// A bottom sheet with fields and one main button that runs [onSubmit]:
/// the button shows a spinner while it runs, a failure stays in the sheet
/// as a banner, and success closes the sheet with what [onSubmit] returned.
class GpFormSheet<T> extends StatefulWidget {
  const GpFormSheet({
    required this.title,
    required this.fields,
    required this.submitLabel,
    required this.onSubmit,
    this.body,
    this.canSubmit,
    this.listen = const [],
    this.danger = false,
    super.key,
  });

  final String title;
  final String? body;

  /// The fields; [refresh] rebuilds the sheet after a local change (a
  /// switch, a choice).
  final List<Widget> Function(BuildContext context, VoidCallback refresh)
  fields;
  final String submitLabel;
  final Future<T> Function() onSubmit;

  /// The main button is enabled only when this says yes.
  final bool Function()? canSubmit;

  /// Rebuilds the sheet when these change (text controllers).
  final List<Listenable> listen;
  final bool danger;

  @override
  State<GpFormSheet<T>> createState() => _GpFormSheetState<T>();
}

class _GpFormSheetState<T> extends State<GpFormSheet<T>> {
  bool _busy = false;
  Object? _error;

  void _setBusy(bool busy) {
    setState(() => _busy = busy);
    // While the request runs the sheet stays open: its answer (a token
    // shown once, a new link) must reach the caller.
    setSheetDismissible(context, !busy);
  }

  Future<void> _submit() async {
    _setBusy(true);
    setState(() => _error = null);
    final session = SessionScope.read(context);
    try {
      final value = await widget.onSubmit();
      if (!mounted) return;
      _setBusy(false);
      Navigator.of(context).pop(value);
    } on PanelException catch (e) {
      await session.handle(e);
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) _setBusy(false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge(widget.listen),
    builder: (context, _) {
      final ok = widget.canSubmit?.call() ?? true;
      final error = _error;
      return PopScope(
        canPop: !_busy,
        child: GpScrollSheet(
          title: widget.title,
          body: widget.body,
          actions: [
            GpButton(
              label: widget.submitLabel,
              kind: widget.danger ? GpButtonKind.danger : GpButtonKind.primary,
              busy: _busy,
              onPressed: ok ? () => unawaited(_submit()) : null,
            ),
            GpButton(
              label: context.t('mobile.common.cancel'),
              kind: GpButtonKind.secondary,
              onPressed: _busy ? null : () => Navigator.of(context).pop<void>(),
            ),
          ],
          children: [
            ...widget.fields(context, () => setState(() {})),
            if (error != null) GpErrorBanner(error: error),
          ],
        ),
      );
    },
  );
}

/// Shows a [GpFormSheet]; completes with what its submit returned, null
/// when cancelled.
Future<T?> showFormSheet<T>(
  BuildContext context, {
  required String title,
  required List<Widget> Function(BuildContext context, VoidCallback refresh)
  fields,
  required String submitLabel,
  required Future<T> Function() onSubmit,
  String? body,
  bool Function()? canSubmit,
  List<Listenable> listen = const [],
  bool danger = false,
}) => showGpSheet<T>(
  context,
  builder: (context) => GpFormSheet<T>(
    title: title,
    body: body,
    fields: fields,
    submitLabel: submitLabel,
    onSubmit: onSubmit,
    canSubmit: canSubmit,
    listen: listen,
    danger: danger,
  ),
);

/// A sheet of actions (the ⋮ of a row): completes with the chosen value.
Future<T?> showActionsSheet<T>(
  BuildContext context, {
  required String title,
  required List<GpOption<T>> actions,
  String? body,
}) => pickOption<T>(context, title: title, options: actions, body: body);

/// Initials of a name for an avatar or a tile ("mc-survival" gives "MC").
String initialsFor(String name) {
  final words = name
      .trim()
      .split(RegExp(r'[\s\-_.]+'))
      .where((w) => w.isNotEmpty)
      .toList();
  if (words.isEmpty) return '?';
  if (words.length == 1) {
    return String.fromCharCodes(words.first.runes.take(2)).toUpperCase();
  }
  return (String.fromCharCode(words.first.runes.first) +
          String.fromCharCode(words[1].runes.first))
      .toUpperCase();
}
