import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_colors.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/motion.dart';
import '../../models/api_exception.dart';
import '../../models/family_member.dart';
import '../../widgets/skeleton_box.dart';
import '../../widgets/status_chip.dart';
import '../activity/activity_controller.dart';
import '../auth/auth_controller.dart';
import '../expenses/expenses_controller.dart';
import 'members_controller.dart';

class MembersScreen extends ConsumerStatefulWidget {
  const MembersScreen({super.key});

  @override
  ConsumerState<MembersScreen> createState() => _MembersScreenState();
}

class _MembersScreenState extends ConsumerState<MembersScreen> {
  final Set<int> _busyIds = {};

  @override
  void initState() {
    super.initState();
    final current = ref.read(membersOverviewProvider);
    if (current.hasValue || current.hasError) {
      Future.microtask(() {
        if (!mounted) return;
        ref.invalidate(membersOverviewProvider);
        ref.read(authProvider.notifier).syncUserSilently();
      });
    }
  }

  Future<void> _copyCode(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Family code copied to clipboard.')),
      );
    }
  }

  Future<void> _handleApprove(FamilyMember req) async {
    setState(() => _busyIds.add(req.id));
    try {
      await ref.read(membersRepositoryProvider).approveRequest(req.id);
      ref.invalidate(membersOverviewProvider);
      ref.invalidate(familyMembersFilterProvider);
      ref.invalidate(activityProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${req.name} approved.')),
        );
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } finally {
      if (mounted) setState(() => _busyIds.remove(req.id));
    }
  }

  Future<void> _handleReject(FamilyMember req) async {
    setState(() => _busyIds.add(req.id));
    try {
      await ref.read(membersRepositoryProvider).rejectRequest(req.id);
      ref.invalidate(membersOverviewProvider);
      ref.invalidate(activityProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${req.name} request rejected.')),
        );
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } finally {
      if (mounted) setState(() => _busyIds.remove(req.id));
    }
  }

  Future<void> _handleRemove(FamilyMember member) async {
    final confirmed = await AppTransitions.showAppDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remove ${member.name}?'),
        content: Text(
          '${member.name} (${member.roleLabel}) will lose access to this family ledger immediately.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _busyIds.add(member.id));
    try {
      await ref.read(membersRepositoryProvider).removeMember(member.id);
      ref.invalidate(membersOverviewProvider);
      ref.invalidate(familyMembersFilterProvider);
      ref.invalidate(activityProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${member.name} removed.')),
        );
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } finally {
      if (mounted) setState(() => _busyIds.remove(member.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final overviewAsync = ref.watch(membersOverviewProvider);
    final currentUser = ref.watch(authProvider).user;
    final isHead = currentUser?.isFamilyHead ?? false;
    final t = Theme.of(context).textTheme;

    return RefreshIndicator(
      onRefresh: () => ref.refresh(membersOverviewProvider.future),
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
            child: overviewAsync.when(
              skipLoadingOnRefresh: true,
              skipLoadingOnReload: true,
              loading: () => _MembersSkeleton(isWide: isWide),
              error: (err, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Members', style: t.headlineSmall),
                  const SizedBox(height: 16),
                  StateFeedbackCard(
                    icon: Icons.cloud_off_outlined,
                    title: 'Could not load members',
                    message: err.toString(),
                    actionLabel: 'Retry',
                    isError: true,
                    onAction: () => ref.invalidate(membersOverviewProvider),
                  ),
                ],
              ),
              data: (overview) {
                final memberCount = overview.members.length;
                final pendingCount = overview.joinRequests.length;
                final subtitle = isHead
                    ? '$memberCount ${memberCount == 1 ? 'member' : 'members'} · $pendingCount waiting for approval'
                    : '$memberCount ${memberCount == 1 ? 'member' : 'members'}';

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header + Family Code card (Family Head only)
                    Wrap(
                      spacing: 16,
                      runSpacing: 16,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Members', style: t.headlineSmall),
                            const SizedBox(height: 4),
                            Text(subtitle, style: t.bodySmall),
                          ],
                        ),
                        if (isHead && overview.family.code != null)
                          _FamilyCodeCard(
                            code: overview.family.code!,
                            onCopy: () => _copyCode(overview.family.code!),
                          ),
                      ],
                    ),
                    const SizedBox(height: 24),

                    // Join requests card (Family Head only)
                    if (isHead && overview.joinRequests.isNotEmpty) ...[
                      _JoinRequestsCard(
                        requests: overview.joinRequests,
                        busyIds: _busyIds,
                        isWide: isWide,
                        onApprove: _handleApprove,
                        onReject: _handleReject,
                      ),
                      const SizedBox(height: 28),
                    ],

                    Text('Family members', style: t.titleLarge),
                    const SizedBox(height: 12),

                    if (overview.members.isEmpty)
                      const StateFeedbackCard(
                        icon: Icons.group_outlined,
                        title: 'No members yet',
                        message: 'Approved family members will appear here.',
                      )
                    else if (isWide)
                      _MembersTable(
                        members: overview.members,
                        currentUserId: currentUser?.id,
                        isHead: isHead,
                        busyIds: _busyIds,
                        onRemove: _handleRemove,
                      )
                    else
                      _MembersCardList(
                        members: overview.members,
                        currentUserId: currentUser?.id,
                        isHead: isHead,
                        busyIds: _busyIds,
                        onRemove: _handleRemove,
                      ),

                    const SizedBox(height: 14),
                    Text(
                      'Clearing permission is set by the system admin. Approvals, removals and joins are recorded in Activity.',
                      style: t.bodySmall,
                    ),
                  ],
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _FamilyCodeCard extends StatelessWidget {
  final String code;
  final VoidCallback onCopy;

  const _FamilyCodeCard({required this.code, required this.onCopy});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppConstants.cardRadius),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Family code', style: t.labelSmall),
              const SizedBox(height: 2),
              Text(
                code,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                  letterSpacing: 0.4,
                ),
              ),
            ],
          ),
          const SizedBox(width: 16),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(64, AppConstants.minTapTarget),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              side: const BorderSide(color: AppColors.border),
              foregroundColor: AppColors.ink,
            ),
            onPressed: onCopy,
            child: const Text('Copy'),
          ),
        ],
      ),
    );
  }
}

