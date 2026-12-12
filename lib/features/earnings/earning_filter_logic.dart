import '../../models/earning.dart';

class EarningFilterCriteria {
  final String search;
  final String? month; // YYYY-MM or null for all months
  final String? source;
  final int? memberId;

  const EarningFilterCriteria({
    this.search = '',
    this.month,
    this.source,
    this.memberId,
  });

  bool get hasAnyFilter =>
      search.trim().isNotEmpty ||
      (month != null && month!.isNotEmpty) ||
      (source != null && source!.isNotEmpty) ||
      memberId != null;

  EarningFilterCriteria copyWith({
    String? search,
    String? month,
    bool clearMonth = false,
    String? source,
    bool clearSource = false,
    int? memberId,
    bool clearMemberId = false,
  }) {
    return EarningFilterCriteria(
      search: search ?? this.search,
      month: clearMonth ? null : (month ?? this.month),
      source: clearSource ? null : (source ?? this.source),
      memberId: clearMemberId ? null : (memberId ?? this.memberId),
    );
  }
}

/// Applies search, month, source, and member filters to a list of earnings.
List<Earning> applyEarningFilters(
  List<Earning> earnings,
  EarningFilterCriteria criteria,
) {
  final q = criteria.search.trim().toLowerCase();
  return earnings.where((e) {
    if (q.isNotEmpty) {
      final matchesSource = e.source.toLowerCase().contains(q);
      final matchesNote = e.note.toLowerCase().contains(q);
      if (!matchesSource && !matchesNote) return false;
    }

    if (criteria.month != null &&
        criteria.month!.isNotEmpty &&
        e.monthKey != criteria.month) {
      return false;
    }

    if (criteria.source != null &&
        criteria.source!.isNotEmpty &&
        e.source.toLowerCase() != criteria.source!.toLowerCase()) {
      return false;
    }

    if (criteria.memberId != null && e.earnedByUserId != criteria.memberId) {
      return false;
    }

    return true;
  }).toList();
}
