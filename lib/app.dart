import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:home_widget/home_widget.dart';

import 'core/i18n/i18n.dart';
import 'core/i18n/language_catalog.dart';
import 'core/security/device_auth.dart';
import 'core/storage/app_settings.dart';
import 'core/storage/panel_store.dart';
import 'features/compat/compat_gate.dart';
import 'features/compat/panel_info_scope.dart';
import 'features/panels/add_panel_screen.dart';
import 'features/panels/current_panel.dart';
import 'features/panels/panels_controller.dart';
import 'features/panels/panels_scope.dart';
import 'features/home/home_shell.dart';
import 'features/lock/app_lock_controller.dart';
import 'features/lock/lock_screen.dart';
import 'features/settings/app_info.dart';
import 'features/settings/app_settings_controller.dart';
import 'features/settings/language_page.dart';
import 'features/session/session.dart';
import 'features/signin/sign_in_screen.dart';
import 'features/widgets/widget_background.dart';
import 'features/widgets/widget_link.dart';
import 'features/widgets/widget_storage.dart';
import 'features/widgets/widget_sync.dart';
import 'ui/i18n_scope.dart';
import 'ui/components/components.dart';
import 'ui/navigation.dart';
import 'ui/page.dart';
import 'ui/theme/accent.dart';
import 'ui/theme/theme.dart';

/// The product name, shown while the app starts. A name, not a message: it
/// is the same in every language.
const String productName = 'Gameplane';

/// Root of the Gameplane app. Built on the widgets library only (no
/// Material or Cupertino); light or dark follows the phone unless a mode
/// was chosen in Appearance.
///
/// Routing: no stored panel shows Add panel; a panel without a session
/// shows Sign in; else the shell (Home first, then Servers, Backups and
/// More). Screens pushed above the root are closed when the root changes
/// (signed in, signed out, panel switched or removed).
class GameplaneApp extends StatefulWidget {
  const GameplaneApp({super.key});

  @override
  State<GameplaneApp> createState() => _GameplaneAppState();
}

