import 'package:flutter/widgets.dart';

import '../../ui/components/components.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/theme/theme.dart';
import 'servers_filters.dart';

/// Shows a filter sheet ("Cluster" in `mobile.fig`): "All" and one row per
/// choice with its server count, and a button "Show N servers". Completes
/// with the chosen value in a record (null inside means "all"); null when
/// dismissed.
Future<(String?,)?> showFilterSheet(
  BuildContext context, {
  required String title,
  required String allLabel,
  required List<FilterChoice> choices,
  required String? current,
  required String Function(String value) labelOf,
  required int Function(String? value) countFor,
}) => showGpSheet<(String?,)>(
  context,
  builder: (context) => _FilterSheet(
    title: title,
    allLabel: allLabel,
    choices: choices,
    initial: current,
    labelOf: labelOf,
    countFor: countFor,
  ),
);

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({
    required this.title,
    required this.allLabel,
    required this.choices,
    required this.initial,
    required this.labelOf,
    required this.countFor,
  });

  final String title;
  final String allLabel;
  final List<FilterChoice> choices;
  final String? initial;
  final String Function(String value) labelOf;
  final int Function(String? value) countFor;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late String? _value = widget.initial;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return GpSheetFrame(
      children: [
        Semantics(
          header: true,
          child: Text(
            widget.title,
            style: GpText.sheetTitle.copyWith(color: c.foreground),
          ),
        ),
        const SizedBox(height: 16),
        Flexible(
          child: SingleChildScrollView(
            child: GpOptionList<String?>(
              onSelected: (v) => setState(() => _value = v),
              options: [
                GpOption<String?>(
                  value: null,
                  title: widget.allLabel,
                  selected: _value == null,
                ),
                for (final choice in widget.choices)
                  GpOption<String?>(
                    value: choice.value,
                    title: widget.labelOf(choice.value),
                    subtitle: context.t('mobile.servers.filter.count', {
                      'n': choice.count,
                    }),
                    selected: _value == choice.value,
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        GpButton(
          label: context.t('mobile.servers.filter.show', {
            'n': widget.countFor(_value),
          }),
          onPressed: () => Navigator.of(context).pop((_value,)),
        ),
      ],
    );
  }
}
