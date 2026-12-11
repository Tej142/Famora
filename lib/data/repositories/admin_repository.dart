import 'package:dio/dio.dart';

import '../../models/admin_family.dart';
import '../../models/api_exception.dart';
import '../../models/app_user.dart';
import '../api/api_client.dart';

class PaginatedAdminFamilies {
  final List<AdminFamily> items;
  final int page;
  final int total;
  final int pages;

  const PaginatedAdminFamilies({
    required this.items,
    required this.page,
    required this.total,
    required this.pages,
  });

  bool get hasMore => page < pages;
}

class PaginatedAdminUsers {
  final List<AppUser> items;
  final int page;
  final int total;
  final int pages;

  const PaginatedAdminUsers({
    required this.items,
    required this.page,
    required this.total,
    required this.pages,
  });

  bool get hasMore => page < pages;
}

class AdminRepository {
  final ApiClient _client;

  AdminRepository(this._client);

  Future<PaginatedAdminFamilies> fetchFamilies({
    String search = '',
    bool? isActive,
    int page = 1,
    int perPage = 20,
  }) async {
    try {
      final params = <String, dynamic>{'page': page, 'per_page': perPage};
      if (search.trim().isNotEmpty) params['q'] = search.trim();
      if (isActive != null) params['is_active'] = isActive.toString();

      final res = await _client.dio.get<Map<String, dynamic>>(
        '/admin/families',
        queryParameters: params,
      );
      final data = res.data!;
      final items = (data['items'] as List<dynamic>? ?? const [])
          .map((e) => AdminFamily.fromJson(e as Map<String, dynamic>))
          .toList();
      return PaginatedAdminFamilies(
        items: items,
        page: (data['page'] as num?)?.toInt() ?? 1,
        total: (data['total'] as num?)?.toInt() ?? items.length,
        pages: (data['pages'] as num?)?.toInt() ?? 1,
      );
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<AdminFamily> createFamily(String name) async {
    try {
      final res = await _client.dio.post<Map<String, dynamic>>(
        '/admin/families',
        data: {'name': name.trim()},
      );
      return AdminFamily.fromJson(res.data!['family'] as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<AdminFamily> deactivateFamily(int familyId) async {
    try {
      final res = await _client.dio.post<Map<String, dynamic>>(
        '/admin/families/$familyId/deactivate',
      );
      return AdminFamily.fromJson(res.data!['family'] as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<PaginatedAdminUsers> fetchUsers({
    String search = '',
    String? status,
    bool? canClear,
    int page = 1,
    int perPage = 20,
  }) async {
    try {
      final params = <String, dynamic>{'page': page, 'per_page': perPage};
      if (search.trim().isNotEmpty) params['q'] = search.trim();
      if (status != null && status.isNotEmpty) params['status'] = status;
      if (canClear != null) params['can_clear'] = canClear.toString();

      final res = await _client.dio.get<Map<String, dynamic>>(
        '/admin/users',
        queryParameters: params,
      );
      final data = res.data!;
      final items = (data['items'] as List<dynamic>? ?? const [])
          .map((e) => AppUser.fromJson(e as Map<String, dynamic>))
          .toList();
      return PaginatedAdminUsers(
        items: items,
        page: (data['page'] as num?)?.toInt() ?? 1,
        total: (data['total'] as num?)?.toInt() ?? items.length,
        pages: (data['pages'] as num?)?.toInt() ?? 1,
      );
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<AppUser> setUserCanClear(int userId, bool canClear) async {
    try {
      final res = await _client.dio.patch<Map<String, dynamic>>(
        '/admin/users/$userId/can-clear',
        data: {'can_clear': canClear},
      );
      return AppUser.fromJson(res.data!['user'] as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<AppUser> setUserSuspended(int userId, bool suspended) async {
    try {
      final res = await _client.dio.patch<Map<String, dynamic>>(
        '/admin/users/$userId/suspend',
        data: {'suspended': suspended},
      );
      return AppUser.fromJson(res.data!['user'] as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }
}
