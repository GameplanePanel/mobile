import 'package:flutter/widgets.dart';

import '../../core/api/client.dart';
import '../../core/api/errors.dart';
import '../../core/validation/names.dart';
import '../../ui/components/components.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/page.dart';
import '../create/config_fields.dart';
import '../servers/servers_controller.dart';
import '../session/session.dart';

/// What the ⋮ button of a server holds.
enum ServerMenuItem { run, clone, share }

/// The entries of the ⋮ button the user may use: Run an action with
/// `actions.run`; Clone server with the role permission `servers:write` in
/// the server's namespace (spec 039 has no action id for it, and the panel
/// checks again with `GET /servers/{name}/access/clone`); Share links with
/// [canShare].
List<ServerMenuItem> serverMenuItems({
  required PanelSession session,
  required ServerTarget target,
  required bool Function(String action) can,
  bool canShare = false,
}) => [
  if (can(ServerActions.actionsRun)) ServerMenuItem.run,
  if (session.perms.inScope(
    'servers:write',
    cluster: target.cluster,
    namespace: target.namespace,
  ))
    ServerMenuItem.clone,
  if (canShare) ServerMenuItem.share,
];

/// The sheet of the ⋮ button; completes with the chosen entry.
Future<ServerMenuItem?> showServerMenu(
  BuildContext context,
  List<ServerMenuItem> items,
) {
  final t = I18nScope.of(context);
  return showActionsSheet<ServerMenuItem>(
    context,
    title: t.text('mobile.server.menu.title'),
    actions: [
      for (final item in items)
        GpOption(
          value: item,
          title: t.text('mobile.server.menu.${item.name}'),
          subtitle: t.text('mobile.server.menu.${item.name}_body'),
          icon: switch (item) {
            ServerMenuItem.run => GpIcons.zap,
            ServerMenuItem.clone => GpIcons.copy,
            ServerMenuItem.share => GpIcons.share,
          },
        ),
    ],
  );
}

/// "Run an action": the quick actions the game module declares
/// (`spec.capabilities.actions` of `GET /servers/{name}/template`). An
/// action with inputs asks for them, one marked `confirm` asks first; then
/// `POST /servers/{name}/actions/run` with `{id, params}`.
Future<void> runServerAction(BuildContext context, ServerTarget target) async {
  final session = SessionScope.read(context);
  final t = I18nScope.of(context);
  List<J> actions;
  try {
    final template = await session.client.onServer(target, 'GET', '/template');
    actions = template.at('spec.capabilities.actions').list;
  } on PanelException catch (e) {
    await session.handle(e);
    if (context.mounted && e is! SignedOut) showErrorToast(context, e);
    return;
  }
  if (!context.mounted) return;
  if (actions.isEmpty) {
    showToast(context, t.text('mobile.server.run.none'));
    return;
  }
  final chosen = await showActionsSheet<J>(
    context,
    title: t.text('mobile.server.run.title'),
    body: t.text('mobile.server.run.body'),
    actions: [
      for (final a in actions)
        GpOption(
          value: a,
          title: a['displayName'].os ?? a['id'].s,
          subtitle: a['description'].os,
          danger: a['danger'].b,
        ),
    ],
  );
  if (chosen == null || !context.mounted) return;
  final name = chosen['displayName'].os ?? chosen['id'].s;
  final params = chosen['params'].list;
  Future<void> send(Map<String, String> values) => session.client.onServer(
    target,
    'POST',
    '/actions/run',
    body: {'id': chosen['id'].s, if (values.isNotEmpty) 'params': values},
  );
  final sent = t.text('mobile.server.run.sent', args: {'name': name});
  if (params.isEmpty) {
    if (chosen['confirm'].b || chosen['danger'].b) {
      final ok = await showConfirmSheet(
        context,
        title: t.text('mobile.server.run.confirm', args: {'name': name}),
        body: chosen['description'].os ?? '',
        confirmLabel: t.text('mobile.server.run.run'),
        confirmKind: chosen['danger'].b
            ? GpButtonKind.danger
            : GpButtonKind.primary,
      );
      if (!ok || !context.mounted) return;
    }
    await runCall(context, () => send(const {}), success: sent);
    return;
  }
  final values = <String, String>{
    for (final p in params) p['name'].s: p['default'].os ?? '',
  };
  final text = <String, TextEditingController>{
    for (final p in params)
      if (p['type'].s != 'enum' && p['type'].s != 'bool')
        p['name'].s: TextEditingController(text: p['default'].os ?? ''),
  };
  bool filled() {
    for (final p in params) {
      final key = p['name'].s;
      final v = text[key]?.text ?? values[key] ?? '';
      if (p['required'].b && v.trim().isEmpty) return false;
      if (p['type'].s == 'int' && v.isNotEmpty && int.tryParse(v) == null) {
        return false;
      }
    }
    return true;
  }

  try {
    final done = await showFormSheet<bool>(
      context,
      title: name,
      body: chosen['description'].os,
      submitLabel: t.text('mobile.server.run.run'),
      danger: chosen['danger'].b,
      listen: text.values.toList(),
      canSubmit: filled,
      fields: (context, refresh) => configFieldWidgets(
        context,
        fields: params,
        values: values,
        text: text,
        onChanged: (key, value) {
          values[key] = value;
          refresh();
        },
      ),
      onSubmit: () async {
        await send({
          for (final p in params)
            p['name'].s: (text[p['name'].s]?.text ?? values[p['name'].s] ?? '')
                .trim(),
        });
        return true;
      },
    );
    if (done == true && context.mounted) showToast(context, sent);
  } finally {
    for (final c in text.values) {
      c.dispose();
    }
  }
}

/// "Clone server": the name of the copy; the settings are copied, the
/// world is not. `GET /servers/{name}/access/clone?newName=` checks first,
/// then `POST /servers/{name}:clone` with `{newName, sourceGeneration}`.
/// Completes with the new name.
Future<String?> cloneServer(BuildContext context, ServerTarget target) async {
  final session = SessionScope.read(context);
  final t = I18nScope.of(context);
  final name = TextEditingController(text: '${target.name}-copy');
  try {
    final created = await showFormSheet<String>(
      context,
      title: t.text('mobile.server.clone.title', args: {'name': target.name}),
      body: t.text('mobile.server.clone.body'),
      submitLabel: t.text('mobile.server.clone.action'),
      listen: [name],
      canSubmit: () {
        final n = name.text.trim();
        return n.isNotEmpty &&
            n.length <= 63 &&
            isDnsLabel(n) &&
            n != target.name;
      },
      fields: (context, refresh) => [
        GpTextField(
          label: t.text('mobile.server.clone.name'),
          controller: name,
          placeholder: '${target.name}-copy',
          helper: t.text('mobile.create.name_helper'),
        ),
      ],
      onSubmit: () async {
        final newName = name.text.trim();
        final check = await session.client.onServer(
          target,
          'GET',
          '/access/clone',
          query: {'newName': newName},
        );
        if (check['permitted'].ob == false) {
          throw const ApiError(status: 403, id: 'server.generic.403');
        }
        await session.client.onServer(
          target,
          'POST',
          ':clone',
          body: {
            'newName': newName,
            'sourceGeneration': ?check['sourceGeneration'].i,
          },
        );
        return newName;
      },
    );
    if (created != null) ServersController.reloadOpen();
    if (created != null && context.mounted) {
      showToast(
        context,
        t.text('mobile.server.clone.done', args: {'name': created}),
      );
    }
    return created;
  } finally {
    name.dispose();
  }
}
