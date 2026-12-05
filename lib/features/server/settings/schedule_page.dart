import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../core/api/client.dart';
import '../../../core/api/errors.dart';
import '../../../ui/components/components.dart';
import '../../../ui/i18n_scope.dart';
import '../../../ui/page.dart';
import '../../session/session.dart';
import 'cron_text.dart';

/// One backup schedule of a server (`GET /schedules`: the one named
/// [SchedulePage.scheduleName], none with [SchedulePage.createNew], else the
/// first whose `spec.serverRef.name` is the server), with on/off, destination (`GET /backup-destinations`), cron
/// schedule with its meaning in words, how many to keep and pause. Save
/// creates (`POST /schedules`), changes (`PUT /schedules/{name}` with the
/// object read just before) or, when switched off, deletes it
/// (`DELETE /schedules/{name}` with the uid and version read).
class SchedulePage extends StatefulWidget {
  const SchedulePage({
    required this.target,
    required this.can,
    this.scheduleName,
    this.createNew = false,
    super.key,
  });

  final ServerTarget target;
  final bool Function(String action) can;

  /// The schedule to edit (`metadata.name`).
  final String? scheduleName;

  /// A new schedule: the page starts switched on, and closes once it is
  /// made.
  final bool createNew;

  @override
  State<SchedulePage> createState() => _SchedulePageState();
}

class _SchedulePageState extends State<SchedulePage> {
  bool _loaded = false;
  Object? _loadError;
  J? _schedule;

  /// Null when the user may not list destinations.
  List<String>? _destinations;
  bool _enabled = false;
  String? _repo;
  bool _suspend = false;
  final TextEditingController _cron = TextEditingController();
  final TextEditingController _keep = TextEditingController();
  bool _saving = false;
  bool _conflict = false;

  @override
  void initState() {
    super.initState();
    _cron.addListener(_changed);
    _keep.addListener(_changed);
    unawaited(_load());
  }

