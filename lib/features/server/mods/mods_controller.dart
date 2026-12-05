import 'dart:async';

import 'package:file_selector/file_selector.dart';

import '../../../core/api/client.dart';
import '../../../core/api/errors.dart';
import '../tab_base.dart';

/// The game module's mod support (`spec.capabilities.mods` of the
/// server's template), read once per screen.
class ModsSupport {
  const ModsSupport(this.raw);

  final J raw;

  /// The game takes mods at all.
  bool get any => !raw.isNull;

  /// The server downloads its own mods from a list of ids (ARK, Project
  /// Zomboid, Steam Workshop): edits are saved together and restart it.
  bool get idList => !raw['idList'].isNull;

  /// The game declares a registry to browse.
  bool get registry => !raw['registry'].isNull;

  /// Hosts a mod may be downloaded from by URL; empty when any host is
  /// allowed by the panel's own policy.
  List<String> get allowedHosts => raw.at('install.allowedHosts').strings;

  /// File extensions the game loads (".jar").
  List<String> get extensions => raw['extensions'].strings;
}

/// The Mods tab of one server: installed mods (`GET /mods`) or, for an
/// id-list game, the list of ids (`GET /mods/ids`) with a draft that is
/// saved at once; update check, install from a registry or a URL, upload,
/// remove.
class ModsController extends ServerTabController {
  ModsController({required super.client, required super.server});

  ModsSupport? _support;
  List<J>? _mods;
  Object? _error;
  bool _loading = false;
  Map<String, J> _updates = const {};
  bool _checking = false;
  DateTime? _checkedAt;
  List<J>? _savedIds;
  List<J>? _draftIds;
  bool _saving = false;
  List<J>? _providers;

  ModsSupport? get support => _support;
  List<J>? get mods => _mods;
  Object? get error => _error;
  bool get loading => _loading;
  Map<String, J> get updates => _updates;
  bool get checking => _checking;
  DateTime? get checkedAt => _checkedAt;
  bool get saving => _saving;

  /// The id list as edited, for an id-list game.
  List<J>? get ids => _draftIds ?? _savedIds;
  bool get idsDirty => _draftIds != null;

  /// Registries this game can browse for mods.
  List<J> get providers => [
    for (final p in _providers ?? const <J>[])
      if (p['modsBrowse'].ob != false) p,
  ];

  /// Registries that offer modpacks.
  List<J> get packProviders => [
    for (final p in _providers ?? const <J>[])
      if (p['modpacks'].b &&
          p['modpacksBlockedReason'].os != 'curseforge_key_not_shared')
        p,
  ];

  List<J> get allProviders => _providers ?? const [];

  @override
  String get viewAction => ServerActions.contentView;

  bool get canBrowse => can(ServerActions.contentBrowse);
  bool get canInstall => can(ServerActions.contentInstall);
  bool get canUpdate => can(ServerActions.contentUpdate);
  bool get canInstallUrl => can(ServerActions.contentInstallUrl);
  bool get canUpload => can(ServerActions.contentUpload);
  bool get canRemove => can(ServerActions.contentRemove);
  bool get canPackInstall => can(ServerActions.contentPackInstall);
  bool get canPackReplace => can(ServerActions.contentPackReplace);
  bool get canPackRemove => can(ServerActions.contentPackRemove);

  /// Any of Install mod's three ways.
  bool get canAdd =>
      (canInstall && canBrowse && (_support?.registry ?? false)) ||
      canInstallUrl ||
      canUpload;

  @override
  Future<void> refresh() async {
    if (disposed) return;
    _loading = true;
    notify();
    try {
      if (_support == null) {
        final template = await request('GET', '/template');
        _support = ModsSupport(template.at('spec.capabilities.mods'));
      }
      final support = _support!;
      if (support.registry && canBrowse && _providers == null) {
        try {
          _providers = (await request('GET', '/mods/registry/providers')).list;
        } on PanelException {
          _providers = const [];
        }
      }
      if (!support.any) {
        _mods = const [];
      } else if (support.idList) {
        _savedIds = (await request('GET', '/mods/ids')).list;
        _mods = const [];
      } else {
        _mods = (await request('GET', '/mods')).list
          ..sort(
            (a, b) =>
                _label(a).toLowerCase().compareTo(_label(b).toLowerCase()),
          );
      }
      _error = null;
    } on PanelException catch (e) {
      _error = await failed(e);
    } finally {
      _loading = false;
      notify();
    }
  }

  static String _label(J mod) => mod.at('meta.projectName').os ?? mod['name'].s;

