import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../core/security/secret_clipboard.dart';
import '../theme/theme.dart';
import 'button.dart';
import 'icons.dart';

/// "Code block": monospace text on a soft fill, with an optional Copy
/// button.
class GpCodeBlock extends StatelessWidget {
  const GpCodeBlock({
    required this.text,
    this.copyLabel,
    this.onCopied,
    this.sensitive = false,
    super.key,
  });

  final String text;

  /// A secret: copied as one ([SecretClipboard]), cleared after a minute.
  final bool sensitive;

  /// Label of the copy button; no button when null.
  final String? copyLabel;
  final VoidCallback? onCopied;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
      decoration: BoxDecoration(
        color: c.surfaceSecondary,
        borderRadius: BorderRadius.circular(GpSpace.fieldRadius),
        border: Border.all(color: c.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                text,
                style: GpText.mono.copyWith(color: c.foreground, fontSize: 14),
              ),
            ),
          ),
          if (copyLabel != null)
            GpIconButton(
              icon: GpIcons.copy,
              label: copyLabel!,
              onPressed: () {
                unawaited(
                  sensitive
                      ? SecretClipboard.copy(text)
                      : Clipboard.setData(ClipboardData(text: text)),
                );
                onCopied?.call();
              },
            ),
        ],
      ),
    );
  }
}
