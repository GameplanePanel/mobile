import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/api/client.dart';
import '../../core/api/errors.dart';
import '../../ui/components/components.dart';
import '../../ui/format.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/navigation.dart';
import '../../ui/page.dart';
import '../create/create_server_flow.dart';
import '../home/home_shell.dart';
import '../session/session.dart';
import 'admin_common.dart';
import 'module_source_actions.dart';

/// "Modules" (role permission `modules:read`): the game templates of every
/// module source (`GET /modules/catalog`) with search and state chips; a
/// module opens its page. With `modules:manage`: install
/// (`POST /modules` with source, module, name and version), update
/// (`PATCH /modules/{name}` with the newest version) and uninstall
/// (`DELETE /modules/{name}`). "Sources" lists where modules come from
/// (`GET /modules/sources`) and deletes one.
class ModulesPage extends StatefulWidget {
  const ModulesPage({super.key});

  @override
  State<ModulesPage> createState() => _ModulesPageState();
}

class _ModulesPageState extends State<ModulesPage> {
  final TextEditingController _search = TextEditingController();
  final FocusNode _focus = FocusNode();
  String _state = 'all';

  @override
  void initState() {
    super.initState();
    _search.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _search.dispose();
    _focus.dispose();
    super.dispose();
  }

  static String _stateOf(J m) {
    if (!m['installed'].b) return 'available';
    final latest = m['latestVersion'].os;
    final installed = m['installedVersion'].os;
    if (m['phase'].os == 'Failed') return 'failed';
    if (latest != null && installed != null && latest != installed) {
      return 'update';
    }
    return 'installed';
  }

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    final manage = SessionScope.of(context).perms.any('modules:manage');
    return LoadedPage(
      title: t.text('mobile.modules.title'),
      fetch: (c) => c.call('GET', '/modules/catalog'),
      action: (context, reload) => GpBarAction(
        icon: GpIcons.database,
        label: t.text('mobile.modules.sources'),
        onPressed: () => unawaited(
          pushScreen<void>(context, ModuleSourcesPage(manage: manage)),
        ),
      ),
      builder: (context, data, reload) {
        final q = _search.text.trim().toLowerCase();
        final all = rowsOf(data)
          ..sort(
            (a, b) => (a['displayName'].os ?? a['name'].s)
                .toLowerCase()
                .compareTo((b['displayName'].os ?? b['name'].s).toLowerCase()),
          );
        final shown = [
          for (final m in all)
            if ((_state == 'all' || _stateOf(m) == _state) &&
                (q.isEmpty ||
                    '${m['name'].s} ${m['displayName'].s} ${m['game'].s}'
                        .toLowerCase()
                        .contains(q)))
              m,
        ];
        return GpListBody(
          onRefresh: reload,
          children: [
            GpSearchField(
              controller: _search,
              focusNode: _focus,
              placeholder: t.text('mobile.modules.search'),
            ),
            GpChipRow(
              children: [
                for (final s in const [
                  'all',
                  'installed',
                  'update',
                  'available',
                ])
                  GpChip(
                    label: t.text('mobile.modules.state.$s'),
                    selected: _state == s,
                    onPressed: () => setState(() => _state = s),
                  ),
              ],
            ),
            if (all.isEmpty)
              GpEmptyState(
                icon: GpIcons.package,
                title: t.text('mobile.modules.empty.title'),
                body: t.text('mobile.modules.empty.body'),
              )
            else if (shown.isEmpty)
              GpEmptyState(
                icon: GpIcons.search,
                title: t.text('mobile.modules.no_match'),
                actionLabel: t.text('mobile.create.no_match.clear'),
                onAction: () {
                  _search.clear();
                  setState(() => _state = 'all');
                },
              )
            else
              GpGroup(
                children: [
                  for (final m in shown)
                    GpListRow(
                      leading: GpLeadingTile(
                        initials: initialsFor(
                          m['displayName'].os ?? m['name'].s,
                        ),
                        tone: m['installed'].b ? GpTone.accent : GpTone.neutral,
                      ),
                      title: m['displayName'].os ?? m['name'].s,
                      subtitle: [
                        if (m['installedVersion'].os != null)
                          m['installedVersion'].s
                        else if (m['latestVersion'].os != null)
                          m['latestVersion'].s,
                        for (final s in m['sources'].list) s['name'].s,
                      ].join(' · '),
                      tag: _stateOf(m) == 'available'
                          ? null
                          : GpTag(
                              label: t.text(
                                'mobile.modules.state.${_stateOf(m)}',
                              ),
                              tone: switch (_stateOf(m)) {
                                'update' => GpTone.warning,
                                'failed' => GpTone.danger,
                                _ => GpTone.success,
                              },
                            ),
                      chevron: true,
                      onPressed: () =>
                          unawaited(_open(context, m, manage, reload)),
                    ),
                ],
              ),
            if (!manage)
              ReadOnlyNotice(
                title: t.text('mobile.settings.read_only.title'),
                body: t.text('mobile.modules.read_only'),
              ),
          ],
        );
      },
    );
  }

  Future<void> _open(
    BuildContext context,
    J m,
    bool manage,
    Future<void> Function() reload,
  ) async {
    await pushScreen<void>(context, ModulePage(module: m, manage: manage));
    await reload();
  }
}

