import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../ui/components/components.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/navigation.dart';
import '../../ui/theme/theme.dart';
import '../panels/panels_pane.dart';

/// "Update needed" (FR-011): says which side has to be updated. It shows only
/// the panel address (typed by the user) and the app version; nothing the
/// panel reported.
class UpdateNeededScreen extends StatelessWidget {
  const UpdateNeededScreen({
    required this.updateApp,
    required this.address,
    required this.appVersion,
    required this.busy,
    required this.onCheckAgain,
    super.key,
  });

  /// True: the app is too old; false: the panel is.
  final bool updateApp;
  final String address;
  final String appVersion;
  final bool busy;
  final VoidCallback onCheckAgain;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final key = updateApp ? 'app' : 'panel';
    return ColoredBox(
      color: c.background,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: Container(
                            width: 72,
                            height: 72,
                            decoration: BoxDecoration(
                              color: c.defaultSoft,
                              borderRadius: BorderRadius.circular(22),
                            ),
                            child: Center(
                              child: GpIcon(
                                updateApp ? GpIcons.download : GpIcons.server,
                                color: c.defaultSoftForeground,
                                size: 32,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 36),
                        Semantics(
                          header: true,
                          child: Text(
                            context.t('mobile.update.$key.title'),
                            textAlign: TextAlign.center,
                            style: GpText.serverName.copyWith(
                              color: c.foreground,
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          context.t('mobile.update.$key.body'),
                          textAlign: TextAlign.center,
                          style: GpText.body.copyWith(color: c.muted),
                        ),
                        const SizedBox(height: 36),
                        GpGroup(
                          children: [
                            GpRow(
                              icon: GpIcons.lock,
                              title: context.t('mobile.update.panel_row'),
                              value: address,
                            ),
                            GpRow(
                              icon: GpIcons.info,
                              title: context.t('mobile.update.app_row'),
                              value: context.t('mobile.update.app_version', {
                                'version': appVersion,
                              }),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              GpButton(
                label: context.t('mobile.update.check_again'),
                busy: busy,
                onPressed: onCheckAgain,
              ),
              const SizedBox(height: 12),
              GpButton(
                label: context.t('mobile.update.other_panels'),
                kind: GpButtonKind.secondary,
                onPressed: () => unawaited(
                  pushScreen<void>(context, const PanelsPane(closable: true)),
                ),
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }
}
