class FamilyMember {
  final int id;
  final String name;
  final String email;
  final String roleLabel;
  final String accessLevel;
  final bool canClear;
  final String status;
  final DateTime createdAt;
  final DateTime? joinedAt;

  const FamilyMember({
    required this.id,
    required this.name,
    required this.email,
    required this.roleLabel,
    required this.accessLevel,
    required this.canClear,
    required this.status,
    required this.createdAt,
    this.joinedAt,
  });

  bool get isFamilyHead => accessLevel == 'family_head';

  String get displayAccessLevel =>
      isFamilyHead ? 'Family Head' : 'Member';

  factory FamilyMember.fromJson(Map<String, dynamic> json) {
    return FamilyMember(
      id: (json['id'] as num).toInt(),
      name: (json['name'] as String?) ?? '',
      email: (json['email'] as String?) ?? '',
      roleLabel: (json['role_label'] as String?) ?? 'Other',
      accessLevel: (json['access_level'] as String?) ?? 'member',
      canClear: (json['can_clear'] as bool?) ?? false,
      status: (json['status'] as String?) ?? 'active',
      createdAt: DateTime.parse(json['created_at'] as String),
      joinedAt: json['joined_at'] != null
          ? DateTime.parse(json['joined_at'] as String)
          : null,
    );
  }
}
