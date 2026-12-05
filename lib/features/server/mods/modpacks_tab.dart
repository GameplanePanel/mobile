import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../core/api/client.dart';
import '../../../core/api/errors.dart';
import '../../../ui/components/components.dart';
import '../../../ui/i18n_scope.dart';
import '../../../ui/navigation.dart';
import '../../../ui/page.dart';
import '../../../ui/theme/theme.dart';
import '../tab_base.dart';
import 'mods_controller.dart';
import 'registry_browse.dart';

/// The server's modpack (`GET /servers/{name}/modpack`): the active pack,
/// the phase of a change (backing up, applying, backup failed) and the
/// files the pack cannot download by itself. Install or change is
/// `POST /modpack`, remove `DELETE /modpack?backupFirst=`.
class ModpackController extends ServerTabController {
  ModpackController({
    required super.client,
    required super.server,
    required this.mods,
  });

  /// The Mods controller: registries, search and versions.
  final ModsController mods;

  J? _view;
  Object? _error;
  bool _loading = false;
  Map<String, Object?>? _lastInstall;
  Timer? _poll;

  J? get view => _view;
  Object? get error => _error;
  bool get loading => _loading;
  J? get pack =>
      _view == null || _view!['active'].isNull ? null : _view!['active'];
  String get phase => _view?['phase'].s ?? '';
  bool get busy =>
      phase == 'Pending' || phase == 'BackingUp' || phase == 'Applying';

  @override
  String get viewAction => ServerActions.contentView;

  @override
  void activeChanged() => _schedule();

  void _schedule() {
    _poll?.cancel();
    _poll = null;
    if (!active || disposed || !busy) return;
    _poll = Timer(const Duration(seconds: 5), () => unawaited(refresh()));
  }

  @override
  Future<void> refresh() async {
    if (disposed) return;
    _loading = true;
    notify();
    try {
      if (mods.support == null) await mods.refresh();
      _view = await request('GET', '/modpack');
      _error = null;
    } on PanelException catch (e) {
      _error = await failed(e);
    } finally {
      _loading = false;
      notify();
      _schedule();
    }
  }

  Future<void> install({
    required String provider,
    required J project,
    required J version,
    required bool backupFirst,
  }) async {
    final body = <String, Object?>{
      'provider': provider,
      'project': project['id'].s,
      'version': version['id'].s,
      'title': ?project['title'].os,
      'versionName': ?(version['versionNumber'].os ?? version['name'].os),
      'backupFirst': backupFirst,
      'serverVersion': ?version['serverVersion'].os,
    };
    _lastInstall = body;
    _view = await guard(
      () => request('POST', '/modpack', body: body),
      pack == null
          ? ServerActions.contentPackInstall
          : ServerActions.contentPackReplace,
    );
    notify();
    _schedule();
  }

  /// Sends the last install again (after "Backup failed").
  Future<void> retry() async {
    final body = _lastInstall;
    if (body == null) {
      await refresh();
      return;
    }
    _view = await guard(() => request('POST', '/modpack', body: body));
    notify();
    _schedule();
  }

  Future<void> remove({required bool backupFirst}) async {
    _view = await guard(
      () =>
          request('DELETE', '/modpack', query: {'backupFirst': '$backupFirst'}),
      ServerActions.contentPackRemove,
    );
    notify();
    _schedule();
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }
}

/// The Modpacks tab (`Screen / Modpacks`).
class ModpacksTab extends StatelessWidget {
  const ModpacksTab({
    required this.controller,
    required this.onOpenFiles,
    super.key,
  });

  final ModpackController controller;

