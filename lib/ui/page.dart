import 'dart:async';

import 'package:flutter/widgets.dart';

import 'components/components.dart';
import 'i18n_scope.dart';

export 'calls.dart';
export 'form_sheet.dart';
export 'list_body.dart';
export 'loadable.dart';

/// Marks a page shown beside a list on a wide screen (the open page of More
/// or of a server's Settings): it has no back button.
class PaneEmbed extends InheritedWidget {
  const PaneEmbed({required super.child, super.key});

  static bool of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<PaneEmbed>() != null;

  @override
  bool updateShouldNotify(PaneEmbed oldWidget) => false;
}

/// A full screen of the round-3 design: compact top bar with a back button
/// and [title] (or the large title of a root screen), the [body], an
/// optional bar at the bottom and an optional floating button.
class GpPage extends StatelessWidget {
  const GpPage({
    required this.title,
    required this.body,
    this.subtitle,
    this.large = false,
    this.back = true,
    this.action,
    this.bottom,
    this.fab,
    this.onBack,
    this.close = false,
    super.key,
  });

  final String title;
  final String? subtitle;
  final bool large;

  /// Shows the back button (pushed screens).
  final bool back;

  /// The button at the end of the top bar (⋮, +, Save…).
  final GpBarAction? action;
  final Widget body;
  final Widget? bottom;
  final Widget? fab;

  /// Called instead of closing the screen (a draft asks first).
  final VoidCallback? onBack;

  /// The leading button is an X (a flow that is closed, not left).
  final bool close;

  @override
  Widget build(BuildContext context) {
    final leading = back && !PaneEmbed.of(context)
        ? GpBarAction(
            icon: close ? GpIcons.close : GpIcons.back,
            label: context.t(
              close ? 'mobile.common.close' : 'mobile.common.back',
            ),
            onPressed:
                onBack ??
                () => unawaited(Navigator.of(context).maybePop<void>()),
          )
        : null;
    final top = large
        ? GpTopBar.large(
            title: title,
            subtitle: subtitle,
            leading: leading,
            trailing: action,
          )
        : GpTopBar.compact(title: title, leading: leading, trailing: action);
    final f = fab;
    return GpScreen(
      topBar: top,
      bottomBar: bottom,
      body: f == null
          ? body
          : Stack(
              children: [
                Positioned.fill(child: body),
                PositionedDirectional(
                  end: 24,
                  bottom: 24 + MediaQuery.paddingOf(context).bottom,
                  child: f,
                ),
              ],
            ),
    );
  }
}

/// Initials of a name for an avatar or a tile ("mc-survival" gives "MC").
String initialsFor(String name) {
  final words = name
      .trim()
      .split(RegExp(r'[\s\-_.]+'))
      .where((w) => w.isNotEmpty)
      .toList();
  if (words.isEmpty) return '?';
  if (words.length == 1) {
    return String.fromCharCodes(words.first.runes.take(2)).toUpperCase();
  }
  return (String.fromCharCode(words.first.runes.first) +
          String.fromCharCode(words[1].runes.first))
      .toUpperCase();
}
