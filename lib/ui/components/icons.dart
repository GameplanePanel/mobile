import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// One shape of a Lucide icon on its 24 × 24 grid.
sealed class _Shape {
  const _Shape();
}

class _PathShape extends _Shape {
  const _PathShape(this.d);
  final String d;
}

class _Circle extends _Shape {
  const _Circle(this.cx, this.cy, this.r);
  final double cx;
  final double cy;
  final double r;
}

class _Rect extends _Shape {
  const _Rect(this.x, this.y, this.w, this.h, this.r);
  final double x;
  final double y;
  final double w;
  final double h;
  final double r;
}

/// The Lucide icons of `mobile.fig` (ISC licence), drawn as strokes of
/// width 2 on a 24 grid with round caps and joins. No icon font is used.
enum GpIcons {
  back,
  close,
  search,
  copy,
  users,
  cpu,
  memory,
  refresh,
  plus,
  trash,
  alert,
  info,
  offline,
  check,
  server,
  lock,
  eye,
  arrowDown,
  shield,
  layers,
  chevronDown,
  more,
  send,
  pause,
  play,
  settings,
  userX,
  ban,
  archive,
  monitor,
  xCircle,
  checkCircle,
  moon,
  chevronRight,
  languages,
  palette,
  fileText,
  logOut,
  download,
}

