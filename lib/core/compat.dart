/// A release number such as `0.7.0-beta.1` (`v` prefix allowed).
class PanelVersion implements Comparable<PanelVersion> {
  const PanelVersion(this.major, this.minor, this.patch, [this.pre = '']);

  /// Null when [text] is not a release number (a `dev` build, empty text).
  static PanelVersion? tryParse(String text) {
    final m = RegExp(r'^v?(\d+)\.(\d+)\.(\d+)(?:-([0-9A-Za-z.-]+))?(?:\+.*)?$')
        .firstMatch(text.trim());
    if (m == null) return null;
    return PanelVersion(
      int.parse(m.group(1)!),
      int.parse(m.group(2)!),
      int.parse(m.group(3)!),
      m.group(4) ?? '',
    );
  }

  final int major;
  final int minor;
  final int patch;

  /// Pre-release part (`beta.1`), empty for a final release.
  final String pre;

  @override
  int compareTo(PanelVersion other) {
    final core = [
      major.compareTo(other.major),
      minor.compareTo(other.minor),
      patch.compareTo(other.patch),
    ].firstWhere((c) => c != 0, orElse: () => 0);
    if (core != 0) return core;
    if (pre == other.pre) return 0;
    if (pre.isEmpty) return 1; // a final release is above its pre-releases
    if (other.pre.isEmpty) return -1;
    return _comparePre(pre, other.pre);
  }

  static int _comparePre(String a, String b) {
    final as = a.split('.');
    final bs = b.split('.');
    for (var i = 0; i < as.length && i < bs.length; i++) {
      final an = int.tryParse(as[i]);
      final bn = int.tryParse(bs[i]);
      final c = an != null && bn != null
          ? an.compareTo(bn)
          : an != null
          ? -1
          : bn != null
          ? 1
          : as[i].compareTo(bs[i]);
      if (c != 0) return c;
    }
    return as.length.compareTo(bs.length);
  }
}

/// Which side has to be updated for the app and a panel to work together.
enum Compatibility { compatible, updateApp, updatePanel }

/// The panel releases this app works with. The panel API carries no
/// compatibility level on `master`, so the app compares the release number
/// of `GET /admin/installation`.
///
/// [minPanel] is the first release with the spec 039 access routes the app
/// needs (`/servers/{name}/access`). [belowPanel] is the first release the
/// app has not been checked against; the panel is pre-1.0, so a 1.0 release
/// stands for a possible breaking change and asks for an app update.
abstract final class PanelCompat {
  static const PanelVersion minPanel = PanelVersion(0, 7, 0, 'beta.1');
  static const PanelVersion belowPanel = PanelVersion(1, 0, 0);

  /// [version] is the text the panel reported. A development build or text
  /// that is not a release number gives [Compatibility.compatible]: the app
  /// does not block what it cannot judge.
  static Compatibility check(String version) {
    final v = PanelVersion.tryParse(version);
    if (v == null) return Compatibility.compatible;
    if (v.compareTo(minPanel) < 0) return Compatibility.updatePanel;
    if (v.compareTo(belowPanel) >= 0) return Compatibility.updateApp;
    return Compatibility.compatible;
  }
}
