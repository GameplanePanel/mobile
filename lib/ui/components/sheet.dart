import 'package:flutter/widgets.dart';

import '../i18n_scope.dart';
import '../theme/theme.dart';
import 'button.dart';

/// Shows the "Confirm sheet" of `mobile.fig`: a bottom sheet over the scrim
/// with a grabber, [title], [body], a [confirmLabel] button of
/// [confirmKind] and Cancel. Completes with true when confirmed.
Future<bool> showConfirmSheet(
  BuildContext context, {
  required String title,
  required String body,
  required String confirmLabel,
  GpButtonKind confirmKind = GpButtonKind.danger,
}) async {
  final colors = context.colors;
  final result = await Navigator.of(context).push<bool>(
    _SheetRoute<bool>(
      scrim: colors.scrim,
      dismissLabel: context.t('mobile.common.dismiss'),
      builder: (context) => _ConfirmSheet(
        title: title,
        body: body,
        confirmLabel: confirmLabel,
        confirmKind: confirmKind,
      ),
    ),
  );
  return result ?? false;
}

class _SheetRoute<T> extends PopupRoute<T> {
  _SheetRoute({
    required this.scrim,
    required this.dismissLabel,
    required this.builder,
  });

  final Color scrim;
  final String dismissLabel;
  final WidgetBuilder builder;

  @override
  Color get barrierColor => scrim;

  @override
  bool get barrierDismissible => true;

  @override
  String get barrierLabel => dismissLabel;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 250);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => Align(
    alignment: Alignment.bottomCenter,
    child: Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      child: builder(context),
    ),
  );

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => SlideTransition(
    position: Tween<Offset>(
      begin: const Offset(0, 1),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: animation, curve: Curves.easeOutCubic)),
    child: child,
  );
}

class _ConfirmSheet extends StatelessWidget {
  const _ConfirmSheet({
    required this.title,
    required this.body,
    required this.confirmLabel,
    required this.confirmKind,
  });

  final String title;
  final String body;
  final String confirmLabel;
  final GpButtonKind confirmKind;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(24, 12, 24, 12 + bottom),
      decoration: BoxDecoration(
        color: c.overlay,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(GpSpace.sheetRadius),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 36,
              height: 5,
              decoration: BoxDecoration(
                color: c.border,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Semantics(
            header: true,
            child: Text(
              title,
              style: GpText.sheetTitle.copyWith(color: c.foreground),
            ),
          ),
          const SizedBox(height: 12),
          Text(body, style: GpText.bodySmall.copyWith(color: c.muted)),
          const SizedBox(height: 28),
          GpButton(
            label: confirmLabel,
            kind: confirmKind,
            onPressed: () => Navigator.of(context).pop(true),
          ),
          const SizedBox(height: 12),
          GpButton(
            label: context.t('mobile.common.cancel'),
            kind: GpButtonKind.secondary,
            onPressed: () => Navigator.of(context).pop(false),
          ),
        ],
      ),
    );
  }
}
