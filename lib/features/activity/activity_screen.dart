import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_colors.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../models/activity_entry.dart';
import '../../models/family_member.dart';
import '../../widgets/activity_dot.dart';
import '../../widgets/skeleton_box.dart';
import '../../widgets/status_chip.dart';
import '../auth/auth_controller.dart';
import '../expenses/expenses_controller.dart';
import 'activity_controller.dart';

class ActivityScreen extends ConsumerStatefulWidget {
  const ActivityScreen({super.key});

  @override
  ConsumerState<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends ConsumerState<ActivityScreen> {
  late final TextEditingController _searchController;

  @override
  void initState() {
    super.initState();
    final current = ref.read(activityProvider);
    final membersCurrent = ref.read(familyMembersFilterProvider);
    final shouldRefreshMembers =
        membersCurrent.hasValue || membersCurrent.hasError;
    _searchController = TextEditingController(text: current.search);
    if (current.hasFetchedOnce) {
      Future.microtask(() {
        if (!mounted) return;
        ref.read(activityProvider.notifier).refresh();
        if (shouldRefreshMembers) ref.invalidate(familyMembersFilterProvider);
        ref.read(authProvider.notifier).syncUserSilently();
      });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _onDatePresetChanged(ActivityDatePreset? preset) async {
    if (preset == null) return;
    if (preset == ActivityDatePreset.custom) {
      final now = DateTime.now();
      final picked = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2024, 1, 1),
        lastDate: now.add(const Duration(days: 1)),
        initialDateRange: DateTimeRange(
          start: now.subtract(const Duration(days: 7)),
          end: now,
        ),
      );
      if (picked != null) {
        await ref.read(activityProvider.notifier).setDatePreset(
              ActivityDatePreset.custom,
              customFrom: picked.start,
              customTo: picked.end,
            );
      }
      return;
    }
    await ref.read(activityProvider.notifier).setDatePreset(preset);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(activityProvider);
    final members = ref.watch(familyMembersFilterProvider).value ?? const [];
    final t = Theme.of(context).textTheme;

    return RefreshIndicator(
      onRefresh: () => ref.read(activityProvider.notifier).refresh(),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= AppConstants.wideBreakpoint;
          return SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              isWide ? 24 : 16,
              24,
              isWide ? 24 : 16,
              isWide ? 32 : 96,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Activity', style: t.headlineSmall),
                const SizedBox(height: 4),
                Text(
                  "A permanent record of everything your family does here. Entries can't be edited or deleted.",
                  style: t.bodySmall,
                ),
                const SizedBox(height: 20),

                // Filters bar
                _ActivityFiltersBar(
                  isWide: isWide,
                  searchController: _searchController,
                  state: state,
                  members: members,
                  onSearchChanged: (v) =>
                      ref.read(activityProvider.notifier).setSearch(v),
                  onActionChanged: (a) =>
                      ref.read(activityProvider.notifier).setAction(a),
                  onMemberChanged: (id) =>
                      ref.read(activityProvider.notifier).setMemberId(id),
                  onDatePresetChanged: _onDatePresetChanged,
                ),
                const SizedBox(height: 20),

                if (state.isLoading && state.items.isNotEmpty)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: LinearProgressIndicator(minHeight: 2),
                  ),
                if (state.isLoading && state.items.isEmpty)
                  const _ActivitySkeleton()
                else if (state.error != null && state.items.isEmpty)
                  StateFeedbackCard(
                    icon: Icons.cloud_off_outlined,
                    title: 'Could not load activity',
                    message: state.error!,
                    actionLabel: 'Retry',
                    isError: true,
                    onAction: () =>
                        ref.read(activityProvider.notifier).refresh(),
                  )
                else if (state.items.isEmpty)
                  StateFeedbackCard(
                    icon: Icons.history_outlined,
                    title: state.hasFilters
                        ? 'No matching activity'
                        : 'No activity yet',
                    message: state.hasFilters
                        ? 'Try clearing or adjusting your filters.'
                        : 'Actions like uploading or clearing expenses will appear here.',
                    actionLabel: state.hasFilters ? 'Clear filters' : null,
                    onAction: state.hasFilters
                        ? () {
                            _searchController.clear();
                            ref.read(activityProvider.notifier).clearFilters();
                          }
                        : null,
                  )
                else ...[
                  if (state.error != null) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: AppColors.danger.withValues(alpha: 0.08),
                        borderRadius:
                            BorderRadius.circular(AppConstants.controlRadius),
                        border: Border.all(
                            color: AppColors.danger.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              state.error!,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: AppColors.danger,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () =>
                                ref.read(activityProvider.notifier).refresh(),
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  _GroupedActivityList(
                    entries: state.items,
                    isWide: isWide,
                  ),
                  if (state.hasMore) ...[
                    const SizedBox(height: 24),
                    Center(
                      child: OutlinedButton(
                        onPressed: state.isLoadingMore
                            ? null
                            : () =>
                                ref.read(activityProvider.notifier).loadMore(),
                        child: state.isLoadingMore
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text('Load older activity'),
                      ),
                    ),
                  ],
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _ActivityFiltersBar extends StatelessWidget {
  final bool isWide;
  final TextEditingController searchController;
  final ActivityState state;
  final List<FamilyMember> members;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<String?> onActionChanged;
  final ValueChanged<int?> onMemberChanged;
  final ValueChanged<ActivityDatePreset?> onDatePresetChanged;

  const _ActivityFiltersBar({
    required this.isWide,
    required this.searchController,
    required this.state,
    required this.members,
    required this.onSearchChanged,
    required this.onActionChanged,
    required this.onMemberChanged,
    required this.onDatePresetChanged,
  });

  @override
  Widget build(BuildContext context) {
    final searchField = TextField(
      controller: searchController,
      onChanged: onSearchChanged,
      decoration: const InputDecoration(
        hintText: 'Search activity',
        prefixIcon: Icon(Icons.search, size: 18, color: AppColors.muted),
      ),
    );

    final actionDropdown = DropdownButtonFormField<String?>(
      initialValue: state.action,
      isExpanded: true,
      items: const [
        DropdownMenuItem<String?>(value: null, child: Text('All actions')),
        DropdownMenuItem<String?>(value: 'uploaded', child: Text('Uploaded')),
        DropdownMenuItem<String?>(value: 'cleared', child: Text('Cleared')),
        DropdownMenuItem<String?>(value: 'edited', child: Text('Edited')),
        DropdownMenuItem<String?>(value: 'earnings', child: Text('Earnings')),
        DropdownMenuItem<String?>(value: 'member', child: Text('Member')),
      ],
      onChanged: onActionChanged,
    );

    final memberDropdown = DropdownButtonFormField<int?>(
      initialValue: state.memberId,
      isExpanded: true,
      items: [
        const DropdownMenuItem<int?>(
          value: null,
          child: Text('All members', overflow: TextOverflow.ellipsis),
        ),
        for (final m in members)
          DropdownMenuItem<int?>(
            value: m.id,
            child: Text(
              '${m.roleLabel} (${m.name})',
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: onMemberChanged,
    );

    final dateDropdown = DropdownButtonFormField<ActivityDatePreset>(
      initialValue: state.datePreset,
      isExpanded: true,
      items: [
        const DropdownMenuItem(
          value: ActivityDatePreset.allTime,
          child: Text('All time'),
        ),
        const DropdownMenuItem(
          value: ActivityDatePreset.last7Days,
          child: Text('Last 7 days'),
        ),
        const DropdownMenuItem(
          value: ActivityDatePreset.last30Days,
          child: Text('Last 30 days'),
        ),
        DropdownMenuItem(
          value: ActivityDatePreset.custom,
          child: Text(
            state.datePreset == ActivityDatePreset.custom &&
                    state.customFrom != null &&
                    state.customTo != null
                ? '${formatShortDate(state.customFrom!)} – ${formatShortDate(state.customTo!)}'
                : 'Custom range...',
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
      onChanged: onDatePresetChanged,
    );

    if (isWide) {
      return Row(
        children: [
          Expanded(flex: 5, child: searchField),
          const SizedBox(width: 12),
          SizedBox(width: 150, child: actionDropdown),
          const SizedBox(width: 12),
          SizedBox(width: 170, child: memberDropdown),
          const SizedBox(width: 12),
          SizedBox(width: 165, child: dateDropdown),
        ],
      );
    }

    return Column(
      children: [
        searchField,
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: actionDropdown),
            const SizedBox(width: 10),
            Expanded(child: dateDropdown),
          ],
        ),
        const SizedBox(height: 10),
        memberDropdown,
      ],
    );
  }
}

class _GroupedActivityList extends StatelessWidget {
  final List<ActivityEntry> entries;
  final bool isWide;

  const _GroupedActivityList({
    required this.entries,
    required this.isWide,
  });

  String _dayHeaderLabel(DateTime localDt) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(localDt.year, localDt.month, localDt.day);
    final diff = today.difference(target).inDays;

    if (diff == 0) {
      return 'TODAY · ${DateFormat('EEEE, d MMM').format(localDt).toUpperCase()}';
    }
    if (diff == 1) {
      return 'YESTERDAY · ${DateFormat('d MMM').format(localDt).toUpperCase()}';
    }
    if (localDt.year == now.year) {
      return DateFormat('d MMM').format(localDt).toUpperCase();
    }
    return DateFormat('d MMM yyyy').format(localDt).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final groups = <(String, List<ActivityEntry>)>[];

    for (final entry in entries) {
      final localDt = entry.createdAt.toLocal();
      final label = _dayHeaderLabel(localDt);
      if (groups.isEmpty || groups.last.$1 != label) {
        groups.add((label, [entry]));
      } else {
        groups.last.$2.add(entry);
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var g = 0; g < groups.length; g++) ...[
          if (g > 0) const SizedBox(height: 20),
          Text(groups[g].$1, style: t.labelMedium),
          const SizedBox(height: 10),
          Container(
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppConstants.cardRadius),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              children: [
                for (var i = 0; i < groups[g].$2.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  _ActivityRow(entry: groups[g].$2[i], isWide: isWide),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _ActivityRow extends StatelessWidget {
  final ActivityEntry entry;
  final bool isWide;

  const _ActivityRow({required this.entry, required this.isWide});

  String _detailLine() {
    final d = entry.details;
    switch (entry.action) {
      case 'expense_cleared_full':
        final amt = d['amount'] is num ? rupees((d['amount'] as num).toInt()) : '';
        final by = (d['uploaded_by_role'] as String?) ?? '';
        return [if (amt.isNotEmpty) amt, if (by.isNotEmpty) 'Uploaded by $by']
            .join(' · ');
      case 'expense_cleared_partial':
        final amt = d['amount'] is num ? rupees((d['amount'] as num).toInt()) : '';
        final total = d['total_amount'] is num
            ? rupees((d['total_amount'] as num).toInt())
            : '';
        final by = (d['uploaded_by_role'] as String?) ?? '';
        final part = (amt.isNotEmpty && total.isNotEmpty)
            ? '$amt of $total'
            : amt;
        return [if (part.isNotEmpty) part, if (by.isNotEmpty) 'Uploaded by $by']
            .join(' · ');
      case 'expense_uploaded':
        final amt = d['amount'] is num ? rupees((d['amount'] as num).toInt()) : '';
        final desc = (d['description'] as String?) ?? '';
        return [if (amt.isNotEmpty) amt, if (desc.isNotEmpty) desc].join(' · ');
      case 'expense_edited':
        final changes = d['changes'];
        if (changes is Map<String, dynamic> && changes.isNotEmpty) {
          final parts = <String>[];
          changes.forEach((field, rawPair) {
            if (rawPair is Map<String, dynamic>) {
              final oldVal = rawPair['old'];
              final newVal = rawPair['new'];
              final oldFmt =
                  field == 'amount' && oldVal is num ? rupees(oldVal.toInt()) : '$oldVal';
              final newFmt =
                  field == 'amount' && newVal is num ? rupees(newVal.toInt()) : '$newVal';
              final label =
                  '${field[0].toUpperCase()}${field.substring(1)}';
              parts.add('$label changed from $oldFmt to $newFmt');
            }
          });
          if (parts.isNotEmpty) return parts.join(' · ');
        }
        return 'Expense updated';
      case 'member_approved':
        final name = (d['target_name'] as String?) ?? '';
        return name.isNotEmpty ? '$name joined the family' : 'Member joined';
      case 'member_rejected':
        final name = (d['target_name'] as String?) ?? '';
        return name.isNotEmpty ? '$name request rejected' : 'Request rejected';
      case 'member_removed':
        final name = (d['target_name'] as String?) ?? '';
        return name.isNotEmpty ? '$name removed from family' : 'Member removed';
      case 'can_clear_changed':
        final newAllowed = d['new_can_clear'] == true;
        return newAllowed
            ? 'Clearing permission enabled by admin'
            : 'Clearing permission removed by admin';
      case 'earning_added':
        final amt = d['amount'] is num ? plusRupees((d['amount'] as num).toInt()) : '';
        final note = (d['note'] as String?) ?? '';
        final who = (d['earned_by_role'] as String?) ?? '';
        return [
          if (amt.isNotEmpty) amt,
          if (note.isNotEmpty) note else if (who.isNotEmpty) 'Earned by $who',
        ].join(' · ');
      case 'earning_edited':
        final changes = d['changes'];
        if (changes is Map<String, dynamic> && changes.isNotEmpty) {
          final parts = <String>[];
          changes.forEach((field, rawPair) {
            if (rawPair is Map<String, dynamic>) {
              final oldVal = rawPair['old'];
              final newVal = rawPair['new'];
              final oldFmt = field == 'amount' && oldVal is num
                  ? rupees(oldVal.toInt())
                  : '$oldVal';
              final newFmt = field == 'amount' && newVal is num
                  ? rupees(newVal.toInt())
                  : '$newVal';
              final label =
                  '${field[0].toUpperCase()}${field.substring(1).replaceAll('_', ' ')}';
              parts.add('$label changed from $oldFmt to $newFmt');
            }
          });
          if (parts.isNotEmpty) return parts.join(' · ');
        }
        return 'Earning updated';
      case 'earning_voided':
        final amt = d['amount'] is num ? rupees((d['amount'] as num).toInt()) : '';
        final reason = (d['reason'] as String?) ?? '';
        return [
          if (amt.isNotEmpty) amt,
          if (reason.isNotEmpty) 'Reason: $reason',
        ].join(' · ');
      default:
        final role = (d['role_label'] as String?) ?? '';
        return role.isNotEmpty ? 'Requested role: $role' : '';
    }
  }

  StatusChip _actionChip() {
    return switch (entry.action) {
      'expense_cleared_full' => const StatusChip(
          label: 'Cleared',
          backgroundColor: AppColors.chipClearedBg,
          foregroundColor: AppColors.chipClearedText,
        ),
      'expense_cleared_partial' => const StatusChip(
          label: 'Partly cleared',
          backgroundColor: AppColors.chipClearedBg,
          foregroundColor: AppColors.chipClearedText,
        ),
      'expense_uploaded' => const StatusChip(
          label: 'Uploaded',
          backgroundColor: AppColors.chipPartialBg,
          foregroundColor: AppColors.chipPartialText,
        ),
      'expense_edited' => StatusChip.edited(),
      'earning_added' => StatusChip.earningAdded(),
      'earning_edited' => StatusChip.earningEdited(),
      'earning_voided' => StatusChip.earningVoided(),
      _ => const StatusChip(
          label: 'Member',
          backgroundColor: AppColors.chipPendingBg,
          foregroundColor: AppColors.chipPendingText,
        ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final detail = _detailLine();

    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: isWide ? 20 : 16,
        vertical: 14,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: isWide ? 74 : 64,
            child: Text(
              formatTime(entry.createdAt),
              style: t.bodySmall,
            ),
          ),
          ActivityDot(action: entry.action),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ActivityInlineText(
                  entry: entry,
                  includeTrailingAmount: false,
                ),
                if (detail.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(detail, style: t.bodySmall),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          _actionChip(),
        ],
      ),
    );
  }
}

class _ActivitySkeleton extends StatelessWidget {
  const _ActivitySkeleton();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppConstants.cardRadius),
        border: Border.all(color: AppColors.border),
      ),
      child: const Column(
        children: [
          SkeletonBox(height: 36),
          SizedBox(height: 16),
          SkeletonBox(height: 36),
          SizedBox(height: 16),
          SkeletonBox(height: 36),
          SizedBox(height: 16),
          SkeletonBox(height: 36),
        ],
      ),
    );
  }
}
