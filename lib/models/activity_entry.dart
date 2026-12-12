class ActivityActor {
  final int id;
  final String name;
  final String roleLabel;

  const ActivityActor({
    required this.id,
    required this.name,
    required this.roleLabel,
  });

  factory ActivityActor.fromJson(Map<String, dynamic> json) {
    return ActivityActor(
      id: (json['id'] as num).toInt(),
      name: (json['name'] as String?) ?? '',
      roleLabel: (json['role_label'] as String?) ?? '',
    );
  }
}

class ActivityEntry {
  final int id;
  final int familyId;
  final String action;
  final String summary;
  final Map<String, dynamic> details;
  final int? expenseId;
  final int? earningId;
  final ActivityActor? actor;
  final ActivityActor? targetUser;
  final DateTime createdAt;

  const ActivityEntry({
    required this.id,
    required this.familyId,
    required this.action,
    required this.summary,
    required this.details,
    this.expenseId,
    this.earningId,
    this.actor,
    this.targetUser,
    required this.createdAt,
  });

  factory ActivityEntry.fromJson(Map<String, dynamic> json) {
    return ActivityEntry(
      id: (json['id'] as num).toInt(),
      familyId: (json['family_id'] as num?)?.toInt() ?? 0,
      action: (json['action'] as String?) ?? '',
      summary: (json['summary'] as String?) ?? '',
      details: (json['details'] as Map<String, dynamic>?) ?? const {},
      expenseId: (json['expense_id'] as num?)?.toInt(),
      earningId: (json['earning_id'] as num?)?.toInt(),
      actor: json['actor'] != null
          ? ActivityActor.fromJson(json['actor'] as Map<String, dynamic>)
          : null,
      targetUser: json['target_user'] != null
          ? ActivityActor.fromJson(json['target_user'] as Map<String, dynamic>)
          : null,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }
}