class _GameplaneAppState extends State<GameplaneApp>
    with WidgetsBindingObserver {
  final GlobalKey<NavigatorState> _navigator = GlobalKey<NavigatorState>();
  final PanelStore _store = PanelStore();
  late final PanelsController _panels = PanelsController(
    store: _store,
    current: CurrentPanelFile(),
    onServersSaved: () => unawaited(_publishWidgets()),
  );
  final HomeWidgetStorage _widgetStorage = HomeWidgetStorage();
  late final WidgetSync _widgets = WidgetSync(
    store: _store,
    storage: _widgetStorage,
  );
  final WidgetLinkController _links = WidgetLinkController();
  StreamSubscription<Uri?>? _widgetClicks;
  Future<void> _widgetWork = Future<void>.value();
  final AppSettingsController _settings = AppSettingsController(
    store: AppSettingsStore(),
  );
  late final AppLockController _lock = AppLockController(
    settings: _settings,
    auth: LocalDeviceAuth(),
  );
  final PanelInfoController _panelInfo = PanelInfoController();
  late final PanelSession _session = PanelSession(panels: _panels);
  final GpToastController _toast = GpToastController();
  Translator? _translator;
  AppInfo? _appInfo;
  String _rootKey = '';
  String _widgetKey = '';
  int _languageLoads = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _panels.addListener(_panelsChanged);
    _settings.addListener(_settingsChanged);
    _lock.addListener(_lockChanged);
    unawaited(_start());
  }

  Future<void> _start() async {
    final info = await AppInfo.load();
    await _settings.load(await bundledLanguages());
    final translator = await _loadTranslator(
      _settings.effectiveLanguage(phoneLanguageTags()),
    );
    await _lock.start();
    if (!mounted) return;
    setState(() {
      _appInfo = info;
      _translator = translator;
    });
    await _panels.load();
    unawaited(_startWidgets());
  }

  /// Home-screen widgets (FR-029 to FR-033): publish what is known, start the
  /// periodic refresh, refresh every panel once now, and listen for taps on a
  /// widget. Every step is best effort: a failure leaves the app as it is.
  Future<void> _startWidgets() async {
    // Taps first: a launch from a widget must not wait for the refresh.
    try {
      _openWidgetLink(await HomeWidget.initiallyLaunchedFromHomeWidget());
      _widgetClicks = HomeWidget.widgetClicked.listen(
        _openWidgetLink,
        onError: (Object _) {},
      );
    } on Object {
      // No widget plugin on this build: taps cannot arrive.
    }
    await _publishWidgets();
    await scheduleWidgetRefresh();
    unawaited(_refreshWidgets());
  }

  Future<void> _refreshWidgets() async {
    final translator = _translator;
    if (translator == null) return;
    try {
      await _widgets.refreshAll(translator: translator);
      await _panels.reloadFromStore();
    } on Object {
      // No widget refresh now; the periodic one tries again.
    }
  }

  /// Writes the snapshots from what the app holds, one run after the other.
  Future<void> _publishWidgets() {
    _widgetWork = _widgetWork.then((_) async {
      final translator = _translator;
      if (translator == null || _panels.rootView == RootView.loading) return;
      try {
        await _widgets.publish(
          panels: [for (final e in _panels.panels) e.connection],
          translator: translator,
        );
        // A removed panel leaves no widget choice (server names) behind.
        await _widgetStorage.removeChoicesOutside({
          for (final e in _panels.panels) e.id,
        });
      } on Object {
        // The widgets keep what they show; the next change writes again.
      }
    });
    return _widgetWork;
  }

  /// Opens what a tap on a widget (or a link from another app) names. A link
  /// whose panel, or whose server in the panel's known list, does not exist
  /// does nothing: no open screen is closed for it.
  void _openWidgetLink(Uri? uri) {
    final link = WidgetLink.parse(uri);
    if (link == null) return;
    final entry = _panels.panels.where((p) => p.id == link.panelId).firstOrNull;
    if (entry == null) return;
    final name = link.name;
    final conn = entry.connection;
    if (name != null &&
        entry.signedIn &&
        conn.serversFetchedAt != null &&
        !conn.servers.any(
          (s) =>
              s.name == name &&
              s.cluster == (link.cluster ?? '') &&
              s.namespace == (link.namespace ?? ''),
        )) {
      return;
    }
    unawaited(_showWidgetLink(link));
  }

  /// A tap on a widget: show the panel it belongs to, then its server (or
  /// the list). Screens above the root close first.
  Future<void> _showWidgetLink(WidgetLink link) async {
    _navigator.currentState?.popUntil((r) => r.isFirst);
    if (_panels.current?.id != link.panelId) {
      await _panels.select(link.panelId);
    }
    _links.open(link);
  }

  /// The settings or the phone's languages changed: load the pack of the
  /// language now in use when it is another one.
  void _settingsChanged() => unawaited(_reloadLanguage());

  @override
  void didChangeLocales(List<Locale>? locales) => unawaited(_reloadLanguage());

  Future<void> _reloadLanguage() async {
    final current = _translator;
    if (current == null) return;
    final tag = _settings.effectiveLanguage(phoneLanguageTags());
    if (tag == current.language) return;
    final load = ++_languageLoads;
    final translator = await _loadTranslator(tag);
    if (!mounted || load != _languageLoads) return;
    setState(() => _translator = translator);
    unawaited(_publishWidgets());
  }

  static Future<Translator> _loadTranslator(String language) async {
    try {
      return await Translator.load(language);
    } on Object {
      // No pack could be read: message ids fall back to themselves rather
      // than stopping the app.
      return Translator(
        language: referenceLanguage,
        packs: const {},
        reference: LanguagePack.parse(referenceLanguage, '{}'),
      );
    }
  }

  /// While the lock screen or the privacy cover is up nothing behind it may
  /// keep the keyboard (a command field, say), so the focus is dropped.
  void _lockChanged() {
    if (_lock.locked || _lock.covered) {
      FocusManager.instance.primaryFocus?.unfocus();
    }
  }

  /// The back button must not pop a screen hidden behind the lock.
  @override
  Future<bool> didPopRoute() async => _lock.locked || _lock.covered;

  void _panelsChanged() {
    _session.bind(
      _panels.rootView == RootView.servers ? _panels.current?.connection : null,
    );
    final key = _panels.rootKey;
    if (key != _rootKey) {
      _rootKey = key;
      _navigator.currentState?.popUntil((r) => r.isFirst);
    }
    // A panel signed in, signed out, added or removed: the widgets must
    // follow at once (a removed or signed-out panel shows no server data).
    // The root can stay the same (another panel is signed out or removed), so
    // the set of panels and their sign-in state is compared on its own.
    final widgetKey = [for (final e in _panels.panels) '${e.id}:${e.signedIn}']
        .join(',');
    if (widgetKey != _widgetKey) {
      _widgetKey = widgetKey;
      unawaited(_publishWidgets());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_widgetClicks?.cancel());
    _links.dispose();
    _panels.removeListener(_panelsChanged);
    _settings.removeListener(_settingsChanged);
    _lock.removeListener(_lockChanged);
    _panelInfo.dispose();
    _session.dispose();
    _toast.dispose();
    _lock.dispose();
    _settings.dispose();
    _panels.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => WidgetsApp(
    title: productName,
    color: GpColors.dark.accent,
    navigatorKey: _navigator,
    debugShowCheckedModeBanner: false,
    pageRouteBuilder: <T>(RouteSettings settings, WidgetBuilder builder) =>
        GpPageRoute<T>(builder: builder, settings: settings),
    home: const _Root(),
    builder: (context, navigator) => ListenableBuilder(
      listenable: Listenable.merge([_panels, _lock, _settings]),
      builder: (context, _) {
        final brightness = _settings.brightnessFor(
          MediaQuery.platformBrightnessOf(context),
        );
        var colors = GpColors.of(brightness);
        final accent = accentForBrightness(
          _panels.current?.connection.accentColors ?? const <int>[],
          brightness,
        );
        if (accent != null) colors = colors.withAccent(Color(accent));
        final translator = _translator;
        final info = _appInfo;
        final Widget child =
            translator == null || navigator == null || info == null
            ? const _Splash()
            : I18nScope(
                translator: translator,
                child: AppInfoScope(
                  info: info,
                  child: AppSettingsScope(
                    controller: _settings,
                    child: AppLockScope(
                      controller: _lock,
                      child: PanelInfoScope(
                        controller: _panelInfo,
                        child: PanelsScope(
                          controller: _panels,
                          child: WidgetLinkScope(
                            controller: _links,
                            child: Stack(
                              textDirection:
                                  Directionality.maybeOf(context) ??
                                  TextDirection.ltr,
                              children: [
                                Positioned.fill(
                                  child: ExcludeFocus(
                                    excluding: _lock.locked || _lock.covered,
                                    child: ExcludeSemantics(
                                      excluding: _lock.locked,
                                      child: SessionScope(
                                        session: _session,
                                        child: AppToastScope(
                                          controller: _toast,
                                          child: GpToastLayer(
                                            controller: _toast,
                                            bottomInset:
                                                96 +
                                                MediaQuery.paddingOf(context)
                                                    .bottom,
                                            child: navigator,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                if (_lock.locked)
                                  Positioned.fill(
                                    child: LockScreen(controller: _lock),
                                  )
                                else if (_lock.covered)
                                  const Positioned.fill(child: PrivacyCover()),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
        // Status bar icons follow the mode in use, not the phone's.
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: brightness == Brightness.dark
              ? SystemUiOverlayStyle.light
              : SystemUiOverlayStyle.dark,
          child: GpTheme(
            colors: colors,
            child: DefaultTextStyle(
              style: GpText.body.copyWith(color: colors.foreground),
              child: ColoredBox(color: colors.background, child: child),
            ),
          ),
        );
      },
    ),
  );
}

/// The root screen for the current panel state.
class _Root extends StatelessWidget {
  const _Root();

  @override
  Widget build(BuildContext context) {
    final panels = PanelsScope.of(context);
    final current = panels.current;
    return switch (panels.rootView) {
      RootView.loading => const _Splash(),
      RootView.addPanel => const AddPanelScreen(key: ValueKey('add')),
      RootView.signIn => SignInScreen(
        // The edge build's trusted certificate is part of the key: a newly
        // trusted one gets a new client.
        key: ValueKey(
          'signin:${current!.id}:${current.connection.trustedCertificate?.sha256}',
        ),
        address: current.connection.address,
        existing: current.connection,
        sessionEnded: panels.sessionEnded(current.id),
      ),
      RootView.servers => CompatGate(
        key: ValueKey(
          'compat:${current!.id}:${current.connection.trustedCertificate?.sha256}',
        ),
        connection: current.connection,
        child: HomeShell(
          key: ValueKey('servers:${current.id}'),
          connection: current.connection,
        ),
      ),
    };
  }
}

/// Shown while the language pack and the stored panels load: the product
/// name on the background colour.
class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ColoredBox(
      color: c.background,
      child: Center(
        child: Text(
          productName,
          textDirection: TextDirection.ltr,
          style: GpText.largeTitle.copyWith(color: c.foreground),
        ),
      ),
    );
  }
}