  @override
  void dispose() {
    _cron.dispose();
    _keep.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  PanelSession get _session => SessionScope.read(context);

  Future<void> _load() async {
    setState(() {
      _loadError = null;
      _conflict = false;
    });
    final client = _session.client;
    try {
      final list = await client.call(
        'GET',
        '/schedules',
        query: widget.target.query,
      );
      List<String>? destinations;
      try {
        final d = await client.call(
          'GET',
          '/backup-destinations',
          query: widget.target.query,
        );
        destinations = [for (final j in d.items) j['name'].s];
      } on ApiError catch (e) {
        if (!e.isForbidden) rethrow;
      }
      final name = widget.scheduleName;
      final mine = widget.createNew
          ? null
          : list.items
                .where(
                  (s) =>
                      s.at('spec.serverRef.name').s == widget.target.name &&
                      (name == null || s.at('metadata.name').s == name),
                )
                .firstOrNull;
      if (!mounted) return;
      setState(() {
        _loaded = true;
        _schedule = mine;
        _destinations = destinations;
        _reset();
      });
    } on PanelException catch (e) {
      await _session.handle(e);
      if (mounted) setState(() => _loadError = e);
    }
  }

  /// Puts the form back to the schedule read.
  void _reset() {
    final s = _schedule;
    _enabled = s != null || widget.createNew;
    _repo = s?.at('spec.repoRef.name').os ?? _destinations?.firstOrNull;
    _suspend = s?.at('spec.suspend').b ?? false;
    _cron.text = s?.at('spec.schedule').s ?? '0 3 * * *';
    _keep.text = '${s?.at('spec.retention.keepLast').i ?? 7}';
  }

  bool get _snapshot => _schedule?.at('spec.strategy').os == 'volume-snapshot';

  bool get _dirty {
    final s = _schedule;
    if (s == null) return _enabled;
    if (!_enabled) return true;
    return _cron.text.trim() != s.at('spec.schedule').s ||
        _keepValue != s.at('spec.retention.keepLast').i ||
        _suspend != s.at('spec.suspend').b ||
        (!_snapshot && _repo != s.at('spec.repoRef.name').os);
  }

  int? get _keepValue => int.tryParse(_keep.text.trim());

  String? _cronError() {
    if (!_enabled || validCron(_cron.text)) return null;
    return I18nScope.of(context).text('mobile.cron.invalid');
  }

  String? _keepError() {
    if (!_enabled) return null;
    final n = _keepValue;
    if (n != null && n > 0) return null;
    return I18nScope.of(context).text('mobile.settings.invalid_number');
  }

  bool get _valid =>
      _cronError() == null &&
      _keepError() == null &&
      (!_enabled || _snapshot || _repo != null);

  Future<void> _save() async {
    final t = I18nScope.of(context);
    final client = _session.client;
    final target = widget.target;
    final existing = _schedule;
    if (existing != null && !_enabled) {
      final ok = await showConfirmSheet(
        context,
        title: t.text('mobile.schedule.delete_title'),
        body: t.text('mobile.schedule.delete_body'),
        confirmLabel: t.text('mobile.schedule.delete_action'),
      );
      if (!ok || !mounted) return;
    }
    setState(() => _saving = true);
    try {
      if (existing == null) {
        await client.call(
          'POST',
          '/schedules',
          query: target.query,
          headers: client.serverHeaders(target),
          body: {
            'apiVersion': 'gameplane.local/v1alpha1',
            'kind': 'BackupSchedule',
            'metadata': {'generateName': '${target.name}-sched-'},
            'spec': {
              'serverRef': {'name': target.name},
              'schedule': _cron.text.trim(),
              'strategy': 'restic-snapshot',
              'repoRef': {'name': _repo, 'key': 'repo'},
              'retention': {'keepLast': _keepValue},
              if (_suspend) 'suspend': true,
            },
          },
        );
      } else {
        final name = existing.at('metadata.name').s;
        final path = '/schedules/${Uri.encodeComponent(name)}';
        if (!_enabled) {
          await client.call(
            'DELETE',
            path,
            query: {
              ...target.query,
              'expectedUID': existing.at('metadata.uid').s,
              'expectedResourceVersion': existing
                  .at('metadata.resourceVersion')
                  .s,
            },
          );
        } else {
          final current = await client.call('GET', path, query: target.query);
          if (current.at('metadata.uid').s != existing.at('metadata.uid').s ||
              current.at('metadata.resourceVersion').s !=
                  existing.at('metadata.resourceVersion').s) {
            throw const ApiError(id: 'server.conflict', status: 409);
          }
          final next = current.copy()! as Map<String, Object?>;
          final spec =
              (next['spec'] ?? <String, Object?>{}) as Map<String, Object?>;
          spec['schedule'] = _cron.text.trim();
          spec['suspend'] = _suspend;
          final retention = spec['retention'];
          spec['retention'] = {
            if (retention is Map<String, Object?>) ...retention,
            'keepLast': _keepValue,
          };
          if (!_snapshot) spec['repoRef'] = {'name': _repo, 'key': 'repo'};
          next['spec'] = spec;
          await client.call('PUT', path, query: target.query, body: next);
        }
      }
      if (!mounted) return;
      showToast(context, t.text('mobile.settings.saved'));
      // A schedule made or deleted from the list goes back to the list.
      final closes =
          (existing == null && widget.createNew) ||
          (existing != null && !_enabled && widget.scheduleName != null);
      if (closes && !PaneEmbed.of(context)) {
        Navigator.of(context).pop<void>();
        return;
      }
      await _load();
    } on PanelException catch (e) {
      await _session.handle(e);
      if (!mounted) return;
      if (e is ApiError && e.status == 409) {
        setState(() => _conflict = true);
      } else if (e is! SignedOut) {
        showErrorToast(context, e, retry: () => unawaited(_save()));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _leave() async {
    if (_dirty) {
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

  Future<void> _pickDestination() async {
    final t = I18nScope.of(context);
    final list = _destinations ?? [?_repo];
    final picked = await pickOption<String>(
      context,
      title: t.text('mobile.schedule.destination'),
      options: [
        for (final d in list)
          GpOption(
            value: d,
            title: d,
            icon: GpIcons.database,
            selected: d == _repo,
          ),
      ],
    );
    if (picked != null && mounted) setState(() => _repo = picked);
  }

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    final can = widget.can;
    final existing = _schedule;
    final loadError = _loadError;
    final canCreate = can(ServerActions.schedulesCreate);
    final canDelete = can(ServerActions.schedulesDelete);
    final canEdit = can(ServerActions.schedulesEdit);
    final canRetention = can(ServerActions.schedulesRetention);
    final canRetarget = can(ServerActions.schedulesRetarget);
    final canPause = existing == null
        ? canCreate
        : existing.at('spec.suspend').b
        ? can(ServerActions.schedulesResume)
        : can(ServerActions.schedulesPause);
    final fresh = existing == null;
    final anyEditable = fresh
        ? canCreate
        : canDelete || canEdit || canRetention || canRetarget || canPause;
    final noDestination =
        _destinations != null && _destinations!.isEmpty && !_snapshot;
    final switchEnabled = fresh
        ? canCreate && !noDestination
        : canDelete || !_enabled;
    final dirty = _loaded && _dirty;
    Widget body;
    if (!_loaded) {
      body = loadError != null
          ? GpErrorState(error: loadError, onRetry: () => unawaited(_load()))
          : GpListBody(children: const [GpListSkeleton()]);
    } else {
      final meaning = describeCron(t, _cron.text);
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
          ],
          if (noDestination && fresh)
            GpBanner(
              kind: GpBannerKind.warning,
              title: t.text('mobile.schedule.no_destination.title'),
              body: t.text('mobile.schedule.no_destination.body'),
            ),
          GpGroup(
            children: [
              GpSwitchRow(
                title: t.text('mobile.schedule.enabled'),
                subtitle: t.text('mobile.schedule.enabled_body'),
                value: _enabled,
                onChanged: switchEnabled
                    ? (v) => setState(() => _enabled = v)
                    : null,
              ),
            ],
          ),
          if (_enabled) ...[
            if (!_snapshot)
              GpSelectField(
                label: t.text('mobile.schedule.destination'),
                value: _repo,
                placeholder: t.text('mobile.schedule.destination_choose'),
                onPressed: (fresh ? canCreate : canRetarget)
                    ? () => unawaited(_pickDestination())
                    : null,
              ),
            GpTextField(
              label: t.text('mobile.schedule.cron'),
              controller: _cron,
              placeholder: '0 3 * * *',
              mono: true,
              enabled: fresh ? canCreate : canEdit,
              error: _cronError(),
              helper: meaning ?? t.text('mobile.schedule.cron_help'),
            ),
            GpTextField(
              label: t.text('mobile.schedule.keep_last'),
              controller: _keep,
              placeholder: '7',
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              enabled: fresh ? canCreate : canRetention,
              error: _keepError(),
              helper: t.text('mobile.schedule.keep_last_help'),
            ),
            GpGroup(
              children: [
                GpSwitchRow(
                  title: t.text('mobile.schedule.paused'),
                  subtitle: t.text('mobile.schedule.paused_body'),
                  value: _suspend,
                  onChanged: canPause
                      ? (v) => setState(() => _suspend = v)
                      : null,
                ),
              ],
            ),
          ],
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
        title: t.text('mobile.settings.section.schedules'),
        onBack: () => unawaited(_leave()),
        bottom: _loaded && anyEditable
            ? GpSaveBar(
                dirty: dirty,
                busy: _saving,
                onDiscard: () => setState(_reset),
                onSave: _valid && !_conflict ? () => unawaited(_save()) : null,
              )
            : null,
        body: body,
      ),
    );
  }
}
