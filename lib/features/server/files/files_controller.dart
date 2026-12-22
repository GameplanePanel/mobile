import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';

import '../../../core/api/client.dart';
import '../../../core/api/errors.dart';
import '../tab_base.dart';

/// One entry of a folder (`GET /servers/{name}/files/list`).
class FileEntry {
  const FileEntry({
    required this.name,
    required this.path,
    required this.size,
    required this.dir,
    this.modified,
  });

  factory FileEntry.fromJson(J j, String folder) {
    final name = j['name'].s;
    final path = j['path'].os ?? joinPath(folder, name);
    return FileEntry(
      name: name,
      path: path.startsWith('/') ? path : '/$path',
      size: j['size'].i ?? 0,
      dir: j['dir'].b,
      modified: j['modTime'].time,
    );
  }

  final String name;

  /// Path from the server's data folder, starting with `/`.
  final String path;
  final int size;
  final bool dir;
  final DateTime? modified;
}

/// [folder] + `/` + [name].
String joinPath(String folder, String name) =>
    folder == '/' || folder.isEmpty ? '/$name' : '$folder/$name';

/// The folder of [path].
String parentPath(String path) {
  final i = path.lastIndexOf('/');
  return i <= 0 ? '/' : path.substring(0, i);
}

/// A name the panel accepts for a new file or folder: not empty, no `/`,
/// not `.` or `..`.
bool validFileName(String name) =>
    name.isNotEmpty &&
    !name.contains('/') &&
    !name.contains('\u0000') &&
    name != '.' &&
    name != '..';

enum UploadStatus { waiting, sending, done, failed, cancelled }

/// One file of the upload tray.
class UploadItem {
  UploadItem(this.file, this.folder, this.size);

  final XFile file;
  final String folder;
  final int size;
  UploadStatus status = UploadStatus.waiting;
  int sent = 0;
  Object? error;
  Completer<void>? _cancel;

  String get name => file.name;
}

/// Files of one server: the folder on show, a selection, and the uploads,
/// which go one after the other as raw `PUT /files/stream` bodies so a
/// large file needs no memory and shows its progress.
class FilesController extends ServerTabController {
  FilesController({required super.client, required super.server});

  String _path = '/';
  List<FileEntry>? _entries;
  Object? _error;
  bool _loading = false;
  final Set<String> _selected = {};
  bool _selecting = false;
  final List<UploadItem> _uploads = [];
  bool _uploading = false;

  String get path => _path;
  List<FileEntry>? get entries => _entries;
  Object? get error => _error;
  bool get loading => _loading;
  bool get selecting => _selecting;
  Set<String> get selected => _selected;
  List<UploadItem> get uploads => _uploads;

  @override
  String get viewAction => ServerActions.filesList;

  bool get canRead => can(ServerActions.filesRead);
  bool get canDownload => can(ServerActions.filesDownload);
  bool get canWrite => can(ServerActions.filesWrite);
  bool get canCreate => can(ServerActions.filesCreate);
  bool get canUpload => can(ServerActions.filesUpload);
  bool get canMkdir => can(ServerActions.filesMkdir);
  bool get canRename => can(ServerActions.filesRename);
  bool get canDelete => can(ServerActions.filesDelete);
  bool get canZip =>
      can(ServerActions.filesArchiveCreate) &&
      can(ServerActions.filesArchiveDownload);

  /// Any change is allowed (the + button and the ⋮ of the rows).
  bool get canChange =>
      canCreate || canUpload || canMkdir || canRename || canDelete;

  /// [error] is the panel's 404 for a server that is still listed but not
  /// running (failed or stopped): its files pod could not be reached. The
  /// panel uses 404 for a missing server too, so this needs the server to
  /// still be on show.
  bool serverDown(Object error) {
    final s = server.server;
    return error is ApiError &&
        error.isNotFoundOrHidden &&
        s != null &&
        s.phase != 'Running';
  }

  Future<void> open(String folder) async {
    if (folder != _path) {
      _path = folder;
      _entries = null;
      _error = null;
      endSelection();
    }
    await refresh();
  }

  Future<void> up() => open(parentPath(_path));

  @override
  Future<void> refresh() async {
    if (disposed) return;
    final folder = _path;
    _loading = true;
    notify();
    try {
      final answer = await request(
        'GET',
        '/files/list',
        query: {'path': folder},
      );
      if (folder != _path) return;
      final list = [for (final j in answer.list) FileEntry.fromJson(j, folder)]
        ..sort((a, b) {
          if (a.dir != b.dir) return a.dir ? -1 : 1;
          return a.name.toLowerCase().compareTo(b.name.toLowerCase());
        });
      _entries = list;
      _error = null;
    } on PanelException catch (e) {
      if (folder == _path) _error = await failed(e);
    } finally {
      if (folder == _path) {
        _loading = false;
        notify();
      }
    }
  }

  // ---- selection ----

  void startSelection(FileEntry first) {
    _selecting = true;
    _selected
      ..clear()
      ..add(first.path);
    notify();
  }

  void toggle(FileEntry e) {
    if (!_selected.remove(e.path)) _selected.add(e.path);
    if (_selected.isEmpty) _selecting = false;
    notify();
  }

  void endSelection() {
    _selecting = false;
    _selected.clear();
    notify();
  }

  // ---- changes ----

  Future<void> mkdir(String name) async {
    await guard(
      () => request(
        'POST',
        '/files/mkdir',
        query: {'path': joinPath(_path, name)},
      ),
      ServerActions.filesMkdir,
    );
    await refresh();
  }

