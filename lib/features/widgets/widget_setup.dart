import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:home_widget/home_widget.dart';

import '../../core/api/client.dart';
import '../../core/i18n/translator.dart';
import '../../core/security/device_auth.dart';
import '../../core/storage/app_settings.dart';
import '../../core/storage/panel_connection.dart';
import '../../core/storage/panel_store.dart';
import '../../ui/components/components.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/navigation.dart';
import '../../ui/theme/theme.dart';
import '../lock/lock_screen.dart';
import '../servers/server_item.dart';
import 'widget_background.dart';
import 'widget_storage.dart';
import 'widget_sync.dart';

/// What the Android widget picker asked for: the `appWidgetId` of the widget
/// being added, when this launch is its configuration screen; null for a
/// normal start and on iOS (the iOS "Edit Widget" sheet is drawn by the
/// system from the choices the widget extension offers).
Future<int?> widgetSetupRequest() async {
  if (!Platform.isAndroid) return null;
  try {
    final id = await HomeWidget.initiallyLaunchedFromHomeWidgetConfigure();
    return id == null ? null : int.tryParse(id);
  } on Object {
    return null;
  }
}

/// Root of the Android configuration screen of a home-screen widget
/// ("Widget setup" of `mobile.fig`): its own small app, started by the
/// system in a separate activity so the real app is not opened.
class WidgetSetupApp extends StatefulWidget {
  const WidgetSetupApp({required this.appWidgetId, super.key});

  final int appWidgetId;

  @override
  State<WidgetSetupApp> createState() => _WidgetSetupAppState();
}

class _WidgetSetupAppState extends State<WidgetSetupApp> {
  Translator? _translator;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final translator = await loadWidgetTranslator();
    if (!mounted) return;
    setState(() => _translator = translator);
  }

  @override
  Widget build(BuildContext context) => WidgetsApp(
    title: 'Gameplane',
    color: GpColors.dark.accent,
    debugShowCheckedModeBanner: false,
    pageRouteBuilder: <T>(RouteSettings settings, WidgetBuilder builder) =>
        GpPageRoute<T>(builder: builder, settings: settings),
    home: WidgetSetupScreen(appWidgetId: widget.appWidgetId),
    builder: (context, navigator) {
      final colors = GpColors.of(MediaQuery.platformBrightnessOf(context));
      final translator = _translator;
      return GpTheme(
        colors: colors,
        child: DefaultTextStyle(
          style: GpText.body.copyWith(color: colors.foreground),
          child: ColoredBox(
            color: colors.background,
            child: translator == null || navigator == null
                ? const SizedBox.expand()
                : I18nScope(translator: translator, child: navigator),
          ),
        ),
      );
    },
  );
}

/// One panel on the setup screen.
class _PanelChoice {
  const _PanelChoice({required this.connection, required this.signedIn});

  final PanelConnection connection;
  final bool signedIn;
}

/// What the widget shows: the user's list, or one server.
class _Pick {
  const _Pick.list() : cluster = null, namespace = null, name = null;
  const _Pick.server(
    String this.cluster,
    String this.namespace,
    String this.name,
  );

  final String? cluster;
  final String? namespace;
  final String? name;

  bool get isList => name == null;

  bool matches(CachedServer s) =>
      !isList &&
      s.cluster == cluster &&
      s.namespace == namespace &&
      s.name == name;
}

/// Choose the panel, then one server or "My servers" (FR-029). With app lock
/// on, adding asks the user to confirm that the widget shows names and state
/// without unlocking (FR-012, User Story 7 scenario 6). Nothing here runs an
/// action on a server (FR-033).
class WidgetSetupScreen extends StatefulWidget {
  const WidgetSetupScreen({
    required this.appWidgetId,
    this.store,
    this.storage,
    this.auth,
    super.key,
  });

  final int appWidgetId;
  final PanelStore? store;
  final WidgetStorage? storage;
  final DeviceAuth? auth;

  @override
  State<WidgetSetupScreen> createState() => _WidgetSetupScreenState();
}

class _WidgetSetupScreenState extends State<WidgetSetupScreen> {
  static const MethodChannel _channel = MethodChannel(
    'io.gameplane.gameplane/widget_setup',
  );

  late final PanelStore _store = widget.store ?? PanelStore();
  late final WidgetStorage _storage = widget.storage ?? HomeWidgetStorage();
  late final DeviceAuth _auth = widget.auth ?? LocalDeviceAuth();

  bool _loaded = false;

  /// App lock is on and the phone unlock was not given: no panel or account
  /// name is shown and no panel is asked for its servers.
  bool _locked = false;
  bool _lockOn = false;
  bool _adding = false;
  List<_PanelChoice> _panels = const [];
  String? _panelId;
  _Pick? _pick;

  /// Which widget is being set up: "server" (one server), "servers" (My
  /// servers), or null when the system does not say (both are offered).
  String? _kind;
  bool get _serversOnly => _kind == 'servers';
  bool get _serverOnly => _kind == 'server';

