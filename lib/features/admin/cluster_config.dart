import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/api/client.dart';
import '../../core/api/errors.dart';
import '../../ui/components/components.dart';
import '../../ui/downloads.dart';
import '../../ui/format.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/navigation.dart';
import '../../ui/page.dart';
import '../session/session.dart';
import 'admin_common.dart';
import 'panel_settings_page.dart';

/// The Configuration tab of a cluster: storage (the game data storage
/// class fixed at install, from `GET /admin/config` `installTimeSettings`,
/// panel's own cluster with `config:read`), Download kubeconfig (`POST
/// /cluster/kubeconfig`, the panel's own cluster, `cluster:issueKubeconfig`
/// in the registration actions; a short-lived read-only file saved to the
/// phone), SFTP (`GET /clusters/{name}/sftp` when the user may see it),
/// Backup destinations (`destinations:read`) and Remove registration
/// (`cluster:remove`, not the panel's own cluster).
class ClusterConfigTab extends StatefulWidget {
  const ClusterConfigTab({
    required this.cluster,
    required this.onRemove,
    super.key,
  });

  final J cluster;
  final VoidCallback onRemove;

  @override
  State<ClusterConfigTab> createState() => _ClusterConfigTabState();
}

class _ClusterConfigTabState extends State<ClusterConfigTab> {
  String? _storageClass;
  bool? _clusterOps;

