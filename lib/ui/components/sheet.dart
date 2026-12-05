import 'package:flutter/widgets.dart';

import '../i18n_scope.dart';
import '../theme/theme.dart';
import 'button.dart';
import 'icons.dart';
import 'pressable.dart';

/// Shows the "Confirm sheet" of `mobile.fig`: a bottom sheet over the scrim
/// with a grabber, [title], [body], a [confirmLabel] button of
/// [confirmKind] and Cancel. Completes with true when confirmed.
Future<bool> showConfirmSheet(
  BuildContext context, {
  required String title,
  required String body,
  required String confirmLabel,
  GpButtonKind confirmKind = GpButtonKind.danger,
  Widget? extra,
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
        extra: extra,
      ),
    ),
  );
  return result ?? false;
}

/// Shows [builder] as a bottom sheet over the scrim (see [GpSheetFrame]).
/// Completes with what the sheet pops, null when dismissed.
Future<T?> showGpSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) => Navigator.of(context).push<T>(
  _SheetRoute<T>(
    scrim: context.colors.scrim,
    dismissLabel: context.t('mobile.common.dismiss'),
    builder: builder,
  ),
);

/// The surface of a bottom sheet: overlay colour, top radius, grabber and
/// the side and bottom padding of `mobile.fig`.
class GpSheetFrame extends StatelessWidget {
  const GpSheetFrame({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Container(
      width: double.infinity,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.9,
      ),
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
          ...children,
        ],
      ),
    );
  }
}

/// Lets the sheet shown in [context] be closed by a tap on the scrim (or
/// not, while a request runs). Back is blocked separately with a
/// `PopScope`.
void setSheetDismissible(BuildContext context, bool dismissible) {
  final route = ModalRoute.of(context);
  if (route is _SheetRoute) route.dismissible = dismissible;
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

  bool _dismissible = true;

  /// Whether a tap on the scrim closes the sheet; off while it is busy.
  set dismissible(bool value) {
    if (value == _dismissible) return;
    _dismissible = value;
    changedInternalState();
  }

  @override
  bool get barrierDismissible => _dismissible;

  @override
  String get barrierLabel => dismissLabel;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 250);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => Padding(
    // A text field in the sheet stays above the keyboard.
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: Align(
      alignment: Alignment.bottomCenter,
      child: Semantics(
        scopesRoute: true,
        namesRoute: true,
        explicitChildNodes: true,
        child: builder(context),
      ),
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
    this.extra,
  });

  final String title;
  final String body;
  final String confirmLabel;
  final GpButtonKind confirmKind;

  /// Shown between the body and the buttons (the optional ban reason).
  final Widget? extra;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return GpSheetFrame(
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            style: GpText.sheetTitle.copyWith(color: c.foreground),
          ),
        ),
        const SizedBox(height: 12),
        Text(body, style: GpText.bodySmall.copyWith(color: c.muted)),
        if (extra != null) ...[
          const SizedBox(height: 12),
          extra!,
          const SizedBox(height: 12),
        ] else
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
    );
  }
}

/// One choice of an [GpOptionList]: a title, an optional second line and an
/// optional leading icon; [selected] draws the accent check.
class GpOption<T> {
  const GpOption({
    required this.value,
    required this.title,
    this.subtitle,
    this.icon,
    this.selected = false,
    this.danger = false,
  });

  final T value;
  final String title;
  final String? subtitle;
  final GpIcons? icon;
  final bool selected;
  final bool danger;
}

/// Rows in one bordered card, separated by hairlines ("Option list" of the
/// filter and player action sheets). A tap pops the sheet with the value.
class GpOptionList<T> extends StatelessWidget {
  const GpOptionList({required this.options, this.onSelected, super.key});

  final List<GpOption<T>> options;

  /// Called instead of closing the sheet when set.
  final ValueChanged<T>? onSelected;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(GpSpace.cardRadius),
        border: Border.all(color: c.border),
      ),
      child: Column(
        children: [
          for (var i = 0; i < options.length; i++) ...[
            if (i > 0) Container(height: 1, color: c.separator),
            _row(context, options[i]),
          ],
        ],
      ),
    );
  }

  Widget _row(BuildContext context, GpOption<T> o) {
    final c = context.colors;
    final fg = o.danger ? c.dangerSoftForeground : c.foreground;
    return GpPressable(
      label: o.subtitle == null ? o.title : '${o.title}. ${o.subtitle}',
      onPressed: () {
        final callback = onSelected;
        if (callback != null) {
          callback(o.value);
        } else {
          Navigator.of(context).pop(o.value);
        }
      },
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            if (o.icon != null) ...[
              GpIcon(o.icon!, color: fg, size: 24),
              const SizedBox(width: 14),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(o.title, style: GpText.rowTitle.copyWith(color: fg)),
                  if (o.subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      o.subtitle!,
                      style: GpText.caption.copyWith(color: c.muted),
                    ),
                  ],
                ],
              ),
            ),
            if (o.selected) GpIcon(GpIcons.check, color: c.accent, size: 22),
          ],
        ),
      ),
    );
  }
}