const Map<GpIcons, List<_Shape>> _iconShapes = <GpIcons, List<_Shape>>{
  GpIcons.back: [_PathShape('m15 18-6-6 6-6')],
  GpIcons.close: [_PathShape('M18 6 6 18M6 6l12 12')],
  GpIcons.search: [_Circle(11, 11, 8), _PathShape('m21 21-4.3-4.3')],
  GpIcons.copy: [
    _Rect(8, 8, 14, 14, 2),
    _PathShape('M4 16c-1.1 0-2-.9-2-2V4c0-1.1.9-2 2-2h10c1.1 0 2 .9 2 2'),
  ],
  GpIcons.users: [
    _PathShape('M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2'),
    _Circle(9, 7, 4),
    _PathShape('M22 21v-2a4 4 0 0 0-3-3.87'),
    _PathShape('M16 3.13a4 4 0 0 1 0 7.75'),
  ],
  GpIcons.cpu: [
    _Rect(4, 4, 16, 16, 2),
    _Rect(9, 9, 6, 6, 1),
    _PathShape('M15 2v2M15 20v2M2 15h2M2 9h2M20 15h2M20 9h2M9 2v2M9 20v2'),
  ],
  GpIcons.memory: [
    _PathShape('M6 19v-3M10 19v-3M14 19v-3M18 19v-3M8 11V9M16 11V9M12 11V9'),
    _PathShape('M2 15h20'),
    _PathShape(
      'M2 7a2 2 0 0 1 2-2h16a2 2 0 0 1 2 2v1.1a2 2 0 0 0 0 3.837V17a2 2 0 0 1-2 '
      '2H4a2 2 0 0 1-2-2v-5.1a2 2 0 0 0 0-3.837Z',
    ),
  ],
  GpIcons.refresh: [
    _PathShape('M3 12a9 9 0 0 1 9-9 9.75 9.75 0 0 1 6.74 2.74L21 8'),
    _PathShape('M21 3v5h-5'),
    _PathShape('M21 12a9 9 0 0 1-9 9 9.75 9.75 0 0 1-6.74-2.74L3 16'),
    _PathShape('M8 16H3v5'),
  ],
  GpIcons.plus: [_PathShape('M5 12h14M12 5v14')],
  GpIcons.trash: [
    _PathShape(
      'M3 6h18M19 6v14c0 1-1 2-2 2H7c-1 0-2-1-2-2V6M8 6V4c0-1 1-2 2-2h4c1 0 '
      '2 1 2 2v2',
    ),
  ],
  GpIcons.alert: [
    _PathShape(
      'm21.73 18-8-14a2 2 0 0 0-3.48 0l-8 14A2 2 0 0 0 4 21h16a2 2 0 0 0 '
      '1.73-3',
    ),
    _PathShape('M12 9v4M12 17h.01'),
  ],
  GpIcons.info: [_Circle(12, 12, 10), _PathShape('M12 16v-4M12 8h.01')],
  GpIcons.offline: [
    _PathShape(
      'M12 20h.01M8.5 16.43a5 5 0 0 1 7 0M2 8.82a15 15 0 0 1 4.17-2.65M10.66 '
      '5c4.01-.36 8.14.9 11.34 3.76M16.85 11.25a10 10 0 0 1 2.22 1.68M5 13a10 '
      '10 0 0 1 5.24-2.76M2 2l20 20',
    ),
  ],
  GpIcons.check: [_PathShape('M20 6 9 17l-5-5')],
  GpIcons.server: [
    _Rect(2, 2, 20, 8, 2),
    _Rect(2, 14, 20, 8, 2),
    _PathShape('M6 6h.01M6 18h.01'),
  ],
  GpIcons.lock: [
    _Rect(3, 11, 18, 11, 2),
    _PathShape('M7 11V7a5 5 0 0 1 10 0v4'),
  ],
  GpIcons.eye: [
    _PathShape('M2 12s3-7 10-7 10 7 10 7-3 7-10 7-10-7-10-7Z'),
    _Circle(12, 12, 3),
  ],
  GpIcons.arrowDown: [_PathShape('M12 5v14M19 12l-7 7-7-7')],
  GpIcons.shield: [
    _PathShape(
      'M20 13c0 5-3.5 7.5-7.66 8.95a1 1 0 0 1-.67-.01C7.5 20.5 4 18 4 13V6a1 '
      '1 0 0 1 1-1c2 0 4.5-1.2 6.24-2.72a1.17 1.17 0 0 1 1.52 0C14.51 3.81 17 '
      '5 19 5a1 1 0 0 1 1 1z',
    ),
  ],
  GpIcons.layers: [
    _PathShape(
      'm12.83 2.18a2 2 0 0 0-1.66 0L2.6 6.08a1 1 0 0 0 0 1.83l8.58 3.91a2 2 0 '
      '0 0 1.66 0l8.58-3.9a1 1 0 0 0 0-1.83Z',
    ),
    _PathShape('m22 17.65-9.17 4.16a2 2 0 0 1-1.66 0L2 17.65'),
    _PathShape('m22 12.65-9.17 4.16a2 2 0 0 1-1.66 0L2 12.65'),
  ],
  GpIcons.chevronDown: [_PathShape('m6 9 6 6 6-6')],
  GpIcons.more: [_Circle(12, 12, 1), _Circle(12, 5, 1), _Circle(12, 19, 1)],
  GpIcons.send: [
    _PathShape(
      'M14.536 21.686a.5.5 0 0 0 .937-.024l6.5-19a.496.496 0 0 0-.635-.635l-19 6.5a.5.5 0 0 0-.024.937l7.93 3.18a2 2 0 0 1 1.112 1.11z',
    ),
    _PathShape('m21.854 2.147-10.94 10.939'),
  ],
  GpIcons.pause: [_Rect(14, 4, 4, 16, 1), _Rect(6, 4, 4, 16, 1)],
  GpIcons.play: [_PathShape('M6 3 20 12 6 21Z')],
  GpIcons.settings: [
    _PathShape(
      'M12.22 2h-.44a2 2 0 0 0-2 2v.18a2 2 0 0 1-1 1.73l-.43.25a2 2 0 0 1-2 '
      '0l-.15-.08a2 2 0 0 0-2.73.73l-.22.38a2 2 0 0 0 .73 2.73l.15.1a2 2 0 0 '
      '1 1 1.72v.51a2 2 0 0 1-1 1.74l-.15.09a2 2 0 0 0-.73 2.73l.22.38a2 2 0 '
      '0 0 2.73.73l.15-.08a2 2 0 0 1 2 0l.43.25a2 2 0 0 1 1 1.73V20a2 2 0 0 '
      '0 2 2h.44a2 2 0 0 0 2-2v-.18a2 2 0 0 1 1-1.73l.43-.25a2 2 0 0 1 2 '
      '0l.15.08a2 2 0 0 0 2.73-.73l.22-.39a2 2 0 0 0-.73-2.73l-.15-.08a2 2 0 '
      '0 1-1-1.74v-.5a2 2 0 0 1 1-1.74l.15-.09a2 2 0 0 0 .73-2.73l-.22-.38a2 '
      '2 0 0 0-2.73-.73l-.15.08a2 2 0 0 1-2 0l-.43-.25a2 2 0 0 1-1-1.73V4a2 '
      '2 0 0 0-2-2z',
    ),
    _Circle(12, 12, 3),
  ],
  GpIcons.userX: [
    _PathShape('M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2'),
    _Circle(9, 7, 4),
    _PathShape('m17 8 5 5M22 8l-5 5'),
  ],
  GpIcons.ban: [_Circle(12, 12, 10), _PathShape('m4.9 4.9 14.2 14.2')],
  GpIcons.archive: [
    _Rect(2, 3, 20, 5, 1),
    _PathShape('M4 8v11a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8M10 12h4'),
  ],
  GpIcons.monitor: [_Rect(2, 3, 20, 14, 2), _PathShape('M8 21h8M12 17v4')],
  GpIcons.xCircle: [_Circle(12, 12, 10), _PathShape('m15 9-6 6M9 9l6 6')],
  GpIcons.checkCircle: [_Circle(12, 12, 10), _PathShape('m9 12 2 2 4-4')],
  GpIcons.moon: [_PathShape('M12 3a6 6 0 0 0 9 9 9 9 0 1 1-9-9Z')],
  GpIcons.chevronRight: [_PathShape('m9 18 6-6-6-6')],
  GpIcons.languages: [
    _PathShape('m5 8 6 6'),
    _PathShape('m4 14 6-6 2-3'),
    _PathShape('M2 5h12'),
    _PathShape('M7 2h1'),
    _PathShape('m22 22-5-10-5 10'),
    _PathShape('M14 18h6'),
  ],
  GpIcons.palette: [
    _PathShape(
      'M12 22a1 1 0 0 1 0-20 10 9 0 0 1 10 9 5 5 0 0 1-5 5h-2.25a1.75 1.75 '
      '0 0 0-1.4 2.8l.3.4a1.75 1.75 0 0 1-1.4 2.8z',
    ),
    _Circle(13.5, 6.5, 0.5),
    _Circle(17.5, 10.5, 0.5),
    _Circle(6.5, 12.5, 0.5),
    _Circle(8.5, 7.5, 0.5),
  ],
  GpIcons.fileText: [
    _PathShape(
      'M6 22a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h8a2.4 2.4 0 0 1 1.704.706l3.588 '
      '3.588A2.4 2.4 0 0 1 20 8v12a2 2 0 0 1-2 2z',
    ),
    _PathShape('M14 2v5a1 1 0 0 0 1 1h5'),
    _PathShape('M10 9H8M16 13H8M16 17H8'),
  ],
  GpIcons.logOut: [
    _PathShape('m16 17 5-5-5-5'),
    _PathShape('M21 12H9'),
    _PathShape('M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4'),
  ],
  GpIcons.download: [
    _PathShape('M12 15V3'),
    _PathShape('M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4'),
    _PathShape('m7 10 5 5 5-5'),
  ],
};

