import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:family_ledger/core/app_theme.dart';
import 'package:family_ledger/features/expenses/expense_filter_logic.dart';
import 'package:family_ledger/features/home/month_card.dart';
import 'package:family_ledger/models/dashboard_data.dart';
import 'package:family_ledger/models/expense.dart';
import 'package:family_ledger/widgets/expense_card.dart';
import 'package:family_ledger/widgets/status_chip.dart';

void main() {
  testWidgets('StatusChip renders all required status variants', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Wrap(
            spacing: 8,
            children: [
              StatusChip.fromExpenseStatus(ExpenseStatus.cleared),
              StatusChip.fromExpenseStatus(ExpenseStatus.partial),
              StatusChip.fromExpenseStatus(ExpenseStatus.pending),
              StatusChip.edited(),
              StatusChip.notAllowed(),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Cleared'), findsOneWidget);
    expect(find.text('Partial'), findsOneWidget);
    expect(find.text('Pending'), findsOneWidget);
    expect(find.text('Edited'), findsOneWidget);
    expect(find.text('Not allowed'), findsOneWidget);
  });

  testWidgets('ExpenseCard shows remaining balance for partial and optional Clear button',
      (tester) async {
    var clearTapped = false;
    final partial = Expense(
      id: 1,
      title: 'Groceries',
      description: 'Weekly vegetables, rice and dairy',
      amount: 3400,
      clearedAmount: 2000,
      uploadedBy: 'Father',
      date: DateTime(2026, 12, 7),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: ExpenseCard(
            expense: partial,
            showClearButton: true,
            onClear: () => clearTapped = true,
          ),
        ),
      ),
    );

    expect(find.text('Groceries'), findsOneWidget);
    expect(find.text('₹3,400'), findsOneWidget);
    expect(find.text('₹1,400 left'), findsOneWidget);
    expect(find.text('Partial'), findsOneWidget);

    await tester.tap(find.text('Clear'));
    expect(clearTapped, isTrue);
  });

  testWidgets('MonthCard renders Current pill, donut percent, legend, and waiting/cleared lists',
      (tester) async {
    var viewedAll = false;
    final currentMonth = DashboardMonth(
      month: '2026-12',
      label: 'December 2026',
      isCurrent: true,
      expenseCount: 14,
      totalAmount: 25000,
      clearedAmount: 18000,
      remainingAmount: 3000,
      pendingAmount: 4000,
      percentCleared: 72,
      waitingItems: [
        DashboardWaitingItem(
          id: 1,
          title: 'School books',
          amount: 1200,
          remainingAmount: 1200,
          status: 'pending',
          uploadedByRole: 'Brother',
          createdAt: DateTime(2026, 12, 10),
        ),
      ],
      lastClearedItems: const [],
    );

    final octMonth = DashboardMonth(
      month: '2026-10',
      label: 'October 2026',
      isCurrent: false,
      expenseCount: 2,
      totalAmount: 18200,
      clearedAmount: 18200,
      remainingAmount: 0,
      pendingAmount: 0,
      percentCleared: 100,
      waitingItems: const [],
      lastClearedItems: [
        DashboardClearedItem(
          id: 2,
          title: 'Festival shopping',
          amount: 6400,
          clearedByRole: 'Mother',
          clearedAt: DateTime(2026, 10, 30),
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                MonthCard(
                  month: currentMonth,
                  onViewAll: () => viewedAll = true,
                ),
                const SizedBox(height: 16),
                MonthCard(
                  month: octMonth,
                  onViewAll: () {},
                ),
              ],
            ),
          ),
        ),
      ),
    );

    expect(find.text('December 2026'), findsOneWidget);
    expect(find.text('Current'), findsOneWidget);
    expect(find.text('72%'), findsOneWidget);
    expect(find.text('₹18,000 of ₹25,000 cleared'), findsOneWidget);
    expect(find.text('WAITING TO BE CLEARED'), findsOneWidget);
    expect(find.text('School books · ₹1,200'), findsOneWidget);

    expect(find.text('October 2026'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);
    expect(find.text('LAST CLEARED'), findsOneWidget);
    expect(find.text('Festival shopping · ₹6,400'), findsOneWidget);

    await tester.tap(find.text('View all →').first);
    expect(viewedAll, isTrue);
  });

  test('applyExpenseFilters filters by search, month, status, and member', () {
    final items = [
      Expense(
        id: 1,
        title: 'School books',
        description: 'Notebooks and textbooks',
        amount: 1200,
        clearedAmount: 1200,
        uploadedById: 3,
        uploadedBy: 'Brother',
        date: DateTime(2026, 12, 10),
      ),
      Expense(
        id: 2,
        title: 'Groceries',
        description: 'Weekly vegetables and dairy',
        amount: 3400,
        clearedAmount: 2000,
        uploadedById: 1,
        uploadedBy: 'Father',
        date: DateTime(2026, 12, 7),
      ),
      Expense(
        id: 3,
        title: 'Internet bill',
        description: 'Monthly broadband renewal',
        amount: 999,
        clearedAmount: 0,
        uploadedById: 2,
        uploadedBy: 'Mother',
        date: DateTime(2026, 11, 9),
      ),
    ];

    expect(
      applyExpenseFilters(items, const ExpenseFilterCriteria(search: 'vegetables'))
          .map((e) => e.id),
      [2],
    );

    expect(
      applyExpenseFilters(items, const ExpenseFilterCriteria(month: '2026-12'))
          .map((e) => e.id),
      [1, 2],
    );

    expect(
      applyExpenseFilters(
        items,
        const ExpenseFilterCriteria(status: ExpenseStatus.pending),
      ).map((e) => e.id),
      [3],
    );

    expect(
      applyExpenseFilters(
        items,
        const ExpenseFilterCriteria(
          month: '2026-12',
          status: ExpenseStatus.partial,
          memberId: 1,
        ),
      ).map((e) => e.id),
      [2],
    );
  });
}
