import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:family_ledger/core/motion.dart';
import 'package:family_ledger/data/api/api_client.dart';
import 'package:family_ledger/data/api/token_storage.dart';
import 'package:family_ledger/data/repositories/activity_repository.dart';
import 'package:family_ledger/data/repositories/admin_repository.dart';
import 'package:family_ledger/data/repositories/auth_repository.dart';
import 'package:family_ledger/data/repositories/dashboard_repository.dart';
import 'package:family_ledger/data/repositories/earnings_repository.dart';
import 'package:family_ledger/data/repositories/expenses_repository.dart';
import 'package:family_ledger/data/repositories/members_repository.dart';
import 'package:family_ledger/features/activity/activity_controller.dart';
import 'package:family_ledger/features/admin/admin_controller.dart';
import 'package:family_ledger/features/auth/auth_controller.dart';
import 'package:family_ledger/features/earnings/earnings_controller.dart';
import 'package:family_ledger/features/earnings/earnings_screen.dart';
import 'package:family_ledger/features/expenses/expenses_controller.dart';
import 'package:family_ledger/features/expenses/expenses_screen.dart';
import 'package:family_ledger/features/home/home_controller.dart';
import 'package:family_ledger/features/members/members_controller.dart';
import 'package:family_ledger/main.dart';
import 'package:family_ledger/models/activity_entry.dart';
import 'package:family_ledger/models/admin_family.dart';
import 'package:family_ledger/models/app_user.dart';
import 'package:family_ledger/models/dashboard_data.dart';
import 'package:family_ledger/models/earning.dart';
import 'package:family_ledger/models/expense.dart';
import 'package:family_ledger/models/family_member.dart';
import 'package:family_ledger/widgets/app_shell.dart';
import 'package:family_ledger/widgets/brand_logo.dart';
import 'package:family_ledger/widgets/expense_card.dart';
import 'package:family_ledger/widgets/status_chip.dart';

class _InMemoryTokenStorage implements TokenStorage {
  AuthTokens? _tokens;

  @override
  bool get usesHttpOnlyCookies => false;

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
    final signUpTab = find.text('Sign up');
    expect(signUpTab, findsOneWidget);

    await tester.ensureVisible(signUpTab);
    await tester.tap(signUpTab);
    await tester.pumpAndSettle();