final Map<GpIcons, Path> _pathCache = <GpIcons, Path>{};

Path _iconPath(GpIcons icon) => _pathCache.putIfAbsent(icon, () {
  final path = Path();
  for (final shape in _iconShapes[icon]!) {
    switch (shape) {
      case _PathShape(:final d):
        _SvgPathParser(d, path).parse();
      case _Circle(:final cx, :final cy, :final r):
        path.addOval(Rect.fromCircle(center: Offset(cx, cy), radius: r));
      case _Rect(:final x, :final y, :final w, :final h, :final r):
        path.addRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, y, w, h),
            Radius.circular(r),
          ),
        );
    }
  }
  return path;
});

/// A Lucide icon. Decorative: the control that holds it carries the
/// screen-reader label.
class GpIcon extends StatelessWidget {
  const GpIcon(this.icon, {required this.color, this.size = 24, super.key});

  final GpIcons icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: _IconPainter(icon, color)),
    ),
  );
}

class _IconPainter extends CustomPainter {
  const _IconPainter(this.icon, this.color);

  final GpIcons icon;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.shortestSide / 24;
    canvas.save();
    canvas.scale(scale);
    canvas.drawPath(
      _iconPath(icon),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..isAntiAlias = true,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_IconPainter oldDelegate) =>
      oldDelegate.icon != icon || oldDelegate.color != color;
}

