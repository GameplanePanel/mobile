import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/widgets.dart';

import '../../core/api/client.dart';
import '../../core/api/errors.dart';
import '../../core/i18n/translator.dart';
import '../../ui/components/components.dart';
import '../../ui/format.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/navigation.dart';
import '../../ui/page.dart';
import '../session/session.dart';
import 'admin_common.dart';

GpTag _stateTag(Translator t, J z) {
  if (z['paused'].b) {
    return GpTag(label: t.text('mobile.dns.paused'), tone: GpTone.warning);
  }
  return switch (z['state'].s) {
    'Ready' => GpTag(label: t.text('mobile.dns.ready'), tone: GpTone.success),
    'Error' ||
    'Failed' => GpTag(label: t.text('mobile.dns.error'), tone: GpTone.danger),
    _ => GpTag(label: z['state'].os ?? t.text('mobile.clusters.unknown')),
  };
}

String _kindText(Translator t, J z) => t.text(
  'mobile.dns.kind.${z['kind'].s.toLowerCase()}',
  fallback: z['kind'].s,
);

/// The DNS providers a zone can be connected at, with the credential keys
/// each one needs (`dnsCredentialKeys` of the panel).
const Map<String, List<String>> _providerKeys = {
  'cloudflare': ['apiToken'],
  'hetzner': ['apiToken'],
  'ovh': ['endpoint', 'applicationKey', 'applicationSecret', 'consumerKey'],
  'rfc2136': ['server', 'tsigName', 'tsigAlgorithm', 'tsigSecret'],
};

/// Credential keys typed as passwords.
const Set<String> _secretKeys = {
  'apiToken',
  'applicationSecret',
  'consumerKey',
  'tsigSecret',
};

/// Record types an administrator may write.
const List<String> _recordTypes = [
  'A',
  'AAAA',
  'CNAME',
  'MX',
  'TXT',
  'SRV',
  'CAA',
  'NS',
];

final RegExp _zoneName = RegExp(
  r'^([a-z0-9]([-a-z0-9]{0,61}[a-z0-9])?)(\.[a-z0-9]([-a-z0-9]{0,61}[a-z0-9])?)+$',
);

