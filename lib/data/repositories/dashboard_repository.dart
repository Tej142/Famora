import 'package:dio/dio.dart';

import '../../models/api_exception.dart';
import '../../models/dashboard_data.dart';
import '../api/api_client.dart';

class DashboardRepository {
  final ApiClient _client;

  DashboardRepository(this._client);

  Future<DashboardData> fetchDashboard() async {
    try {
      final offsetMinutes = DateTime.now().timeZoneOffset.inMinutes;
      final res = await _client.dio.get<Map<String, dynamic>>(
        '/dashboard',
        queryParameters: {'tz_offset_minutes': offsetMinutes},
      );
      return DashboardData.fromJson(res.data!);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }
}