/// One module of the catalog: versions, source, signature, then Install,
/// Update or Uninstall.
class ModulePage extends StatelessWidget {
  const ModulePage({required this.module, required this.manage, super.key});

  final J module;
  final bool manage;

  String get _name => module['moduleName'].os ?? module['name'].s;

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    final m = module;
    final installed = m['installed'].b;
    final latest = m['latestVersion'].os;
    final current = m['installedVersion'].os;
    final verified = m['verifiedDigest'].os;
    final error = m['lastError'].os;
    return GpPage(
      title: m['displayName'].os ?? m['name'].s,
      body: GpListBody(
        top: 16,
        children: [
          if (m['summary'].os != null) Text(m['summary'].s),
          if (error != null && error.isNotEmpty)
            GpBanner(
              kind: GpBannerKind.error,
              title: t.text('mobile.modules.failed'),
              body: error,
            ),
          GpGroup(
            children: [
              if (m['game'].os != null)
                GpInfoRow(
                  label: t.text('mobile.modules.game'),
                  value: m['game'].s,
                ),
              if (current != null)
                GpInfoRow(
                  label: t.text('mobile.modules.installed_version'),
                  value: current,
                ),
              if (latest != null)
                GpInfoRow(
                  label: t.text('mobile.modules.latest_version'),
                  value: latest,
                ),
              GpInfoRow(
                label: t.text('mobile.modules.source'),
                value:
                    m['installedFrom'].os ??
                    [for (final s in m['sources'].list) s['name'].s].join(', '),
              ),
              if (installed)
                GpInfoRow(
                  label: t.text('mobile.modules.signature'),
                  value: verified == null || verified.isEmpty
                      ? t.text('mobile.modules.unsigned')
                      : t.text(
                          'mobile.modules.verified',
                          args: {'policy': m['verifyPolicy'].s},
                        ),
                ),
            ],
          ),
          if (installed && _canCreate(context))
            GpButton(
              label: t.text('mobile.modules.create_server'),
              kind: GpButtonKind.secondary,
              onPressed: () => unawaited(_createServer(context)),
            ),
          if (manage && !installed)
            GpButton(
              label: t.text('mobile.modules.install'),
              onPressed: () => unawaited(_install(context)),
            ),
          if (manage && installed && latest != null && latest != current)
            GpButton(
              label: t.text('mobile.modules.update', args: {'version': latest}),
              onPressed: () => unawaited(_update(context, latest)),
            ),
          if (manage && installed)
            GpButton(
              label: t.text('mobile.modules.uninstall'),
              kind: GpButtonKind.danger,
              onPressed: () => unawaited(_uninstall(context)),
            ),
          if (!manage)
            ReadOnlyNotice(
              title: t.text('mobile.settings.read_only.title'),
              body: t.text('mobile.modules.read_only'),
            ),
        ],
      ),
    );
  }

  static bool _canCreate(BuildContext context) {
    final perms = SessionScope.of(context).perms;
    return perms.any('servers:create') || perms.any('servers:write');
  }

  /// The New server flow with this module's template chosen.
  Future<void> _createServer(BuildContext context) async {
    final shell = ShellScope.maybeOf(context);
    await pushScreen<void>(
      context,
      CreateServerFlow(
        existing: shell?.servers.items ?? const [],
        initialTemplate: module['name'].s,
        onCreated: (item) {
          unawaited(shell?.servers.refresh());
          if (context.mounted) {
            Navigator.of(context).popUntil((r) => r.isFirst);
          }
          shell?.openServer(item);
        },
      ),
    );
  }

  Future<void> _install(BuildContext context) async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    final sources = [for (final s in module['sources'].list) s['name'].s];
    final versions = module['versions'].strings;
    var source = sources.firstOrNull ?? '';
    String? version;
    final name = TextEditingController(text: module['name'].s);
    try {
      final ok = await showFormSheet<bool>(
        context,
        title: t.text('mobile.modules.install_title'),
        submitLabel: t.text('mobile.modules.install'),
        listen: [name],
        canSubmit: () =>
            source.isNotEmpty &&
            RegExp(r'^[a-z0-9]([-a-z0-9]*[a-z0-9])?$').hasMatch(name.text),
        fields: (context, refresh) => [
          GpSelectField(
            label: t.text('mobile.modules.source'),
            value: source,
            onPressed: sources.length < 2
                ? null
                : () async {
                    final picked = await pickOption<String>(
                      context,
                      title: t.text('mobile.modules.source'),
                      options: [
                        for (final s in sources)
                          GpOption(value: s, title: s, selected: s == source),
                      ],
                    );
                    if (picked != null) {
                      source = picked;
                      refresh();
                    }
                  },
          ),
          GpSelectField(
            label: t.text('mobile.modules.version'),
            value: version ?? t.text('mobile.modules.latest'),
            onPressed: versions.isEmpty
                ? null
                : () async {
                    final picked = await pickOption<String>(
                      context,
                      title: t.text('mobile.modules.version'),
                      options: [
                        GpOption(
                          value: '',
                          title: t.text('mobile.modules.latest'),
                          selected: version == null,
                        ),
                        for (final v in versions)
                          GpOption(value: v, title: v, selected: v == version),
                      ],
                    );
                    if (picked != null) {
                      version = picked.isEmpty ? null : picked;
                      refresh();
                    }
                  },
          ),
          GpTextField(
            label: t.text('mobile.modules.name'),
            controller: name,
            placeholder: module['name'].s,
            helper: t.text('mobile.modules.name_helper'),
          ),
        ],
        onSubmit: () async {
          await session.client.call(
            'POST',
            '/modules',
            body: {
              'source': source,
              'module': module['name'].s,
              'name': name.text.trim(),
              'version': ?version,
            },
          );
          return true;
        },
      );
      if (ok == true && context.mounted) {
        showToast(
          context,
          t.text('mobile.modules.installing', args: {'name': name.text}),
        );
        Navigator.of(context).pop<void>();
      }
    } finally {
      name.dispose();
    }
  }

  Future<void> _update(BuildContext context, String version) async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    final done = await runCall(
      context,
      () => session.client.call(
        'PATCH',
        '/modules/${Uri.encodeComponent(_name)}',
        body: {'version': version},
      ),
      success: t.text(
        'mobile.modules.updating',
        args: {'name': module['displayName'].os ?? _name, 'version': version},
      ),
    );
    if (done && context.mounted) Navigator.of(context).pop<void>();
  }

  Future<void> _uninstall(BuildContext context) async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    final label = module['displayName'].os ?? _name;
    final ok = await showConfirmSheet(
      context,
      title: t.text('mobile.modules.uninstall_title', args: {'name': label}),
      body: t.text('mobile.modules.uninstall_body'),
      confirmLabel: t.text('mobile.modules.uninstall'),
    );
    if (!ok || !context.mounted) return;
    final done = await runCall(
      context,
      () => session.client.call(
        'DELETE',
        '/modules/${Uri.encodeComponent(_name)}',
      ),
      success: t.text('mobile.modules.uninstalled', args: {'name': label}),
    );
    if (done && context.mounted) Navigator.of(context).pop<void>();
  }
}

