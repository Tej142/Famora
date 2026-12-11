import 'package:dio/dio.dart';

import '../../models/api_exception.dart';
import '../../models/expense.dart';
import '../../models/family_member.dart';
import '../api/api_client.dart';

class ExpensesSummary {
  final int count;
  final int totalAmount;
  final int clearedAmount;
  final int remainingAmount;

  const ExpensesSummary({
    required this.count,
    required this.totalAmount,
    required this.clearedAmount,
    required this.remainingAmount,
  });

  factory ExpensesSummary.fromJson(Map<String, dynamic> json) {
    return ExpensesSummary(
      count: (json['count'] as num?)?.toInt() ?? 0,
      totalAmount: (json['total_amount'] as num?)?.toInt() ?? 0,
      clearedAmount: (json['cleared_amount'] as num?)?.toInt() ?? 0,
      remainingAmount: (json['remaining_amount'] as num?)?.toInt() ?? 0,
    );
  }
}

class ExpensesPage {
  final List<Expense> items;
  final int page;
  final int perPage;
  final int total;
  final int pages;
  final ExpensesSummary summary;
  final List<String> availableMonths;

  const ExpensesPage({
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

class ExpensesRepository {
  final ApiClient _client;

  ExpensesRepository(this._client);

  Future<ExpensesPage> fetchExpenses({
    String search = '',
    String? month,
    String? status,
    int? memberId,
    int page = 1,
    int perPage = 9,
  }) async {
    try {
      final params = <String, dynamic>{
        'page': page,
        'per_page': perPage,
        'tz_offset_minutes': DateTime.now().timeZoneOffset.inMinutes,
      };
      if (search.trim().isNotEmpty) params['q'] = search.trim();
      if (month != null && month.isNotEmpty) params['month'] = month;
      if (status != null && status.isNotEmpty) params['status'] = status;
      if (memberId != null) params['member_id'] = memberId;

      final res = await _client.dio.get<Map<String, dynamic>>(
        '/expenses',
        queryParameters: params,
      );
      final data = res.data!;
      final items = (data['items'] as List<dynamic>? ?? const [])
          .map((e) => Expense.fromJson(e as Map<String, dynamic>))
          .toList();
      final months = (data['available_months'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList();
      return ExpensesPage(
        items: items,
        page: (data['page'] as num?)?.toInt() ?? 1,
        perPage: (data['per_page'] as num?)?.toInt() ?? perPage,
        total: (data['total'] as num?)?.toInt() ?? items.length,
        pages: (data['pages'] as num?)?.toInt() ?? 1,
        summary: ExpensesSummary.fromJson(
          (data['summary'] as Map<String, dynamic>?) ?? const {},
        ),
        availableMonths: months,
      );
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<Expense> fetchExpenseDetail(int expenseId) async {
    try {
      final res =
          await _client.dio.get<Map<String, dynamic>>('/expenses/$expenseId');
      return Expense.fromJson(res.data!['expense'] as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<Expense> createExpense({
    required String title,
    required String description,
    required int amount,
    String? category,
  }) async {
    try {
      final res = await _client.dio.post<Map<String, dynamic>>(
        '/expenses',
        data: {
          'title': title.trim(),
          'description': description.trim(),
          'amount': amount,
          if (category != null && category.trim().isNotEmpty)
            'category': category.trim(),
        },
      );
      return Expense.fromJson(res.data!['expense'] as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<Expense> updateExpense({
    required int expenseId,
    required String title,
    required String description,
    required int amount,
    String? category,
  }) async {
    try {
      final res = await _client.dio.patch<Map<String, dynamic>>(
        '/expenses/$expenseId',
        data: {
          'title': title.trim(),
          'description': description.trim(),
          'amount': amount,
          'category': (category != null && category.trim().isNotEmpty)
              ? category.trim()
              : null,
        },
      );
      return Expense.fromJson(res.data!['expense'] as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<Expense> clearExpense({
    required int expenseId,
    required int amount,
    String? note,
  }) async {
    try {
      final res = await _client.dio.post<Map<String, dynamic>>(
        '/clearings',
        data: {
          'expense_id': expenseId,
          'amount': amount,
          if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
        },
      );
      return Expense.fromJson(res.data!['expense'] as Map<String, dynamic>);
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<List<FamilyMember>> fetchMembersForFilter() async {
    try {
      final res = await _client.dio.get<Map<String, dynamic>>(
        '/members',
        queryParameters: {'per_page': 100},
      );
      final items = res.data!['items'] as List<dynamic>? ?? const [];
      return items
          .map((e) => FamilyMember.fromJson(e as Map<String, dynamic>))
          .toList();
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }
}
