import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/security/device_auth.dart';
import '../../core/storage/app_settings.dart';
import '../../ui/components/components.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/theme/theme.dart';
import '../lock/app_lock_controller.dart';
import '../lock/lock_screen.dart';
import 'app_settings_controller.dart';
import 'settings_page.dart';

/// App lock (FR-012): one switch, and when on the time after which the app
/// asks again. Turning it on asks the phone to confirm first.
class AppLockPage extends StatefulWidget {
  const AppLockPage({this.embedded = false, super.key});

  final bool embedded;

  @override
  State<AppLockPage> createState() => _AppLockPageState();
}

class _AppLockPageState extends State<AppLockPage> {
  @override
  void initState() {
    super.initState();
    unawaited(AppLockScope.read(context).refreshStatus());
  }

  Future<void> _toggle(AppLockController lock, bool on) async {
    if (on) {
      await lock.turnOn(unlockPrompt(context));
    } else {
      await lock.turnOff();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final lock = AppLockScope.of(context);
    final settings = AppSettingsScope.of(context);
    final noLock = lock.status == DeviceLockStatus.noScreenLock;
    final on = lock.enabled;
    return SettingsPage(
      title: context.t('mobile.settings.app_lock.title'),
      embedded: widget.embedded,
      children: [
        if (noLock) ...[
          GpBanner(
            kind: GpBannerKind.warning,
            title: context.t('mobile.app_lock.no_screen_lock.title'),
            body: context.t('mobile.app_lock.no_screen_lock.body'),
          ),
          const SizedBox(height: 16),
        ],
        GpGroup(
          children: [
            GpRow(
              icon: GpIcons.lock,
              title: context.t('mobile.app_lock.switch.title'),
              subtitle: context.t('mobile.app_lock.switch.body'),
              trailing: GpSwitch(
                value: on,
                label: context.t('mobile.app_lock.switch.title'),
                onChanged: noLock || lock.authenticating
                    ? null
                    : (v) => unawaited(_toggle(lock, v)),
              ),
            ),
          ],
        ),
        SettingsNote(context.t('mobile.app_lock.note')),
        if (on) ...[
          const SizedBox(height: 24),
          GpSectionLabel(context.t('mobile.app_lock.delay.title')),
          GpGroup(
            children: [
              for (final (delay, id) in const [
                (LockDelay.immediately, 'mobile.app_lock.delay.now'),
                (LockDelay.oneMinute, 'mobile.app_lock.delay.minute'),
                (LockDelay.fiveMinutes, 'mobile.app_lock.delay.five'),
              ])
                GpRow(
                  title: context.t(id),
                  checked: settings.settings.lockAfter == delay,
                  onPressed: () => unawaited(settings.setLockAfter(delay)),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: c.surfaceSecondary,
              borderRadius: BorderRadius.circular(GpSpace.cardRadius),
              border: Border.all(color: c.border),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GpIcon(GpIcons.info, color: c.muted, size: 22),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    context.t('mobile.app_lock.widgets.note'),
                    style: GpText.body.copyWith(color: c.muted),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
