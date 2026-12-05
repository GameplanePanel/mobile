import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';

import '../../core/api/client.dart';
import '../../core/i18n/translator.dart';
import '../../ui/components/components.dart';
import '../../ui/format.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/page.dart';
import '../admin/admin_common.dart';
import '../session/session.dart';

/// The lifetimes the panel accepts for an MCP token, in days.
const _lifetimes = [7, 30, 90, 365];

enum _TokenState { active, expired, revoked }

_TokenState _stateOf(J token) {
  if (!token['revokedAt'].isNull) return _TokenState.revoked;
  final expires = token['expiresAt'].time;
  if (expires != null && expires.isBefore(DateTime.now())) {
    return _TokenState.expired;
  }
  return _TokenState.active;
}

/// The MCP client configuration for [token] on the panel at [panelUrl],
/// the same snippet the dashboard gives.
String mcpClientConfig(String token, String panelUrl) =>
    const JsonEncoder.withIndent('  ').convert({
      'mcpServers': {
        'gameplane': {
          'command': 'docker',
          'args': [
            'run',
            '--rm',
            '-i',
            '-e',
            'GAMEPLANE_PANEL_URL',
            '-e',
            'GAMEPLANE_MCP_TOKEN',
            'ghcr.io/gameplanepanel/gameplane/mcp-server:edge',
            'serve',
          ],
          'env': {
            'GAMEPLANE_PANEL_URL': panelUrl,
            'GAMEPLANE_MCP_TOKEN': token,
          },
        },
      },
    });

