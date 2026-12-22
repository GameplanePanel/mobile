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
            ? () {
                // The toast outlives the screen that raised it.
                if (!context.mounted) return;
                unawaited(
                  runCall(context, call, success: success, failure: failure),
                );
              }
            : null,
      );
    }
    return false;
  }
}
