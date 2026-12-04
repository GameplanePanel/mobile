import 'package:flutter/widgets.dart';

/// Route of a full screen: slides in from the end edge.
class GpPageRoute<T> extends PageRouteBuilder<T> {
  GpPageRoute({required WidgetBuilder builder, super.settings})
    : super(
        pageBuilder: (context, animation, secondaryAnimation) =>
            builder(context),
        transitionDuration: const Duration(milliseconds: 280),
        reverseTransitionDuration: const Duration(milliseconds: 240),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          );
          return SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(1, 0),
              end: Offset.zero,
            ).animate(curved),
            textDirection: Directionality.of(context),
            child: child,
          );
        },
      );
}

/// Pushes [screen] as a full screen.
Future<T?> pushScreen<T>(BuildContext context, Widget screen) =>
    Navigator.of(context).push<T>(GpPageRoute<T>(builder: (_) => screen));
