part of 'dns_page.dart';

/// "Add zone" (`POST /dns/zones`): at a provider (Cloudflare, Hetzner, OVH
/// or RFC 2136, with that provider's credentials, stored as a secret) or
/// hosted here (the name servers and the SOA contact; the SOA timers take
/// common defaults), on one cluster, with a default TTL.
class AddDnsZonePage extends StatefulWidget {
  const AddDnsZonePage({super.key});

  @override
  State<AddDnsZonePage> createState() => _AddDnsZonePageState();
}

class _AddDnsZonePageState extends State<AddDnsZonePage>
    with SubmitState<AddDnsZonePage> {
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
    await submit(() async {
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
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    final error = this.error;
    final keys = _providerKeys[_provider]!;
    return GpPage(
      title: t.text('mobile.dns.add'),
      bottom: GpActionBar(
        children: [
          GpButton(
            label: t.text('mobile.dns.add'),
            busy: busy,
            onPressed: _valid && !busy ? () => unawaited(_save()) : null,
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
