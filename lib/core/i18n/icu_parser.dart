/// Parser for the ICU MessageFormat subset of the Gameplane language packs.
/// A port of `i18n/icu/parse.go` in Gameplane: simple arguments,
/// `number`/`date`/`time` arguments, `plural` and `select`, tags for inline
/// markup, and apostrophe quoting. `offset:` in a plural is not supported.
library;

/// A message that does not follow the subset. [offset] is the position in the
/// message text.
class IcuSyntaxError extends FormatException {
  IcuSyntaxError(String message, int offset) : super(message, null, offset);
}

/// One element of a parsed message.
sealed class IcuNode {
  const IcuNode();
}

/// Plain text, already unescaped.
class IcuLiteral extends IcuNode {
  const IcuLiteral(this.text);
  final String text;
}

/// `{name}` or `{name, number|date|time[, style]}`.
class IcuArgument extends IcuNode {
  const IcuArgument(this.name, {this.format = '', this.style = ''});
  final String name;

  /// `''`, `number`, `date` or `time`.
  final String format;
  final String style;
}

/// One branch of a plural or select: `=3`, `one`, `other` or a select key.
class IcuOption {
  const IcuOption(this.key, this.value);
  final String key;
  final List<IcuNode> value;
}

/// `{name, plural, ...}`.
class IcuPlural extends IcuNode {
  const IcuPlural(this.name, this.options);
  final String name;
  final List<IcuOption> options;
}

/// `{name, select, ...}`.
class IcuSelect extends IcuNode {
  const IcuSelect(this.name, this.options);
  final String name;
  final List<IcuOption> options;
}

/// `#` inside a plural branch.
class IcuPound extends IcuNode {
  const IcuPound();
}

/// `<name>children</name>`.
class IcuTag extends IcuNode {
  const IcuTag(this.name, this.children);
  final String name;
  final List<IcuNode> children;
}

/// Parses [source]; throws [IcuSyntaxError] on a malformed message.
List<IcuNode> parseIcu(String source) {
  final parser = _Parser(source);
  final message = parser.parseSeq(const _Ctx());
  if (parser.pos < source.length) {
    throw parser.errorAt(parser.pos, "unmatched '}'");
  }
  return message;
}

/// Names of every argument in [message], including plural and select names
/// and names used inside branches and tags.
Set<String> icuArguments(List<IcuNode> message) {
  final names = <String>{};
  void walk(List<IcuNode> nodes) {
    for (final node in nodes) {
      switch (node) {
        case IcuArgument():
          names.add(node.name);
        case IcuPlural():
          names.add(node.name);
          for (final option in node.options) {
            walk(option.value);
          }
        case IcuSelect():
          names.add(node.name);
          for (final option in node.options) {
            walk(option.value);
          }
        case IcuTag():
          walk(node.children);
        case IcuLiteral():
        case IcuPound():
      }
    }
  }

  walk(message);
  return names;
}

class _Ctx {
  const _Ctx({this.plural = false, this.option = false, this.tag = ''});

  /// `#` is a pound inside the nearest enclosing plural.
  final bool plural;

  /// Inside a plural or select branch: an unescaped `}` ends it.
  final bool option;

  /// Inside a tag body: a closing tag ends it.
  final String tag;
}

const int _quote = 0x27;
const int _open = 0x7B;
const int _close = 0x7D;
const int _hash = 0x23;
const int _lt = 0x3C;
const int _gt = 0x3E;
const int _slash = 0x2F;
const int _pipe = 0x7C;
const int _comma = 0x2C;
const int _equals = 0x3D;

bool _isLetter(int c) => (c >= 0x61 && c <= 0x7A) || (c >= 0x41 && c <= 0x5A);
bool _isDigit(int c) => c >= 0x30 && c <= 0x39;

class _Parser {
  _Parser(this.s);

  final String s;
  int pos = 0;

  IcuSyntaxError errorAt(int offset, String message) =>
      IcuSyntaxError(message, offset);

  int _at(int index) => s.codeUnitAt(index);

