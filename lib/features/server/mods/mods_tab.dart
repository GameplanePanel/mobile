import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/widgets.dart';

import '../../../core/api/client.dart';
import '../../../core/i18n/translator.dart';
import '../../../ui/components/components.dart';
import '../../../ui/format.dart';
import '../../../ui/i18n_scope.dart';
import '../../../ui/navigation.dart';
import '../../../ui/page.dart';
import '../../../ui/theme/theme.dart';
import 'mods_controller.dart';
import 'registry_browse.dart';

enum _ModAction { update, version, remove }

enum _InstallWay { browse, url, upload }

/// The Mods tab (`Screen / Mods`): the installed mods with version and
/// source and a ⋮ each, "Check updates" and "Install mod"; for a game that
/// downloads its own mods from a list of ids, that list with Discard and
/// Save changes (saving restarts the server). Buttons follow the
/// `content.*` actions; with `content.view` only the list shows.
class ModsTab extends StatelessWidget {
  const ModsTab({required this.controller, super.key});

  final ModsController controller;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final ctl = controller;
      final t = I18nScope.of(context);
      final mods = ctl.mods;
      final error = ctl.error;
      if (mods == null) {
        if (error != null && !ctl.loading) {
          return GpErrorState(
            error: error,
            title: t.text('mobile.mods.could_not_load'),
            onRetry: () => unawaited(ctl.refresh()),
          );
        }
        return GpListBody(children: const [GpListSkeleton()]);
      }
      final support = ctl.support;
      if (support == null || !support.any) {
        return GpListBody(
          top: 56,
          children: [
            GpEmptyState(
              icon: GpIcons.puzzle,
              title: t.text('mobile.mods.unsupported.title'),
              body: t.text('mobile.mods.unsupported.body'),
            ),
          ],
        );
      }
      if (support.idList) return _IdList(ctl: ctl);
      return _Installed(ctl: ctl);
    },
  );
}

class _Installed extends StatelessWidget {
  const _Installed({required this.ctl});

