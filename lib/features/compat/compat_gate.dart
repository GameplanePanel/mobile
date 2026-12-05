import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/api/client.dart';
import '../../core/api/errors.dart';
import '../../core/api/panel_info.dart';
import '../../core/compat.dart';
import '../../core/storage/panel_connection.dart';
import '../../ui/theme/accent.dart';
import '../panels/panels_controller.dart';
import '../panels/panels_scope.dart';
import '../settings/app_info.dart';
import '../settings/app_settings_controller.dart';
import 'panel_info_scope.dart';
import 'update_needed_screen.dart';

/// Checks, once the user is signed in, that the app and the panel can work
/// together (FR-011) and shows [child] (the signed-in app) when they can.
/// Where the check cannot decide (the panel is unreachable, a development
/// build) the app opens as usual. The same visit reads the panel's default
/// language and the user's accent colours (both best effort).
class CompatGate extends StatefulWidget {
  const CompatGate({required this.connection, required this.child, super.key});

  final PanelConnection connection;
  final Widget child;

  @override
  State<CompatGate> createState() => _CompatGateState();
}

class _CompatGateState extends State<CompatGate> {
  late final PanelClient _client;
  Compatibility _compat = Compatibility.compatible;
  bool _checking = true;
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    _client = PanelsScope.read(context).clientFor(widget.connection);
    // After this build: the version of an earlier panel must not show.
    unawaited(Future<void>.microtask(_check));
  }

  @override
  void dispose() {
    _disposed = true;
    _client.close();
    super.dispose();
  }

  Future<void> _check() async {
    if (_disposed) return;
    final panels = PanelsScope.read(context);
    final settings = AppSettingsScope.read(context);
    final panelInfo = PanelInfoScope.read(context);
    panelInfo.version = null;
    try {
      final info = await _client.installation();
      if (_disposed) return;
      panelInfo.version = info.version.isEmpty ? null : info.version;
      setState(() => _compat = PanelCompat.check(info.version));
    } on SignedOut {
      if (!_disposed) await panels.markSignedOut(widget.connection.panelId);
      return;
    } on PanelException {
      // Cannot judge now (offline, an answer the app does not know): open.
      if (!_disposed) panelInfo.version = null;
    } on FormatException {
      // An answer in a shape the app does not know: open.
      if (!_disposed) panelInfo.version = null;
    } on Object {
      // Anything else cannot decide either: open as usual.
      if (!_disposed) panelInfo.version = null;
    } finally {
      if (!_disposed) setState(() => _checking = false);
    }
    if (_disposed || _compat != Compatibility.compatible) return;
    await _readPreferences(panels, settings);
  }

  Future<void> _readPreferences(
    PanelsController panels,
    AppSettingsController settings,
  ) async {
    try {
      final tag = await _client.defaultLanguage();
      if (_disposed) return;
      await settings.setPanelDefaultLanguage(tag);
    } on Object {
      // The default language is only a fallback.
    }
    try {
      final prefs = await _client.accentPreferences();
      if (_disposed) return;
      await panels.saveAccent(
        widget.connection.panelId,
        accentColorsFor(prefs),
      );
    } on Object {
      // Keeps the colours of the last visit.
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_compat == Compatibility.compatible) {
      return widget.child;
    }
    return UpdateNeededScreen(
      updateApp: _compat == Compatibility.updateApp,
      address:
          Uri.tryParse(widget.connection.address)?.host ??
          widget.connection.address,
      appVersion: AppInfoScope.of(context).version,
      busy: _checking,
      onCheckAgain: () {
        setState(() => _checking = true);
        unawaited(_check());
      },
    );
  }
}