/// Reads the SVG path data commands Lucide uses (M L H V C Q A Z, absolute
/// and relative) into a [Path].
class _SvgPathParser {
  _SvgPathParser(this._d, this._path);

  final String _d;
  final Path _path;
  int _i = 0;
  double _x = 0;
  double _y = 0;
  double _startX = 0;
  double _startY = 0;

  static final RegExp _number = RegExp(
    r'[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?',
  );

  void parse() {
    String? command;
    while (true) {
      _skipSeparators();
      if (_i >= _d.length) return;
      final c = _d[_i];
      if (RegExp('[A-Za-z]').hasMatch(c)) {
        command = c;
        _i++;
      } else if (command == null) {
        throw FormatException('path data must start with a command', _d, _i);
      }
      command = _run(command);
    }
  }

  /// Runs one segment of [command]; returns the command implied for numbers
  /// that follow without a letter.
  String _run(String command) {
    final rel = command.toLowerCase() == command;
    final ox = rel ? _x : 0.0;
    final oy = rel ? _y : 0.0;
    switch (command.toUpperCase()) {
      case 'M':
        _x = ox + _num();
        _y = oy + _num();
        _path.moveTo(_x, _y);
        _startX = _x;
        _startY = _y;
        return rel ? 'l' : 'L';
      case 'L':
        _x = ox + _num();
        _y = oy + _num();
        _path.lineTo(_x, _y);
      case 'H':
        _x = ox + _num();
        _path.lineTo(_x, _y);
      case 'V':
        _y = oy + _num();
        _path.lineTo(_x, _y);
      case 'C':
        final x1 = ox + _num(), y1 = oy + _num();
        final x2 = ox + _num(), y2 = oy + _num();
        _x = ox + _num();
        _y = oy + _num();
        _path.cubicTo(x1, y1, x2, y2, _x, _y);
      case 'Q':
        final x1 = ox + _num(), y1 = oy + _num();
        _x = ox + _num();
        _y = oy + _num();
        _path.quadraticBezierTo(x1, y1, _x, _y);
      case 'A':
        final rx = _num(), ry = _num(), rotation = _num();
        final largeArc = _flag();
        final sweep = _flag();
        _x = ox + _num();
        _y = oy + _num();
        _path.arcToPoint(
          Offset(_x, _y),
          radius: Radius.elliptical(rx, ry),
          rotation: rotation,
          largeArc: largeArc,
          clockwise: sweep,
        );
      case 'Z':
        _path.close();
        _x = _startX;
        _y = _startY;
      default:
        throw FormatException('unsupported path command $command', _d, _i);
    }
    return command;
  }

  void _skipSeparators() {
    while (_i < _d.length && (_d[_i] == ' ' || _d[_i] == ',')) {
      _i++;
    }
  }

  double _num() {
    _skipSeparators();
    final match = _number.matchAsPrefix(_d, _i);
    if (match == null) throw FormatException('expected a number', _d, _i);
    _i = match.end;
    return double.parse(match[0]!);
  }

  bool _flag() {
    _skipSeparators();
    final c = _d[_i];
    _i++;
    return c == '1';
  }
}

/// Spins its child while [spinning] (the refresh indicator).
class GpSpin extends StatefulWidget {
  const GpSpin({required this.child, this.spinning = true, super.key});

  final Widget child;
  final bool spinning;

  @override
  State<GpSpin> createState() => _GpSpinState();
}

class _GpSpinState extends State<GpSpin> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(GpSpin oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    if (widget.spinning && !_controller.isAnimating) {
      // The TickerFuture of repeat() completes only when the animation
      // stops; nothing waits for it.
      unawaited(_controller.repeat());
    } else if (!widget.spinning && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, child) =>
        Transform.rotate(angle: _controller.value * 2 * math.pi, child: child),
    child: widget.child,
  );
}
