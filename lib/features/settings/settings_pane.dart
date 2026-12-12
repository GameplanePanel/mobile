import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/storage/app_settings.dart';
import '../../ui/components/components.dart';
import '../../ui/i18n_scope.dart';
import '../../ui/navigation.dart';
import '../../ui/page.dart';
import '../../ui/theme/theme.dart';
import '../lock/app_lock_controller.dart';
import '../panels/panels_scope.dart';
import 'about_page.dart';
import 'app_info.dart';
import 'app_lock_page.dart';
import 'app_settings_controller.dart';
import 'appearance_page.dart';
import 'dashboard_page.dart';
import 'language_page.dart';

/// Width of the settings list when the pane has room for a second page.
const double _listWidth = 380;

/// Pane width from which the list and the open page sit side by side.
const double _twoPaneWidth = 760;

enum _Page { appLock, language, appearance, dashboard, about }

/// "Settings" tab: the account, App lock, Language, Appearance, "Done in the
/// dashboard", About and Sign out. On a phone a row pushes its page; in a
/// wide pane the page opens beside the list.
class SettingsPane extends StatefulWidget {
  const SettingsPane({this.pushed = false, super.key});

  /// Opened from More as "App settings": a back button leads back.
  final bool pushed;

  @override
  State<SettingsPane> createState() => _SettingsPaneState();
}

class _SettingsPaneState extends State<SettingsPane> {
  bool _busy = false;
  bool _failed = false;
  _Page _open = _Page.appLock;

  Widget _page(_Page page, {required bool embedded}) => switch (page) {
    _Page.appLock => AppLockPage(embedded: embedded),
    _Page.language => LanguagePage(embedded: embedded),
    _Page.appearance => AppearancePage(embedded: embedded),
    _Page.dashboard => DashboardPage(embedded: embedded),
    _Page.about => AboutPage(embedded: embedded),
  };

  void _show(_Page page, {required bool wide}) {
    if (wide) {
      setState(() => _open = page);
    } else {
      unawaited(pushScreen<void>(context, _page(page, embedded: false)));
    }
  }

  Future<void> _signOut() async {
    final panels = PanelsScope.read(context);
    final current = panels.current;
    if (current == null) return;
    final host =
        Uri.tryParse(current.connection.address)?.host ??
        current.connection.address;
    final ok = await showConfirmSheet(
      context,
      title: context.t('mobile.settings.confirm_sign_out.title', {
        'address': host,
      }),
      body: context.t('mobile.settings.confirm_sign_out.body'),
      confirmLabel: context.t('mobile.settings.sign_out'),
    );
    if (!ok || !mounted) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      await panels.signOut(current.id);
    } on Object {
      // The session stays on the phone: say so instead of looking signed out.
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static String _initials(String name) {
    final words = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return '?';
    if (words.length == 1) {
      final runes = words.first.runes.take(2);
      return String.fromCharCodes(runes).toUpperCase();
    }
    return (String.fromCharCode(words.first.runes.first) +
            String.fromCharCode(words[1].runes.first))
        .toUpperCase();
  }

  Widget _list(BuildContext context, {required bool wide}) {
    final c = context.colors;
    final panels = PanelsScope.of(context);
    final settings = AppSettingsScope.of(context);
    final lock = AppLockScope.of(context);
    final app = AppInfoScope.of(context);
    final connection = panels.current?.connection;
    final host = connection == null
        ? ''
        : Uri.tryParse(connection.address)?.host ?? connection.address;
    final language = settings.nameOf(
      settings.effectiveLanguage(phoneLanguageTags()),
    );
    GpRow row(
      _Page page, {
      required GpIcons icon,
      required String title,
      String? value,
    }) => GpRow(
      icon: icon,
      title: title,
      value: value,
      chevron: true,
      selected: wide && _open == page,
      onPressed: () => _show(page, wide: wide),
    );
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
      children: [
        if (connection != null) ...[
          Semantics(
            container: true,
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(GpSpace.cardRadius),
                border: Border.all(color: c.border),
              ),
              child: Row(
                children: [
                  GpAvatar(
                    initials: _initials(
                      connection.accountName.isEmpty
                          ? connection.username
                          : connection.accountName,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          connection.accountName.isEmpty
                              ? connection.username
                              : connection.accountName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GpText.navTitle.copyWith(color: c.foreground),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          host,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GpText.caption.copyWith(color: c.muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
        ],
        GpGroup(
          children: [
            row(
              _Page.appLock,
              icon: GpIcons.lock,
              title: context.t('mobile.settings.app_lock.title'),
              value: lock.enabled
                  ? context.t('mobile.settings.value_on')
                  : context.t('mobile.settings.value_off'),
            ),
          ],
        ),
        const SizedBox(height: 14),
        GpGroup(
          children: [
            row(
              _Page.language,
              icon: GpIcons.languages,
              title: context.t('mobile.settings.language.title'),
              value: language,
            ),
            row(
              _Page.appearance,
              icon: GpIcons.palette,
              title: context.t('mobile.settings.appearance.title'),
              value: context.t(switch (settings.settings.theme) {
                ThemeChoice.phone => 'mobile.settings.appearance.value',
                ThemeChoice.light => 'mobile.appearance.mode.light',
                ThemeChoice.dark => 'mobile.appearance.mode.dark',
              }),
            ),
          ],
        ),
        const SizedBox(height: 14),
        GpGroup(
          children: [
            row(
              _Page.dashboard,
              icon: GpIcons.monitor,
              title: context.t('mobile.settings.dashboard.title'),
            ),
            row(
              _Page.about,
              icon: GpIcons.info,
              title: context.t('mobile.settings.about.title'),
              value: app.version,
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (_failed) ...[
          GpBanner(
            kind: GpBannerKind.error,
            title: context.t('mobile.settings.sign_out_failed.title'),
            body: context.t('mobile.settings.sign_out_failed.body'),
          ),
          const SizedBox(height: 14),
        ],
        GpGroup(
          children: [
            GpRow(
              icon: GpIcons.logOut,
              title: context.t('mobile.settings.sign_out'),
              color: c.dangerSoftForeground,
              onPressed: _busy ? null : () => unawaited(_signOut()),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final wide = constraints.maxWidth >= _twoPaneWidth;
      final list = GpScreen(
        topBar: GpTopBar.large(
          title: context.t(
            widget.pushed
                ? 'mobile.more.app_settings'
                : 'mobile.settings.title',
          ),
          leading: widget.pushed && !PaneEmbed.of(context)
              ? GpBarAction(
                  icon: GpIcons.back,
                  label: context.t('mobile.common.back'),
                  onPressed: () =>
                      unawaited(Navigator.of(context).maybePop<void>()),
                )
              : null,
        ),
        body: _list(context, wide: wide),
      );
      if (!wide) return list;
      return Row(
        children: [
          SizedBox(width: _listWidth, child: list),
          Container(width: 1, color: context.colors.separator),
          Expanded(child: _page(_open, embedded: true)),
        ],
      );
    },
  );
}
