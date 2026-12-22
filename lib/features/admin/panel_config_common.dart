part of 'panel_config_pages.dart';

/// Whether the signed-in user may [effect] (`read`, `manage`, `test`,
/// `replaceCredential`, `removeCredential`) the Panel settings [section],
/// as the panel's `rbac.SectionAllowed` decides it: `config:read` or the
/// section's own `config:<section>:read` to see it; `config:manage` or
/// `config:<section>:<effect>` for the rest. Authentication is changed
/// only by the primary administrator.
bool sectionAllowed(Perms perms, String section, String effect) {
  final view =
      perms.global('config:read') || perms.global('config:$section:read');
  if (effect == 'read') return view;
  if (section == 'auth') return view && perms.fullAdmin;
  return view &&
      (perms.global('config:manage') ||
          perms.global('config:$section:$effect'));
}

/// The rows of a list section ([group] of [section]) as editable maps.
List<Map<String, Object?>> _rows(J section, String group) => [
  for (final r in section[group].list)
    if (r.isMap) r.copy()! as Map<String, Object?>,
];

/// Reads the configuration again, lets [change] edit the rows of [group]
/// and saves the section (`PUT /admin/config/{section}`). The auth section
/// keeps its `helmOverride` unless [helmOverride] replaces it.
Future<void> _saveRows(
  PanelClient client,
  String section,
  String group,
  List<Map<String, Object?>> Function(List<Map<String, Object?>> rows) change, {
  Object? helmOverride,
  bool replaceOverride = false,
}) async {
  final all = await client.call('GET', '/admin/config');
  var rows = _rows(all[section], group);
  if (section == 'auth' && rows.isEmpty) rows = [_localProvider()];
  final body = <String, Object?>{group: change(rows)};
  if (section == 'auth') {
    final keep = replaceOverride
        ? helmOverride
        : all['auth']['helmOverride'].copy();
    if (keep != null) body['helmOverride'] = keep;
  }
  await client.call('PUT', '/admin/config/$section', body: body);
}

/// Saves a row of [group]: a new one ([adding], switched on) or the one
/// named [key], filled in by [apply].
Future<void> _saveNamedRow(
  PanelClient client,
  String section,
  String group, {
  required bool adding,
  required String key,
  required Map<String, Object?> Function(Map<String, Object?> row) apply,
}) => _saveRows(
  client,
  section,
  group,
  (rows) => adding
      ? [
          ...rows,
          apply({'enabled': true}),
        ]
      : [for (final r in rows) r['name'] == key ? apply(r) : r],
);

/// The Edit and Delete entries of a row's actions.
List<GpOption<String>> _editDeleteOptions(Translator t) => [
  GpOption(
    value: 'edit',
    title: t.text('mobile.common.edit'),
    icon: GpIcons.pencil,
  ),
  GpOption(
    value: 'delete',
    title: t.text('mobile.common.delete'),
    icon: GpIcons.trash,
    danger: true,
  ),
];

Map<String, Object?> _localProvider() => {
  'name': 'Local accounts',
  'kind': 'local',
  'enabled': true,
};

/// The row has a credential reference: `configRef` for a configuration
/// reader, `credentialReferenceConfigured` for a delegated editor.
bool _hasCredential(J row) =>
    (row['configRef'].os ?? '').isNotEmpty ||
    row['credentialReferenceConfigured'].b;

GpTag _onOff(Translator t, bool on) => GpTag(
  label: t.text(on ? 'mobile.settings.value.on' : 'mobile.settings.value.off'),
  tone: on ? GpTone.success : GpTone.neutral,
);

/// `group=role` lines to rules and back.
List<Map<String, String>> _parseRules(String text) => [
  for (final line in text.split('\n'))
    if (line.contains('=') &&
        line.substring(0, line.indexOf('=')).trim().isNotEmpty &&
        line.substring(line.indexOf('=') + 1).trim().isNotEmpty)
      {
        'group': line.substring(0, line.indexOf('=')).trim(),
        'role': line.substring(line.indexOf('=') + 1).trim(),
      },
];

String _rulesText(J rules) =>
    [for (final r in rules.list) '${r['group'].s}=${r['role'].s}'].join('\n');
