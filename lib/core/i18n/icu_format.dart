/// Renders a parsed ICU message. A port of `i18n/icu/format.go` in Gameplane
/// without any package: plural categories come from [pluralCategory] and
/// numbers are grouped by [formatNumber].
library;

import 'icu_parser.dart';

/// Renders [message] for the language [tag] (for example `fr` or `pt-BR`)
/// using [args]. A missing argument renders as `{name}`. Never throws on an
/// unexpected argument type: it renders the value as text.
String formatIcu(List<IcuNode> message, String tag, Map<String, Object?> args) {
  final out = StringBuffer();
  _write(out, message, _State(tag, args));
  return out.toString();
}

class _State {
  const _State(this.tag, this.args, {this.pound});

  final String tag;
  final Map<String, Object?> args;

  /// Text of `#`, when inside a plural branch.
  final String? pound;
}

void _write(StringBuffer out, List<IcuNode> nodes, _State st) {
  for (final node in nodes) {
    switch (node) {
      case IcuLiteral():
        out.write(node.text);
      case IcuPound():
        out.write(st.pound ?? '#');
      case IcuTag():
        out.write('<${node.name}>');
        _write(out, node.children, st);
        out.write('</${node.name}>');
      case IcuArgument():
        if (!st.args.containsKey(node.name)) {
          out.write('{${node.name}}');
        } else {
          out.write(_formatArgument(st.args[node.name], node, st.tag));
        }
      case IcuPlural():
        if (!st.args.containsKey(node.name)) {
          out.write('{${node.name}}');
        } else {
          _writePlural(out, node, st.args[node.name], st);
        }
      case IcuSelect():
        final option = st.args.containsKey(node.name)
            ? _find(node.options, '${st.args[node.name]}') ??
                  _find(node.options, 'other')
            : _find(node.options, 'other');
        _writeOption(out, option, st, null);
    }
  }
}

void _writePlural(StringBuffer out, IcuPlural node, Object? value, _State st) {
  final number = _toNumber(value);
  if (number == null) {
    _writeOption(out, _find(node.options, 'other'), st, '$value');
    return;
  }
  var option = _exact(node.options, number.value);
  option ??= _find(node.options, pluralCategory(st.tag, number.text));
  option ??= _find(node.options, 'other');
  _writeOption(out, option, st, formatNumber(number.value, st.tag));
}

void _writeOption(
  StringBuffer out,
  IcuOption? option,
  _State st,
  String? pound,
) {
  if (option == null) {
    return;
  }
  _write(
    out,
    option.value,
    pound == null ? st : _State(st.tag, st.args, pound: pound),
  );
}

IcuOption? _find(List<IcuOption> options, String key) {
  for (final option in options) {
    if (option.key == key) {
      return option;
    }
  }
  return null;
}

IcuOption? _exact(List<IcuOption> options, num x) {
  for (final option in options) {
    if (!option.key.startsWith('=')) {
      continue;
    }
    final n = int.tryParse(option.key.substring(1));
    if (n != null && x == n) {
      return option;
    }
  }
  return null;
}

class _Number {
  const _Number(this.value, this.text);
  final num value;

  /// Plain decimal text, for example `-12.5`, with no exponent.
  final String text;
}

_Number? _toNumber(Object? v) {
  num? n;
  if (v is num) {
    n = v;
  } else if (v is String) {
    n = num.tryParse(v.trim());
  }
  if (n == null || n.isNaN || n.isInfinite) {
    return null;
  }
  if (n is int) {
    return _Number(n, n.toString());
  }
  final d = n.toDouble();
  if (d == d.truncateToDouble() && d.abs() < 1e15) {
    return _Number(d, d.toInt().toString());
  }
  return _Number(d, d.toString());
}

String _formatArgument(Object? v, IcuArgument node, String tag) {
  switch (node.format) {
    case 'number':
      final number = _toNumber(v);
      if (number != null) {
        return formatNumber(number.value, tag);
      }
    case 'date':
      if (v is DateTime) {
        return '${_pad(v.year, 4)}-${_pad(v.month, 2)}-${_pad(v.day, 2)}';
      }
    case 'time':
      if (v is DateTime) {
        return '${_pad(v.hour, 2)}:${_pad(v.minute, 2)}';
      }
  }
  return '$v';
}

