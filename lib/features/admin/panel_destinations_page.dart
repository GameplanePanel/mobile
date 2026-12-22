import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/api/client.dart';
import '../../core/validation/names.dart';
import '../../ui/components/components.dart';
import '../../ui/format.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/page.dart';
import '../session/session.dart';
import 'admin_common.dart';

/// Backup destinations (`GET /backup-destinations`): address, stored
/// secrets and creation; with `destinations:manage` Add
/// (`POST /backup-destinations` with name, restic address, repository
/// password and storage credentials as name/value pairs, the values hidden) and Delete (the
/// backups themselves stay).
class DestinationsPage extends StatelessWidget {
  const DestinationsPage({required this.manage, super.key});

  final bool manage;

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    return LoadedPage(
      title: t.text('mobile.panel.section.destinations'),
      fetch: (c) => c.call('GET', '/backup-destinations'),
      fab: (context, data, reload) => manage
          ? GpFab(
              label: t.text('mobile.destinations.add'),
              onPressed: () => unawaited(_add(context, reload)),
            )
          : null,
      builder: (context, data, reload) {
        final list = rowsOf(data);
        return GpListBody(
          onRefresh: reload,
          fab: manage,
          children: [
            if (list.isEmpty)
              GpEmptyState(
                icon: GpIcons.database,
                title: t.text('mobile.destinations.empty'),
              )
            else
              GpGroup(
                children: [
                  for (final d in list)
                    GpListRow(
                      leading: const GpLeadingTile(icon: GpIcons.database),
                      title: d['name'].s,
                      subtitle: [
                        d['url'].s,
                        if (d['createdAt'].time != null)
                          formatWhen(t, d['createdAt'].time),
                      ].join(' · '),
                      mono: true,
                      tag: d['hasPassword'].b
                          ? null
                          : GpTag(
                              label: t.text('mobile.destinations.no_password'),
                              tone: GpTone.warning,
                            ),
                      onMore: manage
                          ? () => unawaited(_delete(context, d, reload))
                          : null,
                      moreLabel: d['name'].s,
                    ),
                ],
              ),
          ],
        );
      },
    );
  }

  Future<void> _add(
    BuildContext context,
    Future<void> Function() reload,
  ) async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    final name = TextEditingController();
    final url = TextEditingController();
    final password = TextEditingController();
    // Storage credentials: name and hidden value per row.
    final creds = <(TextEditingController, TextEditingController)>[
      (TextEditingController(), TextEditingController()),
    ];
    final listen = <Listenable>[
      name,
      url,
      password,
      creds.first.$1,
      creds.first.$2,
    ];
    // A pair with only one side filled would be dropped.
    bool halfFilled((TextEditingController, TextEditingController) pair) =>
        pair.$1.text.trim().isEmpty != pair.$2.text.isEmpty;
    try {
      final ok = await showFormSheet<bool>(
        context,
        title: t.text('mobile.destinations.add'),
        submitLabel: t.text('mobile.destinations.add'),
        listen: listen,
        canSubmit: () =>
            !creds.any(halfFilled) &&
            isDnsLabel(name.text) &&
            url.text.trim().isNotEmpty &&
            password.text.isNotEmpty,
        fields: (context, refresh) => [
          GpTextField(
            label: t.text('mobile.destinations.name'),
            controller: name,
            placeholder: 'offsite',
          ),
          GpTextField(
            label: t.text('mobile.destinations.url'),
            controller: url,
            placeholder: 's3:https://s3.example.com/bucket',
            mono: true,
            helper: t.text('mobile.destinations.url_help'),
          ),
          GpTextField(
            label: t.text('mobile.destinations.password'),
            controller: password,
            placeholder: '',
            obscureText: true,
          ),
          GpSectionLabel(t.text('mobile.destinations.credentials')),
          for (final (i, (key, value)) in creds.indexed) ...[
            GpTextField(
              label: t.text('mobile.destinations.cred_name'),
              controller: key,
              placeholder: i == 0
                  ? 'AWS_ACCESS_KEY_ID'
                  : 'AWS_SECRET_ACCESS_KEY',
              mono: true,
            ),
            GpTextField(
              label: t.text('mobile.destinations.cred_value'),
              controller: value,
              placeholder: '',
              mono: true,
              obscureText: true,
              helper: i == creds.length - 1
                  ? t.text('mobile.destinations.credentials_help')
                  : null,
            ),
          ],
          GpButton(
            label: t.text('mobile.destinations.cred_add'),
            kind: GpButtonKind.secondary,
            onPressed: () {
              final pair = (TextEditingController(), TextEditingController());
              creds.add(pair);
              listen.addAll([pair.$1, pair.$2]);
              refresh();
            },
          ),
        ],
        onSubmit: () async {
          final credentials = <String, String>{
            for (final (key, value) in creds)
              if (key.text.trim().isNotEmpty && value.text.isNotEmpty)
                key.text.trim(): value.text,
          };
          await session.client.call(
            'POST',
            '/backup-destinations',
            body: {
              'name': name.text.trim(),
              'url': url.text.trim(),
              'password': password.text,
              if (credentials.isNotEmpty) 'credentials': credentials,
            },
          );
          return true;
        },
      );
      if (ok == true && context.mounted) {
        showToast(context, t.text('mobile.destinations.added'));
        await reload();
      }
    } finally {
      name.dispose();
      url.dispose();
      password.dispose();
      for (final (key, value) in creds) {
        key.dispose();
        value.dispose();
      }
    }
  }

  Future<void> _delete(
    BuildContext context,
    J d,
    Future<void> Function() reload,
  ) async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    final name = d['name'].s;
    final ok = await showConfirmSheet(
      context,
      title: t.text('mobile.destinations.delete_title', args: {'name': name}),
      body: t.text('mobile.destinations.delete_body'),
      confirmLabel: t.text('mobile.common.delete'),
    );
    if (!ok || !context.mounted) return;
    final done = await runCall(
      context,
      () => session.client.call(
        'DELETE',
        '/backup-destinations/${Uri.encodeComponent(name)}',
      ),
      success: t.text('mobile.destinations.deleted'),
    );
    if (done) await reload();
  }
}
