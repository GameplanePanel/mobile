import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/widgets.dart';

import '../../core/api/client.dart';
import '../../core/api/errors.dart';
import '../../ui/components/components.dart';
import '../../ui/format.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/messages.dart';
import '../../ui/page.dart';
import '../../ui/theme/theme.dart';
import '../session/session.dart';
import 'backup_details.dart';

enum _Step { choose, uploading, checking, review, refused }

/// "Upload a backup" in four steps (spec 041): choose a `.tar.gz` or
/// `.zip` file, send it (`POST /restores:upload?server&format&fileName`
/// with the raw file, with progress; Cancel aborts and the panel deletes
/// what it got), see what the panel found (`GET /restores/{name}`,
/// `status.upload`), and confirm that it replaces the server's data
/// (`POST /restores/{name}:confirm` with `uid`, `generation` and, for an
/// archive in one top folder, `dropTopFolder`). An archive that fails its
/// checks ends in "refused"; leaving before confirming deletes the
/// restore (`DELETE /restores/{name}`).
class RestoreUploadScreen extends StatefulWidget {
  const RestoreUploadScreen({
    required this.target,
    this.template,
    this.onStarted,
    super.key,
  });

  final ServerTarget target;

  /// The server's template, sent for a plain archive.
  final String? template;
  final VoidCallback? onStarted;

  @override
  State<RestoreUploadScreen> createState() => _RestoreUploadScreenState();
}

class _RestoreUploadScreenState extends State<RestoreUploadScreen> {
  _Step _step = _Step.choose;
  XFile? _file;
  int _size = 0;
  int _sent = 0;
  Completer<void>? _cancel;
  String? _restore;
  J _restoreObject = J.none;
  // The failed status read was already reported.
  bool _readFailed = false;
  String? _refusal;
  bool _dropTopFolder = true;
  bool _confirming = false;
  Timer? _poll;

  @override
  void dispose() {
    _poll?.cancel();
    final c = _cancel;
    if (c != null && !c.isCompleted) c.complete();
    super.dispose();
  }

  PanelSession get _session => SessionScope.read(context);
  ServerTarget get _t => widget.target;
  Map<String, String> get _query => _t.query;

  static String? _format(String name) {
    final n = name.toLowerCase();
    if (n.endsWith('.tar.gz') || n.endsWith('.tgz')) return 'tar.gz';
    if (n.endsWith('.zip')) return 'zip';
    return null;
  }

  Future<void> _choose() async {
    final t = I18nScope.of(context);
    final file = await openFile(
      acceptedTypeGroups: [
        XTypeGroup(
          label: t.text('mobile.upload.archives'),
          extensions: const ['gz', 'tgz', 'zip'],
        ),
      ],
    );
    if (file == null || !mounted) return;
    if (_format(file.name) == null) {
      showToast(context, t.text('mobile.upload.wrong_type'), error: true);
      return;
    }
    final size = await file.length();
    if (!mounted) return;
    setState(() {
      _file = file;
      _size = size;
    });
  }

  Future<void> _upload() async {
    final file = _file;
    if (file == null) return;
    final format = _format(file.name)!;
    final client = _session.client;
    final cancel = Completer<void>();
    setState(() {
      _step = _Step.uploading;
      _sent = 0;
      _cancel = cancel;
    });
    try {
      final answer = await client.sendStream(
        'POST',
        '/restores:upload',
        body: file.openRead(),
        length: _size,
        query: {
          ..._query,
          'server': _t.name,
          'format': format,
          'fileName': file.name,
          if (widget.template != null && widget.template!.isNotEmpty)
            'template': widget.template!,
        },
        headers: recoveryHeaders(serverUid: _t.uid),
        cancel: cancel.future,
        onProgress: (sent) {
          if (mounted) setState(() => _sent = sent);
        },
      );
      if (!mounted) return;
      _restore = answer['restore'].s;
      setState(() => _step = _Step.checking);
      _readFailed = false;
      await _read();
    } on PanelException catch (e) {
      await _session.handle(e);
      if (!mounted || cancel.isCompleted) return;
      final t = I18nScope.of(context);
      setState(() {
        _step = _Step.refused;
        _refusal = panelErrorText(t, e).body ?? panelErrorText(t, e).title;
      });
    } on Object {
      // The upload was cancelled, or the file could not be read.
      if (!mounted || cancel.isCompleted) return;
      setState(() {
        _step = _Step.refused;
        _refusal = null;
      });
    }
  }

