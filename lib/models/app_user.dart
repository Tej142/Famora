/// Authenticated user model matching the `/api/v1/auth/*` JSON payload.
class AppUser {
  final int id;
  final int? familyId;
  final String? familyName;
  final String name;
  final String email;
  final String roleLabel;
  final String accessLevel;
  final bool canClear;
  final String status;
  final DateTime createdAt;
  final DateTime? joinedAt;

  const AppUser({
    required this.id,
    required this.familyId,
    required this.familyName,
    required this.name,
    required this.email,
    required this.roleLabel,
    required this.accessLevel,
    required this.canClear,
    required this.status,
    required this.createdAt,
    required this.joinedAt,
  });

  bool get isSuperAdmin => accessLevel == 'super_admin';
  bool get isFamilyHead => accessLevel == 'family_head';
  bool get isPending => status == 'pending';
  bool get isActive => status == 'active';

  String get displayAccessLevel => switch (accessLevel) {
        'super_admin' => 'Super Admin',
        'family_head' => 'Family Head',
        _ => 'Member',
      };

  factory AppUser.fromJson(Map<String, dynamic> json) {
    return AppUser(
      id: (json['id'] as num).toInt(),
      familyId: (json['family_id'] as num?)?.toInt(),
      familyName: json['family_name'] as String?,
      name: (json['name'] as String?) ?? '',
      email: (json['email'] as String?) ?? '',
      roleLabel: (json['role_label'] as String?) ?? 'Other',
      accessLevel: (json['access_level'] as String?) ?? 'member',
      canClear: (json['can_clear'] as bool?) ?? false,
      status: (json['status'] as String?) ?? 'pending',
      createdAt: DateTime.parse(json['created_at'] as String),
      joinedAt: json['joined_at'] != null
          ? DateTime.parse(json['joined_at'] as String)
          : null,
    );
  }
}
