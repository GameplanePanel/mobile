import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../core/api/client.dart';
import '../../core/api/errors.dart';
import '../../ui/components/components.dart';
import '../../ui/format.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/page.dart';
import '../../ui/theme/theme.dart';
import '../servers/server_item.dart';
import '../session/session.dart';

/// A cluster and namespace where the user may create servers, with the
/// templates offered there (`GET /fleet/placements`).
class Placement {
  const Placement(this.cluster, this.namespace, this.templates);

  final String cluster;
  final String namespace;
  final List<J> templates;

  String get label => '$cluster / $namespace';
}

/// The steps of "New server".
enum CreateStep { template, version, configure, network, review }

/// "New server" (`Screen / Create server` in `mobile.fig`): five steps,
/// Template, Version, Configure, Network and Review, then
/// `POST /servers?cluster=&namespace=` with the GameServer and, for a
/// tunnel, `PUT /servers/{name}:tunnel-credentials`. The places offered are
/// those of `GET /fleet/placements` (where the user may create servers and
/// the templates they may use there). [onCreated] opens the new server.
class CreateServerFlow extends StatefulWidget {
  const CreateServerFlow({
    required this.existing,
    required this.onCreated,
    this.initialTemplate,
    super.key,
  });

  /// The template to start with ("Create a server with it" on a module):
  /// chosen as soon as the places that offer it are read.
  final String? initialTemplate;

  /// Servers already known, to say a name is taken before asking the
  /// panel.
  final List<ServerItem> existing;
  final ValueChanged<ServerItem> onCreated;

  @override
  State<CreateServerFlow> createState() => _CreateServerFlowState();
}

final RegExp _nameRule = RegExp(r'^[a-z0-9]([-a-z0-9]*[a-z0-9])?$');

class _CreateServerFlowState extends State<CreateServerFlow> {
  late final Loadable<List<Placement>> _placements;
  CreateStep _step = CreateStep.template;

  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  String? _category;
  String? _template;
  String? _version;

  final _name = TextEditingController();
  final _description = TextEditingController();
  Placement? _place;
  final _cpu = TextEditingController();
  final _memory = TextEditingController();
  final _storage = TextEditingController(text: '10');
  bool _reserve = false;
  final _cpuRequest = TextEditingController();
  final _memoryRequest = TextEditingController();
  final Map<String, String> _config = {};
  final Map<String, TextEditingController> _configText = {};
  String? _nameError;

  String _expose = 'LoadBalancer';
  final _hostname = TextEditingController();
  final _ranges = TextEditingController();
  bool _tunnel = false;
  String _provider = 'frp';
  final _frpAddress = TextEditingController();
  final _frpPort = TextEditingController(text: '7000');
  final _remotePort = TextEditingController();
  final _secret = TextEditingController();
  final _tunnelName = TextEditingController();