  Future<void> _read() async {
    final name = _restore;
    if (name == null) return;
    try {
      final r = await _session.client.call(
        'GET',
        '/restores/${Uri.encodeComponent(name)}',
        query: _query,
      );
      if (!mounted) return;
      final phase = r.at('status.phase').s;
      _readFailed = false;
      setState(() {
        _restoreObject = r;
        if (phase == 'Failed') {
          _step = _Step.refused;
          _refusal = r.at('status.message').os;
        }
      });
      // Waiting for the user, or finished (Succeeded, Failed): no more
      // polling.
      if (!const {
        'AwaitingConfirmation',
        'Succeeded',
        'Failed',
      }.contains(phase)) {
        _poll?.cancel();
        _poll = Timer(const Duration(seconds: 2), () => unawaited(_read()));
      }
    } on PanelException catch (e) {
      await _session.handle(e);
      // Nothing to say once the flow has been left.
      if (!mounted || e is SignedOut || _restore != name) return;
      if (e is ApiError && e.isNotFoundOrHidden) {
        final t = I18nScope.of(context);
        setState(() {
          _step = _Step.refused;
          _refusal = panelErrorText(t, e).body ?? panelErrorText(t, e).title;
        });
        return;
      }
      if (!_readFailed) showErrorToast(context, e);
      _readFailed = true;
      // A failed read says nothing about the restore: ask again.
      _poll?.cancel();
      _poll = Timer(const Duration(seconds: 2), () => unawaited(_read()));
    }
  }

  bool get _awaiting =>
      _restoreObject.at('status.phase').s == 'AwaitingConfirmation';

  Future<void> _confirm() async {
    final t = I18nScope.of(context);
    final name = _restore;
    if (name == null) return;
    setState(() => _confirming = true);
    final top = _restoreObject.at('status.upload.topFolder').os;
    final done = await runCall(
      context,
      () => _session.client.call(
        'POST',
        '/restores/${Uri.encodeComponent(name)}:confirm',
        query: _query,
        body: {
          'uid': _restoreObject.at('metadata.uid').s,
          'generation': _restoreObject.at('metadata.generation').i ?? 0,
          if (top != null && top.isNotEmpty) 'dropTopFolder': _dropTopFolder,
        },
      ),
    );
    if (!mounted) return;
    setState(() => _confirming = false);
    if (!done) return;
    _restore = null;
    showToast(
      context,
      t.text('mobile.backup.restore_started', args: {'name': _t.name}),
    );
    widget.onStarted?.call();
    Navigator.of(context).pop<void>();
  }