  /// Servers read from the panel in this screen, with the time of the read.
  final Map<String, (List<CachedServer>, DateTime)> _fresh = {};
  final Set<String> _loading = <String>{};
  final Set<String> _failed = <String>{};

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      _kind = await _channel.invokeMethod<String>('widgetKind', {
        'appWidgetId': widget.appWidgetId,
      });
    } on Object {
      // An older host or a test: both choices are offered.
      _kind = null;
    }
    var lockOn = false;
    try {
      lockOn = (await AppSettingsStore().read()).appLock;
    } on Object {
      // Unreadable settings: the lock is assumed on rather than skipped.
      lockOn = true;
    }
    if (!mounted) return;
    if (lockOn) {
      // App lock is on: the setup shows panel and account names and reads
      // servers, so it asks for the phone unlock first (FR-012).
      final outcome = await _auth.authenticate(unlockPrompt(context));
      if (!mounted) return;
      if (outcome != AuthOutcome.success &&
          outcome != AuthOutcome.noScreenLock) {
        setState(() {
          _locked = true;
          _lockOn = true;
          _loaded = true;
        });
        return;
      }
    }
    var panels = const <_PanelChoice>[];
    try {
      final list = await _store.list();
      panels = [
        for (final conn in list)
          _PanelChoice(
            connection: conn,
            signedIn: await _store.session(conn.panelId) != null,
          ),
      ];
    } on Object {
      // No panel can be read: the screen says to sign in first.
    }
    if (!mounted) return;
    final first = panels.where((p) => p.signedIn).firstOrNull;
    setState(() {
      _panels = panels;
      _lockOn = lockOn;
      _locked = false;
      _loaded = true;
    });
    if (first != null) await _choosePanel(first.connection.panelId);
  }

  void _unlockAgain() {
    setState(() {
      _loaded = false;
      _locked = false;
    });
    unawaited(_load());
  }

  PanelConnection? get _panel => _panels
      .where((p) => p.connection.panelId == _panelId)
      .firstOrNull
      ?.connection;

  List<CachedServer> get _servers {
    final conn = _panel;
    if (conn == null) return const [];
    return _fresh[conn.panelId]?.$1 ?? conn.servers;
  }

  Future<void> _choosePanel(String id) async {
    if (id == _panelId) return;
    setState(() {
      _panelId = id;
      _pick = null;
    });
    _defaultPick();
    final conn = _panel;
    if (conn == null || _fresh.containsKey(id)) return;
    setState(() {
      _loading.add(id);
      _failed.remove(id);
    });
    final client = PanelClient.forPanel(_store, conn);
    try {
      final fleet = await client.fleetServers();
      final servers = [
        for (final s in fleet.items) ServerItem.fromFleet(s).toCache(),
      ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      _fresh[id] = (servers, DateTime.now());
    } on Object {
      if (mounted) setState(() => _failed.add(id));
    } finally {
      client.close();
      if (mounted) setState(() => _loading.remove(id));
    }
    if (_panelId == id) _defaultPick();
  }

  /// My servers is chosen for that widget; otherwise the first server is
  /// chosen until the user picks something else (the Server widget has no
  /// choice until a server is listed).
  void _defaultPick() {
    if (_pick != null || !mounted) return;
    if (_serversOnly) {
      setState(() => _pick = const _Pick.list());
      return;
    }
    final first = _servers.firstOrNull;
    if (first == null && _serverOnly) return;
    setState(
      () => _pick = first == null
          ? const _Pick.list()
          : _Pick.server(first.cluster, first.namespace, first.name),
    );
  }

  void _cancel() {
    unawaited(SystemNavigator.pop());
  }

  Future<void> _openApp() async {
    try {
      await _channel.invokeMethod<void>('openApp');
    } on Object {
      _cancel();
    }
  }

  Future<void> _add() async {
    final conn = _panel;
    final pick = _pick;
    if (_adding || conn == null || pick == null) return;
    final translator = I18nScope.of(context);
    if (_lockOn) {
      final confirmed = await showGpSheet<bool>(
        context,
        builder: (_) => const _LockNotice(),
      );
      if (confirmed != true || !mounted) return;
    }
    setState(() => _adding = true);
    try {
      final fresh = _fresh[conn.panelId];
      if (fresh != null) {
        // The list just read keeps the widget from starting empty.
        try {
          final current = await _store.get(conn.panelId);
          if (current != null) {
            await _store.update(
              current.copyWith(servers: fresh.$1, serversFetchedAt: fresh.$2),
            );
          }
        } on Object {
          // The widget then shows the older list until its first refresh.
        }
      }
      await _storage.write(
        WidgetKeys.config(widget.appWidgetId),
        jsonEncode(<String, Object?>{
          'panelId': conn.panelId,
          'kind': pick.isList ? 'servers' : 'server',
          'cluster': pick.cluster,
          'namespace': pick.namespace,
          'name': pick.name,
        }),
      );
      final conns = await _store.list();
      await WidgetSync(
        store: _store,
        storage: _storage,
      ).publish(panels: conns, translator: translator);
      await scheduleWidgetRefresh();
      await HomeWidget.finishHomeWidgetConfigure();
    } on Object {
      if (mounted) setState(() => _adding = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final topBar = GpTopBar.compact(
      title: context.t(
        _serversOnly
            ? 'mobile.widget.setup.title_servers'
            : 'mobile.widget.setup.title',
      ),
      leading: GpBarAction(
        icon: GpIcons.close,
        label: context.t('mobile.common.close'),
        onPressed: _cancel,
      ),
    );
    if (!_loaded) {
      return GpScreen(topBar: topBar, body: const SizedBox.expand());
    }
    if (_locked) {
      return GpScreen(
        topBar: topBar,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: GpEmptyState(
              icon: GpIcons.lock,
              title: context.t('mobile.lock.title'),
              body: context.t('mobile.lock.body'),
              actionLabel: context.t('mobile.lock.unlock'),
              onAction: _unlockAgain,
            ),
          ),
        ),
      );
    }
    if (!_panels.any((p) => p.signedIn)) {
      return GpScreen(
        topBar: topBar,
        body: ListView(
          padding: const EdgeInsets.fromLTRB(24, 116, 24, 24),
          children: [
            GpEmptyState(
              icon: GpIcons.lock,
              title: context.t('mobile.widget.setup.signed_out.title'),
              body: context.t('mobile.widget.setup.signed_out.body'),
            ),
            const SizedBox(height: 12),
            GpButton(
              label: context.t('mobile.widget.setup.signed_out.open'),
              onPressed: () => unawaited(_openApp()),
            ),
          ],
        ),
      );
    }
    final id = _panelId;
    final loading = id != null && _loading.contains(id);
    final servers = _servers;
    return GpScreen(
      topBar: topBar,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        children: [
          GpSectionLabel(context.t('mobile.widget.setup.panel')),
          GpGroup(
            children: [
              for (final p in _panels)
                GpRow(
                  icon: GpIcons.shield,
                  title: p.connection.instanceName,
                  subtitle: p.signedIn
                      ? context.t('mobile.panels.signed_in_as', {
                          'account': p.connection.accountName,
                        })
                      : context.t('mobile.widget.setup.not_signed_in'),
                  checked: p.connection.panelId == _panelId,
                  onPressed: p.signedIn
                      ? () => unawaited(_choosePanel(p.connection.panelId))
                      : null,
                ),
            ],
          ),
          if (!_serversOnly) ...[
            const SizedBox(height: 12),
            GpSectionLabel(context.t('mobile.widget.setup.show')),
            GpGroup(
              children: [
                if (!_serverOnly)
                  GpRow(
                    icon: GpIcons.layers,
                    title: context.t('mobile.widget.setup.my_servers'),
                    subtitle: context.t('mobile.widget.setup.my_servers_body'),
                    checked: _pick?.isList ?? false,
                    onPressed: () => setState(() => _pick = const _Pick.list()),
                  ),
                for (final s in servers)
                  GpRow(
                    icon: GpIcons.server,
                    title: s.name,
                    subtitle: gameLabel(s.game ?? ''),
                    checked: _pick?.matches(s) ?? false,
                    onPressed: () => setState(
                      () =>
                          _pick = _Pick.server(s.cluster, s.namespace, s.name),
                    ),
                  ),
              ],
            ),
            if (loading && servers.isEmpty) ...[
              const SizedBox(height: 12),
              Semantics(
                label: context.t('mobile.widget.setup.loading'),
                child: const GpSkeleton(height: 56, radius: 12),
              ),
            ],
            if (id != null && _failed.contains(id) && servers.isEmpty) ...[
              const SizedBox(height: 12),
              Text(
                context.t('mobile.widget.setup.cannot_load'),
                style: GpText.bodySmall.copyWith(color: context.colors.muted),
              ),
            ],
          ],
        ],
      ),
      bottomBar: GpActionBar(
        separator: true,
        children: [
          GpButton(
            label: context.t('mobile.widget.setup.add'),
            busy: _adding,
            onPressed: _pick == null ? null : () => unawaited(_add()),
          ),
        ],
      ),
    );
  }
}

/// The notice before adding a widget while app lock is on: the widget shows
/// names and state without unlocking the app ("Widget setup / App lock
/// notice" of `mobile.fig`). Pops `true` on Add widget.
class _LockNotice extends StatelessWidget {
  const _LockNotice();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return GpSheetFrame(
      children: [
        Semantics(
          header: true,
          child: Text(
            context.t('mobile.widget.setup.lock.title'),
            style: GpText.sheetTitle.copyWith(color: c.foreground),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          context.t('mobile.widget.setup.lock.body'),
          style: GpText.bodySmall.copyWith(color: c.muted),
        ),
        const SizedBox(height: 28),
        GpButton(
          label: context.t('mobile.widget.setup.add'),
          onPressed: () => Navigator.of(context).pop(true),
        ),
        const SizedBox(height: 12),
        GpButton(
          label: context.t('mobile.common.cancel'),
          kind: GpButtonKind.secondary,
          onPressed: () => Navigator.of(context).pop(false),
        ),
      ],
    );
  }
}
