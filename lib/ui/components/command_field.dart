import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../theme/theme.dart';
import 'icons.dart';
import 'log_view.dart';
import 'nav.dart';
import 'text_field.dart';

/// "Command field" of the console: a pill with a ">" prompt and a round
/// send button. [error] shows the refusal above it and a red border.
class GpCommandField extends StatelessWidget {
  const GpCommandField({
    required this.controller,
    required this.focusNode,
    required this.placeholder,
    required this.sendLabel,
    required this.onSend,
    this.enabled = true,
    this.error,
    super.key,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String placeholder;
  final String sendLabel;
  final VoidCallback onSend;
  final bool enabled;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final mono = GpLogView.style(context).copyWith(fontSize: 15, height: 1.3);
    return Container(
      color: c.background,
      padding: EdgeInsets.fromLTRB(12, 8, 12, 8 + bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6, left: 4, right: 4),
              child: Semantics(
                liveRegion: true,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: GpIcon(
                        GpIcons.alert,
                        color: c.dangerSoftForeground,
                        size: 16,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        error!,
                        style: GpText.small.copyWith(
                          color: c.dangerSoftForeground,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Row(
            children: [
              Expanded(
                child: Opacity(
                  opacity: enabled ? 1 : 0.5,
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 48),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      color: c.fieldBackground,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: error != null ? c.danger : c.fieldBorder,
                        width: error != null ? 2 : 1,
                      ),
                    ),
                    child: Row(
                      children: [
                        Text('>', style: mono.copyWith(color: c.accent)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: GpEditable(
                            controller: controller,
                            focusNode: focusNode,
                            enabled: enabled,
                            style: mono.copyWith(color: c.fieldForeground),
                            placeholder: placeholder,
                            placeholderStyle: mono.copyWith(
                              color: c.fieldPlaceholder,
                            ),
                            textInputAction: TextInputAction.send,
                            onSubmitted: (_) => onSend(),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ListenableBuilder(
                listenable: controller,
                builder: (context, _) => GpRoundButton(
                  icon: GpIcons.send,
                  label: sendLabel,
                  onPressed: enabled && controller.text.trim().isNotEmpty
                      ? onSend
                      : null,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