/// "DNS zones" (`*` cluster-wide): the domains server names are published
/// under, with kind, cluster and state. The zones of every cluster where
/// the user holds `*` are listed (`GET /dns/zones?cluster=` per cluster,
/// each row taking the cluster asked); a cluster answering `404` or `501`
/// has no DNS part, and when every cluster does the page says DNS is not
/// installed. A zone opens its page; Add zone ([AddDnsZonePage]) connects
/// one at a provider or hosts it here.
class DnsZonesPage extends StatelessWidget {
  const DnsZonesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    final perms = SessionScope.of(context).perms;
    return LoadedPage(
      title: t.text('mobile.dns.title'),
      fetch: (c) => _loadZones(c, perms),
      fab: (context, data, reload) =>
          data == null || data['notEnabled'].b || rowsOf(data).isEmpty
          ? null
          : GpFab(
              icon: GpIcons.plus,
              label: t.text('mobile.dns.add'),
              onPressed: () => unawaited(_add(context, reload)),
            ),
      builder: (context, data, reload) {
        if (data['notEnabled'].b) {
          return GpListBody(
            top: 16,
            children: [
              GpEmptyState(
                icon: GpIcons.globe,
                title: t.text('mobile.dns.not_enabled.title'),
                body: t.text('mobile.dns.not_enabled.body'),
              ),
            ],
          );
        }
        final zones = rowsOf(data);
        final failed = data['failed'].strings;
        final warning = failed.isEmpty
            ? null
            : GpBanner(
                kind: GpBannerKind.warning,
                title: t.text(
                  'mobile.dns.clusters_failed',
                  args: {'list': failed.join(', ')},
                ),
              );
        if (zones.isEmpty) {
          return GpListBody(
            top: 16,
            onRefresh: reload,
            children: [
              ?warning,
              GpEmptyState(
                icon: GpIcons.globe,
                title: t.text('mobile.dns.empty.title'),
                body: t.text('mobile.dns.empty.body'),
                actionLabel: t.text('mobile.dns.add'),
                onAction: () => unawaited(_add(context, reload)),
              ),
            ],
          );
        }
        return GpListBody(
          fab: true,
          onRefresh: reload,
          children: [
            ?warning,
            GpGroup(
              children: [
                for (final z in zones)
                  GpListRow(
                    leading: const GpLeadingTile(icon: GpIcons.globe),
                    title: z['zone'].os ?? z['name'].s,
                    subtitle: [
                      _kindText(t, z),
                      ?z['provider'].os,
                      z['cluster'].s,
                    ].where((v) => v.isNotEmpty).join(' · '),
                    tag: _stateTag(t, z),
                    chevron: true,
                    onPressed: () => unawaited(_open(context, z, reload)),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }

  /// The zones of every cluster the user may manage DNS on, as one list
  /// (`items`), with the clusters that failed (`failed`), or
  /// `notEnabled` when no cluster has the DNS part.
  static Future<J> _loadZones(PanelClient c, Perms perms) async {
    var clusters = <String>['local'];
    try {
      clusters = [
        for (final x in rowsOf(await c.call('GET', '/clusters')))
          if (perms.inScope('*', cluster: x['name'].s)) x['name'].s,
      ];
    } on ApiError {
      // Only the panel's own cluster is asked.
    }
    final items = <Object?>[];
    final failed = <String>[];
    var disabled = 0;
    ApiError? firstError;
    Future<void> one(String cluster) async {
      try {
        final answer = await c.call(
          'GET',
          '/dns/zones',
          query: {'cluster': cluster},
        );
        for (final z in rowsOf(answer)) {
          // The cluster of a row is the one that was asked.
          items.add({...z.copy()! as Map<String, Object?>, 'cluster': cluster});
        }
      } on ApiError catch (e) {
        if (e.status == 404 || e.status == 501) {
          disabled++;
        } else {
          firstError ??= e;
          failed.add(cluster);
        }
      }
    }

    await Future.wait([for (final cluster in clusters) one(cluster)]);
    if (clusters.isNotEmpty && disabled == clusters.length) {
      return const J({'notEnabled': true});
    }
    final error = firstError;
    if (error != null && failed.length + disabled == clusters.length) {
      throw error;
    }
    return J({'items': items, 'failed': failed});
  }

  Future<void> _add(
    BuildContext context,
    Future<void> Function() reload,
  ) async {
    await pushScreen<void>(context, const AddDnsZonePage());
    await reload();
  }

  Future<void> _open(
    BuildContext context,
    J z,
    Future<void> Function() reload,
  ) async {
    await pushScreen<void>(context, DnsZonePage(zone: z));
    await reload();
  }
}

/// "Add zone" (`POST /dns/zones`): at a provider (Cloudflare, Hetzner, OVH
/// or RFC 2136, with that provider's credentials, stored as a secret) or
/// hosted here (the name servers and the SOA contact; the SOA timers take
/// common defaults), on one cluster, with a default TTL.
class AddDnsZonePage extends StatefulWidget {
  const AddDnsZonePage({super.key});

  @override
  State<AddDnsZonePage> createState() => _AddDnsZonePageState();
}

class _AddDnsZonePageState extends State<AddDnsZonePage> {
  final _zone = TextEditingController();
  final _ttl = TextEditingController(text: '300');
  final _nameservers = TextEditingController();
  final _contact = TextEditingController();
  final Map<String, TextEditingController> _creds = {
    for (final k in {for (final l in _providerKeys.values) ...l})
      k: TextEditingController(),
  };
  bool _hosted = false;
  String _provider = 'cloudflare';
  String? _cluster;
  List<String> _clusters = const [];
  bool _busy = false;
  Object? _error;

  List<TextEditingController> get _all => [
    _zone,
    _ttl,
    _nameservers,
    _contact,
    ..._creds.values,
  ];

  @override
  void initState() {
    super.initState();
    for (final c in _all) {
      c.addListener(_changed);
    }
    unawaited(_loadClusters());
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

  Future<void> _loadClusters() async {
    final session = SessionScope.read(context);
    try {
      final answer = await session.client.call('GET', '/clusters');
      if (!mounted) return;
      final names = [
        for (final c in rowsOf(answer))
          if (session.perms.inScope('*', cluster: c['name'].s)) c['name'].s,
      ];
      setState(() {
        _clusters = names;
        _cluster ??= names.contains('local')
            ? 'local'
            : (names.isEmpty ? null : names.first);
      });
    } on PanelException catch (e) {
      await session.handle(e);
    }
  }

  String get _zoneText =>
      _zone.text.trim().toLowerCase().replaceAll(RegExp(r'\.$'), '');

  List<String> get _nsList => [
    for (final n in _nameservers.text.split(RegExp(r'[,\s]+')))
      if (n.trim().isNotEmpty) n.trim(),
  ];

  int? get _ttlValue => int.tryParse(_ttl.text.trim());

  bool get _valid {
    final ttl = _ttlValue;
    if (!_zoneName.hasMatch(_zoneText)) return false;
    if (ttl == null || ttl < 60 || ttl > 86400) return false;
    if (_cluster == null) return false;
    if (_hosted) {
      return _nsList.isNotEmpty && _contact.text.trim().isNotEmpty;
    }
    return _providerKeys[_provider]!.every(
      (k) => _creds[k]!.text.trim().isNotEmpty,
    );
  }

  Future<void> _pickProvider() async {
    final t = I18nScope.of(context);
    final picked = await pickOption<String>(
      context,
      title: t.text('mobile.dns.provider'),
      options: [
        for (final p in _providerKeys.keys)
          GpOption(
            value: p,
            title: t.text('mobile.dns.providers.$p'),
            selected: p == _provider,
          ),
      ],
    );
    if (picked != null && mounted) setState(() => _provider = picked);
  }

  Future<void> _pickCluster() async {
    final t = I18nScope.of(context);
    final picked = await pickOption<String>(
      context,
      title: t.text('mobile.dns.cluster'),
      options: [
        for (final c in _clusters)
          GpOption(value: c, title: c, selected: c == _cluster),
      ],
    );
    if (picked != null && mounted) setState(() => _cluster = picked);
  }

  Future<void> _save() async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    final zone = _zoneText;
    final ns = _nsList;
    // An e-mail address is written in SOA form (hostmaster.example.org).
    final contact = _contact.text.trim().replaceFirst('@', '.');
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await session.client.call(
        'POST',
        '/dns/zones',
        body: {
          'zone': zone,
          'kind': _hosted ? 'Hosted' : 'Provider',
          'defaultTTL': _ttlValue,
          'clusters': [_cluster],
          if (!_hosted) ...{
            'provider': _provider,
            'credentials': {
              for (final k in _providerKeys[_provider]!)
                k: _creds[k]!.text.trim(),
            },
          },
          if (_hosted)
            'hosted': {
              'nameservers': ns,
              'soa': {
                'mname': ns.first,
                'rname': contact,
                'refresh': 3600,
                'retry': 600,
                'expire': 604800,
                'minimum': 300,
              },
            },
        },
      );
      if (!mounted) return;
      showToast(context, t.text('mobile.dns.added', args: {'name': zone}));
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
    final keys = _providerKeys[_provider]!;
    return GpPage(
      title: t.text('mobile.dns.add'),
      bottom: GpActionBar(
        children: [
          GpButton(
            label: t.text('mobile.dns.add'),
            busy: _busy,
            onPressed: _valid && !_busy ? () => unawaited(_save()) : null,
          ),
        ],
      ),
      body: GpListBody(
        top: 16,
        children: [
          if (error != null) GpErrorBanner(error: error),
          GpSegmented(
            labels: [
              t.text('mobile.dns.at_provider'),
              t.text('mobile.dns.host_here'),
            ],
            selected: _hosted ? 1 : 0,
            onSelected: (i) => setState(() => _hosted = i == 1),
          ),
          GpTextField(
            label: t.text('mobile.dns.zone'),
            controller: _zone,
            placeholder: 'example.org',
            mono: true,
            keyboardType: TextInputType.url,
            error: _zone.text.isEmpty || _zoneName.hasMatch(_zoneText)
                ? null
                : t.text('mobile.dns.zone_invalid'),
          ),
          if (!_hosted) ...[
            GpSelectField(
              label: t.text('mobile.dns.provider'),
              value: t.text('mobile.dns.providers.$_provider'),
              onPressed: () => unawaited(_pickProvider()),
            ),
            for (final k in keys)
              GpTextField(
                label: t.text('mobile.dns.cred.$k'),
                controller: _creds[k]!,
                placeholder: '',
                mono: true,
                obscureText: _secretKeys.contains(k),
                helper: k == keys.last
                    ? t.text('mobile.dns.secret_helper')
                    : null,
              ),
          ] else ...[
            GpTextField(
              label: t.text('mobile.dns.nameservers'),
              controller: _nameservers,
              placeholder: 'ns1.example.org, ns2.example.org',
              mono: true,
              helper: t.text('mobile.dns.nameservers_helper'),
            ),
            GpTextField(
              label: t.text('mobile.dns.contact'),
              controller: _contact,
              placeholder: 'hostmaster@example.org',
              mono: true,
              keyboardType: TextInputType.emailAddress,
              helper: t.text('mobile.dns.contact_helper'),
            ),
          ],
          GpSelectField(
            label: t.text('mobile.dns.cluster'),
            value: _cluster ?? '',
            placeholder: t.text('mobile.common.choose'),
            onPressed: () => unawaited(_pickCluster()),
          ),
          GpTextField(
            label: t.text('mobile.dns.default_ttl'),
            controller: _ttl,
            placeholder: '300',
            mono: true,
            keyboardType: TextInputType.number,
            helper: t.text('mobile.dns.ttl_helper'),
          ),
        ],
      ),
    );
  }
}

/// One zone: kind, cluster, TTL, last sync; Test (`POST
/// /dns/zones/{name}/test`), Pause or Resume (`PATCH` with `paused`), Edit
/// (`PATCH` the default TTL and, at a provider, new credentials) and
/// Disconnect (`DELETE`). Records (`GET /dns/zones/{name}/records`): each
/// with its owner; on a hosted zone Add record (`POST .../records`), an
/// administrator's own record edited (`PUT .../records/{id}`) or deleted,
/// and Import a zone file (`POST .../import`, the file as plain text).
/// Every call names the zone's cluster (`?cluster=`).
class DnsZonePage extends StatefulWidget {
  const DnsZonePage({required this.zone, super.key});

  final J zone;

  @override
  State<DnsZonePage> createState() => _DnsZonePageState();
}

class _DnsZonePageState extends State<DnsZonePage> {
  int _tab = 0;
  late J _zone = widget.zone;
  Loadable<J>? _records;

  String get _name => _zone['name'].s;
  String get _domain => _zone['zone'].os ?? _name;
  String get _path => '/dns/zones/${Uri.encodeComponent(_name)}';
  Map<String, String> get _query => {
    if (_zone['cluster'].s.isNotEmpty) 'cluster': _zone['cluster'].s,
  };
  bool get _hostedZone => _zone['kind'].s == 'Hosted';

  @override
  void dispose() {
    _records?.dispose();
    super.dispose();
  }

  Loadable<J> get _recordsLoad {
    final r = _records;
    if (r != null) return r;
    final session = SessionScope.read(context);
    final load = Loadable<J>(
      () => session.client.call('GET', '$_path/records', query: _query),
      session: session,
    );
    unawaited(load.load());
    return _records = load;
  }

  Future<void> _reloadZone() async {
    final session = SessionScope.read(context);
    try {
      final z = await session.client.call('GET', _path, query: _query);
      if (mounted) setState(() => _zone = z);
    } on PanelException catch (e) {
      await session.handle(e);
    }
  }

  Future<void> _test() async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    final done = await runCall(
      context,
      () => session.client.call('POST', '$_path/test', query: _query),
      success: t.text('mobile.dns.test_requested'),
    );
    if (done) await _reloadZone();
  }

  Future<void> _pause(bool paused) async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    final done = await runCall(
      context,
      () => session.client.call(
        'PATCH',
        _path,
        query: _query,
        body: {'paused': paused},
      ),
      success: t.text('mobile.settings.saved'),
    );
    if (done) await _reloadZone();
  }

  Future<void> _edit() async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    final provider = _zone['provider'].os;
    final keys = _providerKeys[provider] ?? const <String>[];
    final ttl = TextEditingController(text: '${_zone['defaultTTL'].i ?? 300}');
    final creds = {for (final k in keys) k: TextEditingController()};
    final all = [ttl, ...creds.values];
    bool credsGiven() => creds.values.any((c) => c.text.trim().isNotEmpty);
    try {
      final done = await showFormSheet<bool>(
        context,
        title: t.text('mobile.dns.edit_title', args: {'name': _domain}),
        submitLabel: t.text('mobile.common.save'),
        listen: all,
        canSubmit: () {
          final v = int.tryParse(ttl.text.trim());
          return v != null &&
              v >= 60 &&
              v <= 86400 &&
              (!credsGiven() ||
                  creds.values.every((c) => c.text.trim().isNotEmpty));
        },
        fields: (context, refresh) => [
          GpTextField(
            label: t.text('mobile.dns.default_ttl'),
            controller: ttl,
            placeholder: '300',
            mono: true,
            keyboardType: TextInputType.number,
            helper: t.text('mobile.dns.ttl_helper'),
          ),
          if (creds.isNotEmpty) ...[
            GpSectionLabel(t.text('mobile.dns.replace_credentials')),
            for (final e in creds.entries)
              GpTextField(
                label: t.text('mobile.dns.cred.${e.key}'),
                controller: e.value,
                placeholder: t.text('mobile.auth.secret_keep'),
                mono: true,
                obscureText: _secretKeys.contains(e.key),
              ),
          ],
        ],
        onSubmit: () async {
          await session.client.call(
            'PATCH',
            _path,
            query: _query,
            body: {
              'defaultTTL': int.parse(ttl.text.trim()),
              if (credsGiven())
                'credentials': {
                  for (final e in creds.entries) e.key: e.value.text.trim(),
                },
            },
          );
          return true;
        },
      );
      if (done == true && mounted) {
        showToast(context, t.text('mobile.settings.saved'));
        await _reloadZone();
      }
    } finally {
      for (final c in all) {
        c.dispose();
      }
    }
  }

  Future<void> _disconnect() async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    final ok = await showConfirmSheet(
      context,
      title: t.text('mobile.dns.disconnect_title', args: {'name': _domain}),
      body: t.text('mobile.dns.disconnect_body'),
      confirmLabel: t.text('mobile.dns.disconnect'),
    );
    if (!ok || !mounted) return;
    final done = await runCall(
      context,
      () => session.client.call('DELETE', _path, query: _query),
      success: t.text('mobile.dns.disconnected', args: {'name': _domain}),
    );
    if (done && mounted) Navigator.of(context).pop<void>();
  }

  /// A record name as typed ("www", "@" or a full name) made absolute.
  String _absolute(String typed) {
    final n = typed.trim().toLowerCase().replaceAll(RegExp(r'\.$'), '');
    if (n.isEmpty || n == '@') return _domain;
    if (n == _domain || n.endsWith('.$_domain')) return n;
    return '$n.$_domain';
  }

  /// A record name shown relative to the zone ("@" for the zone itself).
  String _relative(String name) {
    if (name == _domain) return '@';
    final suffix = '.$_domain';
    return name.endsWith(suffix)
        ? name.substring(0, name.length - suffix.length)
        : name;
  }

  Future<void> _editRecord(J? r) async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    var type = r?['type'].s ?? 'A';
    final name = TextEditingController(
      text: r == null ? '' : _relative(r['name'].s),
    );
    final values = TextEditingController(
      text: r == null ? '' : r['values'].strings.join('\n'),
    );
    final ttl = TextEditingController(
      text: '${r?['ttl'].i ?? _zone['defaultTTL'].i ?? 300}',
    );
    final all = [name, values, ttl];
    List<String> valueList() => [
      for (final v in values.text.split('\n'))
        if (v.trim().isNotEmpty) v.trim(),
    ];
    try {
      final done = await showFormSheet<bool>(
        context,
        title: t.text(
          r == null ? 'mobile.dns.add_record' : 'mobile.dns.edit_record',
        ),
        submitLabel: t.text('mobile.common.save'),
        listen: all,
        canSubmit: () {
          final v = int.tryParse(ttl.text.trim());
          return valueList().isNotEmpty && v != null && v >= 60 && v <= 86400;
        },
        fields: (context, refresh) => [
          GpSelectField(
            label: t.text('mobile.dns.record_type'),
            value: type,
            onPressed: () => unawaited(() async {
              final picked = await pickOption<String>(
                context,
                title: t.text('mobile.dns.record_type'),
                options: [
                  for (final k in _recordTypes)
                    GpOption(value: k, title: k, selected: k == type),
                ],
              );
              if (picked == null) return;
              type = picked;
              refresh();
            }()),
          ),
          GpTextField(
            label: t.text('mobile.dns.record_name'),
            controller: name,
            placeholder: 'www',
            mono: true,
            helper: t.text(
              'mobile.dns.record_name_helper',
              args: {'name': _absolute(name.text)},
            ),
          ),
          GpTextField(
            label: t.text('mobile.dns.record_values'),
            controller: values,
            placeholder: switch (type) {
              'A' => '203.0.113.50',
              'AAAA' => '2001:db8::1',
              'MX' => '10 mail.example.org',
              'SRV' => '0 5 25565 mc.example.org',
              'TXT' => '"v=spf1 -all"',
              'CAA' => '0 issue "letsencrypt.org"',
              _ => 'host.example.org',
            },
            mono: true,
            minLines: 1,
            maxLines: 6,
            helper: t.text('mobile.dns.record_values_helper'),
          ),
          GpTextField(
            label: 'TTL',
            controller: ttl,
            placeholder: '300',
            mono: true,
            keyboardType: TextInputType.number,
            helper: t.text('mobile.dns.ttl_helper'),
          ),
        ],
        onSubmit: () async {
          final body = {
            'name': _absolute(name.text),
            'type': type,
            'ttl': int.parse(ttl.text.trim()),
            'values': valueList(),
          };
          if (r == null) {
            await session.client.call(
              'POST',
              '$_path/records',
              query: _query,
              body: body,
            );
          } else {
            await session.client.call(
              'PUT',
              '$_path/records/${Uri.encodeComponent(r['id'].s)}',
              query: _query,
              body: body,
            );
          }
          return true;
        },
      );
      if (done == true && mounted) {
        showToast(context, t.text('mobile.settings.saved'));
        await _records?.load();
      }
    } finally {
      for (final c in all) {
        c.dispose();
      }
    }
  }

  Future<void> _recordActions(J r) async {
    final t = I18nScope.of(context);
    final picked = await showActionsSheet<String>(
      context,
      title: '${r['type'].s} ${_relative(r['name'].s)}',
      actions: [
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
      ],
    );
    if (picked == 'edit') await _editRecord(r);
    if (picked == 'delete') await _deleteRecord(r);
  }

  Future<void> _deleteRecord(J r) async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    final ok = await showConfirmSheet(
      context,
      title: t.text(
        'mobile.dns.delete_record_title',
        args: {'name': '${r['type'].s} ${r['name'].s}'},
      ),
      body: t.text('mobile.dns.delete_record_body'),
      confirmLabel: t.text('mobile.common.delete'),
    );
    if (!ok || !mounted) return;
    final done = await runCall(
      context,
      () => session.client.call(
        'DELETE',
        '$_path/records/${Uri.encodeComponent(r['id'].s)}',
        query: _query,
      ),
    );
    if (done) await _records?.load();
  }

