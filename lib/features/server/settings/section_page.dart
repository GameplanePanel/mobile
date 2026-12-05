import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../core/api/client.dart';
import '../../../core/api/errors.dart';
import '../../../core/i18n/translator.dart';
import '../../../ui/components/components.dart';
import '../../../ui/i18n_scope.dart';
import '../../../ui/messages.dart';
import '../../../ui/page.dart';
import '../../../ui/theme/theme.dart';
import '../../../ui/navigation.dart';
import '../../session/session.dart';
import 'cron_text.dart';
import 'server_object_pages.dart';
import 'tunnel_credentials.dart';

/// The order of the fields of each section (the panel sends a map).
const Map<String, List<String>> settingsFieldOrder = {
  'general': ['description'],
  'version': ['version'],
  'resources': [
    'limits.cpu',
    'limits.memory',
    'requests.cpu',
    'requests.memory',
    'storage.size',
    'storage.storageClassName',
  ],
  'networking': [
    'expose',
    'hostname',
    'addressPool',
    'address',
    'portOverrides',
    'sourceRanges',
    'dns.publish',
    'dns.publicMappings',
    'tunnel.enabled',
    'tunnel.provider',
    'tunnel.credentials',
    'tunnel.frp.serverAddr',
    'tunnel.frp.serverPort',
    'tunnel.frp.remotePorts',
    'tunnel.tailscale.hostname',
    'tunnel.tailscale.tags',
    'tunnel.playit.tunnelName',
  ],
  'lifecycle': [
    'suspend',
    'idle.enabled',
    'idle.afterMinutes',
    'idle.wakeOnConnect',
    'idle.wakeWindows',
    'stopGracePeriodSeconds',
  ],
  'placement': ['nodeSelector', 'affinity', 'tolerations'],
  'security': ['runAsUser', 'runAsGroup', 'fsGroup', 'volumeOwnershipCheck'],
};

/// Sections whose save restarts the server: they ask first.
const Set<String> _restarting = {
  'version',
  'game',
  'resources',
  'environment',
  'security',
  'placement',
};

/// Fields edited as a list of rows with an Add sheet: wake windows (cron
/// expressions) and the tunnel's port mappings (`{name, remotePort}`).
const Set<String> _listFields = {'idle.wakeWindows', 'tunnel.frp.remotePorts'};

/// The numbers of a version id or name ("1.21.4-paper" gives 1, 21, 4),
/// to tell an older version from a newer one.
List<int> _versionNumbers(String v) => [
  for (final m in RegExp(r'\d+').allMatches(v)) int.parse(m.group(0)!),
];

/// True when [to] is older than [from] by their numbers.
bool isDowngrade(String from, String to) {
  final a = _versionNumbers(from);
  final b = _versionNumbers(to);
  for (var i = 0; i < a.length && i < b.length; i++) {
    if (a[i] != b[i]) return b[i] < a[i];
  }
  return false;
}

/// The label of a field: the template's for game and environment fields,
/// else `mobile.settings.field.<id>`.
String settingsFieldLabel(Translator t, String id, J control) {
  final label = control['label'].os;
  if (label != null && label.isNotEmpty) return label;
  return t.text(
    'mobile.settings.field.${id.replaceAll('.', '_')}',
    fallback: id,
  );
}

/// One section of a server's settings (`GET /servers/{name}/settings/
/// {section}`): the fields the user may see, each drawn from its control
/// (`kind`, `choices`, `editable`), and Discard / Save changes, which sends
/// only the changed fields with the `uid` and `resourceVersion` read
/// (`PUT`). A `409` means the server changed elsewhere: a banner offers
/// Reload. A field the user may not edit is disabled; with none editable a
/// notice replaces the buttons.
class SettingsSectionPage extends StatefulWidget {
  const SettingsSectionPage({
    required this.target,
    required this.section,
    required this.title,
    this.versions = const [],
    this.tunnelCredentials,
    this.fullSettings = false,
    super.key,
  });

  final ServerTarget target;
  final String section;
  final String title;

  /// The template's versions (for the Version section's select).
  final List<J> versions;

  /// Credential actions of the Networking section (null hides the row's
  /// actions).
  final TunnelCredentialRights? tunnelCredentials;

  /// The user may change the whole server: Lifecycle then shows Health
  /// checks.
  final bool fullSettings;

  @override
  State<SettingsSectionPage> createState() => _SettingsSectionPageState();
}

