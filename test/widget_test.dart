import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:family_ledger/data/api/api_client.dart';
import 'package:family_ledger/data/api/token_storage.dart';
import 'package:family_ledger/data/repositories/activity_repository.dart';
import 'package:family_ledger/data/repositories/admin_repository.dart';
import 'package:family_ledger/data/repositories/auth_repository.dart';
import 'package:family_ledger/data/repositories/dashboard_repository.dart';
import 'package:family_ledger/data/repositories/expenses_repository.dart';
import 'package:family_ledger/data/repositories/members_repository.dart';
import 'package:family_ledger/features/activity/activity_controller.dart';
import 'package:family_ledger/features/admin/admin_controller.dart';
import 'package:family_ledger/features/auth/auth_controller.dart';
import 'package:family_ledger/features/expenses/expenses_controller.dart';
import 'package:family_ledger/features/home/home_controller.dart';
import 'package:family_ledger/features/members/members_controller.dart';
import 'package:family_ledger/main.dart';
import 'package:family_ledger/models/activity_entry.dart';
import 'package:family_ledger/models/admin_family.dart';
import 'package:family_ledger/models/app_user.dart';
import 'package:family_ledger/models/dashboard_data.dart';
import 'package:family_ledger/models/expense.dart';
import 'package:family_ledger/models/family_member.dart';
import 'package:family_ledger/widgets/expense_card.dart';
import 'package:family_ledger/widgets/status_chip.dart';

class _InMemoryTokenStorage implements TokenStorage {
  AuthTokens? _tokens;

  @override
  Future<void> clearTokens() async => _tokens = null;

  @override
  Future<AuthTokens?> readTokens() async => _tokens;

  @override
  Future<void> saveTokens(AuthTokens tokens) async => _tokens = tokens;
}

class _FakeAuthRepository extends AuthRepository {
  final AppUser? meUser;

  _FakeAuthRepository({this.meUser})
      : super(ApiClient(tokenStorage: _InMemoryTokenStorage()));

  @override
  Future<AppUser> fetchMe() async {
    if (meUser == null) throw StateError('No user');
    return meUser!;
  }

  @override
  Future<void> logout(String? refreshToken) async {}
}

class _FakeDashboardRepository extends DashboardRepository {
  _FakeDashboardRepository()
      : super(ApiClient(tokenStorage: _InMemoryTokenStorage()));

  @override
  Future<DashboardData> fetchDashboard() async {
    return DashboardData(
      months: [
        DashboardMonth(
          month: '2026-12',
          label: 'December 2026',
          isCurrent: true,
          expenseCount: 1,
          totalAmount: 1200,
          clearedAmount: 1200,
          remainingAmount: 0,
          pendingAmount: 0,
          percentCleared: 100,
          waitingItems: const [],
          lastClearedItems: [
            DashboardClearedItem(
              id: 1,
              title: 'School books',
              amount: 1200,
              clearedByRole: 'Father',
              clearedAt: DateTime(2026, 12, 11),
            ),
          ],
        ),
      ],
      recentActivity: const [],
    );
  }
}

class _FakeAdminRepository extends AdminRepository {
  _FakeAdminRepository()
      : super(ApiClient(tokenStorage: _InMemoryTokenStorage()));

  @override
  Future<PaginatedAdminFamilies> fetchFamilies({
    String search = '',
    bool? isActive,
    int page = 1,
    int perPage = 20,
  }) async {
    return PaginatedAdminFamilies(
      items: [
        AdminFamily(
          id: 1,
          name: 'Sharma Family',
          code: 'K7Q2-9XMD-4PWT',
          isActive: true,
          activeMemberCount: 4,
          pendingRequestCount: 2,
          createdAt: DateTime.utc(2026, 9, 12),
        ),
      ],
      page: 1,
      total: 1,
      pages: 1,
    );
  }

  @override
  Future<PaginatedAdminUsers> fetchUsers({
    String search = '',
    String? status,
    bool? canClear,
    int page = 1,
    int perPage = 20,
  }) async {
    return const PaginatedAdminUsers(
      items: [],
      page: 1,
      total: 0,
      pages: 1,
    );
  }
}