  /// `GET /mods/updates`: the managed mods with a newer version.
  Future<void> checkUpdates() async {
    _checking = true;
    notify();
    try {
      final answer = await guard(
        () => request('GET', '/mods/updates'),
        ServerActions.contentBrowse,
      );
      _updates = {for (final u in answer['updates'].list) u['name'].s: u};
      _checkedAt = answer['checkedAt'].time ?? DateTime.now();
    } finally {
      _checking = false;
      notify();
    }
  }

  /// Installs [file] of a registry [version] (`POST /mods/install`), in
  /// place of [replaces] for an update or another version.
  Future<void> install({
    required J file,
    required String provider,
    required String projectId,
    String? projectName,
    J? version,
    String? replaces,
  }) async {
    await guard(
      () => request(
        'POST',
        '/mods/install',
        body: {
          'url': file['downloadUrl'].s,
          'name': ?file['filename'].os,
          'replaces': ?replaces,
          'meta': {
            'provider': provider,
            'projectId': projectId,
            'projectName': ?projectName,
            'versionId': ?version?['id'].os,
            'versionNumber':
                version?['versionNumber'].os ?? version?['name'].os,
          },
        },
      ),
      replaces == null
          ? ServerActions.contentInstall
          : ServerActions.contentUpdate,
    );
    _updates = {..._updates}..remove(replaces);
    await refresh();
  }

  /// Applies one update of `GET /mods/updates`.
  Future<void> applyUpdate(J update) => install(
    file: update['file'],
    provider: update['provider'].s,
    projectId: update['projectId'].s,
    projectName: update['projectName'].os,
    version: J({
      'id': update['latestVersionId'].s,
      'versionNumber': update['latestVersionNumber'].os,
    }),
    replaces: update['name'].s,
  );

  Future<void> installUrl(String url, String? name) async {
    await guard(
      () => request(
        'POST',
        '/mods/install',
        body: {'url': url, if (name != null && name.isNotEmpty) 'name': name},
      ),
      ServerActions.contentInstallUrl,
    );
    await refresh();
  }

  Future<void> upload(XFile file) async {
    final length = await file.length();
    await guard(
      () => client.sendMultipart(
        client.serverPath(target, '/mods/upload'),
        filename: file.name,
        body: file.openRead(),
        length: length,
        query: client.serverQuery(target),
        headers: client.serverHeaders(target),
      ),
      ServerActions.contentUpload,
    );
    await refresh();
  }

  Future<void> remove(J mod) async {
    await guard(
      () => request('DELETE', '/mods', query: {'name': mod['name'].s}),
      ServerActions.contentRemove,
    );
    await refresh();
  }

  /// Versions of a registry project that fit this server, newest first.
  Future<List<J>> versions(
    String project,
    String provider, {
    bool modpack = false,
  }) async => (await guard(
    () => request(
      'GET',
      '/mods/registry/projects/${Uri.encodeComponent(project)}/versions',
      query: {'provider': provider, if (modpack) 'type': 'modpack'},
    ),
    ServerActions.contentBrowse,
  )).list;

  /// `GET /mods/registry/search`.
  Future<List<J>> search({
    required String provider,
    String query = '',
    String sort = '',
    bool modpack = false,
    int offset = 0,
  }) async => (await guard(
    () => request(
      'GET',
      '/mods/registry/search',
      query: {
        'provider': provider,
        if (query.isNotEmpty) 'q': query,
        if (sort.isNotEmpty) 'sort': sort,
        'type': modpack ? 'modpack' : 'mod',
        'limit': '24',
        if (offset > 0) 'offset': '$offset',
      },
    ),
    ServerActions.contentBrowse,
  )).list;

  // ---- id-list games ----

  void addId(String id, String? name) {
    final list = [...?ids];
    if (list.any((e) => e['id'].s == id)) return;
    list.add(J({'id': id, if (name != null && name.isNotEmpty) 'name': name}));
    _draftIds = list;
    notify();
  }

  void removeId(J entry) {
    _draftIds = [
      for (final e in ids ?? const <J>[])
        if (e['id'].s != entry['id'].s) e,
    ];
    notify();
  }

  void discardIds() {
    _draftIds = null;
    notify();
  }

  /// `PUT /mods/ids`: the whole list; the server restarts.
  Future<void> saveIds() async {
    final draft = _draftIds;
    if (draft == null) return;
    _saving = true;
    notify();
    try {
      final saved = await guard(
        () => request(
          'PUT',
          '/mods/ids',
          body: [for (final e in draft) e.copy()],
        ),
        ServerActions.contentInstall,
      );
      _savedIds = saved.isList ? saved.list : draft;
      _draftIds = null;
    } finally {
      _saving = false;
      notify();
    }
  }
}
