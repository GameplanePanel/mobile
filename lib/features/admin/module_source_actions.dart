import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/widgets.dart';

import '../../core/api/client.dart';
import '../../core/api/errors.dart';
import '../../ui/components/components.dart';
import '../../ui/format.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/page.dart';
import '../session/session.dart';

/// The kinds of module source the app can add.
const _kinds = ['oci', 'git', 'http'];

final RegExp _dnsName = RegExp(r'^[a-z0-9]([-a-z0-9]*[a-z0-9])?$');

/// "Add source" (`modules:manage`): a name, the kind (OCI registry, Git
/// repository or HTTP archive), its address and the kind's own fields (the
/// OCI module names; the Git ref and folder), an optional secret with the
/// credentials and how often it is read again (`POST /modules/sources`).
/// Signature policies and local folders stay in the dashboard.
class AddModuleSourcePage extends StatefulWidget {
  const AddModuleSourcePage({super.key});

  @override
  State<AddModuleSourcePage> createState() => _AddModuleSourcePageState();
}

class _AddModuleSourcePageState extends State<AddModuleSourcePage> {
  final _name = TextEditingController();
  final _url = TextEditingController();
  final _modules = TextEditingController();
  final _ref = TextEditingController();
  final _subPath = TextEditingController();
  final _secret = TextEditingController();
  final _refresh = TextEditingController(text: '1h');
  String _kind = 'oci';
  bool _busy = false;
  Object? _error;

  List<TextEditingController> get _all => [
    _name,
    _url,
    _modules,
    _ref,
    _subPath,
    _secret,
    _refresh,
  ];

  @override
  void initState() {
    super.initState();
    for (final c in _all) {
      c.addListener(_changed);
    }
  }

  @override
  void dispose() {
    for (final c in _all) {
      c.dispose();
    }
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  List<String> get _moduleNames => [
    for (final m in _modules.text.split(RegExp(r'[,\s]+')))
      if (m.trim().isNotEmpty) m.trim(),
  ];

  String? get _nameError {
    final n = _name.text.trim();
    if (n.isEmpty || _dnsName.hasMatch(n)) return null;
    return I18nScope.of(context).text('mobile.modules.add_source.name_invalid');
  }

  bool get _valid =>
      _name.text.trim().isNotEmpty &&
      _nameError == null &&
      _url.text.trim().isNotEmpty &&
      (_kind != 'oci' || _moduleNames.isNotEmpty);

  Future<void> _pickKind() async {
    final t = I18nScope.of(context);
    final picked = await pickOption<String>(
      context,
      title: t.text('mobile.modules.add_source.kind'),
      options: [
        for (final k in _kinds)
          GpOption(
            value: k,
            title: t.text('mobile.modules.add_source.kind_$k'),
            selected: k == _kind,
          ),
      ],
    );
    if (picked != null && mounted) setState(() => _kind = picked);
  }

  Future<void> _save() async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    final secret = _secret.text.trim();
    final ref = secret.isEmpty ? null : {'name': secret};
    final url = _url.text.trim();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await session.client.call(
        'POST',
        '/modules/sources',
        body: {
          'name': _name.text.trim(),
          'type': _kind,
          if (_refresh.text.trim().isNotEmpty)
            'refreshInterval': _refresh.text.trim(),
          if (_kind == 'oci')
            'oci': {
              'url': url,
              'modules': [
                for (final m in _moduleNames) {'name': m},
              ],
              'pullSecretRef': ?ref,
            },
          if (_kind == 'git')
            'git': {
              'url': url,
              if (_ref.text.trim().isNotEmpty) 'ref': _ref.text.trim(),
              if (_subPath.text.trim().isNotEmpty)
                'subPath': _subPath.text.trim(),
              'secretRef': ?ref,
            },
          if (_kind == 'http') 'http': {'url': url, 'secretRef': ?ref},
        },
      );
      if (!mounted) return;
      showToast(
        context,
        t.text(
          'mobile.modules.add_source.added',
          args: {'name': _name.text.trim()},
        ),
      );
      Navigator.of(context).pop<void>();
    } on PanelException catch (e) {
      await session.handle(e);
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    final error = _error;
    return GpPage(
      title: t.text('mobile.modules.add_source.title'),
      bottom: GpActionBar(
        children: [
          GpButton(
            label: t.text('mobile.modules.add_source.save'),
            busy: _busy,
            onPressed: _valid && !_busy ? () => unawaited(_save()) : null,
          ),
        ],
      ),
      body: GpListBody(
        top: 16,
        children: [
          if (error != null) GpErrorBanner(error: error),
          GpTextField(
            label: t.text('mobile.modules.add_source.name'),
            controller: _name,
            placeholder: 'community',
            mono: true,
            error: _nameError,
          ),
          GpSelectField(
            label: t.text('mobile.modules.add_source.kind'),
            value: t.text('mobile.modules.add_source.kind_$_kind'),
            onPressed: () => unawaited(_pickKind()),
          ),
          GpTextField(
            label: t.text('mobile.modules.add_source.url'),
            controller: _url,
            placeholder: switch (_kind) {
              'oci' => 'oci://ghcr.io/example/modules',
              'git' => 'https://github.com/example/modules.git',
              _ => 'https://example.net/modules.tar.gz',
            },
            mono: true,
            keyboardType: TextInputType.url,
          ),
          if (_kind == 'oci')
            GpTextField(
              label: t.text('mobile.modules.add_source.modules'),
              controller: _modules,
              placeholder: 'minecraft-java, valheim',
              helper: t.text('mobile.modules.add_source.modules_helper'),
              mono: true,
            ),
          if (_kind == 'git') ...[
            GpTextField(
              label: t.text('mobile.modules.add_source.ref'),
              controller: _ref,
              placeholder: 'main',
              mono: true,
            ),
            GpTextField(
              label: t.text('mobile.modules.add_source.sub_path'),
              controller: _subPath,
              placeholder: 'modules',
              mono: true,
            ),
          ],
          GpTextField(
            label: t.text('mobile.modules.add_source.secret'),
            controller: _secret,
            placeholder: t.text('mobile.modules.add_source.secret_none'),
            helper: t.text('mobile.modules.add_source.secret_helper'),
            mono: true,
          ),
          GpTextField(
            label: t.text('mobile.modules.add_source.refresh'),
            controller: _refresh,
            placeholder: '1h',
            helper: t.text('mobile.modules.add_source.refresh_helper'),
            mono: true,
          ),
        ],
      ),
    );
  }
}