  final ModsController ctl;

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    final mods = ctl.mods ?? const <J>[];
    final updates = ctl.updates;
    final error = ctl.error;
    final readOnly = !ctl.canAdd && !ctl.canRemove && !ctl.canUpdate;
    final checked = ctl.checkedAt;
    return GpListBody(
      onRefresh: ctl.refresh,
      children: [
        if (error != null) GpErrorBanner(error: error),
        if (!readOnly)
          Row(
            children: [
              if (ctl.canBrowse)
                Expanded(
                  child: GpButton(
                    label: ctl.checking
                        ? t.text('mobile.mods.checking')
                        : t.text('mobile.mods.check_updates'),
                    kind: GpButtonKind.secondary,
                    busy: ctl.checking,
                    onPressed: () =>
                        unawaited(runCall(context, ctl.checkUpdates)),
                  ),
                ),
              if (ctl.canBrowse && ctl.canAdd) const SizedBox(width: 12),
              if (ctl.canAdd)
                Expanded(
                  child: GpButton(
                    label: t.text('mobile.mods.install_mod'),
                    onPressed: () => unawaited(_installSheet(context)),
                  ),
                ),
            ],
          ),
        if (updates.isNotEmpty && ctl.canUpdate)
          GpButton(
            label: t.text(
              'mobile.mods.update_all',
              args: {'n': updates.length},
            ),
            kind: GpButtonKind.secondary,
            onPressed: () => unawaited(_updateAll(context)),
          )
        else if (checked != null)
          Text(
            t.text(
              'mobile.mods.up_to_date',
              args: {'when': formatAgo(t, checked)},
            ),
            style: GpText.caption.copyWith(color: context.colors.muted),
          ),
        if (mods.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 40),
            child: GpEmptyState(
              icon: GpIcons.puzzle,
              title: t.text('mobile.mods.empty.title'),
              body: t.text('mobile.mods.empty.body'),
            ),
          )
        else
          GpGroup(
            children: [
              for (final m in mods)
                GpListRow(
                  leading: GpLeadingTile(
                    initials: initialsFor(
                      m.at('meta.projectName').os ?? m['name'].s,
                    ),
                    tone: GpTone.accent,
                  ),
                  title: m.at('meta.projectName').os ?? m['name'].s,
                  subtitle: _line(t, m),
                  tag: updates.containsKey(m['name'].s)
                      ? GpTag(
                          label: t.text('mobile.mods.update'),
                          tone: GpTone.accent,
                        )
                      : null,
                  onMore: _actionsFor(m).isEmpty
                      ? null
                      : () => unawaited(_modActions(context, m)),
                  moreLabel: t.text(
                    'mobile.mods.actions_for',
                    args: {'name': m['name'].s},
                  ),
                ),
            ],
          ),
        if (readOnly)
          GpNoticeCard(
            icon: GpIcons.eye,
            title: t.text('mobile.mods.read_only.title'),
            body: t.text('mobile.mods.read_only.body'),
          ),
      ],
    );
  }

  String _line(Translator t, J m) {
    final meta = m['meta'];
    final version = meta['versionNumber'].os;
    final provider = meta['provider'].os;
    final source = provider == null
        ? t.text('mobile.mods.source.manual')
        : t.text('mobile.registry.$provider', fallback: provider);
    return [
      ?version,
      source,
      if (m['size'].i != null) formatBytes(m['size'].i),
    ].join(' · ');
  }

  List<_ModAction> _actionsFor(J m) {
    final managed =
        m['meta'].isMap && (m.at('meta.provider').os ?? 'upload') != 'upload';
    return [
      if (ctl.canUpdate && ctl.updates.containsKey(m['name'].s))
        _ModAction.update,
      if (ctl.canUpdate && ctl.canBrowse && managed) _ModAction.version,
      if (ctl.canRemove) _ModAction.remove,
    ];
  }

  Future<void> _modActions(BuildContext context, J m) async {
    final t = I18nScope.of(context);
    final name = m.at('meta.projectName').os ?? m['name'].s;
    final action = await showActionsSheet<_ModAction>(
      context,
      title: name,
      actions: [
        for (final a in _actionsFor(m))
          GpOption(
            value: a,
            title: t.text('mobile.mods.action.${a.name}'),
            icon: switch (a) {
              _ModAction.update => GpIcons.arrowUp,
              _ModAction.version => GpIcons.history,
              _ModAction.remove => GpIcons.trash,
            },
            danger: a == _ModAction.remove,
          ),
      ],
    );
    if (action == null || !context.mounted) return;
    switch (action) {
      case _ModAction.update:
        final u = ctl.updates[m['name'].s];
        if (u == null) return;
        await runCall(
          context,
          () => ctl.applyUpdate(u),
          success: t.text('mobile.mods.updated', args: {'name': name}),
        );
      case _ModAction.version:
        final provider = m.at('meta.provider').s;
        final project = J({'id': m.at('meta.projectId').s, 'title': name});
        final version = await chooseVersion(
          context,
          controller: ctl,
          project: project,
          provider: provider,
          current: m.at('meta.versionId').os,
        );
        if (version == null || !context.mounted) return;
        final file = primaryFile(version);
        if (file == null) return;
        await runCall(
          context,
          () => ctl.install(
            file: file,
            provider: provider,
            projectId: project['id'].s,
            projectName: name,
            version: version,
            replaces: m['name'].s,
          ),
          success: t.text('mobile.mods.installed', args: {'name': name}),
        );
      case _ModAction.remove:
        final ok = await showConfirmSheet(
          context,
          title: t.text('mobile.mods.remove.title', args: {'name': name}),
          body: t.text('mobile.mods.remove.body'),
          confirmLabel: t.text('mobile.common.remove'),
        );
        if (!ok || !context.mounted) return;
        await runCall(
          context,
          () => ctl.remove(m),
          success: t.text('mobile.mods.removed', args: {'name': name}),
        );
    }
  }

  Future<void> _updateAll(BuildContext context) async {
    final t = I18nScope.of(context);
    final all = ctl.updates.values.toList();
    await runCall(context, () async {
      for (final u in all) {
        await ctl.applyUpdate(u);
      }
    }, success: t.text('mobile.mods.updated_n', args: {'n': all.length}));
  }

  Future<void> _installSheet(BuildContext context) async {
    final t = I18nScope.of(context);
    final support = ctl.support!;
    final way = await showActionsSheet<_InstallWay>(
      context,
      title: t.text('mobile.mods.install_mod'),
      actions: [
        if (ctl.canInstall && ctl.canBrowse && support.registry)
          GpOption(
            value: _InstallWay.browse,
            title: t.text('mobile.mods.way.browse'),
            subtitle: t.text('mobile.mods.way.browse_body'),
            icon: GpIcons.search,
          ),
        if (ctl.canInstallUrl)
          GpOption(
            value: _InstallWay.url,
            title: t.text('mobile.mods.way.url'),
            subtitle: t.text('mobile.mods.way.url_body'),
            icon: GpIcons.link,
          ),
        if (ctl.canUpload)
          GpOption(
            value: _InstallWay.upload,
            title: t.text('mobile.mods.way.upload'),
            subtitle: support.extensions.isEmpty
                ? t.text('mobile.mods.way.upload_body')
                : support.extensions.join(', '),
            icon: GpIcons.upload,
          ),
      ],
    );
    if (way == null || !context.mounted) return;
    switch (way) {
      case _InstallWay.browse:
        await pushScreen<void>(
          context,
          RegistryBrowseScreen(
            controller: ctl,
            modpack: false,
            onPick: (context, project, provider, version) async {
              final file = primaryFile(version);
              if (file == null) return;
              final name = project['title'].os ?? project['id'].s;
              await runCall(
                context,
                () => ctl.install(
                  file: file,
                  provider: provider,
                  projectId: project['id'].s,
                  projectName: name,
                  version: version,
                ),
                success: t.text('mobile.mods.installed', args: {'name': name}),
              );
            },
          ),
        );
      case _InstallWay.url:
        await _fromUrl(context, support);
      case _InstallWay.upload:
        final file = await openFile(
          acceptedTypeGroups: [
            if (support.extensions.isNotEmpty)
              XTypeGroup(
                label: t.text('mobile.mods.title'),
                extensions: [
                  for (final e in support.extensions)
                    e.startsWith('.') ? e.substring(1) : e,
                ],
              ),
          ],
        );
        if (file == null || !context.mounted) return;
        showToast(
          context,
          t.text('mobile.mods.uploading', args: {'name': file.name}),
        );
        await runCall(
          context,
          () => ctl.upload(file),
          success: t.text('mobile.mods.installed', args: {'name': file.name}),
        );
    }
  }

  Future<void> _fromUrl(BuildContext context, ModsSupport support) async {
    final t = I18nScope.of(context);
    final url = TextEditingController();
    final name = TextEditingController();
    try {
      await showFormSheet<bool>(
        context,
        title: t.text('mobile.mods.way.url'),
        body: support.allowedHosts.isEmpty
            ? t.text('mobile.mods.url_body')
            : t.text(
                'mobile.mods.url_hosts',
                args: {'hosts': support.allowedHosts.join(', ')},
              ),
        submitLabel: t.text('mobile.mods.install'),
        listen: [url],
        canSubmit: () {
          final u = Uri.tryParse(url.text.trim());
          return u != null && u.scheme == 'https' && u.host.isNotEmpty;
        },
        fields: (context, refresh) => [
          GpTextField(
            label: t.text('mobile.mods.url'),
            controller: url,
            placeholder: 'https://',
            keyboardType: TextInputType.url,
            mono: true,
          ),
          GpTextField(
            label: t.text('mobile.mods.file_name'),
            controller: name,
            placeholder: t.text('mobile.mods.file_name_placeholder'),
            helper: t.text('mobile.mods.file_name_helper'),
          ),
        ],
        onSubmit: () async {
          await ctl.installUrl(url.text.trim(), name.text.trim());
          return true;
        },
      );
    } finally {
      url.dispose();
      name.dispose();
    }
  }
}

