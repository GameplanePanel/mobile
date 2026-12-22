part of 'section_page.dart';

/// The fields edited as a list of rows: their rows, Remove and the Add
/// sheets.
mixin _ListFields on State<SettingsSectionPage> {
  /// The values of the fields not edited as text.
  Map<String, Object?> get _values;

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
