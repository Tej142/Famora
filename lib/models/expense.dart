enum ExpenseStatus { pending, partial, cleared }

class ClearingRecord {
  final int id;
  final int expenseId;
  final int amount;
  final String? note;
  final String clearedByName;
  final String clearedByRole;
  final DateTime createdAt;

  const ClearingRecord({
    required this.id,
    required this.expenseId,
    required this.amount,
    this.note,
    required this.clearedByName,
    required this.clearedByRole,
    required this.createdAt,
  });

  factory ClearingRecord.fromJson(Map<String, dynamic> json) {
    final clearer = json['cleared_by'] as Map<String, dynamic>?;
    return ClearingRecord(
      id: (json['id'] as num).toInt(),
      expenseId: (json['expense_id'] as num).toInt(),
      amount: (json['amount'] as num).toInt(),
      note: json['note'] as String?,
      clearedByName: (clearer?['name'] as String?) ?? '',
      clearedByRole: (clearer?['role_label'] as String?) ?? '',
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }
}

class Expense {
  final int id;
  final int familyId;
  final String title;
  final String description;
  final int amount; // whole rupees
  final int clearedAmount;
  final String? category;
  final int uploadedById;
  final String uploadedByName;
  final String uploadedBy; // role label shown in UI
  final DateTime date;
  final DateTime? updatedAt;
  final List<ClearingRecord> clearings;

  Expense({
    this.id = 0,
    this.familyId = 0,
    required this.title,
    required this.description,
    required this.amount,
    required this.uploadedBy,
    required this.date,
    this.clearedAmount = 0,
    this.category,
    this.uploadedById = 0,
    this.uploadedByName = '',
    this.updatedAt,
    this.clearings = const [],
  });

  int get remaining => amount - clearedAmount;

  /// Computed purely from integer amounts (never trusted from stored status).
  ExpenseStatus get status {
    if (clearedAmount <= 0) return ExpenseStatus.pending;
    if (clearedAmount >= amount) return ExpenseStatus.cleared;
    return ExpenseStatus.partial;
  }

  factory Expense.fromJson(Map<String, dynamic> json) {
    final clearingsJson = json['clearings'] as List<dynamic>?;
    return Expense(
      id: (json['id'] as num).toInt(),
      familyId: (json['family_id'] as num?)?.toInt() ?? 0,
      title: (json['title'] as String?) ?? '',
      description: (json['description'] as String?) ?? '',
      amount: (json['amount'] as num).toInt(),
      clearedAmount: (json['cleared_amount'] as num?)?.toInt() ?? 0,
      category: json['category'] as String?,
      uploadedById: (json['uploaded_by_id'] as num?)?.toInt() ?? 0,
      uploadedByName: (json['uploaded_by_name'] as String?) ?? '',
      uploadedBy: (json['uploaded_by_role'] as String?) ?? 'Other',
      date: DateTime.parse(json['created_at'] as String),
      updatedAt: json['updated_at'] != null
          ? DateTime.parse(json['updated_at'] as String)
          : null,
      clearings: clearingsJson == null
          ? const []
          : clearingsJson
              .map((e) => ClearingRecord.fromJson(e as Map<String, dynamic>))
              .toList(),
    );
  }
}
