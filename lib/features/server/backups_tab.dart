import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/api/client.dart';
import '../../ui/components/components.dart';
import '../../ui/format.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/messages.dart';
import '../../ui/theme/theme.dart';
import 'backups_controller.dart';

/// The Backups tab: this server's backups with status, size and time, and
/// "Back up now" (`backups.view`, `backups.create`). Restore and schedules
/// stay in the dashboard.
class BackupsTab extends StatelessWidget {
  const BackupsTab({
    required this.controller,
    required this.serverName,
    required this.toast,
    super.key,
  });

  final BackupsController controller;
  final String serverName;
  final GpToastController toast;

  Future<void> _backUp(BuildContext context, {bool confirm = true}) async {
    if (confirm) {
      final ok = await showConfirmSheet(
        context,
        title: context.t('mobile.backups.confirm.title', {'name': serverName}),
        body: context.t('mobile.backups.confirm.body'),
        confirmLabel: context.t('mobile.backups.confirm.action'),
        confirmKind: GpButtonKind.primary,
      );
      if (!ok || !context.mounted) return;
    }
    final result = await controller.backUpNow();
    if (!context.mounted) return;
    switch (result) {
      case BackupStart.started:
        toast.show(
          GpToastData(message: context.t('mobile.backups.toast_started')),
        );
      case BackupStart.noDestination:
        break;
      case BackupStart.failed:
        toast.show(
          GpToastData(
            message: context.t('mobile.backups.toast_failed'),
            error: true,
            actionLabel: context.t('mobile.common.retry'),
            onAction: () => unawaited(_backUp(context, confirm: false)),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final t = I18nScope.of(context);
      final ctl = controller;
      final error = ctl.error;
      final backups = ctl.backups;
      final children = <Widget>[
        if (error != null)
          Builder(
            builder: (context) {
              final text = panelErrorText(t, error);
              return GpBanner(
                kind: GpBannerKind.error,
                title: text.title,
                body: text.body,
              );
            },
          ),
        if (ctl.loading)
          const Column(
            children: [
              GpSkeleton(height: 64, radius: 12),
              SizedBox(height: 12),
              GpSkeleton(height: 64, radius: 12),
            ],
          )
        else if (backups.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 56, 16, 0),
            child: GpEmptyState(
              icon: GpIcons.archive,
              title: context.t('mobile.backups.empty.title'),
              body: context.t('mobile.backups.empty.body'),
            ),
          )
        else
          _BackupList(backups: backups),
        GpNoticeCard(
          icon: GpIcons.monitor,
          title: context.t(
            backups.isEmpty && !ctl.loading
                ? 'mobile.backups.dashboard_destination.title'
                : 'mobile.backups.dashboard.title',
          ),
          body: context.t(
            backups.isEmpty && !ctl.loading
                ? 'mobile.backups.dashboard_destination.body'
                : 'mobile.backups.dashboard.body',
          ),
        ),
      ];
      final canStart = ctl.canCreate && ctl.destination != null;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
              itemCount: children.length,
              itemBuilder: (context, i) => children[i],
              separatorBuilder: (context, i) => const SizedBox(height: 16),
            ),
          ),
          if (canStart)
            GpActionBar(
              separator: true,
              children: [
                GpButton(
                  label: context.t(
                    ctl.running
                        ? 'mobile.backups.running_button'
                        : 'mobile.backups.back_up_now',
                  ),
                  busy: ctl.starting,
                  onPressed: ctl.running
                      ? null
                      : () => unawaited(_backUp(context)),
                ),
              ],
            ),
        ],
      );
    },
  );
}

class _BackupList extends StatelessWidget {
  const _BackupList({required this.backups});

  final List<Backup> backups;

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
          for (var i = 0; i < backups.length; i++) ...[
            if (i > 0) Container(height: 1, color: c.separator),
            _BackupRow(backup: backups[i]),
          ],
        ],
      ),
    );
  }
}

class _BackupRow extends StatelessWidget {
  const _BackupRow({required this.backup});

  final Backup backup;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = I18nScope.of(context);
    final phase = backup.phase;
    final failed = phase == 'Failed';
    final running = phase == 'Running' || phase == 'Pending';
    final (statusText, statusColor, tileColor, icon) = failed
        ? (
            context.t('mobile.backups.status_failed'),
            c.dangerSoftForeground,
            c.dangerSoft,
            GpIcons.close,
          )
        : running
        ? (
            context.t('mobile.backups.status_running'),
            c.warningSoftForeground,
            c.warningSoft,
            GpIcons.refresh,
          )
        : (
            context.t('mobile.backups.status_usable'),
            c.successSoftForeground,
            c.successSoft,
            GpIcons.check,
          );
    final at = backup.startedAt ?? backup.createdAt;
    final title = at == null ? backup.name : whenText(t, at);
    final parts = <String>[
      if (!running && !failed && backup.size != null) sizeText(backup.size!),
      context.t(
        backup.scheduled
            ? 'mobile.backups.kind_scheduled'
            : 'mobile.backups.kind_manual',
      ),
      if (backup.repoName != null) backup.repoName!,
    ];
    final message = failed ? backup.failureMessage : null;
    return Semantics(
      container: true,
      label: '$title. $statusText. ${parts.join(', ')}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: tileColor,
                shape: BoxShape.circle,
              ),
              child: running
                  ? GpSpin(child: GpIcon(icon, color: statusColor, size: 22))
                  : GpIcon(icon, color: statusColor, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    title,
                    style: GpText.rowTitle.copyWith(color: c.foreground),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    parts.join(' · '),
                    style: GpText.caption.copyWith(color: c.muted),
                  ),
                  if (message != null && message.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      message,
                      style: GpText.caption.copyWith(color: statusColor),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(statusText, style: GpText.chip.copyWith(color: statusColor)),
          ],
        ),
      ),
    );
  }
}
