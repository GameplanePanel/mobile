part of 'icons.dart';

/// Reads the SVG path data commands Lucide uses (M L H V C S Q T A Z,
/// absolute and relative) into a [Path].
class _SvgPathParser {
  _SvgPathParser(this._d, this._path);

  final String _d;
  final Path _path;
  int _i = 0;
  double _x = 0;
  double _y = 0;
  double _startX = 0;
  double _startY = 0;

  // Last control point of the previous C/S (or Q/T) segment, for the
  // reflected first control point of S (or T); null after any other command.
  Offset? _lastCubic;
  Offset? _lastQuad;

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
    final upper = command.toUpperCase();
    // Only a C/S (Q/T) segment sets these again below, so S (T) reflects
    // a control point only right after another cubic (quadratic).
    final prevCubic = _lastCubic;
    final prevQuad = _lastQuad;
    _lastCubic = null;
    _lastQuad = null;
    switch (upper) {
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
        _lastCubic = Offset(x2, y2);
      case 'S':
        final x1 = prevCubic == null ? _x : 2 * _x - prevCubic.dx;
        final y1 = prevCubic == null ? _y : 2 * _y - prevCubic.dy;
        final x2 = ox + _num(), y2 = oy + _num();
        _x = ox + _num();
        _y = oy + _num();
        _path.cubicTo(x1, y1, x2, y2, _x, _y);
        _lastCubic = Offset(x2, y2);
      case 'Q':
        final x1 = ox + _num(), y1 = oy + _num();
        _x = ox + _num();
        _y = oy + _num();
        _path.quadraticBezierTo(x1, y1, _x, _y);
        _lastQuad = Offset(x1, y1);
      case 'T':
        final x1 = prevQuad == null ? _x : 2 * _x - prevQuad.dx;
        final y1 = prevQuad == null ? _y : 2 * _y - prevQuad.dy;
        _x = ox + _num();
        _y = oy + _num();
        _path.quadraticBezierTo(x1, y1, _x, _y);
        _lastQuad = Offset(x1, y1);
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