/// "Upload module file" (`modules:manage`): a module bundle (`.tar.gz`)
/// from the phone goes to an upload source (`POST
/// /modules/sources/{name}/upload`, the archive as the body). A dry run
/// (`?dryRun=true`) shows the module's name, version and game first. With
/// no upload source yet the app offers to make one (`uploads`, type
/// `upload`). The module then shows in the catalog, ready to install.
Future<void> uploadModuleBundle(
  BuildContext context,
  List<J> sources,
  Future<void> Function() reload,
) async {
  final t = I18nScope.of(context);
  final session = SessionScope.read(context);
  final client = session.client;
  final uploads = [
    for (final s in sources)
      if (s.at('spec.type').s == 'upload') s.at('metadata.name').s,
  ];
  String? source;
  if (uploads.isEmpty) {
    final ok = await showConfirmSheet(
      context,
      title: t.text('mobile.modules.upload.no_source.title'),
      body: t.text('mobile.modules.upload.no_source.body'),
      confirmLabel: t.text('mobile.modules.upload.no_source.action'),
      confirmKind: GpButtonKind.primary,
    );
    if (!ok || !context.mounted) return;
    final made = await runCall(
      context,
      () => client.call(
        'POST',
        '/modules/sources',
        body: {'name': 'uploads', 'type': 'upload'},
      ),
    );
    if (!made || !context.mounted) return;
    source = 'uploads';
    await reload();
  } else if (uploads.length == 1) {
    source = uploads.first;
  } else {
    source = await pickOption<String>(
      context,
      title: t.text('mobile.modules.upload.choose_source'),
      options: [
        for (final s in uploads)
          GpOption(value: s, title: s, icon: GpIcons.database),
      ],
    );
  }
  if (source == null || !context.mounted) return;
  final file = await openFile(
    acceptedTypeGroups: [
      XTypeGroup(
        label: t.text('mobile.modules.upload.bundles'),
        extensions: const ['gz', 'tgz'],
      ),
    ],
  );
  if (file == null || !context.mounted) return;
  final size = await file.length();
  if (!context.mounted) return;
  final path = '/modules/sources/${Uri.encodeComponent(source)}/upload';
  Future<J> send({required bool dryRun}) => client.sendStream(
    'POST',
    path,
    body: file.openRead(),
    length: size,
    query: {if (dryRun) 'dryRun': 'true'},
    contentType: 'application/gzip',
  );
  J preview;
  try {
    preview = await send(dryRun: true);
  } on PanelException catch (e) {
    await session.handle(e);
    if (context.mounted && e is! SignedOut) showErrorToast(context, e);
    return;
  }
  if (!context.mounted) return;
  final m = preview['module'];
  final ok = await showConfirmSheet(
    context,
    title: t.text(
      'mobile.modules.upload.confirm_title',
      args: {'name': m['displayName'].os ?? m['name'].s},
    ),
    body: t.text(
      'mobile.modules.upload.confirm_body',
      args: {
        'name': m['name'].s,
        'version': m['version'].s,
        'game': m['game'].s,
        'size': formatBytes(size),
        'source': source,
      },
    ),
    confirmLabel: t.text('mobile.modules.upload.action'),
    confirmKind: GpButtonKind.primary,
  );
  if (!ok || !context.mounted) return;
  final done = await runCall(
    context,
    () => send(dryRun: false),
    success: t.text(
      'mobile.modules.upload.done',
      args: {'name': m['displayName'].os ?? m['name'].s},
    ),
  );
  if (done) await reload();
}
