import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/api/client.dart';
import '../../ui/components/components.dart';
import '../../ui/i18n_scope.dart';

/// The fields of a template's `configSchema`: a select for an enum, a
/// switch for a bool, a text field (numbers for an int, hidden for a
/// password) otherwise. [values] holds the enum and bool values, [text]
/// the controllers of the others. Shared by New server and a server's
/// "Run an action" sheet.
List<Widget> configFieldWidgets(
  BuildContext context, {
  required List<J> fields,
  required Map<String, String> values,
  required Map<String, TextEditingController> text,
  required void Function(String key, String value) onChanged,
  bool enabled = true,
}) {
  final t = I18nScope.of(context);
  final out = <Widget>[];
  final switches = <Widget>[];
  for (final f in fields) {
    final key = f['name'].s;
    final label = f['displayName'].os ?? key;
    final help = f['description'].os;
    switch (f['type'].s) {
      case 'bool':
        switches.add(
          GpSwitchRow(
            title: label,
            subtitle: help,
            value: values[key] == 'true',
            onChanged: enabled ? (v) => onChanged(key, '$v') : null,
          ),
        );
      case 'enum':
        final options = f['enum'].strings;
        out.add(
          GpSelectField(
            label: label,
            value: values[key]?.isEmpty ?? true ? null : values[key],
            placeholder: t.text('mobile.common.choose'),
            helper: help,
            onPressed: !enabled
                ? null
                : () => unawaited(
                    pickOption<String>(
                      context,
                      title: label,
                      options: [
                        for (final o in options)
                          GpOption(
                            value: o,
                            title: o,
                            selected: o == values[key],
                          ),
                      ],
                    ).then((v) {
                      if (v != null) onChanged(key, v);
                    }),
                  ),
          ),
        );
      default:
        final controller = text[key];
        if (controller == null) continue;
        out.add(
          GpTextField(
            label: label,
            controller: controller,
            placeholder: f['default'].os ?? '',
            helper: help,
            enabled: enabled,
            obscureText: f['type'].s == 'password',
            keyboardType: f['type'].s == 'int'
                ? TextInputType.number
                : TextInputType.text,
          ),
        );
    }
  }
  if (switches.isNotEmpty) out.add(GpGroup(children: switches));
  return out;
}
