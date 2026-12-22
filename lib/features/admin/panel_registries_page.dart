part of 'panel_config_pages.dart';

/// Registries that need no key.
const List<String> _openRegistries = ['modrinth', 'thunderstore'];

/// Registries that need an API key (`registry.KeyedProviders`).
const List<String> _keyedRegistries = ['curseforge', 'steam', 'nexus'];

/// "Mod registries" (`GET /admin/config` `modRegistries.registries`): the
/// registries the Mods browser offers. Modrinth and Thunderstore are always
/// there; CurseForge, Steam and Nexus need a key: Set key writes it (`PUT
/// /admin/registries/{provider}/secret`) and saves the row with that
/// `configRef`; Remove key does the reverse. Share the CurseForge key with
/// servers (`GET|PUT /admin/registries/curseforge/share`) needs a key set
/// here (not one from the installation).
class ModRegistriesPage extends StatelessWidget {
  const ModRegistriesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    final perms = SessionScope.of(context).perms;
    final manage = sectionAllowed(perms, 'modRegistries', 'manage');
    final replace = sectionAllowed(perms, 'modRegistries', 'replaceCredential');
    final remove = sectionAllowed(perms, 'modRegistries', 'removeCredential');
    return LoadedPage(
      title: t.text('mobile.panel.section.modRegistries'),
      fetch: (c) async {
        final config = await c.call('GET', '/admin/config');
        Object? share;
        try {
          share = (await c.call(
            'GET',
            '/admin/registries/curseforge/share',
          )).raw;
        } on ApiError {
          // Not allowed or not available: the switch is left out.
        }
        return J({'config': config.raw, 'share': share});
      },
      builder: (context, data, reload) {
        final rows = data.at('config.modRegistries.registries').list;
        final share = data['share'];
        J? rowOf(String p) {
          for (final r in rows) {
            if (r['provider'].s == p) return r;
          }
          return null;
        }

        return GpListBody(
          top: 16,
          onRefresh: reload,
          children: [
            GpGroup(
              children: [
                for (final p in _openRegistries)
                  GpListRow(
                    leading: const GpLeadingTile(icon: GpIcons.puzzle),
                    title: t.text('mobile.registry.$p'),
                    subtitle: t.text('mobile.registries.always'),
                    tag: _onOff(t, true),
                  ),
                for (final p in _keyedRegistries)
                  () {
                    final row = rowOf(p);
                    final keyed = row != null && _hasCredential(row);
                    final fromInstall =
                        p == 'curseforge' &&
                        !keyed &&
                        share['keySource'].s == 'startup-flag';
                    return GpListRow(
                      leading: const GpLeadingTile(icon: GpIcons.puzzle),
                      title: t.text('mobile.registry.$p'),
                      subtitle: t.text(
                        keyed
                            ? 'mobile.registries.key_set'
                            : fromInstall
                            ? 'mobile.registries.key_install'
                            : 'mobile.registries.hidden',
                      ),
                      tag: keyed || fromInstall
                          ? _onOff(t, true)
                          : GpTag(
                              label: t.text('mobile.registries.no_key'),
                              tone: GpTone.warning,
                            ),
                      onMore: manage && (replace || (keyed && remove))
                          ? () => unawaited(
                              _actions(
                                context,
                                p,
                                keyed,
                                replace,
                                remove,
                                reload,
                              ),
                            )
                          : null,
                      moreLabel: t.text('mobile.registry.$p'),
                    );
                  }(),
              ],
            ),
            if (share.isMap)
              GpGroup(
                children: [
                  GpSwitchRow(
                    title: t.text('mobile.registries.share'),
                    subtitle: t.text(
                      share['managedKey'].b
                          ? 'mobile.registries.share_body'
                          : 'mobile.registries.share_needs_key',
                    ),
                    value: share['share'].b,
                    onChanged: manage && share['managedKey'].b
                        ? (v) => unawaited(() async {
                            final ok = await runCall(
                              context,
                              () => SessionScope.read(context).client.call(
                                'PUT',
                                '/admin/registries/curseforge/share',
                                body: {'share': v},
                              ),
                            );
                            if (ok) await reload();
                          }())
                        : null,
                  ),
                ],
              ),
            if (!manage)
              ReadOnlyNotice(
                title: t.text('mobile.settings.read_only.title'),
                body: t.text('mobile.settings.read_only.body'),
              ),
          ],
        );
      },
    );
  }

  Future<void> _actions(
    BuildContext context,
    String provider,
    bool keyed,
    bool replace,
    bool remove,
    Future<void> Function() reload,
  ) async {
    final t = I18nScope.of(context);
    final session = SessionScope.read(context);
    final label = t.text('mobile.registry.$provider');
    final picked = await showActionsSheet<String>(
      context,
      title: label,
      actions: [
        if (replace)
          GpOption(
            value: 'set',
            title: t.text(
              keyed
                  ? 'mobile.registries.replace_key'
                  : 'mobile.registries.set_key',
            ),
            icon: GpIcons.key,
          ),
        if (keyed && remove)
          GpOption(
            value: 'remove',
            title: t.text('mobile.registries.remove_key'),
            icon: GpIcons.trash,
            danger: true,
          ),
      ],
    );
    if (picked == null || !context.mounted) return;
    final path = '/admin/registries/${Uri.encodeComponent(provider)}/secret';
    if (picked == 'remove') {
      final sure = await showConfirmSheet(
        context,
        title: t.text('mobile.registries.remove_title', args: {'name': label}),
        body: t.text('mobile.registries.remove_body'),
        confirmLabel: t.text('mobile.registries.remove_key'),
      );
      if (!sure || !context.mounted) return;
      final ok = await runCall(context, () async {
        await _saveRows(
          session.client,
          'modRegistries',
          'registries',
          (rows) => [
            for (final r in rows)
              if (r['provider'] != provider) r,
          ],
        );
        try {
          await session.client.call('DELETE', path);
        } on ApiError {
          // Not a Secret the panel manages.
        }
      });
      if (ok) await reload();
      return;
    }
    final key = TextEditingController();
    try {
      final done = await showFormSheet<bool>(
        context,
        title: t.text('mobile.registries.key_title', args: {'name': label}),
        body: t.text('mobile.registries.key_body'),
        submitLabel: t.text('mobile.common.save'),
        listen: [key],
        canSubmit: () => key.text.trim().isNotEmpty,
        fields: (context, refresh) => [
          GpTextField(
            label: t.text('mobile.registries.api_key'),
            controller: key,
            placeholder: '',
            obscureText: true,
            mono: true,
          ),
        ],
        onSubmit: () async {
          final answer = await session.client.call(
            'PUT',
            path,
            body: {'apiKey': key.text.trim()},
          );
          final ref = answer['name'].s;
          await _saveRows(
            session.client,
            'modRegistries',
            'registries',
            (rows) => [
              for (final r in rows)
                if (r['provider'] != provider) r,
              {'provider': provider, 'configRef': ref},
            ],
          );
          return true;
        },
      );
      if (done == true && context.mounted) {
        showToast(context, t.text('mobile.registries.key_saved'));
        await reload();
      }
    } finally {
      key.dispose();
    }
  }
}