  bool _creating = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    final session = SessionScope.read(context);
    _placements = Loadable(() async {
      final answer = await session.client.call('GET', '/fleet/placements');
      return [
        for (final p in answer.items)
          Placement(p['cluster'].s, p['namespace'].s, p['templates'].list),
      ];
    }, session: session)..addListener(_changed);
    unawaited(_placements.load());
    for (final c in [_search, _name, _cpu, _memory, _storage]) {
      c.addListener(_changed);
    }
  }

  void _changed() {
    if (!mounted) return;
    final first = widget.initialTemplate;
    if (first != null &&
        _template == null &&
        _placements.data != null &&
        _placements.data!.any(
          (p) => p.templates.any((t) => t['metadata']['name'].s == first),
        )) {
      _pickTemplate(first);
      return;
    }
    setState(() {});
  }

  @override
  void dispose() {
    _placements.dispose();
    for (final c in [
      _search,
      _name,
      _description,
      _cpu,
      _memory,
      _storage,
      _cpuRequest,
      _memoryRequest,
      _hostname,
      _ranges,
      _frpAddress,
      _frpPort,
      _remotePort,
      _secret,
      _tunnelName,
      ..._configText.values,
    ]) {
      c.dispose();
    }
    _searchFocus.dispose();
    super.dispose();
  }

  // ---- data ----

  /// Every template offered somewhere, once, by name.
  List<J> get _templates {
    final seen = <String, J>{};
    for (final p in _placements.data ?? const <Placement>[]) {
      for (final t in p.templates) {
        seen.putIfAbsent(t.at('metadata.name').s, () => t);
      }
    }
    final list = seen.values.toList()
      ..sort(
        (a, b) => _title(a).toLowerCase().compareTo(_title(b).toLowerCase()),
      );
    return list;
  }

  J? get _chosen =>
      _templates.where((t) => t.at('metadata.name').s == _template).firstOrNull;

  List<Placement> get _placesForTemplate => [
    for (final p in _placements.data ?? const <Placement>[])
      if (p.templates.any((t) => t.at('metadata.name').s == _template)) p,
  ];

  static String _title(J t) =>
      t.at('spec.displayName').os ?? t.at('metadata.name').s;

  List<J> get _versions => _chosen?.at('spec.versions').list ?? const [];

  J? get _versionEntry =>
      _versions.where((v) => v['id'].s == _version).firstOrNull;

  String _versionLabel(J v) {
    final name = v['displayName'].os ?? v['id'].s;
    final loader = v['loader'].os;
    return loader == null || loader.isEmpty || name.contains(loader)
        ? name
        : '$name · $loader';
  }

  void _pickTemplate(String name) {
    if (_template == name) return;
    setState(() {
      _template = name;
      final t = _chosen;
      final versions = _versions;
      _version =
          (versions.where((v) => v['default'].b).firstOrNull ??
                  versions.firstOrNull)?['id']
              .os;
      final places = _placesForTemplate;
      if (_place == null || !places.contains(_place)) {
        _place = places.firstOrNull;
      }
      final limits = t?.at('spec.resources.limits');
      final cores = parseQuantity(limits?['cpu'].os);
      final bytes = parseQuantity(limits?['memory'].os);
      _cpu.text = cores == null ? '2' : _trim(cores);
      _memory.text = bytes == null ? '4' : _trim(bytes / (1 << 30));
      _config.clear();
      for (final c in _configText.values) {
        c.dispose();
      }
      _configText.clear();
      for (final f in t?.at('spec.configSchema').list ?? const <J>[]) {
        final key = f['name'].s;
        final value = f['default'].os ?? '';
        _config[key] = value;
        if (f['type'].s != 'enum' && f['type'].s != 'bool') {
          _configText[key] = TextEditingController(text: value)
            ..addListener(_changed);
        }
      }
      final port = t
          ?.at('spec.ports')
          .list
          .where((p) => p['advertise'].b)
          .firstOrNull;
      _remotePort.text = '${port?['containerPort'].i ?? ''}';
    });
  }

  static String _trim(double v) =>
      v.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');

  // ---- validation ----

  String? _checkName() {
    final t = I18nScope.of(context);
    final name = _name.text.trim();
    if (name.isEmpty) return null;
    if (name.length > 63 || !_nameRule.hasMatch(name)) {
      return t.text('mobile.create.name_rule_error');
    }
    final place = _place;
    final taken = widget.existing.any(
      (s) =>
          s.name == name &&
          (place == null ||
              (s.target.cluster == place.cluster &&
                  s.target.namespace == place.namespace)),
    );
    if (taken) return t.text('mobile.create.name_taken');
    return null;
  }

  bool get _configOk {
    for (final f in _chosen?.at('spec.configSchema').list ?? const <J>[]) {
      final key = f['name'].s;
      final value = _configText[key]?.text ?? _config[key] ?? '';
      if (f['required'].b && value.trim().isEmpty) return false;
      if (f['type'].s == 'int' &&
          value.isNotEmpty &&
          int.tryParse(value.trim()) == null) {
        return false;
      }
    }
    return true;
  }

  bool get _resourcesOk {
    final cpu = double.tryParse(_cpu.text.trim());
    final mem = double.tryParse(_memory.text.trim());
    final disk = double.tryParse(_storage.text.trim());
    if (cpu == null || cpu <= 0 || mem == null || mem <= 0) return false;
    if (disk == null || disk <= 0) return false;
    if (_reserve) {
      final rc = double.tryParse(_cpuRequest.text.trim());
      final rm = double.tryParse(_memoryRequest.text.trim());
      if (rc == null || rc <= 0 || rc > cpu) return false;
      if (rm == null || rm <= 0 || rm > mem) return false;
    }
    return true;
  }

  bool get _networkOk {
    if (!_tunnel || _provider != 'frp') return true;
    return _frpAddress.text.trim().isNotEmpty &&
        int.tryParse(_remotePort.text.trim()) != null;
  }

  bool get _canContinue => switch (_step) {
    CreateStep.template => _template != null,
    CreateStep.version => _versions.isEmpty || _version != null,
    CreateStep.configure =>
      _name.text.trim().isNotEmpty &&
          _checkName() == null &&
          _nameError == null &&
          _place != null &&
          _resourcesOk &&
          _configOk,
    CreateStep.network => _networkOk,
    CreateStep.review => !_creating,
  };

  bool get _started => _template != null || _name.text.isNotEmpty;

  // ---- navigation ----

  Future<void> _close() async {
    if (_creating) return;
    if (_started) {
      final t = I18nScope.of(context);
      final ok = await showConfirmSheet(
        context,
        title: t.text('mobile.create.discard.title'),
        body: t.text('mobile.create.discard.body'),
        confirmLabel: t.text('mobile.create.discard.action'),
      );
      if (!ok || !mounted) return;
    }
    Navigator.of(context).pop<void>();
  }

  void _back() {
    if (_step == CreateStep.template) {
      unawaited(_close());
      return;
    }
    setState(() {
      _step = CreateStep.values[_step.index - 1];
      _error = null;
    });
  }

  void _next() {
    _searchFocus.unfocus();
    FocusManager.instance.primaryFocus?.unfocus();
    if (_step == CreateStep.review) {
      unawaited(_create());
      return;
    }
    var next = CreateStep.values[_step.index + 1];
    // A template without versions has nothing to choose on step 2.
    if (next == CreateStep.version && _versions.isEmpty) {
      next = CreateStep.configure;
    }
    setState(() => _step = next);
  }

  // ---- create ----

  Map<String, Object?> _body() {
    final cpu = _cpu.text.trim();
    final mem = '${_memory.text.trim()}Gi';
    final config = <String, String>{
      for (final f in _chosen?.at('spec.configSchema').list ?? const <J>[])
        f['name'].s:
            (_configText[f['name'].s]?.text ?? _config[f['name'].s] ?? '')
                .trim(),
    }..removeWhere((k, v) => v.isEmpty);
    final ranges = _ranges.text
        .split(RegExp(r'[\s,]+'))
        .where((r) => r.isNotEmpty)
        .toList();
    final port = _chosen
        ?.at('spec.ports')
        .list
        .where((p) => p['advertise'].b)
        .firstOrNull;
    final description = _description.text.trim();
    return {
      'apiVersion': 'gameplane.local/v1alpha1',
      'kind': 'GameServer',
      'metadata': {
        'name': _name.text.trim(),
        if (description.isNotEmpty)
          'annotations': {'gameplane.local/description': description},
      },
      'spec': {
        'templateRef': {'name': _template},
        'version': ?_version,
        if (config.isNotEmpty) 'config': config,
        'storage': {'size': '${_storage.text.trim()}Gi'},
        'resources': {
          'limits': {'cpu': cpu, 'memory': mem},
          'requests': _reserve
              ? {
                  'cpu': _cpuRequest.text.trim(),
                  'memory': '${_memoryRequest.text.trim()}Gi',
                }
              : {'cpu': cpu, 'memory': mem},
        },
        'networking': {
          'expose': _expose,
          if (_hostname.text.trim().isNotEmpty)
            'hostname': _hostname.text.trim(),
          if (ranges.isNotEmpty) 'sourceRanges': ranges,
          if (_tunnel)
            'tunnel': {
              'enabled': true,
              'provider': _provider,
              if (_provider == 'frp')
                'frp': {
                  'serverAddr': _frpAddress.text.trim(),
                  'serverPort': ?int.tryParse(_frpPort.text.trim()),
                  'remotePorts': [
                    {
                      'name': port?['name'].os ?? 'game',
                      'remotePort': int.tryParse(_remotePort.text.trim()) ?? 0,
                    },
                  ],
                },
              if (_provider == 'playit' && _tunnelName.text.trim().isNotEmpty)
                'playit': {'tunnelName': _tunnelName.text.trim()},
              if (_provider == 'tailscale' &&
                  _tunnelName.text.trim().isNotEmpty)
                'tailscale': {'hostname': _tunnelName.text.trim()},
            },
        },
      },
    };
  }

  Future<void> _create() async {
    final place = _place;
    if (place == null) return;
    final session = SessionScope.read(context);
    setState(() {
      _creating = true;
      _error = null;
    });
    try {
      final created = await session.client.call(
        'POST',
        '/servers',
        query: {
          if (place.cluster != 'local') 'cluster': place.cluster,
          'namespace': place.namespace,
        },
        body: _body(),
      );
      final target = ServerTarget(
        cluster: place.cluster,
        namespace: place.namespace,
        name: created.at('metadata.name').os ?? _name.text.trim(),
        uid: created.at('metadata.uid').s,
      );
      final secret = _secret.text;
      if (_tunnel && secret.isNotEmpty) {
        final key = switch (_provider) {
          'frp' => 'token',
          'tailscale' => 'authKey',
          _ => 'secretKey',
        };
        try {
          await session.client.onServer(
            target,
            'PUT',
            ':tunnel-credentials',
            body: {
              'provider': _provider,
              'values': {key: secret},
            },
          );
        } on PanelException catch (e) {
          // The server exists; the credential can be set again in its
          // Networking settings.
          if (mounted) showErrorToast(context, e);
        }
      }
      if (!mounted) return;
      final item = ServerItem(
        target: target,
        game: gameLabel(_template ?? ''),
        state: ServerState.starting,
      );
      Navigator.of(context).pop<void>();
      widget.onCreated(item);
    } on PanelException catch (e) {
      await session.handle(e);
      if (!mounted) return;
      setState(() {
        _error = e;
        if (e is ApiError && e.status == 409) {
          _nameError = I18nScope.of(context).text('mobile.create.name_taken');
          _step = CreateStep.configure;
        }
      });
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  // ---- UI ----

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    final stepName = t.text('mobile.create.step.${_step.name}');
    return PopScope<void>(
      canPop: !_started,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_close());
      },
      child: GpPage(
        title: t.text('mobile.create.title'),
        close: true,
        onBack: () => unawaited(_close()),
        bottom: _bottom(context),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 4),
              child: GpWizardSteps(
                count: CreateStep.values.length,
                current: _step.index,
                label: stepName,
              ),
            ),
            Expanded(child: _content(context)),
          ],
        ),
      ),
    );
  }

  Widget? _bottom(BuildContext context) {
    final t = I18nScope.of(context);
    if (_placements.data?.isEmpty ?? true) return null;
    final next = GpButton(
      label: _step == CreateStep.review
          ? t.text('mobile.create.create')
          : t.text('mobile.create.continue'),
      busy: _creating,
      onPressed: _canContinue && !_creating ? _next : null,
    );
    if (_step == CreateStep.template) {
      return GpActionBar(separator: true, children: [next]);
    }
    return GpActionBar(
      separator: true,
      children: [
        GpButton(
          label: t.text('mobile.common.back'),
          kind: GpButtonKind.secondary,
          onPressed: _creating ? null : _back,
        ),
        next,
      ],
    );
  }

  Widget _content(BuildContext context) {
    final t = I18nScope.of(context);
    final places = _placements.data;
    if (places == null) {
      final error = _placements.error;
      if (error != null && !_placements.loading) {
        return GpErrorState(
          error: error,
          onRetry: () => unawaited(_placements.load()),
        );
      }
      return GpListBody(children: const [GpListSkeleton()]);
    }
    if (places.isEmpty) {
      return GpListBody(
        top: 56,
        children: [
          GpEmptyState(
            icon: GpIcons.server,
            title: t.text('mobile.create.no_place.title'),
            body: t.text('mobile.create.no_place.body'),
          ),
        ],
      );
    }
    return switch (_step) {
      CreateStep.template => _templateStep(context),
      CreateStep.version => _versionStep(context),
      CreateStep.configure => _configureStep(context),
      CreateStep.network => _networkStep(context),
      CreateStep.review => _reviewStep(context),
    };
  }

  Widget _templateStep(BuildContext context) {
    final t = I18nScope.of(context);
    final all = _templates;
    final categories = <String>{
      for (final tpl in all) ...tpl.at('spec.categories').strings,
    }.toList()..sort();
    final q = _search.text.trim().toLowerCase();
    final shown = [
      for (final tpl in all)
        if ((_category == null ||
                tpl.at('spec.categories').strings.contains(_category)) &&
            (q.isEmpty ||
                _title(tpl).toLowerCase().contains(q) ||
                tpl.at('spec.game').s.toLowerCase().contains(q)))
          tpl,
    ];
    return GpListBody(
      children: [
        GpSearchField(
          controller: _search,
          placeholder: t.text('mobile.create.search'),
          focusNode: _searchFocus,
        ),
        if (categories.isNotEmpty)
          GpChipRow(
            children: [
              GpChip(
                label: t.text('mobile.create.all'),
                selected: _category == null,
                onPressed: () => setState(() => _category = null),
              ),
              for (final c in categories)
                GpChip(
                  label: c,
                  selected: _category == c,
                  onPressed: () =>
                      setState(() => _category = _category == c ? null : c),
                ),
            ],
          ),
        if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 40),
            child: GpEmptyState(
              icon: GpIcons.search,
              title: t.text('mobile.create.no_match.title'),
              body: t.text('mobile.create.no_match.body'),
              actionLabel: t.text('mobile.create.no_match.clear'),
              onAction: () {
                _search.clear();
                setState(() => _category = null);
              },
            ),
          )
        else
          GpGroup(
            children: [
              for (final tpl in shown)
                GpListRow(
                  leading: GpLeadingTile(
                    initials: initialsFor(_title(tpl)),
                    tone: GpTone.accent,
                  ),
                  title: _title(tpl),
                  subtitle: [
                    tpl.at('spec.description').os,
                    if (tpl.at('spec.version').os != null)
                      'v${tpl.at('spec.version').s}',
                  ].nonNulls.where((s) => s.isNotEmpty).join(' · '),
                  selected: tpl.at('metadata.name').s == _template,
                  trailing: tpl.at('metadata.name').s == _template
                      ? GpIcon(GpIcons.check, color: context.colors.accent)
                      : null,
                  onPressed: () => _pickTemplate(tpl.at('metadata.name').s),
                ),
            ],
          ),
      ],
    );
  }

  Widget _versionStep(BuildContext context) {
    final t = I18nScope.of(context);
    final versions = _versions;
    final loaders = <String>{
      for (final v in versions)
        if ((v['loader'].os ?? '').isNotEmpty) v['loader'].s,
    };
    return GpListBody(
      children: [
        Text(
          t.text(
            'mobile.create.version_hint',
            args: {'template': _title(_chosen ?? J.none)},
          ),
          style: GpText.caption.copyWith(color: context.colors.muted),
        ),
        GpGroup(
          children: [
            for (final v in versions)
              GpRow(
                title: v['displayName'].os ?? v['id'].s,
                subtitle: loaders.length > 1 ? v['loader'].os : null,
                checked: v['id'].s == _version,
                onPressed: () => setState(() => _version = v['id'].s),
              ),
          ],
        ),
      ],
    );
  }

  Widget _configureStep(BuildContext context) {
    final t = I18nScope.of(context);
    final places = _placesForTemplate;
    final fields = _chosen?.at('spec.configSchema').list ?? const <J>[];
    final numbers = <TextInputFormatter>[
      FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
    ];
    return GpListBody(
      children: [
        GpTextField(
          label: t.text('mobile.create.name'),
          controller: _name,
          placeholder: 'mc-survival',
          helper: t.text('mobile.create.name_helper'),
          error: _nameError ?? _checkName(),
          onChanged: (_) {
            if (_nameError != null) setState(() => _nameError = null);
          },
        ),
        GpTextField(
          label: t.text('mobile.create.description'),
          controller: _description,
          placeholder: t.text('mobile.create.description_placeholder'),
        ),
        GpSelectField(
          label: t.text('mobile.create.place'),
          value: _place?.label,
          onPressed: () => unawaited(_pickPlace(places)),
        ),
        GpPair(
          start: GpTextField(
            label: t.text('mobile.create.cpu'),
            controller: _cpu,
            placeholder: '2',
            helper: t.text('mobile.create.cores'),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: numbers,
          ),
          end: GpTextField(
            label: t.text('mobile.create.memory'),
            controller: _memory,
            placeholder: '4',
            helper: t.text('mobile.create.gib'),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: numbers,
          ),
        ),
        GpTextField(
          label: t.text('mobile.create.storage'),
          controller: _storage,
          placeholder: '10',
          helper: t.text('mobile.create.storage_helper'),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: numbers,
        ),
        GpGroup(
          children: [
            GpSwitchRow(
              title: t.text('mobile.create.reserve'),
              subtitle: t.text('mobile.create.reserve_body'),
              value: _reserve,
              onChanged: (v) => setState(() {
                _reserve = v;
                if (v && _cpuRequest.text.isEmpty) {
                  _cpuRequest.text = _cpu.text;
                  _memoryRequest.text = _memory.text;
                }
              }),
            ),
          ],
        ),
        if (_reserve)
          GpPair(
            start: GpTextField(
              label: t.text('mobile.create.cpu_request'),
              controller: _cpuRequest,
              placeholder: '1',
              helper: t.text('mobile.create.cores'),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: numbers,
              onChanged: (_) => setState(() {}),
            ),
            end: GpTextField(
              label: t.text('mobile.create.memory_request'),
              controller: _memoryRequest,
              placeholder: '2',
              helper: t.text('mobile.create.gib'),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: numbers,
              onChanged: (_) => setState(() {}),
            ),
          ),
        if (fields.isNotEmpty) ...[
          GpSectionLabel(t.text('mobile.create.template_config')),
          ...configFieldWidgets(
            context,
            fields: fields,
            values: _config,
            text: _configText,
            onChanged: (key, value) => setState(() => _config[key] = value),
          ),
        ],
      ],
    );
  }

  Future<void> _pickPlace(List<Placement> places) async {
    final t = I18nScope.of(context);
    final chosen = await pickOption<Placement>(
      context,
      title: t.text('mobile.create.place'),
      body: t.text('mobile.create.place_body'),
      options: [
        for (final p in places)
          GpOption(value: p, title: p.label, selected: p == _place),
      ],
    );
    if (chosen != null && mounted) setState(() => _place = chosen);
  }

  Widget _networkStep(BuildContext context) {
    final t = I18nScope.of(context);
    const providers = ['frp', 'playit', 'tailscale'];
    return GpListBody(
      children: [
        GpSelectField(
          label: t.text('mobile.create.expose'),
          value: t.text('mobile.network.expose.${_expose.toLowerCase()}'),
          helper: t.text('mobile.create.expose_helper'),
          onPressed: () => unawaited(_pickExpose()),
        ),
        GpTextField(
          label: t.text('mobile.create.hostname'),
          controller: _hostname,
          placeholder: 'mc.example.com',
          helper: t.text('mobile.create.hostname_helper'),
          keyboardType: TextInputType.url,
        ),
        GpTextField(
          label: t.text('mobile.create.allow_list'),
          controller: _ranges,
          placeholder: '203.0.113.0/24',
          helper: t.text('mobile.create.allow_list_helper'),
          mono: true,
        ),
        GpGroup(
          children: [
            GpSwitchRow(
              title: t.text('mobile.create.tunnel'),
              subtitle: t.text('mobile.create.tunnel_body'),
              value: _tunnel,
              onChanged: (v) => setState(() => _tunnel = v),
            ),
          ],
        ),
        if (_tunnel) ...[
          GpSegmented(
            labels: [
              for (final p in providers) t.text('mobile.tunnel.provider.$p'),
            ],
            selected: providers.indexOf(_provider),
            onSelected: (i) => setState(() {
              _provider = providers[i];
              _secret.clear();
              _tunnelName.clear();
            }),
          ),
          if (_provider == 'frp') ...[
            GpTextField(
              label: t.text('mobile.tunnel.server_address'),
              controller: _frpAddress,
              placeholder: 'relay.example.com',
              keyboardType: TextInputType.url,
              onChanged: (_) => setState(() {}),
            ),
            GpPair(
              start: GpTextField(
                label: t.text('mobile.tunnel.server_port'),
                controller: _frpPort,
                placeholder: '7000',
                keyboardType: TextInputType.number,
              ),
              end: GpTextField(
                label: t.text('mobile.tunnel.remote_port'),
                controller: _remotePort,
                placeholder: '25565',
                keyboardType: TextInputType.number,
                onChanged: (_) => setState(() {}),
              ),
            ),
          ] else
            GpTextField(
              label: t.text('mobile.tunnel.name_$_provider'),
              controller: _tunnelName,
              placeholder: _provider == 'tailscale' ? 'mc-survival' : '',
            ),
          GpTextField(
            label: t.text('mobile.tunnel.secret_$_provider'),
            controller: _secret,
            placeholder: '',
            obscureText: true,
            helper: t.text('mobile.tunnel.secret_helper'),
          ),
        ],
      ],
    );
  }

  Future<void> _pickExpose() async {
    final t = I18nScope.of(context);
    const values = ['LoadBalancer', 'NodePort', 'Hostport', 'ClusterIP'];
    final chosen = await pickOption<String>(
      context,
      title: t.text('mobile.create.expose'),
      options: [
        for (final v in values)
          GpOption(
            value: v,
            title: t.text('mobile.network.expose.${v.toLowerCase()}'),
            subtitle: t.text('mobile.network.expose.${v.toLowerCase()}_body'),
            selected: v == _expose,
          ),
      ],
    );
    if (chosen != null && mounted) setState(() => _expose = chosen);
  }

  Widget _reviewStep(BuildContext context) {
    final t = I18nScope.of(context);
    final version = _versionEntry;
    final error = _error;
    Widget row(String label, String value) => GpRow(title: label, value: value);
    return GpListBody(
      children: [
        if (error != null) GpErrorBanner(error: error),
        GpGroup(
          children: [
            row(t.text('mobile.create.review.template'), _title(_chosen!)),
            if (version != null)
              row(
                t.text('mobile.create.review.version'),
                _versionLabel(version),
              ),
            row(t.text('mobile.create.review.name'), _name.text.trim()),
            row(t.text('mobile.create.review.place'), _place?.label ?? '–'),
          ],
        ),
        GpGroup(
          children: [
            row(
              t.text('mobile.create.cpu'),
              t.text('mobile.create.n_cores', args: {'n': _cpu.text.trim()}),
            ),
            row(t.text('mobile.create.memory'), '${_memory.text.trim()} GiB'),
            row(t.text('mobile.create.storage'), '${_storage.text.trim()} GiB'),
            row(
              t.text('mobile.create.expose'),
              t.text('mobile.network.expose.${_expose.toLowerCase()}'),
            ),
            row(
              t.text('mobile.create.review.tunnel'),
              _tunnel
                  ? t.text('mobile.tunnel.provider.$_provider')
                  : t.text('mobile.common.off'),
            ),
          ],
        ),
      ],
    );
  }
}

