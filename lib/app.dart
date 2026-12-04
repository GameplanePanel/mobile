import 'dart:async';

import 'package:flutter/widgets.dart';

import 'core/i18n/i18n.dart';
import 'core/storage/panel_store.dart';
import 'features/panels/add_panel_screen.dart';
import 'features/panels/current_panel.dart';
import 'features/panels/panels_controller.dart';
import 'features/panels/panels_scope.dart';
import 'features/servers/servers_screen.dart';
import 'features/signin/sign_in_screen.dart';
import 'ui/i18n_scope.dart';
import 'ui/navigation.dart';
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

class _GameplaneAppState extends State<GameplaneApp> {
  final GlobalKey<NavigatorState> _navigator = GlobalKey<NavigatorState>();
  final PanelsController _panels = PanelsController(
    store: PanelStore(),
    current: CurrentPanelFile(),
  );
  Translator? _translator;
  String _rootKey = '';

  @override
  void initState() {
    super.initState();
    _panels.addListener(_panelsChanged);
    unawaited(_start());
  }

  Future<void> _start() async {
    final language = WidgetsBinding.instance.platformDispatcher.locale
        .toLanguageTag();
    final translator = await _loadTranslator(language);
    if (!mounted) return;
    setState(() => _translator = translator);
    await _panels.load();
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

  void _panelsChanged() {
    final key = _panels.rootKey;
    if (key != _rootKey) {
      _rootKey = key;
      _navigator.currentState?.popUntil((r) => r.isFirst);
    }
  }

  @override
  void dispose() {
    _panels.removeListener(_panelsChanged);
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
    builder: (context, navigator) {
      final colors = GpColors.of(MediaQuery.platformBrightnessOf(context));
      final translator = _translator;
      final Widget child = translator == null || navigator == null
          ? const _Splash()
          : I18nScope(
              translator: translator,
              child: PanelsScope(controller: _panels, child: navigator),
            );
      return GpTheme(
        colors: colors,
        child: DefaultTextStyle(
          style: GpText.body.copyWith(color: colors.foreground),
          child: ColoredBox(color: colors.background, child: child),
        ),
      );
    },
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
      RootView.servers => ServersScreen(
        key: ValueKey('servers:${current!.id}'),
        connection: current.connection,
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
