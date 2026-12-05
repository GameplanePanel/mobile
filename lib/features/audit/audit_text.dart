import '../../core/api/client.dart';
import '../../core/i18n/translator.dart';

/// What an entry of the panel's audit log (`GET /admin/audit`) did, in one
/// sentence ("admin started mc-survival"). The log records the request
/// (method, path, status), so the sentence is read from the route; a route
/// the app does not know shows the method and path.
String auditSentence(Translator t, J event) {
  final actor = event['actor'].os ?? '';
  final who = actor.isEmpty ? t.text('mobile.audit.someone') : actor;
  final method = event['method'].s.toUpperCase();
  final path = _route(event['path'].s);
  final status = event['status'].i ?? 0;
  final failed = status >= 400;
  String say(String key, [String? target]) => t.text(
    'mobile.audit.sentence.$key',
    args: {'actor': who, 'target': target ?? _target(event, path)},
  );
  if (path.startsWith('/auth/login')) {
    return say(failed ? 'sign_in_failed' : 'sign_in');
  }
  if (path.startsWith('/auth/logout')) return say('sign_out');
  final server = RegExp(r'^/servers/([^/:?]+)(?::([a-z-]+))?').firstMatch(path);
  if (server != null && !failed) {
    final verb = server.group(2) ?? '';
    final name = server.group(1)!;
    switch (verb) {
      case 'start' || 'stop' || 'restart' || 'wake' || 'clone' || 'transfer':
        return say(verb, name);
      case 'wipe-data':
        return say('wipe', name);
    }
  }
  if (path.startsWith('/backups') && method == 'POST' && !failed) {
    return say('backup');
  }
  if (path.startsWith('/restores') && method == 'POST' && !failed) {
    return say('restore');
  }
  if (failed) {
    return t.text(
      'mobile.audit.sentence.failed',
      args: {'actor': who, 'method': method, 'path': path},
    );
  }
  final key = switch (method) {
    'POST' => 'create',
    'PUT' || 'PATCH' => 'update',
    'DELETE' => 'delete',
    _ => null,
  };
  if (key == null) {
    return t.text(
      'mobile.audit.sentence.other',
      args: {'actor': who, 'method': method, 'path': path},
    );
  }
  return say(key);
}

/// The tone of an entry's dot: refused or failed requests amber, starts
/// green, the rest neutral.
enum AuditTone { neutral, success, warning }

AuditTone auditTone(J event) {
  final status = event['status'].i ?? 0;
  if (status >= 400) return AuditTone.warning;
  if (_route(event['path'].s).contains(':start')) return AuditTone.success;
  return AuditTone.neutral;
}

/// The path without the API prefix and the query.
String _route(String path) {
  var p = path;
  final q = p.indexOf('?');
  if (q >= 0) p = p.substring(0, q);
  for (final prefix in ['/api/v1', '/api']) {
    if (p.startsWith(prefix)) {
      p = p.substring(prefix.length);
      break;
    }
  }
  return p;
}

/// What the entry acted on: the panel's `target`, else the last part of
/// the path.
String _target(J event, String path) {
  final target = event['target'].os;
  if (target != null && target.isNotEmpty) return target;
  final parts = path.split('/').where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return path;
  return parts.last.split(':').first;
}