/// Where modules come from (`GET /modules/sources`): kind, address, last
/// sync and state; with `modules:manage` Add source, Upload module file
/// and delete a source.
class ModuleSourcesPage extends StatelessWidget {
  const ModuleSourcesPage({required this.manage, super.key});

  final bool manage;

  static String _address(J spec) =>
      spec.at('oci.repository').os ??
      spec.at('oci.url').os ??
      spec.at('git.url').os ??
      spec.at('http.url').os ??
      '';

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    return LoadedPage(
      title: t.text('mobile.modules.sources'),
      fetch: (c) => c.call('GET', '/modules/sources'),
      fab: (context, data, reload) => manage
          ? GpFab(
              icon: GpIcons.plus,
              label: t.text('mobile.modules.add_source.title'),
              onPressed: () => unawaited(_add(context, reload)),
            )
          : null,
      action: (context, reload) => manage
          ? GpBarAction(
              icon: GpIcons.upload,
              label: t.text('mobile.modules.upload.title'),
              onPressed: () => unawaited(_upload(context, reload)),
            )
          : null,
      builder: (context, data, reload) {
        final sources = rowsOf(data);
        return GpListBody(
          fab: manage,
          onRefresh: reload,
          children: [
            if (sources.isEmpty)
              GpEmptyState(
                icon: GpIcons.database,
                title: t.text('mobile.modules.no_sources'),
              )
            else
              GpGroup(
                children: [
                  for (final s in sources)
                    GpListRow(
                      leading: const GpLeadingTile(icon: GpIcons.database),
                      title: s.at('metadata.name').s,
                      subtitle: [
                        s.at('spec.type').os ?? '',
                        _address(s['spec']),
                        if (s.at('status.lastSync').time != null)
                          t.text(
                            'mobile.modules.synced',
                            args: {
                              'when': formatWhen(
                                t,
                                s.at('status.lastSync').time,
                              ),
                            },
                          ),
                      ].where((v) => v.isNotEmpty).join(' · '),
                      tag: _ready(s)
                          ? null
                          : GpTag(
                              label: t.text('mobile.modules.source_problem'),
                              tone: GpTone.warning,
                            ),
                      onMore: manage
                          ? () => unawaited(_delete(context, s, reload))
                          : null,
                      moreLabel: s.at('metadata.name').s,
                    ),
                ],
              ),
          ],
        );
      },
    );
  }

  Future<void> _add(
    BuildContext context,
    Future<void> Function() reload,
  ) async {
    await pushScreen<void>(context, const AddModuleSourcePage());
    await reload();
  }

  Future<void> _upload(
    BuildContext context,
    Future<void> Function() reload,
  ) async {
    final session = SessionScope.read(context);
    final List<J> sources;
    try {
      sources = rowsOf(await session.client.call('GET', '/modules/sources'));
    } on PanelException catch (e) {
      await session.handle(e);
      if (context.mounted && e is! SignedOut) showErrorToast(context, e);
      return;
    }
    if (!context.mounted) return;
    await uploadModuleBundle(context, sources, reload);
  }

  static bool _ready(J s) {
    final ready = s
        .at('status.conditions')
        .list
        .where((c) => c['type'].s == 'Ready')
        .firstOrNull;
    return ready == null || ready['status'].s == 'True';
  }

  Future<void> _delete(
    BuildContext context,
    J s,
    Future<void> Function() reload,
  ) async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    final name = s.at('metadata.name').s;
    final ok = await showConfirmSheet(
      context,
      title: t.text('mobile.modules.delete_source_title', args: {'name': name}),
      body: t.text('mobile.modules.delete_source_body'),
      confirmLabel: t.text('mobile.common.delete'),
    );
    if (!ok || !context.mounted) return;
    final done = await runCall(
      context,
      () => session.client.call(
        'DELETE',
        '/modules/sources/${Uri.encodeComponent(name)}',
      ),
    );
    if (done) await reload();
  }
}