  List<IcuNode> parseSeq(_Ctx c) {
    final out = <IcuNode>[];
    final lit = StringBuffer();
    void flush() {
      if (lit.isNotEmpty) {
        out.add(IcuLiteral(lit.toString()));
        lit.clear();
      }
    }

    while (pos < s.length) {
      final ch = _at(pos);
      if (ch == _quote) {
        _apostrophe(c, lit);
      } else if (ch == _open) {
        flush();
        out.add(_parseArgument(c));
      } else if (ch == _close) {
        if (c.option) {
          flush();
          return out;
        }
        throw errorAt(pos, "unmatched '}'");
      } else if (ch == _hash) {
        if (c.plural) {
          flush();
          out.add(const IcuPound());
        } else {
          lit.writeCharCode(_hash);
        }
        pos++;
      } else if (ch == _lt && pos + 1 < s.length && _at(pos + 1) == _slash) {
        if (c.tag.isNotEmpty) {
          flush();
          return out;
        }
        throw errorAt(pos, 'closing tag has no matching opening tag');
      } else if (ch == _lt && pos + 1 < s.length && _isLetter(_at(pos + 1))) {
        flush();
        out.add(_parseTag(c));
      } else {
        lit.writeCharCode(ch);
        pos++;
      }
    }
    flush();
    return out;
  }

  /// Two adjacent apostrophes are a literal apostrophe. A quote before `{`,
  /// `}`, `<` or `|` (or `#` inside a plural) starts quoted text that runs to
  /// the next lone apostrophe. Any other apostrophe is literal.
  void _apostrophe(_Ctx c, StringBuffer lit) {
    final next = pos + 1 < s.length ? _at(pos + 1) : 0;
    if (next == _quote) {
      lit.writeCharCode(_quote);
      pos += 2;
    } else if (next == _open ||
        next == _close ||
        next == _lt ||
        next == _pipe ||
        (next == _hash && c.plural)) {
      pos++; // opening quote
      while (pos < s.length) {
        final b = _at(pos);
        if (b == _quote) {
          if (pos + 1 < s.length && _at(pos + 1) == _quote) {
            lit.writeCharCode(_quote);
            pos += 2;
            continue;
          }
          pos++; // closing quote
          return;
        }
        lit.writeCharCode(b);
        pos++;
      }
    } else {
      lit.writeCharCode(_quote);
      pos++;
    }
  }

  IcuNode _parseArgument(_Ctx c) {
    final open = pos;
    pos++; // '{'
    _skipSpace();
    final name = _parseName(dashes: false);
    if (name == null) {
      throw errorAt(pos, 'expected argument name');
    }
    _skipSpace();
    if (pos >= s.length) {
      throw errorAt(open, "unterminated '{'");
    }
    if (_at(pos) == _close) {
      pos++;
      return IcuArgument(name);
    }
    if (_at(pos) != _comma) {
      throw errorAt(pos, "expected ',' or '}' after argument name");
    }
    pos++;
    _skipSpace();
    final typeOffset = pos;
    final type = _parseWord();
    _skipSpace();
    if (pos >= s.length) {
      throw errorAt(open, "unterminated '{'");
    }
    switch (type) {
      case 'number' || 'date' || 'time':
        if (_at(pos) == _close) {
          pos++;
          return IcuArgument(name, format: type);
        }
        if (_at(pos) != _comma) {
          throw errorAt(pos, "expected ',' or '}' after format");
        }
        pos++;
        final end = s.indexOf('}', pos);
        if (end < 0) {
          throw errorAt(open, "unterminated '{'");
        }
        final style = s.substring(pos, end).trim();
        pos = end + 1;
        return IcuArgument(name, format: type, style: style);
      case 'plural' || 'select':
        return _parseChoice(c, name, type, open);
      case '':
        throw errorAt(typeOffset, 'expected argument type');
      default:
        throw errorAt(typeOffset, 'unknown argument type "$type"');
    }
  }