String _pad(int n, int width) => n.toString().padLeft(width, '0');

String _baseLanguage(String tag) =>
    tag.split(RegExp('[-_]')).first.toLowerCase();

/// Formats [value] with the digit grouping and decimal mark of [tag].
/// Covers the common separators only (comma, dot, space, narrow no-break
/// space); a language it does not know uses the English style.
String formatNumber(num value, String tag) {
  final lang = _baseLanguage(tag);
  final (group, decimal) = switch (lang) {
    'de' || 'es' || 'it' || 'nl' || 'pt' || 'id' || 'tr' || 'da' => ('.', ','),
    'fr' => (' ', ','),
    'ru' ||
    'uk' ||
    'pl' ||
    'cs' ||
    'sk' ||
    'sv' ||
    'fi' ||
    'nb' ||
    'no' => (' ', ','),
    _ => (',', '.'),
  };
  final negative = value < 0;
  final plain = _toNumber(value.abs())?.text ?? value.abs().toString();
  final dot = plain.indexOf('.');
  final whole = dot < 0 ? plain : plain.substring(0, dot);
  final fraction = dot < 0 ? '' : plain.substring(dot + 1);
  final grouped = StringBuffer();
  for (var i = 0; i < whole.length; i++) {
    if (i > 0 && (whole.length - i) % 3 == 0) {
      grouped.write(group);
    }
    grouped.write(whole[i]);
  }
  final sign = negative ? '-' : '';
  return fraction.isEmpty ? '$sign$grouped' : '$sign$grouped$decimal$fraction';
}

/// CLDR cardinal plural category (`zero`, `one`, `two`, `few`, `many`,
/// `other`) of the plain decimal [text] for the language of [tag].
///
/// Hand-written for the languages Gameplane packs are likely to cover; any
/// other language uses the English rule (`one` for exactly 1).
String pluralCategory(String tag, String text) {
  final unsigned = text.startsWith('-') ? text.substring(1) : text;
  final parts = unsigned.split('.');
  final i =
      int.tryParse(
        parts[0].length > 9
            ? parts[0].substring(parts[0].length - 9)
            : parts[0],
      ) ??
      0;
  final hasFraction = parts.length > 1 && parts[1].isNotEmpty;
  final lang = _baseLanguage(tag);
  switch (lang) {
    case 'ja' || 'zh' || 'ko' || 'vi' || 'th' || 'id' || 'ms':
      return 'other';
    case 'fr':
      return i <= 1 ? 'one' : 'other';
    case 'pt':
      return i <= 1 ? 'one' : 'other';
    case 'ru' || 'uk':
      if (hasFraction) {
        return 'other';
      }
      final m10 = i % 10;
      final m100 = i % 100;
      if (m10 == 1 && m100 != 11) {
        return 'one';
      }
      if (m10 >= 2 && m10 <= 4 && (m100 < 12 || m100 > 14)) {
        return 'few';
      }
      return 'many';
    case 'pl':
      if (hasFraction) {
        return 'other';
      }
      final m10 = i % 10;
      final m100 = i % 100;
      if (i == 1) {
        return 'one';
      }
      if (m10 >= 2 && m10 <= 4 && (m100 < 12 || m100 > 14)) {
        return 'few';
      }
      return 'many';
    case 'cs' || 'sk':
      if (hasFraction) {
        return 'many';
      }
      if (i == 1) {
        return 'one';
      }
      return i >= 2 && i <= 4 ? 'few' : 'other';
    case 'ar':
      if (hasFraction) {
        return 'other';
      }
      final m100 = i % 100;
      if (i == 0) {
        return 'zero';
      }
      if (i == 1) {
        return 'one';
      }
      if (i == 2) {
        return 'two';
      }
      if (m100 >= 3 && m100 <= 10) {
        return 'few';
      }
      return m100 >= 11 ? 'many' : 'other';
    default:
      return i == 1 && !hasFraction ? 'one' : 'other';
  }
}
