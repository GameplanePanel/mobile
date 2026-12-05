import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../core/api/errors.dart';
import '../../../ui/components/components.dart';
import '../../../ui/downloads.dart';
import '../../../ui/format.dart';
import '../../../ui/i18n_scope.dart';
import '../../../ui/page.dart';
import '../../../ui/theme/theme.dart';
import 'files_controller.dart';

/// Files the editor opens: the panel reads at most 2 MiB inline.
const int maxEditableBytes = 2 << 20;

/// A file opened from Files (`Screen / Files — Editor`): the text in
/// JetBrains Mono, Save in the top bar with `files.write`, a status line
/// ("Saved", "Unsaved changes"), and a question before leaving with
/// unsaved changes. Without `files.write` it is read only with Download; a
/// file that is not text or is too large shows its size and Download.
class FileEditorScreen extends StatefulWidget {
  const FileEditorScreen({
    required this.controller,
    required this.entry,
    super.key,
  });

  final FilesController controller;
  final FileEntry entry;

  @override
  State<FileEditorScreen> createState() => _FileEditorScreenState();
}

class _FileEditorScreenState extends State<FileEditorScreen> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  String? _saved;
  Object? _error;
  bool _binary = false;
  bool _saving = false;

  FilesController get _ctl => widget.controller;
  bool get _tooLarge => widget.entry.size > maxEditableBytes;
  bool get _dirty => _saved != null && _text.text != _saved;
  bool get _canEdit => _ctl.canWrite && _saved != null && !_binary;

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() {}));
    if (!_tooLarge && _ctl.canRead) unawaited(_load());
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final text = await _ctl.read(widget.entry.path);
      if (!mounted) return;
      setState(() {
        _binary = text.contains('\u0000') || text.contains('�');
        _saved = text;
        _text.text = text;
      });
    } on PanelException catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _save() async {
    final text = _text.text;
    setState(() => _saving = true);
    final ok = await runCall(
      context,
      () => _ctl.write(widget.entry.path, text),
      success: context.t('mobile.files.editor.saved_toast', {
        'name': widget.entry.name,
      }),
    );
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (ok) _saved = text;
    });
  }

  Future<void> _leave() async {
    if (_dirty) {
      final ok = await showConfirmSheet(
        context,
        title: context.t('mobile.files.editor.discard.title'),
        body: context.t('mobile.files.editor.discard.body', {
          'name': widget.entry.name,
        }),
        confirmLabel: context.t('mobile.common.discard'),
      );
      if (!ok || !mounted) return;
    }
    Navigator.of(context).pop<void>();
  }

  void _download() => unawaited(
    runDownload(
      context,
      widget.entry.name,
      (out) => _ctl.download(widget.entry, out),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final e = widget.entry;
    final cannotEdit = _tooLarge || _binary || !_ctl.canRead;
    final GpBarAction? action;
    if (_canEdit) {
      action = GpBarAction(
        icon: GpIcons.check,
        label: context.t('mobile.common.save'),
        onPressed: () {
          if (_dirty && !_saving) unawaited(_save());
        },
      );
    } else if (_ctl.canDownload) {
      action = GpBarAction(
        icon: GpIcons.download,
        label: context.t('mobile.files.download'),
        onPressed: _download,
      );
    } else {
      action = null;
    }
    final Widget body;
    final error = _error;
    if (cannotEdit) {
      body = GpListBody(
        top: 40,
        children: [
          GpEmptyState(
            icon: GpIcons.file,
            title: context.t('mobile.files.cannot_edit.title'),
            body: context.t('mobile.files.cannot_edit.body', {
              'size': formatBytes(e.size),
            }),
            actionLabel: _ctl.canDownload
                ? context.t('mobile.files.download')
                : null,
            onAction: _ctl.canDownload ? _download : null,
          ),
        ],
      );
    } else if (_saved == null) {
      body = error != null
          ? GpErrorState(error: error, onRetry: () => unawaited(_load()))
          : GpListBody(children: const [GpListSkeleton(rows: 8)]);
    } else {
      final status = !_ctl.canWrite
          ? context.t('mobile.files.editor.read_only')
          : _saving
          ? context.t('mobile.files.editor.saving')
          : _dirty
          ? context.t('mobile.files.editor.unsaved')
          : context.t('mobile.files.editor.saved');
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text(
              '${formatBytes(e.size)} · $status',
              style: GpText.caption.copyWith(
                color: _dirty ? c.warning : c.muted,
              ),
            ),
          ),
          Expanded(
            child: Container(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(GpSpace.cardRadius),
                border: Border.all(color: c.border),
              ),
              padding: const EdgeInsets.all(12),
              child: SingleChildScrollView(
                child: GpEditable(
                  controller: _text,
                  focusNode: _focus,
                  style: GpText.mono.copyWith(color: c.foreground),
                  placeholder: '',
                  placeholderStyle: GpText.mono.copyWith(color: c.muted),
                  enabled: _ctl.canWrite,
                  maxLines: null,
                  minLines: 20,
                ),
              ),
            ),
          ),
        ],
      );
    }
    return PopScope<void>(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_leave());
      },
      child: GpPage(
        title: e.name,
        action: action,
        onBack: () => unawaited(_leave()),
        body: body,
      ),
    );
  }
}
