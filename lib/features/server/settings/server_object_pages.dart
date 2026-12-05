import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../core/api/client.dart';
import '../../../core/api/errors.dart';
import '../../../core/i18n/translator.dart';
import '../../../ui/components/components.dart';
import '../../../ui/i18n_scope.dart';
import '../../../ui/navigation.dart';
import '../../../ui/page.dart';
import '../../../ui/theme/theme.dart';
import '../../session/session.dart';
import 'section_page.dart';

/// Reads the whole server object and saves a change to it with
/// `PUT /servers/{name}` (the user's `fullSettings`): the object is read
/// again just before, and a `uid` or `resourceVersion` other than the one
/// shown is a conflict (`409`).
mixin _ServerObjectEditor<W extends StatefulWidget> on State<W> {
  ServerTarget get target;

  J? object;
  Object? loadError;
  bool saving = false;
  bool conflict = false;

  PanelSession get session => SessionScope.read(context);

  /// Puts the form back to [object].
  void resetForm();

  Future<void> loadObject() async {
    setState(() {
      loadError = null;
      conflict = false;
    });
    try {
      final o = await session.client.onServer(target, 'GET', '');
      if (!mounted) return;
      setState(() {
        object = o;
        resetForm();
      });
    } on PanelException catch (e) {
      await session.handle(e);
      if (mounted) setState(() => loadError = e);
    }
  }

  /// Saves [spec] changes (applied by [change] to a copy of the `spec`
  /// read just before), after the restart confirm.
  Future<void> saveObject(
    void Function(Map<String, Object?> spec) change,
  ) async {
    final t = I18nScope.of(context);
    final shown = object;
    if (shown == null) return;
    final ok = await showConfirmSheet(
      context,
      title: t.text('mobile.settings.restart_confirm.title'),
      body: t.text('mobile.settings.restart_confirm.body'),
      confirmLabel: t.text('mobile.settings.restart_confirm.action'),
      confirmKind: GpButtonKind.primary,
    );
    if (!ok || !mounted) return;
    setState(() => saving = true);
    try {
      final current = await session.client.onServer(target, 'GET', '');
      if (current.at('metadata.uid').s != shown.at('metadata.uid').s ||
          current.at('metadata.resourceVersion').s !=
              shown.at('metadata.resourceVersion').s) {
        throw const ApiError(id: 'server.conflict', status: 409);
      }
      final next = current.copy()! as Map<String, Object?>;
      final spec = Map<String, Object?>.from(
        (next['spec'] as Map<Object?, Object?>?)?.cast<String, Object?>() ??
            const {},
      );
      change(spec);
      next['spec'] = spec;
      next.remove('status');
      await session.client.onServer(target, 'PUT', '', body: next);
      if (!mounted) return;
      showToast(context, t.text('mobile.settings.saved'));
      await loadObject();
    } on PanelException catch (e) {
      await session.handle(e);
      if (!mounted) return;
      if (e is ApiError && e.status == 409) {
        setState(() => conflict = true);
      } else if (e is! SignedOut) {
        showErrorToast(context, e);
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> leave(bool dirty) async {
    if (dirty) {
      final t = I18nScope.of(context);
      final ok = await showConfirmSheet(
        context,
        title: t.text('mobile.settings.discard.title'),
        body: t.text('mobile.settings.discard.body'),
        confirmLabel: t.text('mobile.common.discard'),
      );
      if (!ok || !mounted) return;
    }
    Navigator.of(context).pop<void>();
  }

  List<Widget> conflictBanner(Translator t) => [
    if (conflict) ...[
      GpBanner(
        kind: GpBannerKind.warning,
        title: t.text('mobile.settings.changed_elsewhere.title'),
        body: t.text('mobile.settings.changed_elsewhere.body'),
      ),
      GpButton(
        label: t.text('mobile.settings.reload'),
        kind: GpButtonKind.secondary,
        onPressed: () => unawaited(loadObject()),
      ),
    ],
  ];

  Widget page({
    required String title,
    required bool dirty,
    required bool valid,
    required VoidCallback onDiscard,
    required VoidCallback onSave,
    required List<Widget> Function() children,
  }) {
    final error = loadError;
    final Widget body = object == null
        ? error != null
              ? GpErrorState(
                  error: error,
                  onRetry: () => unawaited(loadObject()),
                )
              : GpListBody(children: const [GpListSkeleton()])
        : GpListBody(children: children());
    return PopScope<void>(
      canPop: !dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(leave(dirty));
      },
      child: GpPage(
        title: title,
        onBack: () => unawaited(leave(dirty)),
        bottom: object == null
            ? null
            : GpSaveBar(
                dirty: dirty,
                busy: saving,
                onDiscard: onDiscard,
                onSave: valid && !conflict ? onSave : null,
              ),
        body: body,
      ),
    );
  }
}

/// "Environment" for a user with `fullSettings`: the server's own
/// environment variables (`spec.env`), plain values and values from a
/// secret (`valueFrom.secretKeyRef`, whose value is never shown), with Add
/// variable, Add from secret, edit and remove; saved with the whole server
/// (`PUT /servers/{name}`, restarts it). The template's environment
/// settings, when the user may see them, open from the first row.
class EnvironmentPage extends StatefulWidget {
  const EnvironmentPage({
    required this.target,
    required this.title,
    this.schemaSection = false,
    super.key,
  });

  final ServerTarget target;
  final String title;

  /// The template has environment settings the user may see
  /// (`settings.environment.view`).
  final bool schemaSection;

  @override
  State<EnvironmentPage> createState() => _EnvironmentPageState();
}

class _EnvironmentPageState extends State<EnvironmentPage>
    with _ServerObjectEditor<EnvironmentPage> {
  List<Map<String, Object?>> _env = [];

  static final _name = RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$');

  @override
  ServerTarget get target => widget.target;

  @override
  void initState() {
    super.initState();
    unawaited(loadObject());
  }

  List<Map<String, Object?>> _read() => [
    for (final e in object?.at('spec.env').list ?? const <J>[])
      if (e.isMap) Map<String, Object?>.from(e.copy()! as Map<String, Object?>),
  ];

  @override
  void resetForm() => _env = _read();

  bool get _dirty => object != null && jsonEncode(_env) != jsonEncode(_read());

  static String? _secret(Map<String, Object?> e, String key) {
    final from = e['valueFrom'];
    if (from is! Map) return null;
    final ref = from['secretKeyRef'];
    if (ref is! Map) return null;
    final v = ref[key];
    return v is String ? v : '';
  }

  Future<void> _edit({int? index, required bool secret}) async {
    final t = I18nScope.of(context);
    final current = index == null ? null : _env[index];
    final name = TextEditingController(text: current?['name'] as String?);
    final value = TextEditingController(
      text: current?['value'] is String ? current!['value']! as String : '',
    );
    final secretName = TextEditingController(
      text: current == null ? '' : _secret(current, 'name') ?? '',
    );
    final secretKey = TextEditingController(
      text: current == null ? '' : _secret(current, 'key') ?? '',
    );
    final others = {
      for (final (i, e) in _env.indexed)
        if (i != index) e['name'],
    };
    String? nameError() {
      final n = name.text.trim();
      if (n.isEmpty) return null;
      if (!_name.hasMatch(n)) return t.text('mobile.env.name_invalid');
      if (others.contains(n)) return t.text('mobile.env.name_taken');
      return null;
    }

    final saved = await showFormSheet<Map<String, Object?>>(
      context,
      title: secret
          ? t.text('mobile.env.add_secret_title')
          : t.text('mobile.env.add_title'),
      body: secret ? t.text('mobile.env.add_secret_body') : null,
      submitLabel: index == null
          ? t.text('mobile.env.add')
          : t.text('mobile.common.save'),
      listen: [name, value, secretName, secretKey],
      canSubmit: () =>
          name.text.trim().isNotEmpty &&
          nameError() == null &&
          (!secret ||
              (secretName.text.trim().isNotEmpty &&
                  secretKey.text.trim().isNotEmpty)),
      fields: (context, refresh) => [
        GpTextField(
          label: t.text('mobile.env.name'),
          controller: name,
          placeholder: 'MAX_PLAYERS',
          mono: true,
          error: nameError(),
        ),
        if (secret) ...[
          GpTextField(
            label: t.text('mobile.env.secret_name'),
            controller: secretName,
            placeholder: 'game-secrets',
            mono: true,
          ),
          GpTextField(
            label: t.text('mobile.env.secret_key'),
            controller: secretKey,
            placeholder: 'rcon-password',
            mono: true,
            helper: t.text('mobile.env.secret_helper'),
          ),
        ] else
          GpTextField(
            label: t.text('mobile.env.value'),
            controller: value,
            placeholder: '',
            mono: true,
          ),
      ],
      onSubmit: () async => {
        'name': name.text.trim(),
        if (secret)
          'valueFrom': {
            'secretKeyRef': {
              'name': secretName.text.trim(),
              'key': secretKey.text.trim(),
            },
          }
        else
          'value': value.text,
      },
    );
    name.dispose();
    value.dispose();
    secretName.dispose();
    secretKey.dispose();
    if (saved == null || !mounted) return;
    setState(() {
      if (index == null) {
        _env.add(saved);
      } else {
        _env[index] = saved;
      }
    });
  }

  Future<void> _actions(int index) async {
    final t = I18nScope.of(context);
    final e = _env[index];
    final action = await showActionsSheet<String>(
      context,
      title: '${e['name']}',
      actions: [
        GpOption(
          value: 'edit',
          title: t.text('mobile.common.edit'),
          icon: GpIcons.pencil,
        ),
        GpOption(
          value: 'remove',
          title: t.text('mobile.common.remove'),
          icon: GpIcons.trash,
          danger: true,
        ),
      ],
    );
    if (!mounted) return;
    if (action == 'edit') {
      await _edit(index: index, secret: _secret(e, 'name') != null);
    } else if (action == 'remove') {
      setState(() => _env.removeAt(index));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    final c = context.colors;
    return page(
      title: widget.title,
      dirty: _dirty,
      valid: true,
      onDiscard: () => setState(resetForm),
      onSave: () => unawaited(saveObject((spec) => spec['env'] = _env)),
      children: () => [
        ...conflictBanner(t),
        Text(
          t.text('mobile.settings.restarts'),
          style: GpText.caption.copyWith(color: c.muted),
        ),
        if (widget.schemaSection)
          GpGroup(
            children: [
              GpRow(
                icon: GpIcons.sliders,
                title: t.text('mobile.env.template_settings'),
                chevron: true,
                onPressed: () => unawaited(
                  pushScreen<void>(
                    context,
                    SettingsSectionPage(
                      target: widget.target,
                      section: 'environment',
                      title: t.text('mobile.env.template_settings'),
                    ),
                  ),
                ),
              ),
            ],
          ),
        GpSectionLabel(t.text('mobile.env.variables')),
        GpGroup(
          children: [
            for (final (i, e) in _env.indexed)
              GpListRow(
                leading: GpLeadingTile(
                  icon: _secret(e, 'name') != null
                      ? GpIcons.lock
                      : GpIcons.braces,
                ),
                title: '${e['name']}',
                mono: true,
                subtitle: _secret(e, 'name') != null
                    ? t.text(
                        'mobile.env.from_secret',
                        args: {
                          'name': _secret(e, 'name'),
                          'key': _secret(e, 'key'),
                        },
                      )
                    : (e['value'] is String &&
                              (e['value']! as String).isNotEmpty
                          ? e['value']! as String
                          : t.text('mobile.env.empty_value')),
                onMore: saving ? null : () => unawaited(_actions(i)),
                moreLabel: '${e['name']}',
              ),
            GpRow(
              icon: GpIcons.plus,
              title: t.text('mobile.env.add_variable'),
              onPressed: () => unawaited(_edit(secret: false)),
            ),
            GpRow(
              icon: GpIcons.lock,
              title: t.text('mobile.env.add_from_secret'),
              onPressed: () => unawaited(_edit(secret: true)),
            ),
          ],
        ),
      ],
    );
  }
}

/// The health checks of a server, and the timing fields a check has.
const _probeKinds = ['startup', 'readiness', 'liveness'];
const _probeFields = [
  'initialDelaySeconds',
  'periodSeconds',
  'timeoutSeconds',
  'failureThreshold',
  'successThreshold',
];

/// "Health checks" (Lifecycle, for a user with `fullSettings`): per-server
/// overrides of the template's startup, readiness and liveness checks
/// (`spec.probes`). An override starts from the template's check (`GET
/// /servers/{name}/template`, `spec.probes`) and changes its timings; off
/// goes back to the template's. Saved with the whole server
/// (`PUT /servers/{name}`, restarts it).
class HealthChecksPage extends StatefulWidget {
  const HealthChecksPage({required this.target, super.key});

  final ServerTarget target;

  @override
  State<HealthChecksPage> createState() => _HealthChecksPageState();
}

class _HealthChecksPageState extends State<HealthChecksPage>
    with _ServerObjectEditor<HealthChecksPage> {
  J _template = J.none;
  final Map<String, bool> _on = {};
  final Map<String, TextEditingController> _text = {};

  @override
  ServerTarget get target => widget.target;

  @override
  void initState() {
    super.initState();
    for (final k in _probeKinds) {
      for (final f in _probeFields) {
        _text['$k.$f'] = TextEditingController()..addListener(_changed);
      }
    }
    unawaited(_loadAll());
  }

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _loadAll() async {
    try {
      final tpl = await session.client.onServer(target, 'GET', '/template');
      if (mounted) _template = tpl.at('spec.probes');
    } on PanelException {
      // Without the template only existing overrides can be changed.
    }
    if (mounted) await loadObject();
  }

  J _probe(String kind) {
    final own = object?.at('spec.probes.$kind') ?? J.none;
    return own.isMap ? own : _template[kind];
  }

  @override
  void resetForm() {
    for (final k in _probeKinds) {
      _on[k] = object?.at('spec.probes.$k').isMap ?? false;
      final p = _probe(k);
      for (final f in _probeFields) {
        final v = p[f].i;
        _text['$k.$f']!.text = v == null ? '' : '$v';
      }
    }
  }

  Map<String, Object?>? _value(String kind) {
    if (!(_on[kind] ?? false)) return null;
    final base = _probe(kind);
    final out = base.isMap
        ? Map<String, Object?>.from(base.copy()! as Map<String, Object?>)
        : <String, Object?>{};
    for (final f in _probeFields) {
      final n = int.tryParse(_text['$kind.$f']!.text.trim());
      if (n == null) {
        out.remove(f);
      } else {
        out[f] = n;
      }
    }
    return out;
  }

  Map<String, Object?> get _probes => {
    for (final k in _probeKinds)
      if (_value(k) case final v?) k: v,
  };

  bool get _dirty {
    final o = object;
    if (o == null) return false;
    final before = o.at('spec.probes');
    return jsonEncode(_probes) !=
        jsonEncode(before.isMap ? before.raw : const <String, Object?>{});
  }

  bool _canOverride(String kind) =>
      _probe(kind).isMap &&
      (_probe(kind)['tcpSocket'].isMap ||
          _probe(kind)['httpGet'].isMap ||
          _probe(kind)['exec'].isMap ||
          _probe(kind)['grpc'].isMap);

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    final c = context.colors;
    return page(
      title: t.text('mobile.health.title'),
      dirty: _dirty,
      valid: true,
      onDiscard: () => setState(resetForm),
      onSave: () => unawaited(
        saveObject((spec) {
          final p = _probes;
          if (p.isEmpty) {
            spec.remove('probes');
          } else {
            spec['probes'] = p;
          }
        }),
      ),
      children: () => [
        ...conflictBanner(t),
        Text(
          t.text('mobile.health.intro'),
          style: GpText.caption.copyWith(color: c.muted),
        ),
        for (final k in _probeKinds) ...[
          GpGroup(
            children: [
              GpSwitchRow(
                title: t.text('mobile.health.kind.$k'),
                subtitle: _canOverride(k)
                    ? t.text('mobile.health.override')
                    : t.text('mobile.health.none'),
                value: _on[k] ?? false,
                onChanged: saving || !_canOverride(k)
                    ? null
                    : (v) => setState(() => _on[k] = v),
              ),
            ],
          ),
          if (_on[k] ?? false)
            for (final f in _probeFields)
              GpTextField(
                label: t.text('mobile.health.field.$f'),
                controller: _text['$k.$f']!,
                placeholder: '${_template[k][f].i ?? ''}',
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                enabled: !saving,
                helper: _template[k][f].i == null
                    ? null
                    : t.text(
                        'mobile.health.template_value',
                        args: {'n': _template[k][f].i},
                      ),
              ),
        ],
      ],
    );
  }
}