  /// Leaves the flow: cancels an upload, deletes a restore not confirmed.
  Future<void> _leave() async {
    final c = _cancel;
    if (c != null && !c.isCompleted) c.complete();
    final name = _restore;
    _poll?.cancel();
    if (name != null) {
      _restore = null;
      try {
        await _session.client.call(
          'DELETE',
          '/restores/${Uri.encodeComponent(name)}',
          query: _query,
        );
      } on PanelException catch (e) {
        await _session.handle(e);
      }
    }
    if (mounted) Navigator.of(context).pop<void>();
  }

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    final c = context.colors;
    final file = _file;
    final stepNumber = switch (_step) {
      _Step.choose => 1,
      _Step.uploading => 2,
      _Step.checking || _Step.refused => 3,
      _Step.review => 4,
    };
    final upload = _restoreObject.at('status.upload');
    final warnings = upload['warnings'].strings;
    final top = upload['topFolder'].os;
    final List<Widget> children;
    Widget? bottom;
    switch (_step) {
      case _Step.choose:
        children = [
          Text(
            t.text('mobile.upload.choose_body'),
            style: GpText.body.copyWith(color: c.muted),
          ),
          if (file == null)
            GpButton(
              label: t.text('mobile.upload.choose'),
              kind: GpButtonKind.secondary,
              onPressed: () => unawaited(_choose()),
            )
          else
            GpGroup(
              children: [
                GpListRow(
                  leading: const GpLeadingTile(icon: GpIcons.archive),
                  title: file.name,
                  subtitle: formatBytes(_size),
                  trailing: GpTextButton(
                    label: t.text('mobile.upload.change'),
                    onPressed: () => unawaited(_choose()),
                  ),
                ),
              ],
            ),
        ];
        bottom = GpActionBar(
          separator: true,
          children: [
            GpButton(
              label: t.text('mobile.upload.send'),
              onPressed: file == null ? null : () => unawaited(_upload()),
            ),
          ],
        );
      case _Step.uploading:
        children = [
          GpUploadRow(
            name: file?.name ?? '',
            status: t.text(
              'mobile.files.upload_progress',
              args: {
                'sent': formatBytes(_sent),
                'total': formatBytes(_size),
                'percent': _size == 0 ? 0 : (_sent * 100 ~/ _size),
              },
            ),
            fraction: _size == 0 ? null : _sent / _size,
          ),
          Text(
            t.text('mobile.upload.uploading_body'),
            style: GpText.caption.copyWith(color: c.muted),
          ),
        ];
        bottom = GpActionBar(
          separator: true,
          children: [
            GpButton(
              label: t.text('mobile.common.cancel'),
              kind: GpButtonKind.secondary,
              onPressed: () => unawaited(_leave()),
            ),
          ],
        );
      case _Step.checking:
        children = [
          if (!_awaiting) ...[
            GpProgressBar(color: c.accent),
            Text(
              t.text('mobile.upload.checking'),
              style: GpText.body.copyWith(color: c.muted),
            ),
          ] else ...[
            GpBanner(
              kind: GpBannerKind.info,
              title: t.text('mobile.upload.checked'),
            ),
            GpGroup(
              children: [
                GpInfoRow(
                  label: t.text('mobile.upload.kind'),
                  value: upload['kind'].s == 'gameplane'
                      ? t.text('mobile.upload.kind_gameplane')
                      : t.text('mobile.upload.kind_plain'),
                ),
                if (upload['unpackedBytes'].i != null)
                  GpInfoRow(
                    label: t.text('mobile.upload.unpacked'),
                    value: formatBytes(upload['unpackedBytes'].i),
                  ),
                if (upload.at('manifest.template').os != null)
                  GpInfoRow(
                    label: t.text('mobile.upload.template'),
                    value: upload.at('manifest.template').s,
                  ),
                if (upload.at('manifest.gameVersion').os != null)
                  GpInfoRow(
                    label: t.text('mobile.upload.game_version'),
                    value: upload.at('manifest.gameVersion').s,
                  ),
              ],
            ),
            for (final w in warnings)
              GpBanner(kind: GpBannerKind.warning, title: w),
            if (top != null && top.isNotEmpty)
              GpGroup(
                children: [
                  GpSwitchRow(
                    title: t.text(
                      'mobile.upload.top_folder',
                      args: {'folder': top},
                    ),
                    subtitle: t.text('mobile.upload.top_folder_body'),
                    value: _dropTopFolder,
                    onChanged: (v) => setState(() => _dropTopFolder = v),
                  ),
                ],
              ),
          ],
        ];
        bottom = GpActionBar(
          separator: true,
          children: [
            GpButton(
              label: t.text('mobile.create.continue'),
              onPressed: _awaiting
                  ? () => setState(() => _step = _Step.review)
                  : null,
            ),
          ],
        );
      case _Step.review:
        children = [
          GpBanner(
            kind: GpBannerKind.warning,
            title: t.text('mobile.upload.replaces', args: {'name': _t.name}),
            body: t.text('mobile.upload.replaces_body'),
          ),
          GpGroup(
            children: [
              GpInfoRow(
                label: t.text('mobile.upload.file'),
                value: file?.name ?? '',
              ),
              GpInfoRow(
                label: t.text('mobile.upload.size'),
                value: formatBytes(_size),
              ),
            ],
          ),
        ];
        bottom = GpActionBar(
          separator: true,
          children: [
            GpButton(
              label: t.text('mobile.upload.confirm'),
              kind: GpButtonKind.danger,
              busy: _confirming,
              onPressed: _confirming ? null : () => unawaited(_confirm()),
            ),
          ],
        );
      case _Step.refused:
        children = [
          GpEmptyState(
            icon: GpIcons.xCircle,
            title: t.text('mobile.upload.refused.title'),
            body: _refusal ?? t.text('mobile.upload.refused.body'),
            actionLabel: t.text('mobile.upload.try_other'),
            onAction: () => setState(() {
              _step = _Step.choose;
              _file = null;
              _restore = null;
              _restoreObject = J.none;
            }),
          ),
        ];
        bottom = null;
    }
    return PopScope<void>(
      canPop: _step == _Step.choose || _step == _Step.refused,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_leave());
      },
      child: GpPage(
        title: t.text('mobile.upload.title'),
        close: true,
        onBack: () => unawaited(_leave()),
        bottom: bottom,
        body: GpListBody(
          top: 16,
          children: [
            GpWizardSteps(
              count: 4,
              current: stepNumber - 1,
              label: t.text(
                'mobile.upload.step',
                args: {'n': stepNumber, 'count': 4},
              ),
            ),
            ...children,
          ],
        ),
      ),
    );
  }
}