class _IdList extends StatelessWidget {
  const _IdList({required this.ctl});

  final ModsController ctl;

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    final ids = ctl.ids ?? const <J>[];
    final canEdit = ctl.canInstall || ctl.canRemove;
    final error = ctl.error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: GpListBody(
            onRefresh: ctl.refresh,
            children: [
              if (error != null) GpErrorBanner(error: error),
              if (ctl.idsDirty)
                GpBanner(
                  kind: GpBannerKind.warning,
                  title: t.text('mobile.mods.pending.title'),
                  body: t.text('mobile.mods.pending.body'),
                ),
              if (ctl.canInstall)
                GpButton(
                  label: t.text('mobile.mods.add_id'),
                  onPressed: () => unawaited(_addId(context)),
                ),
              if (ids.isEmpty)
                GpEmptyState(
                  icon: GpIcons.puzzle,
                  title: t.text('mobile.mods.empty.title'),
                  body: t.text('mobile.mods.empty_ids.body'),
                )
              else
                GpGroup(
                  children: [
                    for (final e in ids)
                      GpListRow(
                        leading: const GpLeadingTile(icon: GpIcons.puzzle),
                        title: e['name'].os ?? e['id'].s,
                        subtitle: e['name'].os == null ? null : e['id'].s,
                        mono: e['name'].os == null,
                        trailing: ctl.canRemove
                            ? GpIconButton(
                                icon: GpIcons.trash,
                                label: t.text('mobile.common.remove'),
                                onPressed: () => ctl.removeId(e),
                              )
                            : null,
                      ),
                  ],
                ),
              if (!canEdit)
                GpNoticeCard(
                  icon: GpIcons.eye,
                  title: t.text('mobile.mods.read_only.title'),
                  body: t.text('mobile.mods.read_only.body'),
                ),
            ],
          ),
        ),
        if (canEdit && ctl.idsDirty)
          GpSaveBar(
            dirty: ctl.idsDirty,
            busy: ctl.saving,
            onDiscard: ctl.discardIds,
            onSave: () => unawaited(_save(context)),
          ),
      ],
    );
  }

  Future<void> _save(BuildContext context) async {
    final t = I18nScope.of(context);
    final ok = await showConfirmSheet(
      context,
      title: t.text('mobile.mods.restart.title'),
      body: t.text('mobile.mods.restart.body'),
      confirmLabel: t.text('mobile.mods.restart.action'),
      confirmKind: GpButtonKind.primary,
    );
    if (!ok || !context.mounted) return;
    await runCall(context, ctl.saveIds, success: t.text('mobile.mods.saved'));
  }

  Future<void> _addId(BuildContext context) async {
    final t = I18nScope.of(context);
    final id = TextEditingController();
    final name = TextEditingController();
    try {
      await showFormSheet<bool>(
        context,
        title: t.text('mobile.mods.add_id'),
        submitLabel: t.text('mobile.common.add'),
        listen: [id],
        canSubmit: () => id.text.trim().isNotEmpty,
        fields: (context, refresh) => [
          GpTextField(
            label: t.text('mobile.mods.id'),
            controller: id,
            placeholder: '',
            mono: true,
          ),
          GpTextField(
            label: t.text('mobile.mods.id_name'),
            controller: name,
            placeholder: t.text('mobile.create.description_placeholder'),
          ),
        ],
        onSubmit: () async {
          ctl.addId(id.text.trim(), name.text.trim());
          return true;
        },
      );
    } finally {
      id.dispose();
      name.dispose();
    }
  }
}
