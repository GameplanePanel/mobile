import 'dart:async';

import 'package:flutter/widgets.dart';

import '../core/api/errors.dart';
import '../features/session/session.dart';
import 'components/components.dart';
import 'i18n_scope.dart';
import 'loadable.dart';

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