    expect(find.text('Create account'), findsOneWidget);
    expect(find.text('Family code'), findsOneWidget);
    expect(find.text('Your role in the family'), findsOneWidget);
    expect(find.text('Send verification code'), findsOneWidget);
  });

  testWidgets('Sign in supports email code mode and Forgot password link',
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

    expect(find.text('Sign in with email code'), findsOneWidget);
    expect(find.text('Forgot password?'), findsOneWidget);

    await tester.ensureVisible(find.text('Sign in with email code'));
    await tester.tap(find.text('Sign in with email code'));
    await tester.pumpAndSettle();
    expect(find.text('Send sign-in code'), findsOneWidget);

    await tester.ensureVisible(find.text('Use password instead'));
    await tester.tap(find.text('Use password instead'));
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
    expect(find.text('Earnings'), findsOneWidget);
    expect(find.text('Activity'), findsOneWidget);
    expect(find.text('Members'), findsOneWidget);
    expect(find.text('Ramesh'), findsOneWidget);
    expect(find.text('Father'), findsOneWidget);
    expect(find.text('Family Head'), findsNothing);

    // Narrow mobile layout (< 900)
    tester.view.physicalSize = const Size(420, 800);
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Earnings'), findsOneWidget);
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

  testWidgets(
      'Navigating between routes shows FadeTransition while AppShell persists',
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
      uploadedById: 1,
      uploadedBy: 'Father',
      date: DateTime(2026, 12, 9),
    );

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
          expensesRepositoryProvider.overrideWithValue(
            _FakeExpensesRepository(items: [sampleItem]),
          ),
        ],
        child: const FamilyLedgerApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Expenses').first);
    await tester.pump();
    await tester.pump(
      Duration(milliseconds: AppMotion.pageDuration.inMilliseconds ~/ 2),
    );

    // Shell remains mounted while route content inside it fades through.
    expect(find.byType(AppShell), findsOneWidget);
    final innerFades = tester.widgetList<FadeTransition>(
      find.descendant(
        of: find.byType(AppShell),
        matching: find.byType(FadeTransition),
      ),
    );
    expect(innerFades, isNotEmpty);
    expect(
      innerFades.any((f) => f.opacity.value > 0 && f.opacity.value < 1),
      isTrue,
    );

    await tester.pumpAndSettle();
    expect(find.byType(ExpensesScreen), findsOneWidget);
    expect(find.text('Internet bill'), findsOneWidget);
  });

  testWidgets(
      'Reduced motion navigates between routes immediately without fade',
      (tester) async {
    final storage = _InMemoryTokenStorage();
    await storage.saveTokens(
      const AuthTokens(accessToken: 'a', refreshToken: 'r'),
    );

    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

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
          expensesRepositoryProvider.overrideWithValue(
            _FakeExpensesRepository(),
          ),
        ],
        child: const FamilyLedgerApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Expenses').first);
    await tester.pump();

    expect(find.byType(ExpensesScreen), findsOneWidget);
    expect(find.text('Search by title or description'), findsOneWidget);
    expect(
      find.text('Money in, money out, and what is left each month'),
      findsNothing,
    );

    await tester.pumpAndSettle();
  });

  testWidgets('BrandLogo renders light, dark, and icon-only variants',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              BrandLogo(height: 44),
              BrandLogo(height: 44, onDark: true),
              BrandLogo(height: 30, iconOnly: true),
            ],
          ),
        ),
      ),
    );

    expect(find.bySemanticsLabel('Famora'), findsNWidgets(3));
    final images = tester.widgetList<Image>(find.byType(Image)).toList();
    expect(
      (images[0].image as AssetImage).assetName,
      'assets/logos/famora-logo.png',
    );
    expect(
      (images[1].image as AssetImage).assetName,
      'assets/logos/famora-logo-white.png',
    );
    expect(
      (images[2].image as AssetImage).assetName,
      'assets/logos/icon-192.png',
    );
  });

  testWidgets('Switching tabs refreshes data instead of showing stale state',
      (tester) async {
    final storage = _InMemoryTokenStorage();
    await storage.saveTokens(
      const AuthTokens(accessToken: 'a', refreshToken: 'r'),
    );

    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final dashRepo = _MutableDashboardRepository();
    final expensesRepo = _MutableExpensesRepository();
    final activityRepo = _MutableActivityRepository();
    final membersRepo = _MutableMembersRepository();

    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('tab_refresh_test'),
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
          dashboardRepositoryProvider.overrideWithValue(dashRepo),
          expensesRepositoryProvider.overrideWithValue(expensesRepo),
          activityRepositoryProvider.overrideWithValue(activityRepo),
          membersRepositoryProvider.overrideWithValue(membersRepo),
        ],
        child: const FamilyLedgerApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('₹1,200'), findsWidgets);

    // First visit to Expenses shows initial item
    await tester.tap(find.text('Expenses').first);
    await tester.pumpAndSettle();
    expect(find.text('Internet bill'), findsOneWidget);
    expect(find.text('Electricity bill'), findsNothing);

    // First visit to Activity & Members
    await tester.tap(find.text('Activity').first);
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Father cleared "School books"', findRichText: true),
      findsOneWidget,
    );

    await tester.tap(find.text('Members').first);
    await tester.pumpAndSettle();
    expect(find.text('Meera'), findsNothing);

    // Simulate backend updates happening while on other tabs
    dashRepo.totalAmount = 2700;
    expensesRepo.items = [
      Expense(
        id: 2,
        title: 'Electricity bill',
        description: 'December power',
        amount: 1500,
        clearedAmount: 0,
        uploadedById: 2,
        uploadedBy: 'Mother',
        date: DateTime(2026, 12, 10),
      ),
    ];
    activityRepo.summary = 'Mother uploaded "Electricity bill"';
    membersRepo.includeExtraMember = true;

    // Switching back to Expenses, Activity, Members, and Home shows updated data
    await tester.tap(find.text('Expenses').first);
    await tester.pumpAndSettle();
    expect(find.text('Electricity bill'), findsOneWidget);

    await tester.tap(find.text('Activity').first);
    await tester.pumpAndSettle();
    expect(
      find.textContaining(
        'Mother uploaded "Electricity bill"',
        findRichText: true,
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Members').first);
    await tester.pumpAndSettle();
    expect(find.text('Meera'), findsOneWidget);

    await tester.tap(find.text('Home').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('₹2,700'), findsOneWidget);
    expect(find.text('44%'), findsOneWidget);
  });

  testWidgets('Admin console refreshes data when switching between tabs',
      (tester) async {
    final storage = _InMemoryTokenStorage();
    await storage.saveTokens(
      const AuthTokens(accessToken: 'a', refreshToken: 'r'),
    );

    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final adminRepo = _MutableAdminRepository();

    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('admin_tab_refresh_test'),
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          authRepositoryProvider.overrideWithValue(
            _FakeAuthRepository(
              meUser: _makeUser(accessLevel: 'super_admin', status: 'active'),
            ),
          ),
          adminRepositoryProvider.overrideWithValue(adminRepo),
        ],
        child: const FamilyLedgerApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sharma Family'), findsOneWidget);

    // Update backend users and switch to Users tab
    adminRepo.userName = 'Karthik Updated';
    await tester.tap(find.text('Users'));
    await tester.pumpAndSettle();
    expect(find.text('Karthik Updated'), findsOneWidget);

    // Update backend families and switch back to Families & Codes tab
    adminRepo.familyName = 'Verma Family';
    await tester.tap(find.text('Families & Codes'));
    await tester.pumpAndSettle();
    expect(find.text('Verma Family'), findsOneWidget);
  });

  testWidgets(
      'Sign in routes same email to Super Admin or Family Home by password',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final storage = _InMemoryTokenStorage();
    final authRepo = _DualPersonaAuthRepository();

    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('dual_login_test'),
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          authRepositoryProvider.overrideWithValue(authRepo),
          adminRepositoryProvider.overrideWithValue(_FakeAdminRepository()),
          dashboardRepositoryProvider.overrideWithValue(
            _FakeDashboardRepository(),
          ),
        ],
        child: const FamilyLedgerApp(),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Sign in with Super Admin password -> lands on Super Admin Console
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'charanpc1420091@gmail.com');
    await tester.enterText(fields.at(1), 'AdminSecret123!');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Super Admin Console'), findsOneWidget);

    // Sign out back to Sign in
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);

    // 2. Sign in with Family password -> lands on normal Family Home
    final fields2 = find.byType(TextFormField);
    await tester.enterText(fields2.at(0), 'charanpc1420091@gmail.com');
    await tester.enterText(fields2.at(1), 'FamilySecret123!');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();
    expect(
      find.text('Money in, money out, and what is left each month'),
      findsOneWidget,
    );
  });

  testWidgets(
      'CookieTokenStorage restores session via fetchMe without stored tokens',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('cookie_restore_test'),
        overrides: [
          tokenStorageProvider.overrideWithValue(const CookieTokenStorage()),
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

    expect(
      find.text('Money in, money out, and what is left each month'),
      findsOneWidget,
    );
    expect(find.text('Ramesh'), findsOneWidget);
  });

  testWidgets(
      'Earnings tab displays summary, table, chart, form validation, and void validation',
      (tester) async {
    final storage = _InMemoryTokenStorage();
    await storage.saveTokens(
      const AuthTokens(accessToken: 'a', refreshToken: 'r'),
    );

    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final earningsRepo = _FakeEarningsRepository();

    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('earnings_tab_test'),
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
          earningsRepositoryProvider.overrideWithValue(earningsRepo),
          expensesRepositoryProvider.overrideWithValue(
            _FakeExpensesRepository(),
          ),
        ],
        child: const FamilyLedgerApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Navigate to Earnings tab
    await tester.tap(find.text('Earnings').first);
    await tester.pumpAndSettle();

    expect(find.byType(EarningsScreen), findsOneWidget);
    expect(find.text('FREE AFTER BILLS'), findsOneWidget);
    expect(find.text('Earned vs paid'), findsOneWidget);
    expect(find.text('+₹45,000'), findsOneWidget);
    expect(find.text('Monthly'), findsOneWidget);
    expect(find.text('Showing 1 of 1 entries'), findsOneWidget);

    // Open Add earning form and verify amount validation
    await tester.tap(find.text('Add earning'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Add earning').last);
    await tester.pumpAndSettle();
    expect(
      find.text('Enter a whole rupee amount greater than 0.'),
      findsOneWidget,
    );

    // Fill valid earning and submit
    await tester.enterText(find.byType(TextFormField).first, '5000');
    await tester.enterText(find.byType(TextFormField).last, 'Rent received');
    await tester.tap(find.widgetWithText(FilledButton, 'Add earning').last);
    await tester.pumpAndSettle();
    expect(earningsRepo.items.length, 2);

    // Tap row -> open Void dialog -> verify reason required validation
    await tester.tap(find.text('+₹45,000'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, 'Void'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Void earning'));
    await tester.pumpAndSettle();
    expect(
      find.text('Enter a reason for voiding this earning.'),
      findsOneWidget,
    );
  });
}

class _FakeEarningsRepository extends EarningsRepository {
  final List<Earning> items = [
    Earning(
      id: 1,
      familyId: 10,
      earnedByUserId: 1,
      earnedByName: 'Ramesh',
      earnedByRole: 'Father',
      addedByUserId: 1,
      addedByName: 'Ramesh',
      addedByRole: 'Father',
      source: 'Salary',
      note: 'December salary',
      amount: 45000,
      receivedOn: DateTime(2026, 12, 1),
      type: EarningType.monthly,
    ),
  ];

  _FakeEarningsRepository()
      : super(ApiClient(tokenStorage: _InMemoryTokenStorage()));

  @override
  Future<EarningsPage> fetchEarnings({
    String search = '',
    String? month,
    String? source,
    int? memberId,
    int page = 1,
    int perPage = 20,
  }) async {
    return EarningsPage(
      items: items,
      page: 1,
      perPage: 20,
      total: items.length,
      pages: 1,
      summary: EarningsListSummary(
        activeCount: items.where((e) => !e.isVoided).length,
        earnedAmount: items
            .where((e) => !e.isVoided)
            .fold(0, (sum, e) => sum + e.amount),
      ),
      availableMonths: [currentMonthKeyNow()],
    );
  }

  @override
  Future<EarningsSummaryData> fetchSummary({String? month}) async {
    final earned = items
        .where((e) => !e.isVoided)
        .fold(0, (sum, e) => sum + e.amount);
    return EarningsSummaryData(
      month: month ?? currentMonthKeyNow(),
      label: 'December 2026',
      entryCount: items.where((e) => !e.isVoided).length,
      earned: earned,
      paid: 18000,
      uploaded: 25000,
      leftNow: earned - 18000,
      freeAfterBills: earned - 25000,
      series: const [
        EarningChartPoint(month: '2026-07', label: 'Jul', earned: 69000, paid: 15000),
        EarningChartPoint(month: '2026-08', label: 'Aug', earned: 74000, paid: 18000),
        EarningChartPoint(month: '2026-09', label: 'Sep', earned: 69000, paid: 16000),
        EarningChartPoint(month: '2026-10', label: 'Oct', earned: 76000, paid: 18200),
        EarningChartPoint(month: '2026-11', label: 'Nov', earned: 73500, paid: 19500),
        EarningChartPoint(month: '2026-12', label: 'Dec', earned: 78500, paid: 18000),
      ],
    );
  }

  @override
  Future<Earning> createEarning({
    required String source,
    required String note,
    required int amount,
    required DateTime receivedOn,
    required EarningType type,
    int? earnedByUserId,
  }) async {
    final created = Earning(
      id: items.length + 1,
      familyId: 10,
      earnedByUserId: earnedByUserId ?? 1,
      earnedByName: 'Ramesh',
      earnedByRole: 'Father',
      addedByUserId: 1,
      addedByName: 'Ramesh',
      addedByRole: 'Father',
      source: source,
      note: note,
      amount: amount,
      receivedOn: receivedOn,
      type: type,
    );
    items.insert(0, created);
    return created;
  }
}

class _DualPersonaAuthRepository extends AuthRepository {
  AppUser? _activeUser;

  _DualPersonaAuthRepository()
      : super(ApiClient(tokenStorage: _InMemoryTokenStorage()));

  @override
  Future<AuthResult> login({
    required String email,
    required String password,
  }) async {
    if (password == 'AdminSecret123!') {
      _activeUser = _makeUser(accessLevel: 'super_admin', status: 'active');
      return AuthResult(
        user: _activeUser!,
        tokens: const AuthTokens(accessToken: 'admin-a', refreshToken: 'admin-r'),
      );
    }
    _activeUser = _makeUser(
      accessLevel: 'family_head',
      status: 'active',
      canClear: true,
    );
    return AuthResult(
      user: _activeUser!,
      tokens: const AuthTokens(accessToken: 'fam-a', refreshToken: 'fam-r'),
    );
  }

  @override
  Future<AppUser> fetchMe() async {
    if (_activeUser == null) throw StateError('No user');
    return _activeUser!;
  }

  @override
  Future<void> logout(String? refreshToken) async {
    _activeUser = null;
  }
}

class _MutableDashboardRepository extends DashboardRepository {
  int totalAmount = 1200;

  _MutableDashboardRepository()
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
          totalAmount: totalAmount,
          clearedAmount: 1200,
          remainingAmount: totalAmount - 1200,
          pendingAmount: totalAmount - 1200,
          percentCleared: totalAmount == 1200 ? 100 : 44,
          waitingItems: const [],
          lastClearedItems: const [],
        ),
      ],
      recentActivity: const [],
    );
  }
}

