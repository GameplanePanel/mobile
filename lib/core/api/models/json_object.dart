/// Strict reader for decoded JSON objects. A missing or wrongly typed
/// required field throws a [FormatException] whose message names the field
/// (with its path, for example `target.cluster`); unknown fields are never
/// looked at, so a panel that adds fields does not break the app.
class JsonObject {
  const JsonObject._(this._map, this.path);

  /// Wraps [value], which must be a JSON object. [path] names it in errors;
  /// pass an empty string for the document root.
  factory JsonObject.of(Object? value, [String path = '']) {
    if (value is Map<Object?, Object?>) {
      return JsonObject._(value.cast<String, Object?>(), path);
    }
    throw FormatException(
      '${path.isEmpty ? 'response' : path} is not a JSON object',
    );
  }

  final Map<String, Object?> _map;

  /// Dotted path of this object in the document, empty at the root.
  final String path;

  /// Names of the fields present.
  Iterable<String> get keys => _map.keys;

  /// The decoded object as it came, for a lenient reader.
  Map<String, Object?> get raw => _map;

  String _at(String key) => path.isEmpty ? key : '$path.$key';

  Never _bad(String key, String expected) =>
      throw FormatException('${_at(key)} is missing or not $expected');

  /// Required string.
  String string(String key) {
    final v = _map[key];
    if (v is String) return v;
    _bad(key, 'a string');
  }

  /// String, or null when absent or JSON null. Throws on another type.
  String? optString(String key) {
    final v = _map[key];
    if (v == null) return null;
    if (v is String) return v;
    _bad(key, 'a string');
  }

  /// Required whole number.
  int integer(String key) {
    final v = _map[key];
    if (v is int) return v;
    if (v is num && v == v.truncateToDouble()) return v.toInt();
    _bad(key, 'a whole number');
  }

  /// Whole number, or null when absent or JSON null.
  int? optInteger(String key) {
    final v = _map[key];
    if (v == null) return null;
    if (v is int) return v;
    if (v is num && v == v.truncateToDouble()) return v.toInt();
    _bad(key, 'a whole number');
  }

  /// Boolean, [orElse] when absent or JSON null. Throws on another type.
  bool boolean(String key, {bool orElse = false}) {
    final v = _map[key];
    if (v == null) return orElse;
    if (v is bool) return v;
    _bad(key, 'a boolean');
  }

  /// Boolean, or null when absent or JSON null. Throws on another type.
  bool? optBool(String key) {
    final v = _map[key];
    if (v == null) return null;
    if (v is bool) return v;
    _bad(key, 'a boolean');
  }

  /// Required RFC 3339 timestamp.
  DateTime dateTime(String key) {
    final v = _map[key];
    if (v is String) {
      final parsed = DateTime.tryParse(v);
      if (parsed != null) return parsed;
    }
    _bad(key, 'a timestamp');
  }

  /// RFC 3339 timestamp, or null when absent, JSON null or empty.
  DateTime? optDateTime(String key) {
    final v = _map[key];
    if (v == null || v == '') return null;
    if (v is String) {
      final parsed = DateTime.tryParse(v);
      if (parsed != null) return parsed;
    }
    _bad(key, 'a timestamp');
  }

  /// Required nested object.
  JsonObject object(String key) {
    final v = _map[key];
    if (v is Map<Object?, Object?>) return JsonObject.of(v, _at(key));
    _bad(key, 'an object');
  }

  /// Nested object, or null when absent or JSON null.
  JsonObject? optObject(String key) {
    final v = _map[key];
    if (v == null) return null;
    if (v is Map<Object?, Object?>) return JsonObject.of(v, _at(key));
    _bad(key, 'an object');
  }

  /// List of objects parsed by [parse]; empty when absent or JSON null
  /// (Go encodes an empty slice as null).
  List<T> list<T>(String key, T Function(JsonObject item) parse) {
    final v = _map[key];
    if (v == null) return const [];
    if (v is! List<Object?>) _bad(key, 'a list');
    return List<T>.unmodifiable([
      for (var i = 0; i < v.length; i++)
        parse(JsonObject.of(v[i], '${_at(key)}[$i]')),
    ]);
  }

  /// List of strings; empty when absent or JSON null.
  List<String> stringList(String key) {
    final v = _map[key];
    if (v == null) return const [];
    if (v is! List<Object?>) _bad(key, 'a list');
    return List<String>.unmodifiable([
      for (var i = 0; i < v.length; i++)
        v[i] is String
            ? v[i]! as String
            : throw FormatException('${_at(key)}[$i] is not a string'),
    ]);
  }

  /// Object whose values are strings; empty when absent or JSON null.
  Map<String, String> stringMap(String key) {
    final obj = optObject(key);
    if (obj == null) return const {};
    return Map<String, String>.unmodifiable({
      for (final k in obj.keys) k: obj.string(k),
    });
  }

  /// Object whose values are lists of strings, for example a permission map
  /// keyed by namespace; empty when absent or JSON null.
  Map<String, List<String>> stringListMap(String key) {
    final obj = optObject(key);
    if (obj == null) return const {};
    return Map<String, List<String>>.unmodifiable({
      for (final k in obj.keys) k: obj.stringList(k),
    });
  }
}

/// Parses a response body that is a JSON object.
JsonObject jsonRoot(Object? decoded) => JsonObject.of(decoded);