class _SettingsSectionPageState extends State<SettingsSectionPage> {
  J? _data;
  Object? _loadError;
  Object? _saveError;
  bool _conflict = false;
  bool _saving = false;
  final Map<String, Object?> _values = {};
  final Map<String, TextEditingController> _text = {};

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    super.dispose();
  }

  PanelSession get _session => SessionScope.read(context);

  Future<void> _load() async {
    setState(() {
      _loadError = null;
      _conflict = false;
      _saveError = null;
    });
    try {
      final data = await _session.client.onServer(
        widget.target,
        'GET',
        '/settings/${widget.section}',
        query: {
          if (widget.target.uid.isNotEmpty) 'expectedUid': widget.target.uid,
        },
      );
      if (!mounted) return;
      _reset(data);
    } on PanelException catch (e) {
      await _session.handle(e);
      if (mounted) setState(() => _loadError = e);
    }
  }

  void _reset(J data) {
    setState(() {
      _data = data;
      _values.clear();
      for (final c in _text.values) {
        c.dispose();
      }
      _text.clear();
      data['fields'].map.forEach((id, value) {
        final kind = _kind(id);
        if (_usesText(id)) {
          _text[id] = TextEditingController(text: _toText(kind, value))
            ..addListener(_changed);
        } else {
          _values[id] = value.copy();
        }
      });
    });
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  J _control(String id) => _data?['controls'][id] ?? J.none;
  String _kind(String id) => _control(id)['kind'].os ?? 'string';
  bool _editable(String id) => _control(id)['editable'].b;
  List<String> _choices(String id) => _control(id)['choices'].strings;

  /// The field is edited as text (not a switch, a select or the
  /// credential row).
  bool _usesText(String id) =>
      !const {'boolean', 'credentials'}.contains(_kind(id)) &&
      !_isSelect(id) &&
      !_listFields.contains(id);

  bool _isSelect(String id) =>
      _choices(id).isNotEmpty ||
      (widget.section == 'version' && widget.versions.isNotEmpty);

  static String _toText(String kind, J value) {
    if (value.isNull) return '';
    if (kind == 'json') {
      return const JsonEncoder.withIndent('  ').convert(value.raw);
    }
    if (kind == 'password' && value.os == '**redacted**') return '';
    final raw = value.raw;
    return raw is String ? raw : '$raw';
  }

  List<String> get _ids {
    final fields = _data?['fields'].map.keys.toList() ?? const <String>[];
    final order = settingsFieldOrder[widget.section];
    if (order == null) return fields..sort();
    return [
      for (final id in order)
        if (fields.contains(id)) id,
      for (final id in fields)
        if (!order.contains(id)) id,
    ];
  }

  /// The value to send for [id], or a parse error.
  (Object?, String?) _parsed(String id) {
    final kind = _kind(id);
    final t = I18nScope.of(context);
    if (!_usesText(id)) return (_values[id], null);
    final text = _text[id]?.text ?? '';
    switch (kind) {
      case 'json':
        if (text.trim().isEmpty) return (null, null);
        try {
          return (jsonDecode(text), null);
        } on FormatException {
          return (null, t.text('mobile.settings.invalid_json'));
        }
      case 'integer' || 'security-id':
        if (text.trim().isEmpty) return (null, null);
        final n = int.tryParse(text.trim());
        return n == null
            ? (null, t.text('mobile.settings.invalid_number'))
            : (n, null);
      case 'numeric-string':
        if (text.trim().isNotEmpty && num.tryParse(text.trim()) == null) {
          return (null, t.text('mobile.settings.invalid_number'));
        }
        return (text.trim(), null);
      default:
        return (text, null);
    }
  }

  Object? _original(String id) => _data?['fields'][id].raw;

  bool _fieldChanged(String id) {
    final kind = _kind(id);
    if (kind == 'credentials') return false;
    if (kind == 'password') {
      return (_text[id]?.text ?? '').isNotEmpty;
    }
    final (value, error) = _parsed(id);
    if (error != null) return true;
    return jsonEncode(value) != jsonEncode(_normal(id, _original(id)));
  }

  /// The original value as the editor would send it back (an empty text
  /// for a missing string).
  Object? _normal(String id, Object? v) {
    final kind = _kind(id);
    if (_usesText(id) && kind != 'json' && v == null) {
      return kind == 'integer' || kind == 'security-id' ? null : '';
    }
    if (kind == 'numeric-string' && v is num) return '$v';
    return v;
  }

  List<String> get _dirty => [
    for (final id in _ids)
      if (_fieldChanged(id)) id,
  ];

  bool get _valid => _dirty.every((id) => _parsed(id).$2 == null);

  Future<void> _save() async {
    final t = I18nScope.of(context);
    final changed = _dirty;
    if (changed.isEmpty || !_valid) return;
    final from = _data?['fields']['version'].os;
    final to = _values['version']?.toString();
    final downgrade =
        widget.section == 'version' &&
        changed.contains('version') &&
        from != null &&
        to != null &&
        isDowngrade(from, to);
    if (downgrade) {
      final ok = await showConfirmSheet(
        context,
        title: t.text('mobile.settings.downgrade.title'),
        body: t.text('mobile.settings.downgrade.body'),
        confirmLabel: t.text('mobile.settings.downgrade.action'),
      );
      if (!ok || !mounted) return;
    } else if (_restarting.contains(widget.section)) {
      final ok = await showConfirmSheet(
        context,
        title: widget.section == 'security'
            ? t.text('mobile.settings.security_confirm.title')
            : t.text('mobile.settings.restart_confirm.title'),
        body: widget.section == 'security'
            ? t.text('mobile.settings.security_confirm.body')
            : t.text('mobile.settings.restart_confirm.body'),
        confirmLabel: t.text('mobile.settings.restart_confirm.action'),
        confirmKind: GpButtonKind.primary,
      );
      if (!ok || !mounted) return;
    }
    final data = _data!;
    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      final answer = await _session.client.onServer(
        widget.target,
        'PUT',
        '/settings/${widget.section}',
        body: {
          'uid': data['uid'].s,
          'resourceVersion': data['resourceVersion'].s,
          'fields': {for (final id in changed) id: _parsed(id).$1},
        },
      );
      if (!mounted) return;
      showToast(context, t.text('mobile.settings.saved'));
      // Read again: the answer carries only the changed fields.
      if (answer['resourceVersion'].os != null) await _load();
    } on PanelException catch (e) {
      await _session.handle(e);
      if (!mounted) return;
      if (e is ApiError && e.status == 409) {
        setState(() => _conflict = true);
      } else {
        setState(() => _saveError = e);
        showErrorToast(context, e, retry: () => unawaited(_save()));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _discard() {
    final data = _data;
    if (data != null) _reset(data);
  }

  Future<void> _leave() async {
    if (_dirty.isNotEmpty) {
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

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    final data = _data;
    final loadError = _loadError;
    final dirty = _dirty.isNotEmpty;
    final ids = _ids;
    final anyEditable = ids.any(_editable);
    Widget body;
    if (data == null) {
      body = loadError != null
          ? GpErrorState(error: loadError, onRetry: () => unawaited(_load()))
          : GpListBody(children: const [GpListSkeleton()]);
    } else {
      final saveError = _saveError;
      body = GpListBody(
        children: [
          if (_conflict) ...[
            GpBanner(
              kind: GpBannerKind.warning,
              title: t.text('mobile.settings.changed_elsewhere.title'),
              body: t.text('mobile.settings.changed_elsewhere.body'),
            ),
            GpButton(
              label: t.text('mobile.settings.reload'),
              kind: GpButtonKind.secondary,
              onPressed: () => unawaited(_load()),
            ),
          ] else if (saveError != null)
            GpBanner(
              kind: GpBannerKind.error,
              title: t.text('mobile.settings.rejected'),
              body: _errorBody(t, saveError),
            ),
          if (_restarting.contains(widget.section) && anyEditable)
            Text(
              t.text('mobile.settings.restarts'),
              style: GpText.caption.copyWith(color: context.colors.muted),
            ),
          ..._fields(context, ids),
          if (widget.section == 'lifecycle' && widget.fullSettings)
            GpGroup(
              children: [
                GpRow(
                  icon: GpIcons.activity,
                  title: t.text('mobile.health.title'),
                  chevron: true,
                  onPressed: () => unawaited(
                    pushScreen<void>(
                      context,
                      HealthChecksPage(target: widget.target),
                    ),
                  ),
                ),
              ],
            ),
          if (!anyEditable)
            GpNoticeCard(
              icon: GpIcons.eye,
              title: t.text('mobile.settings.read_only.title'),
              body: t.text('mobile.settings.read_only.body'),
            ),
        ],
      );
    }
    return PopScope<void>(
      canPop: !dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_leave());
      },
      child: GpPage(
        title: widget.title,
        onBack: () => unawaited(_leave()),
        bottom: data != null && anyEditable
            ? GpSaveBar(
                dirty: dirty,
                busy: _saving,
                onDiscard: _discard,
                onSave: _valid && !_conflict ? () => unawaited(_save()) : null,
              )
            : null,
        body: body,
      ),
    );
  }

  static String? _errorBody(Translator t, Object e) {
    final text = panelErrorText(t, e);
    return text.body ?? text.title;
  }

  List<Widget> _fields(BuildContext context, List<String> ids) {
    final t = I18nScope.of(context);
    final out = <Widget>[];
    final switches = <Widget>[];
    void flush() {
      if (switches.isEmpty) return;
      out.add(GpGroup(children: [...switches]));
      switches.clear();
    }

    for (final id in ids) {
      final control = _control(id);
      final kind = _kind(id);
      final label = settingsFieldLabel(t, id, control);
      final help = t.text(
        'mobile.settings.help.${id.replaceAll('.', '_')}',
        fallback: '',
      );
      final enabled = _editable(id) && !_saving;
      if (kind == 'boolean' ||
          (_choices(id).length == 2 &&
              _choices(id).contains('true') &&
              _choices(id).contains('false'))) {
        final v = _values[id];
        final on = v == true || v == 'true';
        switches.add(
          GpSwitchRow(
            title: label,
            subtitle: help.isEmpty ? null : help,
            value: on,
            onChanged: enabled
                ? (next) => setState(
                    () => _values[id] = kind == 'boolean' ? next : '$next',
                  )
                : null,
          ),
        );
        continue;
      }
      flush();
      if (_listFields.contains(id)) {
        out.addAll(_listField(context, id, label, help, enabled));
        continue;
      }
      if (kind == 'credentials') {
        out.add(
          TunnelCredentialRow(
            target: widget.target,
            rights: widget.tunnelCredentials,
            provider:
                _values['tunnel.provider']?.toString() ??
                _text['tunnel.provider']?.text ??
                _data?['fields']['tunnel.provider'].os,
          ),
        );
        continue;
      }
      if (_isSelect(id)) {
        final options = widget.section == 'version'
            ? [
                for (final v in widget.versions)
                  (v['id'].s, v['displayName'].os ?? v['id'].s),
              ]
            : [for (final c in _choices(id)) (c, c)];
        final current = _values[id]?.toString();
        out.add(
          GpSelectField(
            label: label,
            value:
                options.where((o) => o.$1 == current).firstOrNull?.$2 ??
                (current == null || current.isEmpty ? null : current),
            placeholder: t.text('mobile.common.choose'),
            helper: help.isEmpty ? null : help,
            onPressed: !enabled
                ? null
                : () => unawaited(
                    pickOption<String>(
                      context,
                      title: label,
                      options: [
                        for (final o in options)
                          GpOption(
                            value: o.$1,
                            title: o.$2,
                            selected: o.$1 == current,
                          ),
                      ],
                    ).then((v) {
                      if (v == null || !mounted) return;
                      setState(() => _values[id] = v);
                    }),
                  ),
          ),
        );
        continue;
      }
      final controller = _text[id];
      if (controller == null) continue;
      final error = _fieldChanged(id) ? _parsed(id).$2 : null;
      final json = kind == 'json';
      out.add(
        GpTextField(
          label: label,
          controller: controller,
          placeholder: kind == 'password'
              ? t.text('mobile.settings.password_unchanged')
              : json
              ? '[]'
              : '',
          helper: help.isEmpty ? null : help,
          error: error,
          enabled: enabled,
          obscureText: kind == 'password',
          mono: json || id.contains('address') || id == 'hostname',
          maxLines: json ? null : 1,
          minLines: json ? 3 : null,
          keyboardType:
              kind == 'integer' ||
                  kind == 'security-id' ||
                  kind == 'numeric-string'
              ? TextInputType.number
              : TextInputType.text,
          inputFormatters: kind == 'integer' || kind == 'security-id'
              ? [FilteringTextInputFormatter.digitsOnly]
              : null,
        ),
      );
    }
    flush();
    return out;
  }

  List<Object?> _list(String id) {
    final v = _values[id];
    return v is List ? v : const [];
  }

  List<Widget> _listField(
    BuildContext context,
    String id,
    String label,
    String help,
    bool enabled,
  ) {
    final t = I18nScope.of(context);
    final rows = _list(id);
    final wake = id == 'idle.wakeWindows';
    return [
      GpSectionLabel(label),
      GpGroup(
        children: [
          for (final (i, row) in rows.indexed)
            if (wake)
              GpListRow(
                leading: const GpLeadingTile(icon: GpIcons.clock),
                title: describeCron(t, '$row') ?? '$row',
                subtitle: '$row',
                mono: true,
                onMore: enabled ? () => unawaited(_removeRow(id, i)) : null,
                moreLabel: '$row',
              )
            else
              GpListRow(
                leading: const GpLeadingTile(icon: GpIcons.network),
                title: J(row)['name'].s,
                subtitle: t.text(
                  'mobile.tunnel.remote_port_value',
                  args: {'port': J(row)['remotePort'].i ?? 0},
                ),
                onMore: enabled ? () => unawaited(_removeRow(id, i)) : null,
                moreLabel: J(row)['name'].s,
              ),
          if (enabled)
            GpRow(
              icon: GpIcons.plus,
              title: wake
                  ? t.text('mobile.lifecycle.add_wake_window')
                  : t.text('mobile.tunnel.add_mapping'),
              onPressed: () =>
                  unawaited(wake ? _addWakeWindow() : _addMapping()),
            ),
        ],
      ),
      if (help.isNotEmpty)
        Text(help, style: GpText.caption.copyWith(color: context.colors.muted)),
    ];
  }

  Future<void> _removeRow(String id, int index) async {
    final t = I18nScope.of(context);
    final ok = await showConfirmSheet(
      context,
      title: t.text('mobile.settings.remove_row.title'),
      body: t.text('mobile.settings.remove_row.body'),
      confirmLabel: t.text('mobile.common.remove'),
    );
    if (!ok || !mounted) return;
    setState(() => _values[id] = [..._list(id)]..removeAt(index));
  }

  Future<void> _addWakeWindow() async {
    final t = I18nScope.of(context);
    final cron = TextEditingController();
    final added = await showFormSheet<String>(
      context,
      title: t.text('mobile.lifecycle.add_wake_window'),
      body: t.text('mobile.lifecycle.wake_window_body'),
      submitLabel: t.text('mobile.common.add'),
      listen: [cron],
      canSubmit: () => validCron(cron.text),
      fields: (context, refresh) => [
        GpTextField(
          label: t.text('mobile.schedule.cron'),
          controller: cron,
          placeholder: '0 18 * * 5',
          mono: true,
          error: cron.text.trim().isEmpty || validCron(cron.text)
              ? null
              : t.text('mobile.cron.invalid'),
          helper:
              describeCron(t, cron.text) ?? t.text('mobile.schedule.cron_help'),
        ),
      ],
      onSubmit: () async => cron.text.trim(),
    );
    cron.dispose();
    if (added == null || !mounted) return;
    setState(
      () => _values['idle.wakeWindows'] = [..._list('idle.wakeWindows'), added],
    );
  }

  Future<void> _addMapping() async {
    final t = I18nScope.of(context);
    final name = TextEditingController();
    final port = TextEditingController();
    final rows = _list('tunnel.frp.remotePorts');
    final names = {for (final r in rows) J(r)['name'].s};
    final ports = {for (final r in rows) J(r)['remotePort'].i};
    final label = RegExp(r'^[a-z0-9]([-a-z0-9]{0,61}[a-z0-9])?$');
    String? nameError() {
      final n = name.text.trim();
      if (n.isEmpty) return null;
      if (!label.hasMatch(n)) return t.text('mobile.tunnel.port_name_invalid');
      if (names.contains(n)) return t.text('mobile.tunnel.port_name_taken');
      return null;
    }

    String? portError() {
      final text = port.text.trim();
      if (text.isEmpty) return null;
      final n = int.tryParse(text);
      if (n == null || n < 1 || n > 65535) {
        return t.text('mobile.settings.invalid_number');
      }
      if (ports.contains(n)) return t.text('mobile.tunnel.port_taken');
      return null;
    }

    final added = await showFormSheet<Map<String, Object?>>(
      context,
      title: t.text('mobile.tunnel.add_mapping'),
      body: t.text('mobile.tunnel.add_mapping_body'),
      submitLabel: t.text('mobile.common.add'),
      listen: [name, port],
      canSubmit: () =>
          name.text.trim().isNotEmpty &&
          port.text.trim().isNotEmpty &&
          nameError() == null &&
          portError() == null,
      fields: (context, refresh) => [
        GpTextField(
          label: t.text('mobile.tunnel.port_name'),
          controller: name,
          placeholder: 'game',
          mono: true,
          error: nameError(),
          helper: t.text('mobile.tunnel.port_name_helper'),
        ),
        GpTextField(
          label: t.text('mobile.tunnel.remote_port_label'),
          controller: port,
          placeholder: '25565',
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          error: portError(),
        ),
      ],
      onSubmit: () async => {
        'name': name.text.trim(),
        'remotePort': int.parse(port.text.trim()),
      },
    );
    name.dispose();
    port.dispose();
    if (added == null || !mounted) return;
    setState(
      () => _values['tunnel.frp.remotePorts'] = [
        ..._list('tunnel.frp.remotePorts'),
        added,
      ],
    );
  }
}
