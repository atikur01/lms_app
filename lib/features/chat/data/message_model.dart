class ChatMessageModel {
  const ChatMessageModel({
    required this.id,
    required this.seq,
    required this.clientId,
    required this.courseId,
    required this.userId,
    required this.userName,
    required this.body,
    required this.createdAt,
    this.isPending = false,
  });

  final String id;
  final int seq;
  final String clientId;
  final String courseId;
  final String userId;
  final String userName;
  final String body;
  final DateTime createdAt;
  final bool isPending;

  factory ChatMessageModel.fromJson(Map<String, dynamic> json) {
    return ChatMessageModel(
      id: (json['id'] ?? '').toString(),
      seq: (json['seq'] as num?)?.toInt() ?? 0,
      clientId: (json['clientId'] ?? '').toString(),
      courseId: (json['courseId'] ?? '').toString(),
      userId: (json['userId'] ?? '').toString(),
      userName: (json['userName'] ?? 'Student').toString(),
      body: (json['body'] ?? '').toString(),
      createdAt:
          DateTime.tryParse((json['createdAt'] ?? '').toString()) ??
          DateTime.now(),
    );
  }

  factory ChatMessageModel.fromDb(Map<String, Object?> row) {
    return ChatMessageModel(
      id: row['id'] as String,
      seq: (row['seq'] as int?) ?? 0,
      clientId: row['client_id'] as String,
      courseId: row['course_id'] as String,
      userId: row['user_id'] as String,
      userName: row['user_name'] as String,
      body: row['body'] as String,
      createdAt:
          DateTime.tryParse((row['created_at'] ?? '').toString()) ??
          DateTime.now(),
      isPending: (row['is_pending'] as int?) == 1,
    );
  }

  Map<String, Object?> toDb() {
    return {
      'id': id,
      'seq': seq,
      'client_id': clientId,
      'course_id': courseId,
      'user_id': userId,
      'user_name': userName,
      'body': body,
      'created_at': createdAt.toIso8601String(),
      'is_pending': isPending ? 1 : 0,
    };
  }
}
