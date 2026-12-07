import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/widgets.dart';

import '../../../core/api/errors.dart';
import '../../../core/i18n/translator.dart';
import '../../../ui/components/components.dart';
import '../../../ui/downloads.dart';
import '../../../ui/format.dart';
import '../../../ui/i18n_scope.dart';
import '../../../ui/messages.dart';
import '../../../ui/navigation.dart';
import '../../../ui/page.dart';
import '../../../ui/theme/theme.dart';
import 'file_editor.dart';
import 'files_controller.dart';

enum _ItemAction { open, download, rename, select, delete }

enum _AddAction { file, folder, upload }

/// The Files tab (`Screen / Files` in `mobile.fig`): the server's data
/// folder with a path bar, folders first, a ⋮ per entry and an Add button;
/// a selection for Download ZIP and Delete; the upload tray. Each button
/// follows its `files.*` action of spec 039; without any change right the
/// rows only open and a notice says so.
class FilesTab extends StatelessWidget {
  const FilesTab({required this.controller, super.key});

  final FilesController controller;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) => _FilesBody(ctl: controller),
  );
}

class _FilesBody extends StatelessWidget {
  const _FilesBody({required this.ctl});

  final FilesController ctl;

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    final entries = ctl.entries;
    final error = ctl.error;
    final List<Widget> rows;
    if (entries == null) {
      if (error != null && !ctl.loading) {
        if (ctl.serverDown(error)) {
          return GpListBody(
            top: 88,
            children: [
              GpEmptyState(
                icon: GpIcons.alert,
                title: t.text('mobile.files.did_not_open'),
                body: t.text('mobile.files.server_down.body'),
                actionLabel: t.text('mobile.common.try_again'),
                onAction: () => unawaited(ctl.refresh()),
              ),
            ],
          );
        }
        return GpErrorState(
          error: error,
          title: t.text('mobile.files.did_not_open'),
          onRetry: () => unawaited(ctl.refresh()),
        );
      }
      rows = [const GpListSkeleton(rows: 6)];
    } else {
      rows = [
        if (error != null) GpErrorBanner(error: error),
        if (entries.isEmpty && ctl.path == '/')
          Padding(
            padding: const EdgeInsets.only(top: 40),
            child: GpEmptyState(
              icon: GpIcons.folder,
              title: t.text('mobile.files.empty.title'),
              body: t.text('mobile.files.empty.body'),
            ),
          )
        else
          GpGroup(
            children: [
              if (ctl.path != '/')
                GpListRow(
                  leading: const GpLeadingTile(icon: GpIcons.folder),
                  title: '..',
                  subtitle: t.text('mobile.files.up'),
                  onPressed: () => unawaited(ctl.up()),
                ),
              for (final e in entries) _row(context, e),
            ],
          ),
        if (entries.isEmpty && ctl.path != '/')
          GpEmptyState(
            icon: GpIcons.folder,
            title: t.text('mobile.files.empty_folder.title'),
            body: ctl.canChange
                ? t.text('mobile.files.empty_folder.body')
                : null,
          ),
        if (!ctl.canChange)
          GpNoticeCard(
            icon: GpIcons.eye,
            title: t.text('mobile.files.read_only.title'),
            body: t.text('mobile.files.read_only.body'),
          ),
      ];
    }
    final count = entries?.length;
    final list = GpListBody(
      onRefresh: ctl.refresh,
      fab: ctl.canChange,
      children: [
        GpPathBar(
          path: ctl.path == '/' ? '/data' : '/data${ctl.path}',
          onUp: ctl.path == '/' ? null : () => unawaited(ctl.up()),
          upLabel: t.text('mobile.files.up'),
        ),
        if (count != null)
          Text(
            t.text('mobile.files.items', args: {'n': count}),
            style: GpText.caption.copyWith(color: context.colors.muted),
          ),
        ...rows,
      ],
    );
    return Stack(
      children: [
        Positioned.fill(child: list),
        if (ctl.selecting)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: _selectionBar(context),
          )
        else if (ctl.uploads.isNotEmpty)
          Positioned(
            left: 16,
            right: 16,
            bottom: 16 + MediaQuery.paddingOf(context).bottom,
            child: _UploadTray(ctl: ctl),
          )
        else if (ctl.canChange)
          PositionedDirectional(
            end: 24,
            bottom: 24 + MediaQuery.paddingOf(context).bottom,
            child: GpFab(
              label: t.text('mobile.common.add'),
              onPressed: () => unawaited(_add(context)),
            ),
          ),
      ],
    );
  }

  Widget _row(BuildContext context, FileEntry e) {
    final t = I18nScope.of(context);
    final changed = e.modified == null
        ? null
        : t.text(
            'mobile.files.changed',
            args: {'when': whenText(t, e.modified!).toLowerCase()},
          );
    final kind = e.dir ? t.text('mobile.files.folder') : formatBytes(e.size);
    final selected = ctl.selected.contains(e.path);
    return GpListRow(
      leading: ctl.selecting
          ? GpCheckbox(
              value: selected,
              label: e.name,
              onChanged: (_) => ctl.toggle(e),
            )
          : GpLeadingTile(icon: e.dir ? GpIcons.folder : GpIcons.file),
      title: e.name,
      subtitle: [kind, ?changed].join(' · '),
      selected: selected,
      onPressed: () {
        if (ctl.selecting) {
          ctl.toggle(e);
        } else if (e.dir) {
          unawaited(ctl.open(e.path));
        } else {
          _openFile(context, e);
        }
      },
      onMore: ctl.selecting || !(ctl.canChange || ctl.canDownload)
          ? null
          : () => unawaited(_itemActions(context, e)),
      moreLabel: t.text('mobile.files.actions_for', args: {'name': e.name}),
    );
  }

  void _openFile(BuildContext context, FileEntry e) {
    if (!ctl.canRead && !ctl.canDownload) return;
    unawaited(
      pushScreen<void>(context, FileEditorScreen(controller: ctl, entry: e)),
    );
  }

  Future<void> _itemActions(BuildContext context, FileEntry e) async {
    final t = I18nScope.of(context);
    final action = await showActionsSheet<_ItemAction>(
      context,
      title: e.name,
      actions: [
        if (e.dir || ctl.canRead)
          GpOption(
            value: _ItemAction.open,
            title: t.text('mobile.files.open'),
            icon: e.dir ? GpIcons.folder : GpIcons.fileText,
          ),
        if (!e.dir && ctl.canDownload)
          GpOption(
            value: _ItemAction.download,
            title: t.text('mobile.files.download'),
            icon: GpIcons.download,
          ),
        if (ctl.canRename)
          GpOption(
            value: _ItemAction.rename,
            title: t.text('mobile.files.rename'),
            icon: GpIcons.pencil,
          ),
        if (ctl.canDelete || ctl.canZip)
          GpOption(
            value: _ItemAction.select,
            title: t.text('mobile.files.select'),
            icon: GpIcons.check,
          ),
        if (ctl.canDelete)
          GpOption(
            value: _ItemAction.delete,
            title: t.text('mobile.files.delete'),
            icon: GpIcons.trash,
            danger: true,
          ),
      ],
    );
    if (action == null || !context.mounted) return;
    switch (action) {
      case _ItemAction.open:
        if (e.dir) {
          await ctl.open(e.path);
        } else {
          _openFile(context, e);
        }
      case _ItemAction.download:
        await runDownload(context, e.name, (out) => ctl.download(e, out));
      case _ItemAction.rename:
        await _nameSheet(
          context,
          title: t.text('mobile.files.rename_title', args: {'name': e.name}),
          label: t.text('mobile.files.new_name'),
          initial: e.name,
          submit: t.text('mobile.files.rename'),
          onSubmit: (name) => ctl.rename(e, name),
          done: t.text('mobile.files.renamed', args: {'name': e.name}),
        );
      case _ItemAction.select:
        ctl.startSelection(e);
      case _ItemAction.delete:
        await _delete(context, [e]);
    }
  }

  Future<void> _delete(BuildContext context, List<FileEntry> items) async {
    final t = I18nScope.of(context);
    final one = items.length == 1 ? items.first : null;
    final ok = await showConfirmSheet(
      context,
      title: one == null
          ? t.text('mobile.files.delete_many.title', args: {'n': items.length})
          : t.text('mobile.files.delete_one.title', args: {'name': one.name}),
      body: items.any((e) => e.dir)
          ? t.text('mobile.files.delete_folder.body')
          : t.text('mobile.files.delete_file.body'),
      confirmLabel: t.text('mobile.files.delete'),
    );
    if (!ok || !context.mounted) return;
    await runCall(
      context,
      () => ctl.delete(items),
      success: one == null
          ? t.text('mobile.files.deleted_many', args: {'n': items.length})
          : t.text('mobile.files.deleted', args: {'name': one.name}),
    );
  }

  Future<void> _add(BuildContext context) async {
    final t = I18nScope.of(context);
    final action = await showActionsSheet<_AddAction>(
      context,
      title: t.text('mobile.files.add_title', args: {'path': ctl.path}),
      actions: [
        if (ctl.canCreate)
          GpOption(
            value: _AddAction.file,
            title: t.text('mobile.files.new_file'),
            icon: GpIcons.filePlus,
          ),
        if (ctl.canMkdir)
          GpOption(
            value: _AddAction.folder,
            title: t.text('mobile.files.new_folder'),
            icon: GpIcons.folderPlus,
          ),
        if (ctl.canUpload)
          GpOption(
            value: _AddAction.upload,
            title: t.text('mobile.files.upload'),
            icon: GpIcons.upload,
          ),
      ],
    );
    if (action == null || !context.mounted) return;
    switch (action) {
      case _AddAction.file:
        await _nameSheet(
          context,
          title: t.text('mobile.files.new_file'),
          label: t.text('mobile.files.file_name'),
          initial: '',
          submit: t.text('mobile.files.create'),
          onSubmit: ctl.createFile,
          done: null,
        );
      case _AddAction.folder:
        await _nameSheet(
          context,
          title: t.text('mobile.files.new_folder'),
          label: t.text('mobile.files.folder_name'),
          initial: '',
          submit: t.text('mobile.files.create'),
          onSubmit: ctl.mkdir,
          done: null,
        );
      case _AddAction.upload:
        final files = await openFiles();
        if (files.isNotEmpty) await ctl.upload(files);
    }
  }

  Future<void> _nameSheet(
    BuildContext context, {
    required String title,
    required String label,
    required String initial,
    required String submit,
    required Future<void> Function(String name) onSubmit,
    required String? done,
  }) async {
    final t = I18nScope.of(context);
    final name = TextEditingController(text: initial);
    try {
      final ok = await showFormSheet<bool>(
        context,
        title: title,
        submitLabel: submit,
        listen: [name],
        canSubmit: () =>
            validFileName(name.text.trim()) && name.text.trim() != initial,
        fields: (context, refresh) => [
          GpTextField(
            label: label,
            controller: name,
            placeholder: '',
            mono: true,
            error: name.text.isEmpty || validFileName(name.text.trim())
                ? null
                : t.text('mobile.files.name_not_allowed'),
            onChanged: (_) => refresh(),
          ),
        ],
        onSubmit: () async {
          await onSubmit(name.text.trim());
          return true;
        },
      );
      if (ok == true && done != null && context.mounted) {
        showToast(context, done);
      }
    } finally {
      name.dispose();
    }
  }

  Widget _selectionBar(BuildContext context) {
    final t = I18nScope.of(context);
    final items = [
      for (final e in ctl.entries ?? const <FileEntry>[])
        if (ctl.selected.contains(e.path)) e,
    ];
    return GpActionBar(
      separator: true,
      children: [
        GpButton(
          label: t.text('mobile.common.cancel'),
          kind: GpButtonKind.secondary,
          onPressed: ctl.endSelection,
        ),
        if (ctl.canZip)
          GpButton(
            label: t.text(
              'mobile.files.download_zip',
              args: {'n': items.length},
            ),
            kind: GpButtonKind.secondary,
            onPressed: items.isEmpty
                ? null
                : () => unawaited(
                    runDownload(
                      context,
                      '${ctl.target.name}-files.zip',
                      (out) =>
                          ctl.downloadZip([for (final e in items) e.path], out),
                    ),
                  ),
          ),
        if (ctl.canDelete)
          GpButton(
            label: t.text('mobile.files.delete_n', args: {'n': items.length}),
            kind: GpButtonKind.danger,
            onPressed: items.isEmpty
                ? null
                : () => unawaited(_delete(context, items)),
          ),
      ],
    );
  }
}

