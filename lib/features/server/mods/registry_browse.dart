import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../core/api/client.dart';
import '../../../core/api/errors.dart';
import '../../../ui/components/components.dart';
import '../../../ui/format.dart';
import '../../../ui/i18n_scope.dart';
import '../../../ui/page.dart';
import 'mods_controller.dart';

/// What the browse screen does with a chosen version.
typedef PickVersion = Future<void> Function(
  BuildContext context,
  J project,
  String provider,
  J version,
);

/// "Browse mods" / "Browse modpacks" (`Screen / Mods — Browse registry`):
/// a registry switch, search, sort chips and the results with Install. A
/// result opens the versions that fit this server; [onPick] installs the
/// chosen one.
class RegistryBrowseScreen extends StatefulWidget {
  const RegistryBrowseScreen({
    required this.controller,
    required this.modpack,
    required this.onPick,
    super.key,
  });

  final ModsController controller;
  final bool modpack;
  final PickVersion onPick;

  @override
  State<RegistryBrowseScreen> createState() => _RegistryBrowseScreenState();
}

const List<String> _sorts = ['', 'downloads', 'updated', 'newest'];

class _RegistryBrowseScreenState extends State<RegistryBrowseScreen> {
  final _query = TextEditingController();
  final _focus = FocusNode();
  late List<J> _providers;
  String? _provider;
  String _sort = '';
  List<J>? _results;
  Object? _error;
  bool _loading = false;
  int _seq = 0;
  Timer? _debounce;

  ModsController get _ctl => widget.controller;

