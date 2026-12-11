import '../../core/format.dart';
import '../../models/expense.dart';

class ExpenseFilterCriteria {
  final String search;
  final String? month; // YYYY-MM or null for all
  final ExpenseStatus? status;
  final String? uploadedByRole;
  final int? memberId;

  const ExpenseFilterCriteria({
    this.search = '',
    this.month,
    this.status,
    this.uploadedByRole,
    this.memberId,
  });

  bool get hasAnyFilter =>
      search.trim().isNotEmpty ||
      (month != null && month!.isNotEmpty) ||
      status != null ||
      (uploadedByRole != null && uploadedByRole!.isNotEmpty) ||
      memberId != null;

  ExpenseFilterCriteria copyWith({
    String? search,
    String? month,
    bool clearMonth = false,
    ExpenseStatus? status,
    bool clearStatus = false,
    String? uploadedByRole,
    bool clearRole = false,
    int? memberId,
    bool clearMemberId = false,
  }) {
    return ExpenseFilterCriteria(
      search: search ?? this.search,
      month: clearMonth ? null : (month ?? this.month),
      status: clearStatus ? null : (status ?? this.status),
      uploadedByRole: clearRole ? null : (uploadedByRole ?? this.uploadedByRole),
      memberId: clearMemberId ? null : (memberId ?? this.memberId),
    );
  }
}

/// Applies search, month, status, and member filters to a list of expenses.
List<Expense> applyExpenseFilters(
  List<Expense> expenses,
  ExpenseFilterCriteria criteria,
) {
  final q = criteria.search.trim().toLowerCase();
  return expenses.where((e) {
    if (q.isNotEmpty) {
      final matchesTitle = e.title.toLowerCase().contains(q);
      final matchesDesc = e.description.toLowerCase().contains(q);
      if (!matchesTitle && !matchesDesc) return false;
    }

    if (criteria.month != null && criteria.month!.isNotEmpty) {
      final local = e.date.toLocal();
      final key =
          '${local.year.toString().padLeft(4, '0')}-${local.month.toString().padLeft(2, '0')}';
      if (key != criteria.month) return false;
    }

    if (criteria.status != null && e.status != criteria.status) {
      return false;
    }

    if (criteria.memberId != null && e.uploadedById != criteria.memberId) {
      return false;
    }

    if (criteria.uploadedByRole != null &&
        criteria.uploadedByRole!.isNotEmpty &&
        e.uploadedBy != criteria.uploadedByRole) {
      return false;
    }

    return true;
  }).toList();
}

/// Formats `2026-12` as `December 2026`.
String formatMonthKey(String monthKey) {
  final parts = monthKey.split('-');
  if (parts.length != 2) return monthKey;
  final year = int.tryParse(parts[0]);
  final month = int.tryParse(parts[1]);
  if (year == null || month == null || month < 1 || month > 12) {
    return monthKey;
  }
  return formatMonthYear(DateTime(year, month, 1));
}