  IcuNode _parseChoice(_Ctx c, String name, String type, int open) {
    if (_at(pos) != _comma) {
      throw errorAt(pos, "expected ',' after $type");
    }
    pos++;
    final options = <IcuOption>[];
    final seen = <String>{};
    while (true) {
      _skipSpace();
      if (pos >= s.length) {
        throw errorAt(open, "unterminated '{'");
      }
      if (_at(pos) == _close) {
        pos++;
        break;
      }
      final keyOffset = pos;
      final key = _parseKey(type);
      if (!seen.add(key)) {
        throw errorAt(keyOffset, 'duplicate key "$key"');
      }
      _skipSpace();
      if (pos >= s.length) {
        throw errorAt(open, "unterminated '{'");
      }
      if (_at(pos) != _open) {
        throw errorAt(pos, 'expected \'{\' after "$key"');
      }
      pos++;
      final value = parseSeq(
        _Ctx(plural: c.plural || type == 'plural', option: true),
      );
      if (pos >= s.length) {
        throw errorAt(open, "unterminated '{'");
      }
      pos++; // closing '}' of the option
      options.add(IcuOption(key, value));
    }
    if (!seen.contains('other')) {
      throw errorAt(open, '$type "$name" is missing other branch');
    }
    return type == 'plural'
        ? IcuPlural(name, options)
        : IcuSelect(name, options);
  }

  String _parseKey(String type) {
    if (type == 'select') {
      final key = _parseName(dashes: true);
      if (key == null) {
        throw errorAt(pos, 'expected select key');
      }
      return key;
    }
    if (pos < s.length && _at(pos) == _equals) {
      final start = pos;
      pos++;
      final digits = pos;
      while (pos < s.length && _isDigit(_at(pos))) {
        pos++;
      }
      if (pos == digits) {
        throw errorAt(start, "expected digits after '='");
      }
      return s.substring(start, pos);
    }
    final offset = pos;
    final word = _parseWord();
    if (word == 'offset') {
      throw errorAt(offset, 'offset: is not supported');
    }
    switch (word) {
      case 'zero' || 'one' || 'two' || 'few' || 'many' || 'other':
        return word;
      case '':
        throw errorAt(offset, 'expected plural key');
      default:
        throw errorAt(offset, 'unknown plural key "$word"');
    }
  }

  IcuNode _parseTag(_Ctx c) {
    final open = pos;
    pos++; // '<'
    final name = _parseName(dashes: true);
    if (name == null || !_isLetter(name.codeUnitAt(0))) {
      throw errorAt(open, 'invalid tag name');
    }
    if (pos >= s.length || _at(pos) != _gt) {
      throw errorAt(pos, 'tag <$name> must not have attributes');
    }
    pos++; // '>'
    final body = parseSeq(_Ctx(plural: c.plural, tag: name));
    if (pos >= s.length) {
      throw errorAt(open, 'missing closing tag </$name>');
    }
    final closeOffset = pos;
    pos += 2; // "</"
    final closeName = _parseName(dashes: true);
    if (pos >= s.length || _at(pos) != _gt) {
      throw errorAt(closeOffset, 'invalid closing tag');
    }
    pos++; // '>'
    if (closeName != name) {
      throw errorAt(
        closeOffset,
        'closing tag </$closeName> does not match <$name>',
      );
    }
    return IcuTag(name, body);
  }

  /// An identifier: a letter or `_` followed by letters, digits, `_` and,
  /// when [dashes] is true, `-`. Null when none is present.
  String? _parseName({required bool dashes}) {
    final start = pos;
    if (pos >= s.length || (!_isLetter(_at(pos)) && _at(pos) != 0x5F)) {
      return null;
    }
    pos++;
    while (pos < s.length) {
      final b = _at(pos);
      if (_isLetter(b) || _isDigit(b) || b == 0x5F || (dashes && b == 0x2D)) {
        pos++;
        continue;
      }
      break;
    }
    return s.substring(start, pos);
  }

  String _parseWord() {
    final start = pos;
    while (pos < s.length && _isLetter(_at(pos))) {
      pos++;
    }
    return s.substring(start, pos);
  }

  void _skipSpace() {
    while (pos < s.length) {
      final b = _at(pos);
      if (b == 0x20 || b == 0x09 || b == 0x0A || b == 0x0D) {
        pos++;
      } else {
        return;
      }
    }
  }
}
