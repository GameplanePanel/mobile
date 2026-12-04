import 'package:flutter/widgets.dart';

import '../theme/theme.dart';
import 'button.dart';
import 'icons.dart';

/// A leading or trailing control of [GpTopBar].
class GpBarAction {
  const GpBarAction({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final GpIcons icon;
  final String label;
  final VoidCallback onPressed;
}

/// "Top bar" component. Large: a 48 high navigation row and a 34 bold title
/// with an optional subtitle. Compact: the navigation row with a centred
/// 17 semibold title. The status bar area comes from the system inset.
class GpTopBar extends StatelessWidget {
  const GpTopBar.large({
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    super.key,
  }) : large = true;

  const GpTopBar.compact({
    this.title = '',
    this.leading,
    this.trailing,
    super.key,
  }) : large = false,
       subtitle = null;

  final bool large;
  final String title;
  final String? subtitle;
  final GpBarAction? leading;
  final GpBarAction? trailing;

  Widget _slot(GpBarAction? action) => SizedBox.square(
    dimension: GpSpace.iconButton,
    child: action == null
        ? null
        : GpIconButton(
            icon: action.icon,
            label: action.label,
            onPressed: action.onPressed,
          ),
  );

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final top = MediaQuery.paddingOf(context).top;
    return Container(
      color: c.background,
      padding: EdgeInsets.only(top: top, bottom: large ? 8 : 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: GpSpace.navHeight,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                children: [
                  _slot(leading),
                  const SizedBox(width: 4),
                  Expanded(
                    child: large
                        ? const SizedBox.shrink()
                        : Semantics(
                            header: true,
                            child: Text(
                              title,
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GpText.navTitle.copyWith(
                                color: c.foreground,
                              ),
                            ),
                          ),
                  ),
                  const SizedBox(width: 4),
                  _slot(trailing),
                ],
              ),
            ),
          ),
          if (large)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 2, 24, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      title,
                      style: GpText.largeTitle.copyWith(color: c.foreground),
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GpText.caption.copyWith(color: c.muted),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Bottom action area: buttons side by side (or stacked), padding 12/24,
/// above the home indicator inset. [separator] draws the 1 px line on top.
class GpActionBar extends StatelessWidget {
  const GpActionBar({
    required this.children,
    this.separator = false,
    super.key,
  });

  final List<Widget> children;
  final bool separator;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Container(
      decoration: BoxDecoration(
        color: c.background,
        border: separator ? Border(top: BorderSide(color: c.separator)) : null,
      ),
      padding: EdgeInsets.fromLTRB(24, 12, 24, 12 + bottom),
      child: Row(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(width: 12),
            Expanded(child: children[i]),
          ],
        ],
      ),
    );
  }
}

/// A screen: background colour, top bar, a body that fills the rest and an
/// optional bottom bar. The body is lifted above the keyboard.
class GpScreen extends StatelessWidget {
  const GpScreen({
    required this.topBar,
    required this.body,
    this.bottomBar,
    super.key,
  });

  final Widget topBar;
  final Widget body;
  final Widget? bottomBar;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return ColoredBox(
      color: c.background,
      child: Padding(
        padding: EdgeInsets.only(bottom: keyboard),
        child: MediaQuery.removeViewInsets(
          context: context,
          removeBottom: true,
          child: Builder(
            builder: (context) => MediaQuery(
              data: keyboard > 0
                  ? MediaQuery.of(context).removePadding(removeBottom: true)
                  : MediaQuery.of(context),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  topBar,
                  Expanded(
                    child: MediaQuery.removePadding(
                      context: context,
                      removeTop: true,
                      removeBottom: bottomBar != null,
                      child: body,
                    ),
                  ),
                  ?bottomBar,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
