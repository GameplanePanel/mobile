import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../ui/components/components.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/theme/theme.dart';

/// Frame of one settings page. Pushed on a phone: a top bar with a back
/// button and the title in the middle. [embedded] (second pane of a wide
/// screen): the title as a heading above the content, no back button.
class SettingsPage extends StatelessWidget {
  const SettingsPage({
    required this.title,
    required this.children,
    this.embedded = false,
    super.key,
  });

  final String title;
  final List<Widget> children;
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final list = ListView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
      children: children,
    );
    if (embedded) {
      return ColoredBox(
        color: context.colors.background,
        child: Align(
          alignment: AlignmentDirectional.topStart,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    24,
                    MediaQuery.paddingOf(context).top + 24,
                    24,
                    8,
                  ),
                  child: Semantics(
                    header: true,
                    child: Text(
                      title,
                      style: GpText.serverName.copyWith(
                        color: context.colors.foreground,
                      ),
                    ),
                  ),
                ),
                Expanded(child: list),
              ],
            ),
          ),
        ),
      );
    }
    return GpScreen(
      topBar: GpTopBar.compact(
        title: title,
        leading: GpBarAction(
          icon: GpIcons.back,
          label: context.t('mobile.common.back'),
          onPressed: () => unawaited(Navigator.of(context).maybePop<void>()),
        ),
      ),
      body: list,
    );
  }
}

/// A muted paragraph under a group.
class SettingsNote extends StatelessWidget {
  const SettingsNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
    child: Text(text, style: GpText.body.copyWith(color: context.colors.muted)),
  );
}