class _MutableExpensesRepository extends ExpensesRepository {
  List<Expense> items = [
    Expense(
      id: 1,
      title: 'Internet bill',
      description: 'Monthly broadband plan',
      amount: 999,
      clearedAmount: 0,
      uploadedById: 2,
      uploadedBy: 'Mother',
      date: DateTime(2026, 12, 9),
    ),
  ];

  _MutableExpensesRepository()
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

class _MutableActivityRepository extends ActivityRepository {
  String summary = 'Father cleared "School books"';

  _MutableActivityRepository()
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
          action: 'expense_uploaded',
          summary: summary,
          details: const {'amount': 1200},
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

class _MutableMembersRepository extends MembersRepository {
  bool includeExtraMember = false;

  _MutableMembersRepository()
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
        if (includeExtraMember)
          FamilyMember(
            id: 2,
            name: 'Meera',
            email: 'meera@sharma.dev',
            roleLabel: 'Mother',
            accessLevel: 'member',
            canClear: false,
            status: 'active',
            createdAt: DateTime.utc(2026, 9, 13),
            joinedAt: DateTime.utc(2026, 9, 13),
          ),
      ],
      joinRequests: const [],
      family: const FamilyInfoSummary(
        id: 10,
        name: 'Sharma Family',
        isActive: true,
        code: 'K7Q2-9XMD-4PWT',
      ),
      pendingCount: 0,
    );
  }
}

class _MutableAdminRepository extends AdminRepository {
  String familyName = 'Sharma Family';
  String userName = 'Karthik';

  _MutableAdminRepository()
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
          name: familyName,
          code: 'K7Q2-9XMD-4PWT',
          isActive: true,
          activeMemberCount: 4,
          pendingRequestCount: 0,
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
    return PaginatedAdminUsers(
      items: [
        AppUser(
          id: 2,
          familyId: 1,
          familyName: familyName,
          name: userName,
          email: 'karthik@sharma.dev',
          roleLabel: 'Brother',
          accessLevel: 'member',
          canClear: false,
          status: 'active',
          createdAt: DateTime.utc(2026, 9, 12),
          joinedAt: DateTime.utc(2026, 9, 12),
        ),
      ],
      page: 1,
      total: 1,
      pages: 1,
    );
  }
}
