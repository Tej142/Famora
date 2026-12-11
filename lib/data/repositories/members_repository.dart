import 'package:dio/dio.dart';

import '../../models/api_exception.dart';
import '../../models/family_member.dart';
import '../api/api_client.dart';

class FamilyInfoSummary {
  final int id;
  final String name;
  final bool isActive;
  final String? code;

  const FamilyInfoSummary({
    required this.id,
    required this.name,
    required this.isActive,
    this.code,
  });

  factory FamilyInfoSummary.fromJson(Map<String, dynamic> json) {
    return FamilyInfoSummary(
      id: (json['id'] as num).toInt(),
      name: (json['name'] as String?) ?? '',
      isActive: (json['is_active'] as bool?) ?? true,
      code: json['code'] as String?,
    );
  }
}

class MembersOverview {
  final List<FamilyMember> members;
  final List<FamilyMember> joinRequests;
  final FamilyInfoSummary family;
  final int pendingCount;

  const MembersOverview({
    required this.members,
    required this.joinRequests,
    required this.family,
    required this.pendingCount,
  });
}

class MembersRepository {
  final ApiClient _client;

  MembersRepository(this._client);

  Future<MembersOverview> fetchMembersOverview({
    required bool isFamilyHead,
  }) async {
    try {
      final membersFuture = _client.dio.get<Map<String, dynamic>>(
        '/members',
        queryParameters: {'per_page': 100},
      );
      final requestsFuture = isFamilyHead
          ? _client.dio.get<Map<String, dynamic>>(
              '/members/requests',
              queryParameters: {'per_page': 100},
            )
          : null;

      final membersRes = await membersFuture;
      final membersData = membersRes.data!;
      final members = (membersData['items'] as List<dynamic>? ?? const [])
          .map((e) => FamilyMember.fromJson(e as Map<String, dynamic>))
          .toList();
      final family = FamilyInfoSummary.fromJson(
        membersData['family'] as Map<String, dynamic>,
      );

      var requests = <FamilyMember>[];
      if (requestsFuture != null) {
        final reqRes = await requestsFuture;
        requests = (reqRes.data!['items'] as List<dynamic>? ?? const [])
            .map((e) => FamilyMember.fromJson(e as Map<String, dynamic>))
            .toList();
      }

      return MembersOverview(
        members: members,
        joinRequests: requests,
        family: family,
        pendingCount: (membersData['pending_count'] as num?)?.toInt() ??
            requests.length,
      );
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<void> approveRequest(int userId) async {
    try {
      await _client.dio.post<void>('/members/requests/$userId/approve');
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<void> rejectRequest(int userId) async {
    try {
      await _client.dio.post<void>('/members/requests/$userId/reject');
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<void> removeMember(int userId) async {
    try {
      await _client.dio.post<void>('/members/$userId/remove');
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }
}
