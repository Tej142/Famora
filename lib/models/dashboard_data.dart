import 'activity_entry.dart';

class DashboardWaitingItem {
  final int id;
  final String title;
  final int amount;
  final int remainingAmount;
  final String status;
  final String uploadedByRole;
  final DateTime createdAt;

  const DashboardWaitingItem({
    required this.id,
    required this.title,
    required this.amount,
    required this.remainingAmount,
    required this.status,
    required this.uploadedByRole,
    required this.createdAt,
  });

  factory DashboardWaitingItem.fromJson(Map<String, dynamic> json) {
    return DashboardWaitingItem(
      id: (json['id'] as num).toInt(),
      title: (json['title'] as String?) ?? '',
      amount: (json['amount'] as num).toInt(),
      remainingAmount: (json['remaining_amount'] as num).toInt(),
      status: (json['status'] as String?) ?? 'pending',
      uploadedByRole: (json['uploaded_by_role'] as String?) ?? '',
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }
}

class DashboardClearedItem {
  final int id;
  final String title;
  final int amount;
  final String clearedByRole;
  final DateTime clearedAt;

  const DashboardClearedItem({
    required this.id,
    required this.title,
    required this.amount,
    required this.clearedByRole,
    required this.clearedAt,
  });

  factory DashboardClearedItem.fromJson(Map<String, dynamic> json) {
    return DashboardClearedItem(
      id: (json['id'] as num).toInt(),
      title: (json['title'] as String?) ?? '',
      amount: (json['amount'] as num).toInt(),
      clearedByRole: (json['cleared_by_role'] as String?) ?? '',
      clearedAt: DateTime.parse(json['cleared_at'] as String),
    );
  }
}

class DashboardMonth {
  final String month;
  final String label;
  final bool isCurrent;
  final int expenseCount;
  final int totalAmount;
  final int clearedAmount;
  final int remainingAmount;
  final int pendingAmount;
  final int percentCleared;
  final int earned;
  final int paid;
  final int leftNow;
  final List<DashboardWaitingItem> waitingItems;
  final List<DashboardClearedItem> lastClearedItems;

  const DashboardMonth({
    required this.month,
    required this.label,
    required this.isCurrent,
    required this.expenseCount,
    required this.totalAmount,
    required this.clearedAmount,
    required this.remainingAmount,
    required this.pendingAmount,
    required this.percentCleared,
    this.earned = 0,
    this.paid = 0,
    this.leftNow = 0,
    required this.waitingItems,
    required this.lastClearedItems,
  });

  factory DashboardMonth.fromJson(Map<String, dynamic> json) {
    final waiting = (json['waiting_items'] as List<dynamic>? ?? const [])
        .map((e) => DashboardWaitingItem.fromJson(e as Map<String, dynamic>))
        .toList();
    final cleared = (json['last_cleared_items'] as List<dynamic>? ?? const [])
        .map((e) => DashboardClearedItem.fromJson(e as Map<String, dynamic>))
        .toList();
    return DashboardMonth(
      month: (json['month'] as String?) ?? '',
      label: (json['label'] as String?) ?? '',
      isCurrent: (json['is_current'] as bool?) ?? false,
      expenseCount: (json['expense_count'] as num?)?.toInt() ?? 0,
      totalAmount: (json['total_amount'] as num?)?.toInt() ?? 0,
      clearedAmount: (json['cleared_amount'] as num?)?.toInt() ?? 0,
      remainingAmount: (json['remaining_amount'] as num?)?.toInt() ?? 0,
      pendingAmount: (json['pending_amount'] as num?)?.toInt() ?? 0,
      percentCleared: (json['percent_cleared'] as num?)?.toInt() ?? 0,
      earned: (json['earned'] as num?)?.toInt() ?? 0,
      paid: (json['paid'] as num?)?.toInt() ?? 0,
      leftNow: (json['left_now'] as num?)?.toInt() ?? 0,
      waitingItems: waiting,
      lastClearedItems: cleared,
    );
  }
}

class DashboardData {
  final List<DashboardMonth> months;
  final List<ActivityEntry> recentActivity;

  const DashboardData({
    required this.months,
    required this.recentActivity,
  });

  factory DashboardData.fromJson(Map<String, dynamic> json) {
    final months = (json['months'] as List<dynamic>? ?? const [])
        .map((e) => DashboardMonth.fromJson(e as Map<String, dynamic>))
        .toList();
    final activity = (json['recent_activity'] as List<dynamic>? ?? const [])
        .map((e) => ActivityEntry.fromJson(e as Map<String, dynamic>))
        .toList();
    return DashboardData(months: months, recentActivity: activity);
  }
}