  Future<void> _import() async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    final file = await openFile(
      acceptedTypeGroups: [
        XTypeGroup(
          label: t.text('mobile.dns.zone_files'),
          extensions: const ['zone', 'txt', 'db'],
        ),
      ],
    );
    if (file == null || !mounted) return;
    final size = await file.length();
    if (!mounted) return;
    final sure = await showConfirmSheet(
      context,
      title: t.text('mobile.dns.import_title', args: {'name': _domain}),
      body: t.text(
        'mobile.dns.import_body',
        args: {'file': file.name, 'size': formatBytes(size)},
      ),
      confirmLabel: t.text('mobile.dns.import'),
      confirmKind: GpButtonKind.primary,
    );
    if (!sure || !mounted) return;
    J? result;
    final ok = await runCall(context, () async {
      result = await session.client.sendStream(
        'POST',
        '$_path/import',
        body: file.openRead(),
        length: size,
        query: _query,
        contentType: 'text/plain',
      );
    });
    if (!ok) return;
    await _records?.load();
    final r = result;
    if (r == null || !mounted) return;
    final rejected = r['rejected'].list;
    final summary = t.text(
      'mobile.dns.imported',
      args: {
        'parsed': r['parsed'].i ?? 0,
        'ignored': r['ignored'].i ?? 0,
        'rejected': rejected.length,
      },
    );
    if (rejected.isEmpty) {
      showToast(context, summary);
      return;
    }
    await showGpSheet<void>(
      context,
      builder: (context) => GpScrollSheet(
        title: t.text('mobile.dns.import_done'),
        body: summary,
        children: [
          GpCodeBlock(
            text: [
              for (final x in rejected)
                '${x['line'].i ?? 0}: ${x['reason'].s}\n  ${x['text'].s}',
            ].join('\n'),
          ),
        ],
      ),
    );
  }

  Widget _overview(Translator t) {
    final z = _zone;
    final paused = z['paused'].b;
    final provider = z['provider'].os;
    return GpListBody(
      top: 16,
      onRefresh: _reloadZone,
      children: [
        if ((z['message'].os ?? '').isNotEmpty && z['state'].s != 'Ready')
          GpBanner(
            kind: GpBannerKind.error,
            title: t.text('mobile.dns.error'),
            body: z['message'].s,
          ),
        GpGroup(
          children: [
            GpInfoRow(
              label: t.text('mobile.dns.state'),
              value: _stateTag(t, z).label,
            ),
            GpInfoRow(
              label: t.text('mobile.dns.kind_label'),
              value: _kindText(t, z),
            ),
            if (provider != null) ...[
              GpInfoRow(
                label: t.text('mobile.dns.provider'),
                value: t.text(
                  'mobile.dns.providers.$provider',
                  fallback: provider,
                ),
              ),
              GpInfoRow(
                label: t.text('mobile.dns.credentials'),
                value: t.text(
                  z['credentialsSet'].b
                      ? 'mobile.dns.credentials_set'
                      : 'mobile.dns.credentials_missing',
                ),
              ),
            ],
            GpInfoRow(
              label: t.text('mobile.dns.cluster'),
              value: z['cluster'].s,
            ),
            GpInfoRow(label: 'TTL', value: '${z['defaultTTL'].i ?? 0} s'),
            GpInfoRow(
              label: t.text('mobile.dns.last_sync'),
              value: formatWhen(t, z['lastSyncTime'].time),
            ),
            GpInfoRow(
              label: t.text('mobile.dns.records'),
              value: '${z['ownedRecords'].i ?? 0}',
            ),
          ],
        ),
        GpButton(
          label: t.text('mobile.dns.test'),
          kind: GpButtonKind.secondary,
          onPressed: () => unawaited(_test()),
        ),
        GpButton(
          label: paused
              ? t.text('mobile.schedule.resume')
              : t.text('mobile.schedule.pause'),
          kind: GpButtonKind.secondary,
          onPressed: () => unawaited(_pause(!paused)),
        ),
        GpButton(
          label: t.text('mobile.common.edit'),
          kind: GpButtonKind.secondary,
          onPressed: () => unawaited(_edit()),
        ),
        GpButton(
          label: t.text('mobile.dns.disconnect'),
          kind: GpButtonKind.danger,
          onPressed: () => unawaited(_disconnect()),
        ),
      ],
    );
  }

  Widget _recordsTab(Translator t) => LoadView<J>(
    loadable: _recordsLoad,
    builder: (context, data) {
      final records = rowsOf(data, 'records');
      return GpListBody(
        top: 16,
        onRefresh: _recordsLoad.load,
        children: [
          if (records.isEmpty)
            GpEmptyState(
              icon: GpIcons.list,
              title: t.text('mobile.dns.no_records'),
              body: _hostedZone ? null : t.text('mobile.dns.provider_records'),
            )
          else
            GpGroup(
              children: [
                for (final r in records)
                  GpListRow(
                    title: _relative(r['name'].s),
                    subtitle: [
                      r['type'].s,
                      r['values'].strings.join(', '),
                      'TTL ${r['ttl'].i ?? 0}',
                      ?r['server'].os,
                    ].where((v) => v.isNotEmpty).join(' · '),
                    mono: true,
                    tag: r['owner'].s == 'admin'
                        ? GpTag(
                            label: t.text('mobile.dns.owner_admin'),
                            tone: GpTone.accent,
                          )
                        : GpTag(label: t.text('mobile.dns.owner_gameplane')),
                    onMore: r['owner'].s == 'admin'
                        ? () => unawaited(_recordActions(r))
                        : null,
                    moreLabel: r['name'].s,
                  ),
              ],
            ),
          if (_hostedZone) ...[
            GpButton(
              label: t.text('mobile.dns.add_record'),
              kind: GpButtonKind.secondary,
              onPressed: () => unawaited(_editRecord(null)),
            ),
            GpButton(
              label: t.text('mobile.dns.import_action'),
              kind: GpButtonKind.secondary,
              onPressed: () => unawaited(_import()),
            ),
          ],
        ],
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    return GpPage(
      title: _domain,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
            child: GpSegmented(
              labels: [t.text('mobile.dns.zone'), t.text('mobile.dns.records')],
              selected: _tab,
              onSelected: (i) => setState(() => _tab = i),
            ),
          ),
          Expanded(child: _tab == 0 ? _overview(t) : _recordsTab(t)),
        ],
      ),
    );
  }
}