  String get _name => widget.cluster['name'].s;
  bool get _local => _name == 'local';
  List<String> get _actions => widget.cluster['registrationActions'].strings;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    if (!_local) return;
    final session = SessionScope.read(context);
    final client = session.client;
    try {
      final info = await client.call('GET', '/cluster/info');
      if (mounted) {
        setState(() => _clusterOps = info['clusterOps'].ob);
      }
    } on PanelException {
      // Without the info the download stays offered; the panel refuses it.
    }
    if (!session.perms.global('config:read')) return;
    try {
      final config = await client.call('GET', '/admin/config');
      if (mounted) {
        setState(
          () => _storageClass = config
              .at('installTimeSettings.gameDataStorageClass')
              .os,
        );
      }
    } on PanelException {
      // The storage row is left out.
    }
  }

  Future<void> _download() async {
    final client = SessionScope.read(context).client;
    await runDownload(
      context,
      'gameplane-kubeconfig.yaml',
      (out) => client.downloadTo('/cluster/kubeconfig', out, method: 'POST'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    final perms = SessionScope.of(context).perms;
    final canDownload =
        _actions.contains('cluster:issueKubeconfig') ||
        (_actions.isEmpty && perms.global('cluster:manage'));
    final canRemove = _actions.contains('cluster:remove') && !_local;
    return GpListBody(
      top: 16,
      onRefresh: _load,
      children: [
        if (_storageClass != null)
          GpGroup(
            children: [
              GpInfoRow(
                label: t.text('mobile.clusters.storage_class'),
                value: _storageClass!,
                mono: true,
              ),
            ],
          ),
        GpSectionLabel(t.text('mobile.clusters.access')),
        GpGroup(
          children: [
            GpRow(
              icon: GpIcons.download,
              title: t.text('mobile.clusters.kubeconfig_download'),
              chevron: false,
              onPressed: _local && canDownload && _clusterOps != false
                  ? () => unawaited(_download())
                  : null,
            ),
            if (perms.any('cluster:manage'))
              GpRow(
                icon: GpIcons.folder,
                title: t.text('mobile.sftp.title'),
                chevron: true,
                onPressed: () => unawaited(
                  pushScreen<void>(context, ClusterSftpPage(cluster: _name)),
                ),
              ),
            if (perms.any('destinations:read'))
              GpRow(
                icon: GpIcons.database,
                title: t.text('mobile.panel.section.destinations'),
                chevron: true,
                onPressed: () => unawaited(
                  pushScreen<void>(
                    context,
                    DestinationsPage(manage: perms.any('destinations:manage')),
                  ),
                ),
              ),
          ],
        ),
        Text(
          !_local
              ? t.text('mobile.clusters.kubeconfig_remote')
              : !canDownload
              ? t.text('mobile.clusters.kubeconfig_denied')
              : _clusterOps == false
              ? t.text('mobile.clusters.kubeconfig_disabled')
              : t.text('mobile.clusters.kubeconfig_body'),
        ),
        if (canRemove)
          GpButton(
            label: t.text('mobile.clusters.remove'),
            kind: GpButtonKind.danger,
            onPressed: widget.onRemove,
          ),
      ],
    );
  }
}

/// SFTP of one cluster (`GET /clusters/{name}/sftp`, the SFTP duties of
/// the user's role): the address and host key fingerprint the SFTP pod of
/// that cluster answers on (the panel's own cluster takes them from the
/// installation; a remote cluster's are edited here, `PUT`), and the
/// service tokens that pod signs in with: issue one (`POST
/// /clusters/{name}/sftp-token`, shown once, at most two at a time) and
/// revoke (`DELETE /clusters/{name}/sftp-token/{id}`). Turning SFTP on or
/// off is an installation setting.
class ClusterSftpPage extends StatelessWidget {
  const ClusterSftpPage({required this.cluster, super.key});

  final String cluster;

  String get _path => '/clusters/${Uri.encodeComponent(cluster)}';

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    return LoadedPage(
      title: t.text('mobile.clusters.sftp_title'),
      fetch: (c) => c.call('GET', '$_path/sftp'),
      builder: (context, data, reload) {
        final caps = data['capabilities'];
        final address = data['address'].os;
        final fp = data['hostKeyFingerprint'].os;
        final tokens = data['tokens'].list;
        return GpListBody(
          top: 16,
          onRefresh: reload,
          children: [
            if (caps['viewEndpoint'].b) ...[
              GpGroup(
                children: [
                  GpInfoRow(
                    label: t.text('mobile.sftp.address'),
                    value: address ?? t.text('mobile.clusters.sftp_off'),
                    mono: address != null,
                    copyLabel: t.text('mobile.common.copy'),
                    onCopy: address == null
                        ? null
                        : () => copyText(context, address),
                  ),
                  if (fp != null)
                    GpInfoRow(
                      label: t.text('mobile.sftp.host_key'),
                      value: fp,
                      mono: true,
                      copyLabel: t.text('mobile.common.copy'),
                      onCopy: () => copyText(context, fp),
                    ),
                ],
              ),
              if (caps['editEndpoint'].b)
                GpButton(
                  label: t.text('mobile.clusters.sftp_edit'),
                  kind: GpButtonKind.secondary,
                  onPressed: () =>
                      unawaited(_editEndpoint(context, data, reload)),
                )
              else if (data['local'].b)
                Text(t.text('mobile.clusters.sftp_local')),
            ],
            if (caps['viewTokens'].b) ...[
              GpSectionLabel(t.text('mobile.clusters.sftp_tokens')),
              GpGroup(
                children: [
                  for (final tok in tokens)
                    GpListRow(
                      leading: const GpLeadingTile(icon: GpIcons.key),
                      title: '${tok['prefix'].s}…',
                      mono: true,
                      subtitle: [
                        if (tok['createdAt'].time != null)
                          t.text(
                            'mobile.sftp.created',
                            args: {'when': formatDate(tok['createdAt'].time!)},
                          ),
                        if (tok['lastUsedAt'].time != null)
                          t.text(
                            'mobile.sftp.used',
                            args: {
                              'when': whenText(t, tok['lastUsedAt'].time!),
                            },
                          ),
                      ].join(' · '),
                      onMore: caps['revokeToken'].b
                          ? () => unawaited(_revoke(context, tok, reload))
                          : null,
                      moreLabel: tok['prefix'].s,
                    ),
                  if (caps['issueToken'].b && tokens.length < 2)
                    GpRow(
                      icon: GpIcons.plus,
                      title: t.text('mobile.clusters.sftp_issue'),
                      onPressed: () => unawaited(_issue(context, reload)),
                    ),
                ],
              ),
              Text(t.text('mobile.clusters.sftp_tokens_body')),
            ],
          ],
        );
      },
    );
  }

  Future<void> _editEndpoint(
    BuildContext context,
    J data,
    Future<void> Function() reload,
  ) async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    final address = TextEditingController(text: data['address'].os ?? '');
    final fp = TextEditingController(text: data['hostKeyFingerprint'].os ?? '');
    final done = await showFormSheet<bool>(
      context,
      title: t.text('mobile.clusters.sftp_edit'),
      submitLabel: t.text('mobile.common.save'),
      listen: [address, fp],
      canSubmit: () =>
          address.text.trim().isNotEmpty &&
          fp.text.trim().startsWith('SHA256:'),
      fields: (context, refresh) => [
        GpTextField(
          label: t.text('mobile.sftp.address'),
          controller: address,
          placeholder: 'sftp.example.net:2222',
          mono: true,
        ),
        GpTextField(
          label: t.text('mobile.sftp.host_key'),
          controller: fp,
          placeholder: 'SHA256:…',
          helper: t.text('mobile.clusters.sftp_fp_helper'),
          mono: true,
        ),
      ],
      onSubmit: () async {
        await session.client.call(
          'PUT',
          '$_path/sftp',
          body: {
            'address': address.text.trim(),
            'hostKeyFingerprint': fp.text.trim(),
          },
        );
        return true;
      },
    );
    address.dispose();
    fp.dispose();
    if (done == true) await reload();
  }

  Future<void> _issue(
    BuildContext context,
    Future<void> Function() reload,
  ) async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    String? token;
    // No Retry: it would issue a new token that is never shown.
    final ok = await runCall(context, () async {
      final answer = await session.client.call('POST', '$_path/sftp-token');
      token = answer['token'].os;
    }, retry: false);
    if (!ok || !context.mounted) return;
    final shown = token;
    if (shown != null) {
      await showGpSheet<void>(
        context,
        builder: (context) => GpScrollSheet(
          title: t.text('mobile.clusters.sftp_token_title'),
          body: t.text('mobile.clusters.sftp_token_body'),
          children: [
            GpCodeBlock(text: shown),
            const SizedBox(height: 16),
            GpButton(
              label: t.text('mobile.common.copy'),
              onPressed: () => copySecret(context, shown),
            ),
          ],
        ),
      );
    }
    await reload();
  }

  Future<void> _revoke(
    BuildContext context,
    J tok,
    Future<void> Function() reload,
  ) async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    final ok = await showConfirmSheet(
      context,
      title: t.text(
        'mobile.clusters.sftp_revoke_title',
        args: {'name': '${tok['prefix'].s}…'},
      ),
      body: t.text('mobile.clusters.sftp_revoke_body'),
      confirmLabel: t.text('mobile.share.revoke'),
    );
    if (!ok || !context.mounted) return;
    final done = await runCall(
      context,
      () => session.client.call(
        'DELETE',
        '$_path/sftp-token/${tok['id'].i ?? 0}',
      ),
    );
    if (done) await reload();
  }
}
