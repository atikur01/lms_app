import 'dart:convert';

enum SyncPhase { idle, syncing, offline, error }

class SyncSnapshot {
  const SyncSnapshot({
    required this.phase,
    required this.pendingCount,
    required this.conflictCount,
    required this.isOnline,
    this.lastSyncedAt,
    this.lastError,
  });

  final SyncPhase phase;
  final int pendingCount;
  final int conflictCount;
  final bool isOnline;
  final DateTime? lastSyncedAt;
  final String? lastError;

  static const initial = SyncSnapshot(
    phase: SyncPhase.idle,
    pendingCount: 0,
    conflictCount: 0,
    isOnline: true,
  );

  SyncSnapshot copyWith({
    SyncPhase? phase,
    int? pendingCount,
    int? conflictCount,
    bool? isOnline,
    DateTime? lastSyncedAt,
    String? lastError,
    bool clearError = false,
  }) {
    return SyncSnapshot(
      phase: phase ?? this.phase,
      pendingCount: pendingCount ?? this.pendingCount,
      conflictCount: conflictCount ?? this.conflictCount,
      isOnline: isOnline ?? this.isOnline,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      lastError: clearError ? null : (lastError ?? this.lastError),
    );
  }
}

class QueuedMutation {
  const QueuedMutation({
    required this.mutationId,
    required this.type,
    required this.entityId,
    required this.payload,
    required this.attempts,
    required this.createdAt,
    this.baseRev,
    this.lastError,
  });

  final String mutationId;
  final String type;
  final String entityId;
  final int? baseRev;
  final Map<String, dynamic> payload;
  final int attempts;
  final String? lastError;
  final DateTime createdAt;

  Map<String, dynamic> toApiJson() {
    final map = <String, dynamic>{
      'mutationId': mutationId,
      'type': type,
      'data': payload,
    };
    if (baseRev != null) {
      map['baseRev'] = baseRev;
    }
    return map;
  }

  factory QueuedMutation.fromDb(Map<String, Object?> row) {
    return QueuedMutation(
      mutationId: row['mutation_id'] as String,
      type: row['type'] as String,
      entityId: row['entity_id'] as String,
      baseRev: row['base_rev'] as int?,
      payload: Map<String, dynamic>.from(
        jsonDecode(row['payload_json'] as String) as Map,
      ),
      attempts: (row['attempts'] as int?) ?? 0,
      lastError: row['last_error'] as String?,
      createdAt:
          DateTime.tryParse(row['created_at'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}

class SyncConflict {
  const SyncConflict({
    required this.id,
    required this.entityType,
    required this.entityId,
    required this.localPayload,
    required this.message,
    required this.createdAt,
    this.serverRecord,
  });

  final String id;
  final String entityType;
  final String entityId;
  final Map<String, dynamic> localPayload;
  final Map<String, dynamic>? serverRecord;
  final String message;
  final DateTime createdAt;

  factory SyncConflict.fromDb(Map<String, Object?> row) {
    final serverRaw = row['server_record_json'] as String?;
    return SyncConflict(
      id: row['id'] as String,
      entityType: row['entity_type'] as String,
      entityId: row['entity_id'] as String,
      localPayload: Map<String, dynamic>.from(
        jsonDecode(row['local_payload_json'] as String) as Map,
      ),
      serverRecord: serverRaw == null
          ? null
          : Map<String, dynamic>.from(jsonDecode(serverRaw) as Map),
      message: row['message'] as String,
      createdAt:
          DateTime.tryParse(row['created_at'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}