class _UploadTray extends StatelessWidget {
  const _UploadTray({required this.ctl});

  final FilesController ctl;

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    final uploads = ctl.uploads;
    final c = context.colors;
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.45,
      ),
      decoration: BoxDecoration(
        color: c.overlay,
        borderRadius: BorderRadius.circular(GpSpace.cardRadius),
        border: Border.all(color: c.border),
      ),
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  t.text('mobile.files.uploads', args: {'n': uploads.length}),
                  style: GpText.rowTitle.copyWith(color: c.foreground),
                ),
              ),
              GpTextButton(
                label:
                    uploads.any(
                      (u) =>
                          u.status == UploadStatus.waiting ||
                          u.status == UploadStatus.sending,
                    )
                    ? t.text('mobile.files.cancel_all')
                    : t.text('mobile.common.close'),
                onPressed: ctl.cancelAll,
              ),
            ],
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              children: [for (final u in uploads) _row(t, u)],
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(Translator t, UploadItem u) {
    final (status, fraction) = switch (u.status) {
      UploadStatus.waiting => (t.text('mobile.files.upload_waiting'), null),
      UploadStatus.sending => (
        t.text(
          'mobile.files.upload_progress',
          args: {
            'sent': formatBytes(u.sent),
            'total': formatBytes(u.size),
            'percent': u.size == 0 ? 100 : (u.sent * 100 ~/ u.size),
          },
        ),
        u.size == 0 ? 1.0 : u.sent / u.size,
      ),
      UploadStatus.done => (t.text('mobile.files.upload_done'), null),
      UploadStatus.cancelled => (t.text('mobile.files.upload_cancelled'), null),
      UploadStatus.failed => (_reason(t, u.error), null),
    };
    final failed = u.status == UploadStatus.failed;
    final active =
        u.status == UploadStatus.sending || u.status == UploadStatus.waiting;
    return GpUploadRow(
      name: u.name,
      status: status,
      fraction: fraction,
      error: failed,
      actionIcon: failed
          ? GpIcons.refresh
          : active
          ? GpIcons.close
          : null,
      actionLabel: failed
          ? t.text('mobile.common.retry')
          : t.text('mobile.common.cancel'),
      onAction: failed
          ? () => ctl.retry(u)
          : active
          ? () => ctl.cancelUpload(u)
          : null,
    );
  }

  static String _reason(Translator t, Object? error) {
    if (error is PanelException) {
      final text = panelErrorText(t, error);
      return text.body ?? text.title;
    }
    return t.text('mobile.files.upload_failed');
  }
}
