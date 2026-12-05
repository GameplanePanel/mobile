/// Lenient reader for panel answers whose shape the app only shows (lists of
/// clusters, users, audit events, files…). A missing or wrongly typed field
/// reads as empty instead of throwing, so a panel that adds, renames or
/// leaves out a field still shows the rest. Typed models with strict
/// parsing (`JsonObject`) stay in use for the answers the app acts on.
class J {
  const J(this.raw);

  /// The decoded JSON value: a map, a list, a string, a number, a bool or
  /// null.
  final Object? raw;

  static const J none = J(null);

  /// The field [key] of an object, or the item [key] of a list.
  J operator [](Object key) {
    final r = raw;
    if (key is String && r is Map<Object?, Object?>) return J(r[key]);
    if (key is int && r is List<Object?> && key >= 0 && key < r.length) {
      return J(r[key]);
    }
    return none;
  }

  /// Follows a dotted path such as `metadata.name`.
  J at(String dotted) {
    var j = this;
    for (final part in dotted.split('.')) {
      j = j[part];
    }
    return j;
  }

  bool get isNull => raw == null;
  bool get isMap => raw is Map<Object?, Object?>;
  bool get isList => raw is List<Object?>;

  /// The value as text: a string as is, a number or a bool written out,
  /// anything else empty.
  String get s {
    final r = raw;
    if (r is String) return r;
    if (r is num || r is bool) return '$r';
    return '';
  }

  /// Like [s] but null when there is no text.
  String? get os {
    final v = s;
    return v.isEmpty ? null : v;
  }

  int? get i {
    final r = raw;
    if (r is int) return r;
    if (r is num) return r.toInt();
    if (r is String) return int.tryParse(r);
    return null;
  }

  double? get d {
    final r = raw;
    if (r is num) return r.toDouble();
    if (r is String) return double.tryParse(r);
    return null;
  }

  /// True only for JSON true.
  bool get b => raw == true;

  bool? get ob {
    final r = raw;
    return r is bool ? r : null;
  }

  DateTime? get time {
    final r = raw;
    if (r is String && r.isNotEmpty) return DateTime.tryParse(r)?.toLocal();
    if (r is int) {
      return DateTime.fromMillisecondsSinceEpoch(r * 1000).toLocal();
    }
    return null;
  }

  List<J> get list {
    final r = raw;
    if (r is! List<Object?>) return const [];
    return [for (final v in r) J(v)];
  }

  /// The items of a list answer, or of its `items` field (Kubernetes lists
  /// and most panel lists).
  List<J> get items => isList ? list : this['items'].list;

  Map<String, J> get map {
    final r = raw;
    if (r is! Map<Object?, Object?>) return const {};
    return {
      for (final e in r.entries)
        if (e.key is String) e.key! as String: J(e.value),
    };
  }

  List<String> get strings => [
    for (final v in list)
      if (v.s.isNotEmpty) v.s,
  ];

  Map<String, String> get strMap => {
    for (final e in map.entries) e.key: e.value.s,
  };

  /// A deep copy as plain JSON values, for editing and sending back.
  Object? copy() => _copy(raw);

  static Object? _copy(Object? v) {
    if (v is Map<Object?, Object?>) {
      return <String, Object?>{
        for (final e in v.entries) '${e.key}': _copy(e.value),
      };
    }
    if (v is List<Object?>) return <Object?>[for (final x in v) _copy(x)];
    return v;
  }
}
