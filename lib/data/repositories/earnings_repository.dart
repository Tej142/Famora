import 'package:dio/dio.dart';

import '../../models/api_exception.dart';
import '../../models/earning.dart';
import '../api/api_client.dart';

class EarningsListSummary {
  final int activeCount;
  final int earnedAmount;

  const EarningsListSummary({
    required this.activeCount,
    required this.earnedAmount,
  });

  factory EarningsListSummary.fromJson(Map<String, dynamic> json) {
    return EarningsListSummary(
      activeCount: (json['active_count'] as num?)?.toInt() ?? 0,
      earnedAmount: (json['earned_amount'] as num?)?.toInt() ?? 0,
    );
  }
}

class EarningsPage {
  final List<Earning> items;
  final int page;
  final int perPage;
  final int total;
  final int pages;
  final EarningsListSummary summary;
  final List<String> availableMonths;

  const EarningsPage({
    required this.items,
    required this.page,
    required this.perPage,
    required this.total,
    required this.pages,
    required this.summary,
    required this.availableMonths,
  });

  bool get hasMore => page < pages;
}

class EarningsRepository {
  final ApiClient _client;

  EarningsRepository(this._client);

  static String _formatDateParam(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<EarningsPage> fetchEarnings({
    String search = '',
    String? month,
    String? source,
    int? memberId,
    int page = 1,
    int perPage = 20,
  }) async {
    try {
      final params = <String, dynamic>{
        'page': page,
        'per_page': perPage,
        'tz_offset_minutes': DateTime.now().timeZoneOffset.inMinutes,
      };
      if (search.trim().isNotEmpty) params['q'] = search.trim();
      if (month != null && month.isNotEmpty) params['month'] = month;
      if (source != null && source.isNotEmpty) params['source'] = source;
      if (memberId != null) params['member_id'] = memberId;

      final res = await _client.dio.get<Map<String, dynamic>>(
        '/earnings',
        queryParameters: params,
      );
      final data = res.data!;
      final items = (data['items'] as List<dynamic>? ?? const [])
          .map((e) => Earning.fromJson(e as Map<String, dynamic>))
          .toList();
      final months = (data['available_months'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList();
      return EarningsPage(
        items: items,
        page: (data['page'] as num?)?.toInt() ?? 1,
        perPage: (data['per_page'] as num?)?.toInt() ?? perPage,
        total: (data['total'] as num?)?.toInt() ?? items.length,
        pages: (data['pages'] as num?)?.toInt() ?? 1,
        summary: EarningsListSummary.fromJson(
          (data['summary'] as Map<String, dynamic>?) ?? const {},
        ),
        availableMonths: months,
      );
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<EarningsSummaryData> fetchSummary({String? month}) async {
    try {
      final params = <String, dynamic>{
        'tz_offset_minutes': DateTime.now().timeZoneOffset.inMinutes,
      };
      if (month != null && month.isNotEmpty) params['month'] = month;

      final res = await _client.dio.get<Map<String, dynamic>>(
        '/earnings/summary',
        queryParameters: params,
      );
      return EarningsSummaryData.fromJson(res.data!);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<Earning> createEarning({
    required String source,
    required String note,
    required int amount,
    required DateTime receivedOn,
    required EarningType type,
    int? earnedByUserId,
  }) async {
    try {
      final res = await _client.dio.post<Map<String, dynamic>>(
        '/earnings',
        data: {
          'source': source,
          'note': note.trim(),
          'amount': amount,
          'received_on': _formatDateParam(receivedOn),
          'type': type.apiValue,
          'tz_offset_minutes': DateTime.now().timeZoneOffset.inMinutes,
          'earned_by_user_id': ?earnedByUserId,
        },
      );
      return Earning.fromJson(res.data!['earning'] as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<Earning> updateEarning({
    required int earningId,
    required String source,
    required String note,
    required int amount,
    required DateTime receivedOn,
    required EarningType type,
    int? earnedByUserId,
  }) async {
    try {
      final res = await _client.dio.patch<Map<String, dynamic>>(
        '/earnings/$earningId',
        data: {
          'source': source,
          'note': note.trim(),
          'amount': amount,
          'received_on': _formatDateParam(receivedOn),
          'type': type.apiValue,
          'tz_offset_minutes': DateTime.now().timeZoneOffset.inMinutes,
          'earned_by_user_id': ?earnedByUserId,
        },
      );
      return Earning.fromJson(res.data!['earning'] as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<Earning> voidEarning({
    required int earningId,
    required String reason,
  }) async {
    try {
      final res = await _client.dio.post<Map<String, dynamic>>(
        '/earnings/$earningId/void',
        data: {'reason': reason.trim()},
      );
      return Earning.fromJson(res.data!['earning'] as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }
}