/// "MCP tokens" (Your account, every signed-in user): personal tokens for
/// AI assistants (`GET /users/me/mcp-tokens`) with state, last use and
/// expiry. Create (`POST /users/me/mcp-tokens {name, expiresInDays}`, 7,
/// 30, 90 or 365 days) shows the token once with Copy and the client
/// configuration; Revoke is `DELETE /users/me/mcp-tokens/{id}`.
class McpTokensPage extends StatelessWidget {
  const McpTokensPage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    return LoadedPage(
      title: t.text('mobile.mcp.title'),
      fetch: (c) => c.call('GET', '/users/me/mcp-tokens'),
      action: (context, reload) => GpBarAction(
        icon: GpIcons.braces,
        label: t.text('mobile.mcp.how_to_connect'),
        onPressed: () => unawaited(_howToConnect(context, null)),
      ),
      fab: (context, data, reload) => data == null || rowsOf(data).isEmpty
          ? null
          : GpFab(
              icon: GpIcons.plus,
              label: t.text('mobile.mcp.create'),
              onPressed: () => unawaited(_create(context, reload)),
            ),
      builder: (context, data, reload) {
        final tokens = rowsOf(data);
        if (tokens.isEmpty) {
          return GpListBody(
            top: 16,
            onRefresh: reload,
            children: [
              GpEmptyState(
                icon: GpIcons.key,
                title: t.text('mobile.mcp.empty.title'),
                body: t.text('mobile.mcp.empty.body'),
                actionLabel: t.text('mobile.mcp.create'),
                onAction: () => unawaited(_create(context, reload)),
              ),
            ],
          );
        }
        return GpListBody(
          fab: true,
          onRefresh: reload,
          children: [
            Text(t.text('mobile.mcp.intro')),
            GpGroup(
              children: [for (final tok in tokens) _row(context, tok, reload)],
            ),
          ],
        );
      },
    );
  }

  Widget _row(BuildContext context, J tok, Future<void> Function() reload) {
    final t = I18nScope.of(context);
    final state = _stateOf(tok);
    final used = tok['lastUsedAt'].time;
    final expires = tok['expiresAt'].time;
    return GpListRow(
      leading: const GpLeadingTile(icon: GpIcons.key),
      title: tok['name'].s,
      subtitle: [
        if (tok['prefix'].os != null) '${tok['prefix'].s}…',
        used == null
            ? t.text('mobile.mcp.never_used')
            : t.text('mobile.mcp.used', args: {'when': whenText(t, used)}),
        if (expires != null && state == _TokenState.active)
          t.text('mobile.mcp.expires', args: {'date': formatDate(expires)}),
      ].join(' · '),
      tag: switch (state) {
        _TokenState.active => GpTag(
          label: t.text('mobile.share.state.active'),
          tone: GpTone.success,
        ),
        _TokenState.expired => GpTag(
          label: t.text('mobile.share.state.expired'),
          tone: GpTone.warning,
        ),
        _TokenState.revoked => GpTag(
          label: t.text('mobile.share.state.revoked'),
        ),
      },
      onMore: state == _TokenState.active
          ? () => unawaited(_revoke(context, tok, reload))
          : null,
      moreLabel: tok['name'].s,
    );
  }

  Future<void> _create(
    BuildContext context,
    Future<void> Function() reload,
  ) async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    final name = TextEditingController();
    var days = 30;
    final created = await showFormSheet<J>(
      context,
      title: t.text('mobile.mcp.create_title'),
      body: t.text('mobile.mcp.create_body'),
      submitLabel: t.text('mobile.mcp.create'),
      listen: [name],
      canSubmit: () {
        final n = name.text.trim().length;
        return n >= 1 && n <= 64;
      },
      fields: (context, refresh) => [
        GpTextField(
          label: t.text('mobile.mcp.name'),
          controller: name,
          placeholder: 'claude-desktop',
        ),
        GpSectionLabel(t.text('mobile.mcp.expiry')),
        GpGroup(
          children: [
            for (final d in _lifetimes)
              GpRow(
                title: t.text('mobile.share.days', args: {'n': d}),
                checked: d == days,
                onPressed: () {
                  days = d;
                  refresh();
                },
              ),
          ],
        ),
      ],
      onSubmit: () => session.client.call(
        'POST',
        '/users/me/mcp-tokens',
        body: {'name': name.text.trim(), 'expiresInDays': days},
      ),
    );
    name.dispose();
    if (created == null) return;
    final token = created['token'].os;
    // The token is shown once: show it first, reload the list after.
    if (token != null && context.mounted) {
      await _showToken(context, token);
    }
    await reload();
  }

  Future<void> _showToken(BuildContext context, String token) {
    final t = I18nScope.of(context);
    return showGpSheet<void>(
      context,
      builder: (context) => GpScrollSheet(
        title: t.text('mobile.mcp.created_title'),
        body: t.text('mobile.mcp.created_body'),
        children: [
          GpCodeBlock(text: token),
          const SizedBox(height: 16),
          GpButton(
            label: t.text('mobile.common.copy'),
            onPressed: () => copySecret(context, token),
          ),
          const SizedBox(height: 8),
          GpButton(
            label: t.text('mobile.mcp.how_to_connect'),
            kind: GpButtonKind.secondary,
            onPressed: () => unawaited(_howToConnect(context, token)),
          ),
        ],
      ),
    );
  }

  /// The client configuration to copy: with the new token when it was just
  /// made, otherwise with a placeholder for it.
  Future<void> _howToConnect(BuildContext context, String? token) {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    final panel = session.connection.address.replaceAll(RegExp(r'/+$'), '');
    final config = mcpClientConfig(
      token ?? t.text('mobile.mcp.token_placeholder'),
      panel,
    );
    return showGpSheet<void>(
      context,
      builder: (context) => GpScrollSheet(
        title: t.text('mobile.mcp.how_to_connect'),
        body: t.text('mobile.mcp.how_to_connect_body'),
        children: [
          GpCodeBlock(
            text: config,
            sensitive: token != null,
            copyLabel: t.text('mobile.common.copy'),
            onCopied: () => showToast(context, _copied(t)),
          ),
        ],
      ),
    );
  }

  static String _copied(Translator t) => t.text('mobile.common.copied');

  Future<void> _revoke(
    BuildContext context,
    J tok,
    Future<void> Function() reload,
  ) async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    final ok = await showConfirmSheet(
      context,
      title: t.text('mobile.mcp.revoke_title', args: {'name': tok['name'].s}),
      body: t.text('mobile.mcp.revoke_body'),
      confirmLabel: t.text('mobile.share.revoke'),
    );
    if (!ok || !context.mounted) return;
    final done = await runCall(
      context,
      () => session.client.call(
        'DELETE',
        '/users/me/mcp-tokens/${tok['id'].i ?? 0}',
      ),
      success: t.text('mobile.mcp.revoked', args: {'name': tok['name'].s}),
    );
    if (done) await reload();
  }
}
