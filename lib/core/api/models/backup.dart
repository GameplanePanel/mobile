import 'json_object.dart';

/// A backup as the panel returns it (`GET /backups`). The wire shape is the
/// Kubernetes `Backup` object (`Backup` and `BackupStatus` in
/// `operator/api/v1alpha1/backup_types.go`, `Backup` in `web/src/types.ts`);
/// only what the app shows is kept.
class Backup {
  const Backup({
    required this.name,
    required this.namespace,
    required this.serverName,
    required this.phase,
    this.repoName,
    this.createdAt,
    this.startedAt,
    this.completedAt,
    this.size,
    this.failureMessage,
    this.snapshotReady,
    this.scheduleName,
  });

  factory Backup.fromJson(JsonObject json) {
    final meta = json.object('metadata');
    final status = json.optObject('status');
    return Backup(
      name: meta.string('name'),
      namespace: meta.optString('namespace') ?? '',
      createdAt: meta.optDateTime('creationTimestamp'),
      serverName: json.object('spec').object('serverRef').string('name'),
      repoName: json.object('spec').optObject('repoRef')?.optString('name'),
      phase: status?.optString('phase') ?? 'Pending',
      startedAt: status?.optDateTime('startTime'),
      completedAt: status?.optDateTime('completionTime'),
      size: status?.optString('size'),
      failureMessage: status?.optString('message'),
      snapshotReady: status?.optBool('snapshotReady'),
      scheduleName: json
          .object('spec')
          .optObject('origin')
          ?.optString('scheduleName'),
    );
  }

  /// Reads the `items` of a `GET /backups` answer (a Kubernetes list).
  static List<Backup> listFromJson(Object? decoded) =>
      JsonObject.of(decoded).list('items', Backup.fromJson);

  final String name;
  final String namespace;
  final DateTime? createdAt;

  /// `spec.serverRef.name`.
  final String serverName;

  /// `spec.repoRef.name`: the backup destination, when the backup has one.
  final String? repoName;

  /// `status.phase`: `Pending`, `Running`, `Succeeded` or `Failed`.
  final String phase;
  final DateTime? startedAt;
  final DateTime? completedAt;

  /// `status.size`, the panel's own text (for example `1.2 GiB`).
  final String? size;

  /// `status.message`: the reason when [phase] is `Failed`.
  final String? failureMessage;

  /// `status.snapshotReady`; null when the panel does not report it.
  final bool? snapshotReady;

  /// `spec.origin.scheduleName`: set on a backup a schedule made.
  final String? scheduleName;

  /// True for a backup a schedule made, false for a manual one.
  bool get scheduled => (scheduleName ?? '').isNotEmpty;
}
