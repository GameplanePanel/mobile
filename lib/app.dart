import 'package:flutter/widgets.dart';

/// Root of the Gameplane app.
///
/// Screens are built only from the approved design export (`mobile.fig`,
/// spec 047 task T022). Until that design exists this shows a single
/// placeholder and no other screen, built from the widgets library alone so
/// that no visual component set is chosen before the design is.
class GameplaneApp extends StatelessWidget {
  const GameplaneApp({super.key});

  static const Color _ink = Color(0xFF000000);

  @override
  Widget build(BuildContext context) {
    return WidgetsApp(
      title: 'Gameplane',
      color: _ink,
      builder: (context, _) => const Center(
        child: Text(
          'Gameplane',
          semanticsLabel: 'Gameplane',
          textDirection: TextDirection.ltr,
        ),
      ),
    );
  }
}
