class SessionModel {
  const SessionModel({
    required this.id,
    required this.deviceName,
    required this.createdAt,
    required this.lastUsedAt,
    required this.expiresAt,
    required this.isCurrent,
  });

  final String id;
  final String? deviceName;
  final DateTime createdAt;
  final DateTime lastUsedAt;
  final DateTime expiresAt;
  final bool isCurrent;

  factory SessionModel.fromJson(Map<String, dynamic> json) {
    return SessionModel(
      id: (json['id'] ?? '').toString(),
      deviceName: json['deviceName']?.toString(),
      createdAt:
          DateTime.tryParse((json['createdAt'] ?? '').toString()) ??
          DateTime.now(),
      lastUsedAt:
          DateTime.tryParse((json['lastUsedAt'] ?? '').toString()) ??
          DateTime.now(),
      expiresAt:
          DateTime.tryParse((json['expiresAt'] ?? '').toString()) ??
          DateTime.now(),
      isCurrent: json['isCurrent'] == true,
    );
  }
}
