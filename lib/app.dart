import 'dart:async';

import 'package:flutter/widgets.dart';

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
import 'features/signin/sign_in_screen.dart';
import 'ui/i18n_scope.dart';
import 'ui/navigation.dart';
import 'ui/theme/accent.dart';
import 'ui/theme/theme.dart';

/// The product name, shown while the app starts. A name, not a message: it
/// is the same in every language.
const String productName = 'Gameplane';

/// Root of the Gameplane app. Built on the widgets library only (no
/// Material or Cupertino); colours follow the system brightness.
///
/// Routing: no stored panel shows Add panel; a panel without a session
/// shows Sign in; else Servers. Screens pushed above the root are closed
/// when the root changes (signed in, signed out, panel switched or removed).
class GameplaneApp extends StatefulWidget {
  const GameplaneApp({super.key});

  @override
  State<GameplaneApp> createState() => _GameplaneAppState();
}

class _GameplaneAppState extends State<GameplaneApp>
    with WidgetsBindingObserver {
  final GlobalKey<NavigatorState> _navigator = GlobalKey<NavigatorState>();
  final PanelsController _panels = PanelsController(
    store: PanelStore(),
    current: CurrentPanelFile(),
  );
  final AppSettingsController _settings = AppSettingsController(
    store: AppSettingsStore(),
  );
  late final AppLockController _lock = AppLockController(
    settings: _settings,
    auth: LocalDeviceAuth(),
  );
  final PanelInfoController _panelInfo = PanelInfoController();
  Translator? _translator;
  AppInfo? _appInfo;
  String _rootKey = '';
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
    final key = _panels.rootKey;
    if (key != _rootKey) {
      _rootKey = key;
      _navigator.currentState?.popUntil((r) => r.isFirst);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _panels.removeListener(_panelsChanged);
    _settings.removeListener(_settingsChanged);
    _lock.removeListener(_lockChanged);
    _panelInfo.dispose();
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
      listenable: Listenable.merge([_panels, _lock]),
      builder: (context, _) {
        final brightness = MediaQuery.platformBrightnessOf(context);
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
                                    child: navigator,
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
              );
        return GpTheme(
          colors: colors,
          child: DefaultTextStyle(
            style: GpText.body.copyWith(color: colors.foreground),
            child: ColoredBox(color: colors.background, child: child),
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
        key: ValueKey('signin:${current!.id}'),
        address: current.connection.address,
        existing: current.connection,
        sessionEnded: panels.sessionEnded(current.id),
      ),
      RootView.servers => CompatGate(
        key: ValueKey('compat:${current!.id}'),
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
