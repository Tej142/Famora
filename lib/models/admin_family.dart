class AdminFamily {
  final int id;
  final String name;
  final String code;
  final bool isActive;
  final int activeMemberCount;
  final int pendingRequestCount;
  final DateTime createdAt;
  final DateTime? deactivatedAt;

  const AdminFamily({
    required this.id,
    required this.name,
    required this.code,
    required this.isActive,
    required this.activeMemberCount,
    required this.pendingRequestCount,
    required this.createdAt,
    this.deactivatedAt,
  });

  factory AdminFamily.fromJson(Map<String, dynamic> json) {
    return AdminFamily(
      id: (json['id'] as num).toInt(),
      name: (json['name'] as String?) ?? '',
      code: (json['code'] as String?) ?? '',
      isActive: (json['is_active'] as bool?) ?? true,
      activeMemberCount: (json['active_member_count'] as num?)?.toInt() ?? 0,
      pendingRequestCount:
          (json['pending_request_count'] as num?)?.toInt() ?? 0,
      createdAt: DateTime.parse(json['created_at'] as String),
      deactivatedAt: json['deactivated_at'] != null
          ? DateTime.parse(json['deactivated_at'] as String)
          : null,
    );
  }
}
