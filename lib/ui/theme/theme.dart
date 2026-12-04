import 'package:flutter/widgets.dart';

import 'colors.dart';

export 'colors.dart';

/// Font families bundled in `assets/fonts/` (SIL Open Font License).
abstract final class GpFonts {
  static const sans = 'Geist';
  static const mono = 'JetBrains Mono';
}

/// Spacing, radii and sizes of `mobile.fig`.
abstract final class GpSpace {
  /// Side padding of every screen.
  static const double screen = 24;
  static const double buttonHeight = 52;
  static const double fieldHeight = 52;
  static const double searchHeight = 48;
  static const double iconButton = 48;
  static const double navHeight = 48;
  static const double buttonRadius = 14;
  static const double fieldRadius = 12;
  static const double cardRadius = 16;
  static const double sheetRadius = 24;
}

/// Text styles of `mobile.fig`; colours are set by the caller from
/// [GpColors].
abstract final class GpText {
  static TextStyle _s(double size, FontWeight weight, {double? height}) =>
      TextStyle(
        fontFamily: GpFonts.sans,
        fontSize: size,
        fontWeight: weight,
        height: height,
        decoration: TextDecoration.none,
      );

  /// Large top bar title (34, bold, line height 41).
  static final TextStyle largeTitle = _s(34, FontWeight.w700, height: 41 / 34);

  /// Server header name (26, bold).
  static final TextStyle serverName = _s(26, FontWeight.w700);

  /// Stat tile value (22, semibold).
  static final TextStyle statValue = _s(22, FontWeight.w600);

  /// Sheet and empty state title (20, semibold).
  static final TextStyle sheetTitle = _s(20, FontWeight.w600);

  /// Compact top bar title (17, semibold).
  static final TextStyle navTitle = _s(17, FontWeight.w600);

  /// Button label (16, semibold).
  static final TextStyle button = _s(16, FontWeight.w600);

  /// Row titles (16, semibold).
  static final TextStyle rowTitle = _s(16, FontWeight.w600);

  /// Field value and intro text (16).
  static final TextStyle body = _s(16, FontWeight.w400);

  /// Banner title (15, semibold).
  static final TextStyle bannerTitle = _s(15, FontWeight.w600);

  /// Sheet body (15).
  static final TextStyle bodySmall = _s(15, FontWeight.w400);

  /// Field label (14, medium).
  static final TextStyle label = _s(14, FontWeight.w500);

  /// Secondary lines (14).
  static final TextStyle caption = _s(14, FontWeight.w400);

  /// Chip and meta labels (13, medium).
  static final TextStyle chip = _s(13, FontWeight.w500);

  /// Helper and hint text (13).
  static final TextStyle small = _s(13, FontWeight.w400);

  /// Stat sub line (12).
  static final TextStyle tiny = _s(12, FontWeight.w400);

  /// Join address (16, monospace).
  static const TextStyle mono = TextStyle(
    fontFamily: GpFonts.mono,
    fontSize: 16,
    fontWeight: FontWeight.w400,
    decoration: TextDecoration.none,
  );
}

/// Gives the colours of the current mode to the tree. The mode follows the
/// system brightness.
class GpTheme extends InheritedWidget {
  const GpTheme({required this.colors, required super.child, super.key});

  final GpColors colors;

  static GpColors of(BuildContext context) {
    final theme = context.dependOnInheritedWidgetOfExactType<GpTheme>();
    return theme?.colors ??
        GpColors.of(MediaQuery.platformBrightnessOf(context));
  }

  @override
  bool updateShouldNotify(GpTheme oldWidget) => oldWidget.colors != colors;
}

extension GpThemeContext on BuildContext {
  GpColors get colors => GpTheme.of(this);
}