class _FakeActivityRepository extends ActivityRepository {
  _FakeActivityRepository()
      : super(ApiClient(tokenStorage: _InMemoryTokenStorage()));

  @override
  Future<ActivityPage> fetchActivity({
    String search = '',
    String? action,
    int? memberId,
    DateTime? dateFrom,
    DateTime? dateTo,
    int page = 1,
    int perPage = 20,
  }) async {
    return ActivityPage(
      items: [
        ActivityEntry(
          id: 1,
          familyId: 10,
          action: 'expense_cleared_full',
          summary: 'Father cleared "School books"',
          details: const {'amount': 1200, 'uploaded_by_role': 'Brother'},
          actor: const ActivityActor(id: 1, name: 'Ramesh', roleLabel: 'Father'),
          createdAt: DateTime.now(),
        ),
      ],
      page: 1,
      total: 1,
      pages: 1,
    );
  }
}

class _FakeMembersRepository extends MembersRepository {
  _FakeMembersRepository()
      : super(ApiClient(tokenStorage: _InMemoryTokenStorage()));

  @override
  Future<MembersOverview> fetchMembersOverview({
    required bool isFamilyHead,
  }) async {
    return MembersOverview(
      members: [
        FamilyMember(
          id: 1,
          name: 'Ramesh',
          email: 'ramesh@sharma.dev',
          roleLabel: 'Father',
          accessLevel: 'family_head',
          canClear: true,
          status: 'active',
          createdAt: DateTime.utc(2026, 9, 12),
          joinedAt: DateTime.utc(2026, 9, 12),
        ),
      ],
      joinRequests: [
        FamilyMember(
          id: 5,
          name: 'Ravi',
          email: 'ravi@sharma.dev',
          roleLabel: 'Uncle',
          accessLevel: 'member',
          canClear: false,
          status: 'pending',
          createdAt: DateTime.now().subtract(const Duration(hours: 2)),
        ),
      ],
      family: const FamilyInfoSummary(
        id: 10,
        name: 'Sharma Family',
        isActive: true,
        code: 'K7Q2-9XMD-4PWT',
      ),
      pendingCount: 1,
    );
  }
}

class _FakeExpensesRepository extends ExpensesRepository {
  final List<Expense> items;
  _FakeExpensesRepository({this.items = const []})
      : super(ApiClient(tokenStorage: _InMemoryTokenStorage()));

  @override
  Future<ExpensesPage> fetchExpenses({
    String search = '',
    String? month,
    String? status,
    int? memberId,
    int page = 1,
    int perPage = 9,
  }) async {
    return ExpensesPage(
      items: items,
      page: 1,
      perPage: 9,
      total: items.length,
      pages: 1,
      summary: ExpensesSummary(
        count: items.length,
        totalAmount: items.fold(0, (s, e) => s + e.amount),
        clearedAmount: items.fold(0, (s, e) => s + e.clearedAmount),
        remainingAmount: items.fold(0, (s, e) => s + e.remaining),
      ),
      availableMonths: const ['2026-12'],
    );
  }

  @override
  Future<List<FamilyMember>> fetchMembersForFilter() async => const [];
}

AppUser _makeUser({
  required String accessLevel,
  required String status,
  String roleLabel = 'Father',
  bool canClear = false,
}) {
  return AppUser(
    id: 1,
    familyId: accessLevel == 'super_admin' ? null : 10,
    familyName: accessLevel == 'super_admin' ? null : 'Sharma Family',
    name: 'Ramesh',
    email: 'ramesh@sharma.dev',
    roleLabel: roleLabel,
    accessLevel: accessLevel,
    canClear: canClear,
    status: status,
    createdAt: DateTime.utc(2026, 9, 12),
    joinedAt: status == 'active' ? DateTime.utc(2026, 9, 12) : null,
  );
}

