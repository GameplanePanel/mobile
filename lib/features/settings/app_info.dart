import 'package:flutter/widgets.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// Version of this app, from the build (`--build-name`, `--build-number`).
class AppInfo {
  const AppInfo({required this.version, required this.build});

  /// Reads the version of the running build; a dash when the platform gives
  /// none.
  static Future<AppInfo> load() async {
    try {
      final info = await PackageInfo.fromPlatform();
      return AppInfo(version: info.version, build: info.buildNumber);
    } on Object {
      return const AppInfo(version: '–', build: '');
    }
  }

  final String version;
  final String build;

  /// `1.0.0 (12)`, or `1.0.0` without a build number.
  String get full => build.isEmpty ? version : '$version ($build)';
}

class AppInfoScope extends InheritedWidget {
  const AppInfoScope({required this.info, required super.child, super.key});

  final AppInfo info;

  static AppInfo of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppInfoScope>();
    assert(scope != null, 'no AppInfoScope above this widget');
    return scope!.info;
  }

  @override
  bool updateShouldNotify(AppInfoScope oldWidget) => oldWidget.info != info;
}