class _JoinRequestsCard extends StatelessWidget {
  final List<FamilyMember> requests;
  final Set<int> busyIds;
  final bool isWide;
  final ValueChanged<FamilyMember> onApprove;
  final ValueChanged<FamilyMember> onReject;

  const _JoinRequestsCard({
    required this.requests,
    required this.busyIds,
    required this.isWide,
    required this.onApprove,
    required this.onReject,
  });

  String _relativeWhen(DateTime dt) {
    final diff = DateTime.now().difference(dt.toLocal());
    if (diff.inMinutes < 60) {
      final m = diff.inMinutes.clamp(1, 59);
      return '$m ${m == 1 ? 'minute' : 'minutes'} ago';
    }
    if (diff.inHours < 24) {
      final h = diff.inHours;
      return '$h ${h == 1 ? 'hour' : 'hours'} ago';
    }
    if (diff.inDays == 1) return 'Yesterday';
    return formatShortDate(dt);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppConstants.cardRadius),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
            child: Row(
              children: [
                Text('Join requests', style: t.titleLarge),
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.green,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${requests.length} new',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
          for (var i = 0; i < requests.length; i++) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              child: isWide
                  ? Row(
                      children: [
                        _MemberAvatar(
                          name: requests[i].name,
                          index: i,
                          isPending: true,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(requests[i].name, style: t.titleMedium),
                              const SizedBox(height: 2),
                              Text(
                                'Wants to join as ${requests[i].roleLabel} · ${_relativeWhen(requests[i].createdAt)}',
                                style: t.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        FilledButton(
                          onPressed: busyIds.contains(requests[i].id)
                              ? null
                              : () => onApprove(requests[i]),
                          child: const Text('Approve'),
                        ),
                        const SizedBox(width: 10),
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: AppColors.border),
                            foregroundColor: AppColors.ink,
                          ),
                          onPressed: busyIds.contains(requests[i].id)
                              ? null
                              : () => onReject(requests[i]),
                          child: const Text('Reject'),
                        ),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            _MemberAvatar(
                              name: requests[i].name,
                              index: i,
                              isPending: true,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(requests[i].name, style: t.titleMedium),
                                  Text(
                                    'Wants to join as ${requests[i].roleLabel} · ${_relativeWhen(requests[i].createdAt)}',
                                    style: t.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: FilledButton(
                                onPressed: busyIds.contains(requests[i].id)
                                    ? null
                                    : () => onApprove(requests[i]),
                                child: const Text('Approve'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  side:
                                      const BorderSide(color: AppColors.border),
                                  foregroundColor: AppColors.ink,
                                ),
                                onPressed: busyIds.contains(requests[i].id)
                                    ? null
                                    : () => onReject(requests[i]),
                                child: const Text('Reject'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MembersTable extends StatelessWidget {
  final List<FamilyMember> members;
  final int? currentUserId;
  final bool isHead;
  final Set<int> busyIds;
  final ValueChanged<FamilyMember> onRemove;

  const _MembersTable({
    required this.members,
    required this.currentUserId,
    required this.isHead,
    required this.busyIds,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppConstants.cardRadius),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Container(
            color: AppColors.tableHeader,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            child: Row(
              children: [
                Expanded(flex: 28, child: Text('MEMBER', style: t.labelMedium)),
                Expanded(flex: 16, child: Text('ROLE', style: t.labelMedium)),
                Expanded(flex: 18, child: Text('ACCESS', style: t.labelMedium)),
                Expanded(
                    flex: 18, child: Text('CAN CLEAR', style: t.labelMedium)),
                Expanded(flex: 16, child: Text('JOINED', style: t.labelMedium)),
                if (isHead) const SizedBox(width: 96),
              ],
            ),
          ),
          const Divider(height: 1),
          for (var i = 0; i < members.length; i++) ...[
            if (i > 0) const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              child: Row(
                children: [
                  Expanded(
                    flex: 28,
                    child: Row(
                      children: [
                        _MemberAvatar(name: members[i].name, index: i),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(members[i].name, style: t.titleMedium),
                              Text(
                                members[i].id == currentUserId
                                    ? 'You'
                                    : 'Active',
                                style: t.labelSmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    flex: 16,
                    child: Text(members[i].roleLabel, style: t.bodyMedium),
                  ),
                  Expanded(
                    flex: 18,
                    child: Text(
                      members[i].displayAccessLevel,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: members[i].isFamilyHead
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 18,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: members[i].canClear
                          ? StatusChip.allowed()
                          : StatusChip.notAllowed(),
                    ),
                  ),
                  Expanded(
                    flex: 16,
                    child: Text(
                      members[i].joinedAt != null
                          ? formatFullDate(members[i].joinedAt!)
                          : '—',
                      style: t.bodySmall,
                    ),
                  ),
                  if (isHead)
                    SizedBox(
                      width: 96,
                      child: members[i].id != currentUserId
                          ? Align(
                              alignment: Alignment.centerRight,
                              child: OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(
                                      80, AppConstants.minTapTarget),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                  ),
                                  side:
                                      const BorderSide(color: AppColors.border),
                                  foregroundColor: AppColors.danger,
                                ),
                                onPressed: busyIds.contains(members[i].id)
                                    ? null
                                    : () => onRemove(members[i]),
                                child: const Text('Remove'),
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MembersCardList extends StatelessWidget {
  final List<FamilyMember> members;
  final int? currentUserId;
  final bool isHead;
  final Set<int> busyIds;
  final ValueChanged<FamilyMember> onRemove;

  const _MembersCardList({
    required this.members,
    required this.currentUserId,
    required this.isHead,
    required this.busyIds,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      children: [
        for (var i = 0; i < members.length; i++) ...[
          if (i > 0) const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppConstants.cardRadius),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _MemberAvatar(name: members[i].name, index: i),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${members[i].name}${members[i].id == currentUserId ? ' (You)' : ''}',
                            style: t.titleMedium,
                          ),
                          Text(
                            '${members[i].roleLabel} · ${members[i].displayAccessLevel}',
                            style: t.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    members[i].canClear
                        ? StatusChip.allowed()
                        : StatusChip.notAllowed(),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Text(
                      members[i].joinedAt != null
                          ? 'Joined ${formatFullDate(members[i].joinedAt!)}'
                          : 'Active',
                      style: t.labelSmall,
                    ),
                    const Spacer(),
                    if (isHead && members[i].id != currentUserId)
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          minimumSize:
                              const Size(80, AppConstants.minTapTarget),
                          side: const BorderSide(color: AppColors.border),
                          foregroundColor: AppColors.danger,
                        ),
                        onPressed: busyIds.contains(members[i].id)
                            ? null
                            : () => onRemove(members[i]),
                        child: const Text('Remove'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _MemberAvatar extends StatelessWidget {
  final String name;
  final int index;
  final bool isPending;

  const _MemberAvatar({
    required this.name,
    required this.index,
    this.isPending = false,
  });

  @override
  Widget build(BuildContext context) {
    final initial = name.trim().isNotEmpty ? name.trim()[0].toUpperCase() : '?';
    final (bg, fg) = isPending
        ? (AppColors.chipPendingBg, AppColors.chipPendingText)
        : switch (index % 3) {
            0 => (AppColors.chipClearedBg, AppColors.chipClearedText),
            1 => (AppColors.chipPartialBg, AppColors.chipPartialText),
            _ => (AppColors.chipEditedBg, AppColors.chipEditedText),
          };
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: Text(
        initial,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }
}

class _MembersSkeleton extends StatelessWidget {
  final bool isWide;
  const _MembersSkeleton({required this.isWide});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SkeletonBox(width: 140, height: 28),
        const SizedBox(height: 8),
        const SkeletonBox(width: 220, height: 14),
        const SizedBox(height: 24),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppConstants.cardRadius),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            children: [
              for (var i = 0; i < (isWide ? 4 : 3); i++) ...[
                if (i > 0) const SizedBox(height: 16),
                const SkeletonBox(height: 32),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
