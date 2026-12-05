import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/security/device_auth.dart';
import '../../ui/components/components.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/theme/theme.dart';
import 'app_lock_controller.dart';

/// The texts of the phone's unlock sheet, in the app language.
AuthPrompt unlockPrompt(BuildContext context) => AuthPrompt(
  reason: context.t('mobile.lock.reason'),
  title: context.t('mobile.lock.reason'),
  cancel: context.t('mobile.common.cancel'),
  hint: context.t('mobile.lock.body'),
);

/// Covers the app while it is locked (FR-012): the app mark, a line and
/// Unlock. The phone's own unlock sheet opens by itself when the screen
/// appears; after a cancel or a failed try the button asks again.
class LockScreen extends StatefulWidget {
  const LockScreen({required this.controller, super.key});

  final AppLockController controller;

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(widget.controller.unlock(unlockPrompt(context)));
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final controller = widget.controller;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {},
      child: ColoredBox(
        color: c.background,
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const GpAppMark(),
                      const SizedBox(height: 34),
                      Semantics(
                        header: true,
                        child: Text(
                          context.t('mobile.lock.title'),
                          textAlign: TextAlign.center,
                          style: GpText.serverName.copyWith(
                            color: c.foreground,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        controller.notRecognised
                            ? context.t('mobile.lock.not_recognised')
                            : context.t('mobile.lock.body'),
                        textAlign: TextAlign.center,
                        style: GpText.body.copyWith(
                          color: controller.notRecognised
                              ? c.dangerSoftForeground
                              : c.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(24, 12, 24, 12 + bottom),
              child: GpButton(
                label: context.t('mobile.lock.unlock'),
                busy: controller.authenticating,
                onPressed: () =>
                    unawaited(controller.unlock(unlockPrompt(context))),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Hides the app in the app switcher while app lock is on: the app mark on
/// the background colour.
class PrivacyCover extends StatelessWidget {
  const PrivacyCover({super.key});

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: context.colors.background,
    child: const Center(child: GpAppMark()),
  );
}