  @override
  void initState() {
    super.initState();
    _providers = widget.modpack
        ? _ctl.allProviders.where((p) => p['modpacks'].b).toList()
        : _ctl.providers;
    _provider =
        _providers
            .where((p) => p['available'].ob != false)
            .firstOrNull?['provider']
            .os ??
        _providers.firstOrNull?['provider'].os;
    _query.addListener(_typed);
    unawaited(_search());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _typed() {
    _debounce?.cancel();
    _debounce = Timer(
      const Duration(milliseconds: 400),
      () => unawaited(_search()),
    );
  }

  J? get _current =>
      _providers.where((p) => p['provider'].os == _provider).firstOrNull;

  /// The provider needs a key the admin has not set (CurseForge).
  bool get _blocked {
    final p = _current;
    if (p == null) return false;
    if (p['available'].ob == false) return true;
    return widget.modpack &&
        p['modpacksBlockedReason'].os == 'curseforge_key_not_shared';
  }

  Future<void> _search() async {
    final provider = _provider;
    // Counted first: an answer still on its way is for an older search.
    final seq = ++_seq;
    if (provider == null || _blocked) {
      setState(() {
        _results = const [];
        _error = null;
        _loading = false;
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await _ctl.search(
        provider: provider,
        query: _query.text.trim(),
        sort: provider == 'ftb' ? '' : _sort,
        modpack: widget.modpack,
      );
      if (!mounted || seq != _seq) return;
      setState(() => _results = list);
    } on PanelException catch (e) {
      if (mounted && seq == _seq) setState(() => _error = e);
    } finally {
      if (mounted && seq == _seq) setState(() => _loading = false);
    }
  }

  Future<void> _open(J project) async {
    final provider = _provider;
    if (provider == null) return;
    final version = await chooseVersion(
      context,
      controller: _ctl,
      project: project,
      provider: provider,
      modpack: widget.modpack,
    );
    if (version == null || !mounted) return;
    await widget.onPick(context, project, provider, version);
  }

  @override
  Widget build(BuildContext context) {
    final t = I18nScope.of(context);
    final results = _results;
    final error = _error;
    return GpPage(
      title: widget.modpack
          ? t.text('mobile.mods.browse_packs')
          : t.text('mobile.mods.browse'),
      body: GpListBody(
        children: [
          if (_providers.length > 1)
            GpSegmented(
              labels: [
                for (final p in _providers)
                  t.text(
                    'mobile.registry.${p['provider'].s}',
                    fallback: p['provider'].s,
                  ),
              ],
              selected: _providers.indexWhere(
                (p) => p['provider'].os == _provider,
              ),
              onSelected: (i) {
                final next = _providers[i]['provider'].os;
                if (next == _provider) return;
                // The old results belong to the other registry: Install
                // would send their ids with the new one.
                setState(() {
                  _provider = next;
                  _results = null;
                });
                unawaited(_search());
              },
            ),
          GpSearchField(
            controller: _query,
            placeholder: widget.modpack
                ? t.text('mobile.mods.search_packs')
                : t.text('mobile.mods.search'),
            focusNode: _focus,
          ),
          if (_provider != 'ftb')
            GpChipRow(
              children: [
                for (final s in _sorts)
                  GpChip(
                    label: t.text(
                      'mobile.mods.sort.${s.isEmpty ? 'relevance' : s}',
                    ),
                    selected: _sort == s,
                    onPressed: () {
                      setState(() => _sort = s);
                      unawaited(_search());
                    },
                  ),
              ],
            ),
          if (_blocked)
            GpBanner(
              kind: GpBannerKind.warning,
              title: t.text('mobile.mods.key_needed.title'),
              body: t.text('mobile.mods.key_needed.body'),
            )
          else if (error != null)
            GpErrorBanner(error: error)
          else if (results == null || (_loading && results.isEmpty))
            const GpListSkeleton(rows: 6)
          else if (results.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 40),
              child: GpEmptyState(
                icon: GpIcons.search,
                title: t.text('mobile.mods.no_results.title'),
                body: t.text('mobile.mods.no_results.body'),
              ),
            )
          else
            GpGroup(
              children: [
                for (final p in results)
                  GpListRow(
                    leading: GpLeadingTile(
                      initials: initialsFor(p['title'].s),
                      tone: GpTone.accent,
                    ),
                    title: p['title'].s,
                    subtitle: p['description'].os,
                    detail: [
                      p['author'].os,
                      if (p['downloads'].i != null)
                        t.text(
                          'mobile.mods.downloads',
                          args: {'n': p['downloads'].i},
                        ),
                    ].nonNulls.join(' · '),
                    trailing: GpTextButton(
                      label: t.text('mobile.mods.install'),
                      onPressed: () => unawaited(_open(p)),
                    ),
                    onPressed: () => unawaited(_open(p)),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

/// The sheet with the versions of [project] that fit this server; for a
/// modpack each shows its release type and the game version it runs on.
Future<J?> chooseVersion(
  BuildContext context, {
  required ModsController controller,
  required J project,
  required String provider,
  bool modpack = false,
  String? current,
}) async {
  final t = I18nScope.of(context);
  final List<J> versions;
  try {
    versions = await controller.versions(
      project['id'].s,
      provider,
      modpack: modpack,
    );
  } on PanelException catch (e) {
    if (context.mounted) showErrorToast(context, e);
    return null;
  }
  if (!context.mounted) return null;
  if (versions.isEmpty) {
    showToast(context, t.text('mobile.mods.no_versions'));
    return null;
  }
  return pickOption<J>(
    context,
    title: t.text(
      'mobile.mods.versions_of',
      args: {'name': project['title'].os ?? project['id'].s},
    ),
    body: t.text('mobile.mods.versions_body'),
    options: [
      for (final v in versions.take(40))
        GpOption(
          value: v,
          title: v['versionNumber'].os ?? v['name'].os ?? v['id'].s,
          subtitle: [
            if (v['releaseType'].os != null)
              t.text(
                'mobile.mods.release.${v['releaseType'].s}',
                fallback: v['releaseType'].s,
              ),
            v['gameVersions'].strings.take(3).join(', '),
            if (v['publishedAt'].time != null)
              formatDate(v['publishedAt'].time!),
          ].where((s) => s.isNotEmpty).join(' · '),
          selected: v['id'].os == current,
        ),
    ],
  );
}

/// The file of a registry version to install: the primary one, else the
/// first.
J? primaryFile(J version) {
  final files = version['files'].list;
  return files.where((f) => f['primary'].b).firstOrNull ?? files.firstOrNull;
}
