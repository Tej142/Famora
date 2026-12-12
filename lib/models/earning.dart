const List<String> earningSources = [
  'Salary',
  'Business',
  'Freelance',
  'Rent',
  'Gift',
  'Other',
];

enum EarningType {
  oneTime('one_time', 'One-time'),
  monthly('monthly', 'Monthly');

  final String apiValue;
  final String label;

  const EarningType(this.apiValue, this.label);

  static EarningType fromApi(String? raw) {
    return raw == 'monthly' ? EarningType.monthly : EarningType.oneTime;
  }
}

enum EarningStatus {
  active('active'),
  voided('voided');

  final String apiValue;
  const EarningStatus(this.apiValue);

  static EarningStatus fromApi(String? raw) {
    return raw == 'voided' ? EarningStatus.voided : EarningStatus.active;
  }
}

class Earning {
  final int id;
  final int familyId;
  final int earnedByUserId;
  final String earnedByName;
  final String earnedByRole;
  final int addedByUserId;
  final String addedByName;
  final String addedByRole;
  final String source;
  final String note;
  final int amount;
  final DateTime receivedOn;
  final EarningType type;
  final EarningStatus status;
  final String? voidReason;
  final DateTime createdAt;
  final DateTime updatedAt;

  const Earning({
    this.id = 0,
    this.familyId = 0,
    this.earnedByUserId = 0,
    this.earnedByName = '',
    required this.earnedByRole,
    this.addedByUserId = 0,
    this.addedByName = '',
    this.addedByRole = '',
    required this.source,
    this.note = '',
    required this.amount,
    required this.receivedOn,
    this.type = EarningType.oneTime,
    this.status = EarningStatus.active,
    this.voidReason,
    DateTime? createdAt,
    DateTime? updatedAt,
  })  : createdAt = createdAt ?? receivedOn,
        updatedAt = updatedAt ?? receivedOn;

  bool get isVoided => status == EarningStatus.voided;

  String get monthKey =>
      '${receivedOn.year.toString().padLeft(4, '0')}-${receivedOn.month.toString().padLeft(2, '0')}';

  factory Earning.fromJson(Map<String, dynamic> json) {
    final receivedRaw = (json['received_on'] as String?) ?? '';
    final receivedDate = _parseLocalDate(receivedRaw);
    return Earning(
      id: (json['id'] as num?)?.toInt() ?? 0,
      familyId: (json['family_id'] as num?)?.toInt() ?? 0,
      earnedByUserId: (json['earned_by_user_id'] as num?)?.toInt() ?? 0,
      earnedByName: (json['earned_by_name'] as String?) ?? '',
      earnedByRole: (json['earned_by_role'] as String?) ?? '',
      addedByUserId: (json['added_by_user_id'] as num?)?.toInt() ?? 0,
      addedByName: (json['added_by_name'] as String?) ?? '',
      addedByRole: (json['added_by_role'] as String?) ?? '',
      source: (json['source'] as String?) ?? 'Other',
      note: (json['note'] as String?) ?? '',
      amount: (json['amount'] as num).toInt(),
      receivedOn: receivedDate,
      type: EarningType.fromApi(json['type'] as String?),
      status: EarningStatus.fromApi(json['status'] as String?),
      voidReason: json['void_reason'] as String?,
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'] as String)
          : receivedDate,
      updatedAt: json['updated_at'] != null
          ? DateTime.parse(json['updated_at'] as String)
          : receivedDate,
    );
  }

  static DateTime _parseLocalDate(String raw) {
    final parts = raw.split('-');
    if (parts.length == 3) {
      final y = int.tryParse(parts[0]);
      final m = int.tryParse(parts[1]);
      final d = int.tryParse(parts[2]);
      if (y != null && m != null && d != null) {
        return DateTime(y, m, d);
      }
    }
    return DateTime.tryParse(raw)?.toLocal() ?? DateTime.now();
  }
}

class EarningChartPoint {
  final String month;
  final String label;
  final int earned;
  final int paid;

  const EarningChartPoint({
    required this.month,
    required this.label,
    required this.earned,
    required this.paid,
  });

  factory EarningChartPoint.fromJson(Map<String, dynamic> json) {
    return EarningChartPoint(
      month: (json['month'] as String?) ?? '',
      label: (json['label'] as String?) ?? '',
      earned: (json['earned'] as num?)?.toInt() ?? 0,
      paid: (json['paid'] as num?)?.toInt() ?? 0,
    );
  }
}

class EarningsSummaryData {
  final String month;
  final String label;
  final int entryCount;
  final int earned;
  final int paid;
  final int uploaded;
  final int leftNow;
  final int freeAfterBills;
  final List<EarningChartPoint> series;

  const EarningsSummaryData({
    required this.month,
    required this.label,
    required this.entryCount,
    required this.earned,
    required this.paid,
    required this.uploaded,
    required this.leftNow,
    required this.freeAfterBills,
    required this.series,
  });

  factory EarningsSummaryData.fromJson(Map<String, dynamic> json) {
    final rawSeries = json['series'] as List<dynamic>? ?? const [];
    return EarningsSummaryData(
      month: (json['month'] as String?) ?? '',
      label: (json['label'] as String?) ?? '',
      entryCount: (json['entry_count'] as num?)?.toInt() ?? 0,
      earned: (json['earned'] as num?)?.toInt() ?? 0,
      paid: (json['paid'] as num?)?.toInt() ?? 0,
      uploaded: (json['uploaded'] as num?)?.toInt() ?? 0,
      leftNow: (json['left_now'] as num?)?.toInt() ?? 0,
      freeAfterBills: (json['free_after_bills'] as num?)?.toInt() ?? 0,
      series: rawSeries
          .map((e) => EarningChartPoint.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}