void main() {
  testWidgets('Unauthenticated user lands on Sign in and can visit Sign up',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tokenStorageProvider.overrideWithValue(_InMemoryTokenStorage()),
        ],
        child: const FamilyLedgerApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sign in'), findsWidgets);
    final createLink = find.text('Create an account');
    expect(createLink, findsOneWidget);

    await tester.ensureVisible(createLink);
    await tester.tap(createLink);
    await tester.pumpAndSettle();

    expect(find.text('Create account'), findsWidgets);
    expect(find.text('Family code'), findsOneWidget);
    expect(find.text('Your role in the family'), findsOneWidget);
    expect(find.text('Send verification code'), findsOneWidget);
  });

  testWidgets('Sign in supports Sign-in code tab and Forgot password link',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('signin_modes'),
        overrides: [
          tokenStorageProvider.overrideWithValue(_InMemoryTokenStorage()),
        ],
        child: const FamilyLedgerApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sign-in code'), findsOneWidget);
    expect(find.text('Forgot password?'), findsOneWidget);

    await tester.tap(find.text('Sign-in code'));
    await tester.pumpAndSettle();
    expect(find.text('Send sign-in code'), findsOneWidget);

    await tester.tap(find.text('Password'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Forgot password?'));
    await tester.pumpAndSettle();
    expect(find.text('Reset password'), findsOneWidget);
    expect(find.text('Send reset link'), findsOneWidget);
  });

  testWidgets('Pending user is guarded onto Waiting for approval screen',
      (tester) async {
    final storage = _InMemoryTokenStorage();
    await storage.saveTokens(
      const AuthTokens(accessToken: 'a', refreshToken: 'r'),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          authRepositoryProvider.overrideWithValue(
            _FakeAuthRepository(
              meUser: _makeUser(
                accessLevel: 'member',
                status: 'pending',
                roleLabel: 'Uncle',
              ),
            ),
          ),
        ],
        child: const FamilyLedgerApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Waiting for approval'), findsOneWidget);
    expect(find.text('Check approval status'), findsOneWidget);
  });

  testWidgets('Active user renders wide top nav and narrow bottom nav',
      (tester) async {
    final storage = _InMemoryTokenStorage();
    await storage.saveTokens(
      const AuthTokens(accessToken: 'a', refreshToken: 'r'),
    );

    // Wide desktop layout (>= 900)
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          authRepositoryProvider.overrideWithValue(
            _FakeAuthRepository(
              meUser: _makeUser(accessLevel: 'family_head', status: 'active'),
            ),
          ),
          dashboardRepositoryProvider.overrideWithValue(
            _FakeDashboardRepository(),
          ),
        ],
        child: const FamilyLedgerApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text('Home'), findsWidgets);
    expect(find.text('Expenses'), findsOneWidget);
    expect(find.text('Activity'), findsOneWidget);
    expect(find.text('Members'), findsOneWidget);
    expect(find.text('Father'), findsOneWidget);

    // Narrow mobile layout (< 900)
    tester.view.physicalSize = const Size(420, 800);
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Upload expense'), findsOneWidget);
  });

  testWidgets('Super Admin is guarded onto Super Admin Console',
      (tester) async {
    final storage = _InMemoryTokenStorage();
    await storage.saveTokens(
      const AuthTokens(accessToken: 'a', refreshToken: 'r'),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          authRepositoryProvider.overrideWithValue(
            _FakeAuthRepository(
              meUser: _makeUser(accessLevel: 'super_admin', status: 'active'),
            ),
          ),
          adminRepositoryProvider.overrideWithValue(_FakeAdminRepository()),
        ],
        child: const FamilyLedgerApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Super Admin Console'), findsOneWidget);
    expect(find.text('K7Q2-9XMD-4PWT'), findsOneWidget);
  });

  testWidgets('Family Head can navigate to Activity and Members screens',
      (tester) async {
    final storage = _InMemoryTokenStorage();
    await storage.saveTokens(
      const AuthTokens(accessToken: 'a', refreshToken: 'r'),
    );

    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          authRepositoryProvider.overrideWithValue(
            _FakeAuthRepository(
              meUser: _makeUser(accessLevel: 'family_head', status: 'active'),
            ),
          ),
          dashboardRepositoryProvider.overrideWithValue(
            _FakeDashboardRepository(),
          ),
          activityRepositoryProvider.overrideWithValue(
            _FakeActivityRepository(),
          ),
          membersRepositoryProvider.overrideWithValue(
            _FakeMembersRepository(),
          ),
        ],
        child: const FamilyLedgerApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Activity'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        "A permanent record of everything your family does here. Entries can't be edited or deleted.",
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Members'));
    await tester.pumpAndSettle();
    expect(find.text('K7Q2-9XMD-4PWT'), findsOneWidget);
    expect(find.text('Join requests'), findsOneWidget);
    expect(find.text('Allowed'), findsOneWidget);

    // Top-right profile menu opens Profile & Account management
    await tester.tap(find.byTooltip('Manage profile'));
    await tester.pumpAndSettle();
    expect(find.text('Manage profile'), findsOneWidget);
    await tester.tap(find.text('Manage profile'));
    await tester.pumpAndSettle();
    expect(find.text('Profile & Account'), findsOneWidget);
    expect(find.text('Save profile'), findsOneWidget);
    expect(find.text('Update password'), findsOneWidget);
  });

  testWidgets('Expenses screen shows Clear button only when user has canClear',
      (tester) async {
    final storage = _InMemoryTokenStorage();
    await storage.saveTokens(
      const AuthTokens(accessToken: 'a', refreshToken: 'r'),
    );

    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final sampleItem = Expense(
      id: 1,
      title: 'Internet bill',
      description: 'Monthly broadband plan',
      amount: 999,
      clearedAmount: 0,
      uploadedById: 2,
      uploadedBy: 'Mother',
      date: DateTime(2026, 12, 9),
    );

    // Without canClear -> Clear button is hidden
    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('no_clear'),
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          authRepositoryProvider.overrideWithValue(
            _FakeAuthRepository(
              meUser: _makeUser(
                accessLevel: 'member',
                status: 'active',
                canClear: false,
              ),
            ),
          ),
          dashboardRepositoryProvider.overrideWithValue(
            _FakeDashboardRepository(),
          ),
          expensesRepositoryProvider.overrideWithValue(
            _FakeExpensesRepository(items: [sampleItem]),
          ),
        ],
        child: const FamilyLedgerApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Expenses').first);
    await tester.pumpAndSettle();
    expect(find.text('Internet bill'), findsOneWidget);
    expect(find.text('Clear'), findsNothing);

    // With canClear -> Clear button is shown for non-cleared expense
    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('with_clear'),
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          authRepositoryProvider.overrideWithValue(
            _FakeAuthRepository(
              meUser: _makeUser(
                accessLevel: 'family_head',
                status: 'active',
                canClear: true,
              ),
            ),
          ),
          dashboardRepositoryProvider.overrideWithValue(
            _FakeDashboardRepository(),
          ),
          expensesRepositoryProvider.overrideWithValue(
            _FakeExpensesRepository(items: [sampleItem]),
          ),
        ],
        child: const FamilyLedgerApp(),
      ),
    );
    await tester.pumpAndSettle();
    if (find.text('Internet bill').evaluate().isEmpty) {
      await tester.tap(find.text('Expenses').first);
      await tester.pumpAndSettle();
    }
    expect(find.text('Clear'), findsOneWidget);
  });

  testWidgets('StatusChip and ExpenseCard render computed status',
      (tester) async {
    final expense = Expense(
      title: 'Groceries',
      description: 'Weekly vegetables',
      amount: 3400,
      clearedAmount: 2000,
      uploadedBy: 'Father',
      date: DateTime(2026, 12, 7),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              StatusChip.fromExpenseStatus(ExpenseStatus.cleared),
              ExpenseCard(expense: expense),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Cleared'), findsOneWidget);
    expect(find.text('Partial'), findsOneWidget);
    expect(find.text('₹1,400 left'), findsOneWidget);
  });
}