  /// Opens Files at a folder (the pack's downloads folder).
  final ValueChanged<String> onOpenFiles;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final t = I18nScope.of(context);
      final ctl = controller;
      final view = ctl.view;
      final error = ctl.error;
      if (view == null) {
        if (error != null && !ctl.loading) {
          return GpErrorState(
            error: error,
            onRetry: () => unawaited(ctl.refresh()),
          );
        }
        return GpListBody(children: const [GpListSkeleton(rows: 3)]);
      }
      final active = ctl.pack;
      final mods = ctl.mods;
      final canBrowse =
          mods.canBrowse && mods.allProviders.any((p) => p['modpacks'].b);
      final canInstall = active == null
          ? mods.canPackInstall
          : mods.canPackReplace;
      final readOnly =
          !mods.canPackInstall && !mods.canPackReplace && !mods.canPackRemove;
      final missing = view['missingFiles'].list;
      final c = context.colors;
      return GpListBody(
        onRefresh: ctl.refresh,
        children: [
          if (error != null) GpErrorBanner(error: error),
          ..._phase(context, ctl),
          if (active == null)
            GpCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  GpIcon(GpIcons.package, color: c.accent),
                  const SizedBox(height: 12),
                  Text(
                    t.text('mobile.modpacks.none.title'),
                    style: GpText.rowTitle.copyWith(color: c.foreground),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    t.text('mobile.modpacks.none.body'),
                    style: GpText.caption.copyWith(color: c.muted),
                  ),
                ],
              ),
            )
          else
            GpCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      GpLeadingTile(
                        initials: initialsFor(active['title'].s),
                        tone: GpTone.accent,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              active['title'].s,
                              style: GpText.rowTitle.copyWith(
                                color: c.foreground,
                              ),
                            ),
                            Text(
                              [
                                active['versionName'].s,
                                t.text(
                                  'mobile.registry.${active['provider'].s}',
                                  fallback: active['provider'].s,
                                ),
                              ].where((s) => s.isNotEmpty).join(' · '),
                              style: GpText.caption.copyWith(color: c.muted),
                            ),
                          ],
                        ),
                      ),
                      if (active['pinned'].b)
                        GpTag(
                          label: t.text('mobile.modpacks.pinned'),
                          tone: GpTone.accent,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          if (!readOnly && !ctl.busy) ...[
            if (active != null && mods.canPackReplace && canBrowse)
              GpButton(
                label: t.text('mobile.modpacks.change_version'),
                kind: GpButtonKind.secondary,
                onPressed: () => unawaited(_changeVersion(context)),
              ),
            if (canInstall && canBrowse)
              GpButton(
                label: t.text('mobile.modpacks.browse'),
                kind: active == null
                    ? GpButtonKind.primary
                    : GpButtonKind.secondary,
                onPressed: () => unawaited(_browse(context)),
              ),
            if (active != null && mods.canPackRemove)
              GpButton(
                label: t.text('mobile.modpacks.remove'),
                kind: GpButtonKind.danger,
                onPressed: () => unawaited(_remove(context)),
              ),
          ],
          if (missing.isNotEmpty) ...[
            GpBanner(
              kind: GpBannerKind.warning,
              title: t.text(
                'mobile.modpacks.missing.title',
                args: {'n': missing.length},
              ),
              body: t.text(
                'mobile.modpacks.missing.body',
                args: {'path': view['downloadsPath'].s},
              ),
            ),
            GpGroup(
              children: [
                for (final f in missing)
                  GpListRow(
                    leading: const GpLeadingTile(icon: GpIcons.file),
                    title: f['filename'].s,
                    subtitle: [
                      f['mod'].s,
                      f['versionName'].s,
                    ].where((s) => s.isNotEmpty).join(' · '),
                  ),
              ],
            ),
            if (view['downloadsPath'].s.isNotEmpty &&
                ctl.can(ServerActions.filesList))
              GpButton(
                label: t.text('mobile.modpacks.open_files'),
                kind: GpButtonKind.secondary,
                onPressed: () => onOpenFiles(view['downloadsPath'].s),
              ),
          ],
          if (readOnly)
            GpNoticeCard(
              icon: GpIcons.eye,
              title: t.text('mobile.modpacks.read_only.title'),
              body: t.text('mobile.modpacks.read_only.body'),
            ),
        ],
      );
    },
  );

  List<Widget> _phase(BuildContext context, ModpackController ctl) {
    final t = I18nScope.of(context);
    final message = ctl.view?['message'].os;
    return switch (ctl.phase) {
      'Pending' || 'BackingUp' => [
        GpBanner(
          kind: GpBannerKind.info,
          title: t.text('mobile.modpacks.backing_up.title'),
          body: t.text('mobile.modpacks.backing_up.body'),
        ),
      ],
      'Applying' => [
        GpBanner(
          kind: GpBannerKind.info,
          title: t.text('mobile.modpacks.applying.title'),
          body: t.text('mobile.modpacks.applying.body'),
        ),
      ],
      'BackupFailed' => [
        GpBanner(
          kind: GpBannerKind.error,
          title: t.text('mobile.modpacks.backup_failed.title'),
          body: message == null || message.isEmpty
              ? t.text('mobile.modpacks.backup_failed.body')
              : message,
        ),
        GpButton(
          label: t.text('mobile.common.retry'),
          kind: GpButtonKind.secondary,
          onPressed: () => unawaited(runCall(context, ctl.retry)),
        ),
      ],
      _ => const [],
    };
  }

  Future<void> _browse(BuildContext context) => pushScreen<void>(
    context,
    RegistryBrowseScreen(
      controller: controller.mods,
      modpack: true,
      onPick: (context, project, provider, version) async {
        final done = await _confirmInstall(
          context,
          project: project,
          provider: provider,
          version: version,
          downgrade: false,
        );
        if (done && context.mounted) Navigator.of(context).pop<void>();
      },
    ),
  );

  Future<void> _changeVersion(BuildContext context) async {
    final active = controller.pack;
    if (active == null) return;
    final provider = active['provider'].s;
    final project = J({'id': active['project'].s, 'title': active['title'].s});
    final version = await chooseVersion(
      context,
      controller: controller.mods,
      project: project,
      provider: provider,
      modpack: true,
      current: active['version'].os,
    );
    if (version == null || !context.mounted) return;
    var downgrade = false;
    try {
      final all = await controller.mods.versions(
        project['id'].s,
        provider,
        modpack: true,
      );
      final now = all.indexWhere((v) => v['id'].s == active['version'].s);
      final next = all.indexWhere((v) => v['id'].s == version['id'].s);
      downgrade = now >= 0 && next > now;
    } on PanelException {
      downgrade = false;
    }
    if (!context.mounted) return;
    await _confirmInstall(
      context,
      project: project,
      provider: provider,
      version: version,
      downgrade: downgrade,
    );
  }

  Future<bool> _confirmInstall(
    BuildContext context, {
    required J project,
    required String provider,
    required J version,
    required bool downgrade,
  }) async {
    final t = I18nScope.of(context);
    final view = controller.view;
    final canBackup = view?['backupAvailable'].b ?? false;
    var backup = canBackup;
    final name = project['title'].os ?? project['id'].s;
    final versionName =
        version['versionNumber'].os ?? version['name'].os ?? version['id'].s;
    final done = await showFormSheet<bool>(
      context,
      title: downgrade
          ? t.text('mobile.modpacks.downgrade.title', args: {'name': name})
          : t.text(
              'mobile.modpacks.install.title',
              args: {'name': name, 'version': versionName},
            ),
      body: downgrade
          ? t.text('mobile.modpacks.downgrade.body')
          : t.text('mobile.modpacks.install.body'),
      submitLabel: downgrade
          ? t.text('mobile.modpacks.downgrade.action')
          : t.text('mobile.modpacks.install.action'),
      danger: downgrade,
      fields: (context, refresh) => [
        if (version['serverVersionName'].os != null)
          GpBanner(
            kind: GpBannerKind.info,
            title: t.text(
              'mobile.modpacks.server_version',
              args: {'version': version['serverVersionName'].s},
            ),
          ),
        GpGroup(
          children: [
            GpSwitchRow(
              title: t.text('mobile.modpacks.backup_first'),
              subtitle: canBackup
                  ? (view?['backupDestination'].os == null
                        ? t.text('mobile.modpacks.backup_first_body')
                        : t.text(
                            'mobile.modpacks.backup_first_to',
                            args: {'name': view!['backupDestination'].s},
                          ))
                  : t.text('mobile.modpacks.backup_unavailable'),
              value: backup,
              onChanged: canBackup
                  ? (v) {
                      backup = v;
                      refresh();
                    }
                  : null,
            ),
          ],
        ),
      ],
      onSubmit: () async {
        await controller.install(
          provider: provider,
          project: project,
          version: version,
          backupFirst: backup,
        );
        return true;
      },
    );
    return done ?? false;
  }

  Future<void> _remove(BuildContext context) async {
    final t = I18nScope.of(context);
    final canBackup = controller.view?['backupAvailable'].b ?? false;
    var backup = canBackup;
    await showFormSheet<bool>(
      context,
      title: t.text('mobile.modpacks.remove_confirm.title'),
      body: t.text('mobile.modpacks.remove_confirm.body'),
      submitLabel: t.text('mobile.modpacks.remove'),
      danger: true,
      fields: (context, refresh) => [
        GpGroup(
          children: [
            GpSwitchRow(
              title: t.text('mobile.modpacks.backup_first'),
              value: backup,
              onChanged: canBackup
                  ? (v) {
                      backup = v;
                      refresh();
                    }
                  : null,
            ),
          ],
        ),
      ],
      onSubmit: () async {
        await controller.remove(backupFirst: backup);
        return true;
      },
    );
  }
}
