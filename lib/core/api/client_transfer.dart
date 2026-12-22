part of 'client.dart';

/// A download the user stopped (its `cancel` completed). Not a panel
/// failure: callers end quietly.
class DownloadCancelled implements Exception {
  const DownloadCancelled();
}

/// Uploads and downloads of a [PanelClient].
mixin _PanelTransfers on _PanelTransport {
  /// Sends [body] as is (an octet stream, a text file) and reads a JSON
  /// answer, if any. [onProgress] gets the bytes sent so far; completing
  /// [cancel] aborts the request. No time limit applies, so a large upload
  /// can take as long as it needs.
  Future<J> sendStream(
    String method,
    String path, {
    required Stream<List<int>> body,
    required int length,
    Map<String, String>? query,
    Map<String, String>? headers,
    String contentType = 'application/octet-stream',
    void Function(int sent)? onProgress,
    Future<void>? cancel,
  }) async {
    final session = await _requireSession();
    final request =
        http.AbortableStreamedRequest(
            method,
            _uri(path, query),
            abortTrigger: cancel,
          )
          ..followRedirects = false
          ..contentLength = length
          ..headers['Accept'] = 'application/problem+json, application/json'
          ..headers['Content-Type'] = contentType
          ..headers.addAll(_sessionHeaders(session, csrf: true));
    if (headers != null) request.headers.addAll(headers);
    _trust?.beginAttempt();
    final http.Response response;
    try {
      final sending = _http.send(request);
      var sent = 0;
      final counted = body.map((chunk) {
        sent += chunk.length;
        onProgress?.call(sent);
        return chunk;
      });
      // Not awaited: the body is only read once the connection is open, so
      // waiting here would hang when the panel cannot be reached. A failure
      // to read [body] reaches the request and fails `sending`.
      unawaited(
        request.sink
            .addStream(counted)
            .whenComplete(request.sink.close)
            .then<void>((_) {}, onError: (Object _) {}),
      );
      response = await http.Response.fromStream(await sending);
    } on PanelException {
      rethrow;
    } on Exception catch (e) {
      throw _mapTransportError(e, _trust?.lastRefused);
    }
    await _checkAuthenticated(response);
    if (response.bodyBytes.isEmpty) return J.none;
    try {
      return J(jsonDecode(utf8.decode(response.bodyBytes)));
    } on FormatException {
      return J.none;
    }
  }

  /// Sends one file as `multipart/form-data` (field [field]) without
  /// holding it in memory: the parts around the file are written before
  /// and after [body]. Used by the routes that take a form upload (a mod
  /// file, a module bundle).
  Future<J> sendMultipart(
    String path, {
    required String filename,
    required Stream<List<int>> body,
    required int length,
    String field = 'file',
    Map<String, String> fields = const {},
    Map<String, String>? query,
    Map<String, String>? headers,
    void Function(int sent)? onProgress,
    Future<void>? cancel,
  }) {
    final boundary =
        'gameplane-${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}';
    final safeName = filename
        .replaceAll('"', '_')
        .replaceAll('\r', '_')
        .replaceAll('\n', '_');
    final head = StringBuffer();
    fields.forEach((k, v) {
      head
        ..write('--$boundary\r\n')
        ..write('Content-Disposition: form-data; name="$k"\r\n\r\n')
        ..write('$v\r\n');
    });
    head
      ..write('--$boundary\r\n')
      ..write(
        'Content-Disposition: form-data; name="$field"; '
        'filename="$safeName"\r\n',
      )
      ..write('Content-Type: application/octet-stream\r\n\r\n');
    final before = utf8.encode(head.toString());
    final after = utf8.encode('\r\n--$boundary--\r\n');
    Stream<List<int>> all() async* {
      yield before;
      yield* body;
      yield after;
    }

    return sendStream(
      'POST',
      path,
      body: all(),
      length: before.length + length + after.length,
      query: query,
      headers: headers,
      contentType: 'multipart/form-data; boundary=$boundary',
      onProgress: onProgress,
      cancel: cancel,
    );
  }

  /// Streams the answer of [method] on [path] into [out] (a backup archive,
  /// a file, a capture). [onProgress] gets the bytes written and the total
  /// when the panel says it; completing [cancel] aborts. A failure removes
  /// the partial file.
  Future<void> downloadTo(
    String path,
    File out, {
    String method = 'GET',
    Map<String, Object>? query,
    Map<String, String>? headers,
    Object? body,
    void Function(int done, int? total)? onProgress,
    Future<void>? cancel,
  }) async {
    final session = await _requireSession();
    final request =
        http.AbortableRequest(method, _uri(path, query), abortTrigger: cancel)
          ..followRedirects = false
          ..headers['Accept'] = '*/*'
          ..headers.addAll(_sessionHeaders(session, csrf: method != 'GET'));
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    if (headers != null) request.headers.addAll(headers);
    _trust?.beginAttempt();
    try {
      final streamed = await _http.send(request);
      if (streamed.statusCode < 200 || streamed.statusCode >= 300) {
        await _checkAuthenticated(await http.Response.fromStream(streamed));
        return;
      }
      final sink = out.openWrite();
      var done = 0;
      try {
        await sink.addStream(
          streamed.stream.map((chunk) {
            done += chunk.length;
            onProgress?.call(done, streamed.contentLength);
            return chunk;
          }),
        );
      } finally {
        await sink.close();
      }
    } on PanelException {
      rethrow;
    } on http.RequestAbortedException {
      _removePartial(out);
      throw const DownloadCancelled();
    } on FileSystemException {
      // The phone could not write the file: not a network failure.
      _removePartial(out);
      rethrow;
    } on Exception catch (e) {
      _removePartial(out);
      throw _mapTransportError(e, _trust?.lastRefused);
    }
  }

  static void _removePartial(File out) {
    try {
      if (out.existsSync()) out.deleteSync();
    } on FileSystemException {
      // Nothing more to clean up.
    }
  }
}