  /// Creates an empty text file.
  Future<void> createFile(String name) async {
    await guard(
      () => client.sendStream(
        'POST',
        client.serverPath(target, '/files/create'),
        body: const Stream<List<int>>.empty(),
        length: 0,
        query: client.serverQuery(target, {'path': joinPath(_path, name)}),
        headers: client.serverHeaders(target),
      ),
      ServerActions.filesCreate,
    );
    await refresh();
  }

  Future<void> rename(FileEntry e, String name) async {
    await guard(
      () => request(
        'POST',
        '/files/rename',
        body: {'from': e.path, 'to': joinPath(parentPath(e.path), name)},
      ),
      ServerActions.filesRename,
    );
    await refresh();
  }

  /// Deletes [paths]; folders with everything inside.
  Future<void> delete(List<FileEntry> items) async {
    var deleted = false;
    try {
      await guard(() async {
        for (final e in items) {
          await request(
            'DELETE',
            '/files/delete',
            query: {'path': e.path, if (e.dir) 'recursive': 'true'},
          );
        }
      }, ServerActions.filesDelete);
      deleted = true;
    } finally {
      // Some may be gone even when a later one failed. The error does not
      // wait for the list.
      endSelection();
      if (!deleted) unawaited(refresh());
    }
    await refresh();
  }

  /// The text of [path] (`GET /files/read`, at most 2 MiB).
  Future<String> read(String path) => guard(
    () => client.text(
      client.serverPath(target, '/files/read'),
      query: client.serverQuery(target, {'path': path}),
      headers: client.serverHeaders(target),
    ),
    ServerActions.filesRead,
  );

  /// Saves [text] into [path] (`POST /files/write`).
  Future<void> write(String path, String text) {
    final bytes = utf8.encode(text);
    return guard(
      () => client.sendStream(
        'POST',
        client.serverPath(target, '/files/write'),
        body: Stream<List<int>>.value(bytes),
        length: bytes.length,
        query: client.serverQuery(target, {'path': path}),
        headers: client.serverHeaders(target),
      ),
      ServerActions.filesWrite,
    );
  }

  /// Saves one file into [out] (`GET /files/download`).
  Future<void> download(FileEntry e, File out) => guard(
    () => client.downloadTo(
      client.serverPath(target, '/files/download'),
      out,
      query: client.serverQuery(target, {
        'path': e.path,
        if (target.uid.isNotEmpty) 'expectedUID': target.uid,
      }),
      headers: client.serverHeaders(target),
    ),
    ServerActions.filesDownload,
  );

  /// Saves the selection as one ZIP into [out] (`GET /files/archive` with
  /// one `path` per entry).
  Future<void> downloadZip(List<String> paths, File out) => guard(
    () => client.downloadTo(
      client.serverPath(target, '/files/archive'),
      out,
      query: <String, Object>{...target.query, 'path': paths},
      headers: client.serverHeaders(target),
    ),
    ServerActions.filesArchiveDownload,
  );

  // ---- uploads ----

  Future<void> upload(List<XFile> files) async {
    for (final f in files) {
      _uploads.add(UploadItem(f, _path, await f.length()));
    }
    notify();
    unawaited(_pump());
  }

  Future<void> _pump() async {
    if (_uploading) return;
    _uploading = true;
    try {
      while (!disposed) {
        final next = _uploads
            .where((u) => u.status == UploadStatus.waiting)
            .firstOrNull;
        if (next == null) break;
        await _send(next);
      }
    } finally {
      _uploading = false;
    }
    if (!disposed && _uploads.every((u) => u.status != UploadStatus.failed)) {
      // Done entries leave the tray a moment after the last one.
      Timer(const Duration(seconds: 3), () {
        if (disposed) return;
        _uploads.removeWhere(
          (u) =>
              u.status == UploadStatus.done ||
              u.status == UploadStatus.cancelled,
        );
        notify();
      });
    }
  }

  Future<void> _send(UploadItem u) async {
    u
      ..status = UploadStatus.sending
      ..sent = 0
      ..error = null
      .._cancel = Completer<void>();
    notify();
    try {
      await client.sendStream(
        'PUT',
        client.serverPath(target, '/files/stream'),
        body: u.file.openRead(),
        length: u.size,
        query: client.serverQuery(target, {'path': joinPath(u.folder, u.name)}),
        headers: client.serverHeaders(target),
        cancel: u._cancel!.future,
        onProgress: (sent) {
          u.sent = sent;
          notify();
        },
      );
      u.status = UploadStatus.done;
      if (u.folder == _path) unawaited(refresh());
    } on PanelException catch (e) {
      if (u.status == UploadStatus.cancelled) return;
      u
        ..status = UploadStatus.failed
        ..error = await failed(e, ServerActions.filesUpload);
    } on Object catch (e) {
      // An abort of a cancelled upload, or the file could not be read.
      if (u.status != UploadStatus.cancelled) {
        u
          ..status = UploadStatus.failed
          ..error = e;
      }
    } finally {
      notify();
    }
  }

  void cancelUpload(UploadItem u) {
    final c = u._cancel;
    u.status = UploadStatus.cancelled;
    if (c != null && !c.isCompleted) c.complete();
    _uploads.remove(u);
    notify();
  }

  void cancelAll() {
    for (final u in [..._uploads]) {
      if (u.status == UploadStatus.waiting ||
          u.status == UploadStatus.sending) {
        cancelUpload(u);
      }
    }
    _uploads.clear();
    notify();
  }

  void retry(UploadItem u) {
    u.status = UploadStatus.waiting;
    notify();
    unawaited(_pump());
  }

  @override
  void dispose() {
    for (final u in _uploads) {
      final c = u._cancel;
      if (c != null && !c.isCompleted) c.complete();
    }
    super.dispose();
  }
}
