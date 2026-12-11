import 'package:dio/dio.dart';

import '../../models/activity_entry.dart';
import '../../models/api_exception.dart';
import '../api/api_client.dart';

class ActivityPage {
  final List<ActivityEntry> items;
  final int page;
  final int total;
  final int pages;

  const ActivityPage({
    required this.items,
    required this.page,
    required this.total,
    required this.pages,
  });

  bool get hasMore => page < pages;
}

class ActivityRepository {
  final ApiClient _client;

  ActivityRepository(this._client);

  Future<ActivityPage> fetchActivity({
    String search = '',
    String? action,
    int? memberId,
    DateTime? dateFrom,
    DateTime? dateTo,
    int page = 1,
    int perPage = 20,
  }) async {
    try {
      final params = <String, dynamic>{
        'page': page,
        'per_page': perPage,
      };
      if (search.trim().isNotEmpty) params['q'] = search.trim();
      if (action != null && action.isNotEmpty) params['action'] = action;
      if (memberId != null) params['member_id'] = memberId;
      if (dateFrom != null) {
        params['date_from'] = dateFrom.toUtc().toIso8601String();
      }
      if (dateTo != null) {
        params['date_to'] = dateTo.toUtc().toIso8601String();
      }

      final res = await _client.dio.get<Map<String, dynamic>>(
        '/activity',
        queryParameters: params,
      );
      final data = res.data!;
      final items = (data['items'] as List<dynamic>? ?? const [])
          .map((e) => ActivityEntry.fromJson(e as Map<String, dynamic>))
          .toList();
      return ActivityPage(
        items: items,
        page: (data['page'] as num?)?.toInt() ?? 1,
        total: (data['total'] as num?)?.toInt() ?? items.length,
        pages: (data['pages'] as num?)?.toInt() ?? 1,
      );
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }
}