/// The fields of a template's `configSchema`: a select for an enum, a
/// switch for a bool, a text field (numbers for an int, hidden for a
/// password) otherwise. [values] holds the enum and bool values, [text]
/// the controllers of the others. Shared by New server and the server's
/// Game configuration settings.
List<Widget> configFieldWidgets(
  BuildContext context, {
  required List<J> fields,
  required Map<String, String> values,
  required Map<String, TextEditingController> text,
  required void Function(String key, String value) onChanged,
  bool enabled = true,
}) {
  final t = I18nScope.of(context);
  final out = <Widget>[];
  final switches = <Widget>[];
  for (final f in fields) {
    final key = f['name'].s;
    final label = f['displayName'].os ?? key;
    final help = f['description'].os;
    switch (f['type'].s) {
      case 'bool':
        switches.add(
          GpSwitchRow(
            title: label,
            subtitle: help,
            value: values[key] == 'true',
            onChanged: enabled ? (v) => onChanged(key, '$v') : null,
          ),
        );
      case 'enum':
        final options = f['enum'].strings;
        out.add(
          GpSelectField(
            label: label,
            value: values[key]?.isEmpty ?? true ? null : values[key],
            placeholder: t.text('mobile.common.choose'),
            helper: help,
            onPressed: !enabled
                ? null
                : () => unawaited(
                    pickOption<String>(
                      context,
                      title: label,
                      options: [
                        for (final o in options)
                          GpOption(
                            value: o,
                            title: o,
                            selected: o == values[key],
                          ),
                      ],
                    ).then((v) {
                      if (v != null) onChanged(key, v);
                    }),
                  ),
          ),
        );
      default:
        final controller = text[key];
        if (controller == null) continue;
        out.add(
          GpTextField(
            label: label,
            controller: controller,
            placeholder: f['default'].os ?? '',
            helper: help,
            enabled: enabled,
            obscureText: f['type'].s == 'password',
            keyboardType: f['type'].s == 'int'
                ? TextInputType.number
                : TextInputType.text,
          ),
        );
    }
  }
  if (switches.isNotEmpty) out.add(GpGroup(children: switches));
  return out;
}
