import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_colors.dart';
import '../../core/constants.dart';
import '../../core/format.dart';
import '../../core/motion.dart';
import '../../core/router.dart';
import '../../models/admin_family.dart';
import '../../models/api_exception.dart';
import '../../models/app_user.dart';
import '../../widgets/brand_logo.dart';
import '../../widgets/skeleton_box.dart';
import '../../widgets/status_chip.dart';
import '../auth/auth_controller.dart';
import 'admin_controller.dart';

class AdminShellScreen extends ConsumerStatefulWidget {
  const AdminShellScreen({super.key});

  @override
  ConsumerState<AdminShellScreen> createState() => _AdminShellScreenState();
}

class _AdminShellScreenState extends ConsumerState<AdminShellScreen> {
  int _tabIndex = 0;
  late final TextEditingController _familySearchController;
  late final TextEditingController _userSearchController;
  final Set<int> _busyIds = {};

  @override
  void initState() {
    super.initState();
    final families = ref.read(adminFamiliesProvider);
    final users = ref.read(adminUsersProvider);
    _familySearchController = TextEditingController(text: families.search);
    _userSearchController = TextEditingController(text: users.search);
    if ((_tabIndex == 0 && families.hasFetchedOnce) ||
        (_tabIndex == 1 && users.hasFetchedOnce)) {
      Future.microtask(() {
        if (!mounted) return;
        if (_tabIndex == 0) {
          ref.read(adminFamiliesProvider.notifier).refresh();
        } else {
          ref.read(adminUsersProvider.notifier).refresh();
        }
      });
    }
  }

  @override
  void dispose() {
    _familySearchController.dispose();
    _userSearchController.dispose();
    super.dispose();
  }

  Future<void> _copyCode(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Copied code $code')),
      );
    }
  }

  Future<void> _showCreateFamilyDialog() async {
    final controller = TextEditingController();
    final formKey = GlobalKey<FormState>();
    String? error;
    var saving = false;

    final created = await AppTransitions.showAppDialog<AdminFamily>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('Create family code'),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'A unique XXXX-XXXX-XXXX code will be generated. The first person to sign up with it becomes Family Head.',
                  style: TextStyle(fontSize: 13, color: AppColors.muted),
                ),
                const SizedBox(height: 16),
                if (error != null) ...[
                  Text(
                    error!,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.danger,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                TextFormField(
                  controller: controller,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Family name',
                    hintText: 'e.g. Sharma Family',
                  ),
                  validator: (v) => (v ?? '').trim().isEmpty
                      ? 'Enter a family name.'
                      : null,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (!formKey.currentState!.validate()) return;
                      setModalState(() {
                        saving = true;
                        error = null;
                      });
                      try {
                        final fam = await ref
                            .read(adminFamiliesProvider.notifier)
                            .createFamily(controller.text);
                        if (ctx.mounted) Navigator.of(ctx).pop(fam);
                      } on ApiException catch (e) {
                        setModalState(() {
                          saving = false;
                          error = e.message;
                        });
                      }
                    },
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();

    if (created != null && mounted) {
      await AppTransitions.showAppDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('${created.name} created'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Share this family code with the Family Head:',
                style: TextStyle(fontSize: 13, color: AppColors.muted),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius:
                      BorderRadius.circular(AppConstants.controlRadius),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: SelectableText(
                        created.code,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                    ),
                    OutlinedButton(
                      onPressed: () => _copyCode(created.code),
                      child: const Text('Copy'),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Done'),
            ),
          ],
        ),
      );
    }
  }

  Future<void> _deactivateFamily(AdminFamily fam) async {
    final confirmed = await AppTransitions.showAppDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Deactivate ${fam.name}?'),
        content: Text(
          'Code ${fam.code} will stop accepting new sign-ups. Existing family members and data are kept.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Deactivate'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _busyIds.add(fam.id));
    try {
      await ref.read(adminFamiliesProvider.notifier).deactivateFamily(fam.id);
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _busyIds.remove(fam.id));
    }
  }

  Future<void> _toggleCanClear(AppUser target, bool nextVal) async {
    setState(() => _busyIds.add(target.id));
    try {
      await ref
          .read(adminUsersProvider.notifier)
          .toggleCanClear(target.id, nextVal);
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _busyIds.remove(target.id));
    }
  }

  Future<void> _toggleSuspend(AppUser target) async {
    final willSuspend = target.status != 'suspended';
    final confirmed = await AppTransitions.showAppDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          willSuspend ? 'Suspend ${target.name}?' : 'Reactivate ${target.name}?',
        ),
        content: Text(
          willSuspend
              ? 'This user will immediately lose access to their account.'
              : 'This user will regain access with their previous status.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: willSuspend
                ? FilledButton.styleFrom(backgroundColor: AppColors.danger)
                : null,
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(willSuspend ? 'Suspend' : 'Reactivate'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _busyIds.add(target.id));
    try {
      await ref
          .read(adminUsersProvider.notifier)
          .setSuspended(target.id, willSuspend);
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _busyIds.remove(target.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final currentUser = ref.watch(authProvider).user;

    return Scaffold(
      body: Column(
        children: [
          Container(
            height: 64,
            decoration: const BoxDecoration(
              color: AppColors.surface,
              border: Border(bottom: BorderSide(color: AppColors.divider)),
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: AppConstants.maxContentWidth,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(
                    children: [
                      BrandLogo(
                        height: 30,
                        iconOnly: MediaQuery.sizeOf(context).width <
                            AppConstants.wideBreakpoint,
                      ),
                      const SizedBox(width: 10),
                      StatusChip.edited(label: 'Super Admin'),
                      const Spacer(),
                      if (currentUser != null &&
                          MediaQuery.of(context).size.width >= 700)
                        Padding(
                          padding: const EdgeInsets.only(right: 12),
                          child: Text(currentUser.email, style: t.bodySmall),
                        ),
                      TextButton(
                        onPressed: () => context.go(AppRoutes.adminSettings),
                        child: const Text('Settings'),
                      ),
                      const SizedBox(width: 6),
                      OutlinedButton(
                        onPressed: () =>
                            ref.read(authProvider.notifier).signOut(),
                        child: const Text('Sign out'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: AppConstants.maxContentWidth,
                ),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final isWide =
                        constraints.maxWidth >= AppConstants.wideBreakpoint;
                    return RefreshIndicator(
                      onRefresh: () async {
                        if (_tabIndex == 0) {
                          await ref
                              .read(adminFamiliesProvider.notifier)
                              .refresh();
                        } else {
                          await ref
                              .read(adminUsersProvider.notifier)
                              .refresh();
                        }
                      },
                      child: SingleChildScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: EdgeInsets.all(isWide ? 24 : 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 16,
                              runSpacing: 12,
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Super Admin Console',
                                        style: t.headlineSmall),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Manage family codes, user accounts, and clearing permissions. Family expenses and activity are never accessible here.',
                                      style: t.bodySmall,
                                    ),
                                  ],
                                ),
                                if (_tabIndex == 0)
                                  FilledButton.icon(
                                    onPressed: _showCreateFamilyDialog,
                                    icon: const Icon(Icons.add, size: 18),
                                    label: const Text('Create family code'),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 20),

                            // Tab switcher
                            Row(
                              children: [
                                _TabPill(
                                  label: 'Families & Codes',
                                  selected: _tabIndex == 0,
                                  onTap: () {
                                    setState(() => _tabIndex = 0);
                                    if (ref
                                        .read(adminFamiliesProvider)
                                        .hasFetchedOnce) {
                                      ref
                                          .read(adminFamiliesProvider.notifier)
                                          .refresh();
                                    }
                                  },
                                ),
                                const SizedBox(width: 8),
                                _TabPill(
                                  label: 'Users',
                                  selected: _tabIndex == 1,
                                  onTap: () {
                                    setState(() => _tabIndex = 1);
                                    if (ref
                                        .read(adminUsersProvider)
                                        .hasFetchedOnce) {
                                      ref
                                          .read(adminUsersProvider.notifier)
                                          .refresh();
                                    }
                                  },
                                ),
                              ],
                            ),
                            const SizedBox(height: 20),

                            if (_tabIndex == 0)
                              _FamiliesTab(
                                isWide: isWide,
                                searchController: _familySearchController,
                                busyIds: _busyIds,
                                onCopyCode: _copyCode,
                                onDeactivate: _deactivateFamily,
                              )
                            else
                              _UsersTab(
                                isWide: isWide,
                                searchController: _userSearchController,
                                busyIds: _busyIds,
                                onToggleCanClear: _toggleCanClear,
                                onToggleSuspend: _toggleSuspend,
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TabPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _TabPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(AppConstants.controlRadius),
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AppColors.greenDark : AppColors.surface,
          borderRadius: BorderRadius.circular(AppConstants.controlRadius),
          border: Border.all(
            color: selected ? AppColors.greenDark : AppColors.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: selected ? Colors.white : AppColors.ink,
          ),
        ),
      ),
    );
  }
}

class _FamiliesTab extends ConsumerWidget {
  final bool isWide;
  final TextEditingController searchController;
  final Set<int> busyIds;
  final ValueChanged<String> onCopyCode;
  final ValueChanged<AdminFamily> onDeactivate;

  const _FamiliesTab({
    required this.isWide,
    required this.searchController,
    required this.busyIds,
    required this.onCopyCode,
    required this.onDeactivate,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(adminFamiliesProvider);
    final t = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        isWide
            ? Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: searchController,
                      onChanged: (v) =>
                          ref.read(adminFamiliesProvider.notifier).setSearch(v),
                      decoration: const InputDecoration(
                        hintText: 'Search family name or code',
                        prefixIcon:
                            Icon(Icons.search, size: 18, color: AppColors.muted),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 180,
                    child: DropdownButtonFormField<bool?>(
                      initialValue: state.isActiveFilter,
                      isExpanded: true,
                      items: const [
                        DropdownMenuItem(
                            value: null,
                            child: Text('All codes',
                                overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(
                            value: true,
                            child: Text('Active',
                                overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(
                            value: false,
                            child: Text('Deactivated',
                                overflow: TextOverflow.ellipsis)),
                      ],
                      onChanged: (v) => ref
                          .read(adminFamiliesProvider.notifier)
                          .setActiveFilter(v),
                    ),
                  ),
                ],
              )
            : Column(
                children: [
                  TextField(
                    controller: searchController,
                    onChanged: (v) =>
                        ref.read(adminFamiliesProvider.notifier).setSearch(v),
                    decoration: const InputDecoration(
                      hintText: 'Search family name or code',
                      prefixIcon:
                          Icon(Icons.search, size: 18, color: AppColors.muted),
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<bool?>(
                    initialValue: state.isActiveFilter,
                    isExpanded: true,
                    items: const [
                      DropdownMenuItem(
                          value: null,
                          child: Text('All codes',
                              overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(
                          value: true,
                          child:
                              Text('Active', overflow: TextOverflow.ellipsis)),
                      DropdownMenuItem(
                          value: false,
                          child: Text('Deactivated',
                              overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: (v) => ref
                        .read(adminFamiliesProvider.notifier)
                        .setActiveFilter(v),
                  ),
                ],
              ),
        const SizedBox(height: 16),
        if (state.isLoading && state.items.isEmpty)
          const _AdminSkeleton()
        else if (state.error != null && state.items.isEmpty)
          StateFeedbackCard(
            icon: Icons.cloud_off_outlined,
            title: 'Could not load families',
            message: state.error!,
            actionLabel: 'Retry',
            isError: true,
            onAction: () => ref.read(adminFamiliesProvider.notifier).refresh(),
          )
        else if (state.items.isEmpty)
          const StateFeedbackCard(
            icon: Icons.key_outlined,
            title: 'No family codes yet',
            message: 'Create a family code to let a family get started.',
          )
        else
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppConstants.cardRadius),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              children: [
                if (isWide)
                  Container(
                    color: AppColors.tableHeader,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 14),
                    child: Row(
                      children: [
                        Expanded(
                            flex: 22,
                            child: Text('FAMILY', style: t.labelMedium)),
                        Expanded(
                            flex: 26, child: Text('CODE', style: t.labelMedium)),
                        Expanded(
                            flex: 18,
                            child: Text('MEMBERS', style: t.labelMedium)),
                        Expanded(
                            flex: 14, child: Text('STATUS', style: t.labelMedium)),
                        Expanded(
                            flex: 14,
                            child: Text('CREATED', style: t.labelMedium)),
                        const SizedBox(width: 110),
                      ],
                    ),
                  ),
                for (var i = 0; i < state.items.length; i++) ...[
                  if (i > 0 || isWide) const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 14),
                    child: isWide
                        ? Row(
                            children: [
                              Expanded(
                                flex: 22,
                                child: Text(state.items[i].name,
                                    style: t.titleMedium),
                              ),
                              Expanded(
                                flex: 26,
                                child: Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        state.items[i].code,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.ink,
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Copy family code',
                                      onPressed: () =>
                                          onCopyCode(state.items[i].code),
                                      icon: const Icon(Icons.copy, size: 16),
                                    ),
                                  ],
                                ),
                              ),
                              Expanded(
                                flex: 18,
                                child: Text(
                                  '${state.items[i].activeMemberCount} active · ${state.items[i].pendingRequestCount} pending',
                                  style: t.bodySmall,
                                ),
                              ),
                              Expanded(
                                flex: 14,
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: state.items[i].isActive
                                      ? StatusChip.allowed(label: 'Active')
                                      : StatusChip.notAllowed(
                                          label: 'Deactivated'),
                                ),
                              ),
                              Expanded(
                                flex: 14,
                                child: Text(
                                  formatFullDate(state.items[i].createdAt),
                                  style: t.bodySmall,
                                ),
                              ),
                              SizedBox(
                                width: 110,
                                child: state.items[i].isActive
                                    ? Align(
                                        alignment: Alignment.centerRight,
                                        child: OutlinedButton(
                                          style: OutlinedButton.styleFrom(
                                            minimumSize: const Size(
                                                0, AppConstants.minTapTarget),
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 12),
                                            side: const BorderSide(
                                                color: AppColors.border),
                                            foregroundColor: AppColors.danger,
                                          ),
                                          onPressed: busyIds
                                                  .contains(state.items[i].id)
                                              ? null
                                              : () =>
                                                  onDeactivate(state.items[i]),
                                          child: const Text('Deactivate'),
                                        ),
                                      )
                                    : const SizedBox.shrink(),
                              ),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(state.items[i].name,
                                        style: t.titleMedium),
                                  ),
                                  state.items[i].isActive
                                      ? StatusChip.allowed(label: 'Active')
                                      : StatusChip.notAllowed(
                                          label: 'Deactivated'),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  Text(
                                    state.items[i].code,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Copy family code',
                                    onPressed: () =>
                                        onCopyCode(state.items[i].code),
                                    icon: const Icon(Icons.copy, size: 16),
                                  ),
                                ],
                              ),
                              Text(
                                '${state.items[i].activeMemberCount} active · ${state.items[i].pendingRequestCount} pending',
                                style: t.bodySmall,
                              ),
                              if (state.items[i].isActive) ...[
                                const SizedBox(height: 10),
                                OutlinedButton(
                                  style: OutlinedButton.styleFrom(
                                    side: const BorderSide(
                                        color: AppColors.border),
                                    foregroundColor: AppColors.danger,
                                  ),
                                  onPressed:
                                      busyIds.contains(state.items[i].id)
                                          ? null
                                          : () => onDeactivate(state.items[i]),
                                  child: const Text('Deactivate code'),
                                ),
                              ],
                            ],
                          ),
                  ),
                ],
                if (state.hasMore) ...[
                  const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: OutlinedButton(
                      onPressed: state.isLoadingMore
                          ? null
                          : () => ref
                              .read(adminFamiliesProvider.notifier)
                              .loadMore(),
                      child: const Text('Load more'),
                    ),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _UsersTab extends ConsumerWidget {
  final bool isWide;
  final TextEditingController searchController;
  final Set<int> busyIds;
  final Future<void> Function(AppUser user, bool nextVal) onToggleCanClear;
  final Future<void> Function(AppUser user) onToggleSuspend;

  const _UsersTab({
    required this.isWide,
    required this.searchController,
    required this.busyIds,
    required this.onToggleCanClear,
    required this.onToggleSuspend,
  });

  StatusChip _statusChip(String status) {
    return switch (status) {
      'active' => StatusChip.allowed(label: 'Active'),
      'pending' => const StatusChip(
          label: 'Pending',
          backgroundColor: AppColors.chipPendingBg,
          foregroundColor: AppColors.chipPendingText,
        ),
      'suspended' => const StatusChip(
          label: 'Suspended',
          backgroundColor: AppColors.chipPartialBg,
          foregroundColor: AppColors.chipPartialText,
        ),
      'rejected' => StatusChip.notAllowed(label: 'Rejected'),
      _ => StatusChip.notAllowed(label: 'Removed'),
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(adminUsersProvider);
    final t = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        isWide
            ? Row(
                children: [
                  Expanded(
                    flex: 5,
                    child: TextField(
                      controller: searchController,
                      onChanged: (v) =>
                          ref.read(adminUsersProvider.notifier).setSearch(v),
                      decoration: const InputDecoration(
                        hintText: 'Search name, email, or role',
                        prefixIcon:
                            Icon(Icons.search, size: 18, color: AppColors.muted),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 160,
                    child: DropdownButtonFormField<String?>(
                      initialValue: state.statusFilter,
                      isExpanded: true,
                      items: const [
                        DropdownMenuItem(
                            value: null,
                            child: Text('All statuses',
                                overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(
                            value: 'active',
                            child:
                                Text('Active', overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(
                            value: 'pending',
                            child: Text('Pending',
                                overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(
                            value: 'suspended',
                            child: Text('Suspended',
                                overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(
                            value: 'rejected',
                            child: Text('Rejected',
                                overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(
                            value: 'removed',
                            child: Text('Removed',
                                overflow: TextOverflow.ellipsis)),
                      ],
                      onChanged: (v) => ref
                          .read(adminUsersProvider.notifier)
                          .setStatusFilter(v),
                    ),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 170,
                    child: DropdownButtonFormField<bool?>(
                      initialValue: state.canClearFilter,
                      isExpanded: true,
                      items: const [
                        DropdownMenuItem(
                            value: null,
                            child: Text('All permissions',
                                overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(
                            value: true,
                            child: Text('Can clear',
                                overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(
                            value: false,
                            child: Text('Not allowed',
                                overflow: TextOverflow.ellipsis)),
                      ],
                      onChanged: (v) => ref
                          .read(adminUsersProvider.notifier)
                          .setCanClearFilter(v),
                    ),
                  ),
                ],
              )
            : Column(
                children: [
                  TextField(
                    controller: searchController,
                    onChanged: (v) =>
                        ref.read(adminUsersProvider.notifier).setSearch(v),
                    decoration: const InputDecoration(
                      hintText: 'Search name, email, or role',
                      prefixIcon:
                          Icon(Icons.search, size: 18, color: AppColors.muted),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String?>(
                          initialValue: state.statusFilter,
                          items: const [
                            DropdownMenuItem(
                                value: null, child: Text('All statuses')),
                            DropdownMenuItem(
                                value: 'active', child: Text('Active')),
                            DropdownMenuItem(
                                value: 'pending', child: Text('Pending')),
                            DropdownMenuItem(
                                value: 'suspended', child: Text('Suspended')),
                          ],
                          onChanged: (v) => ref
                              .read(adminUsersProvider.notifier)
                              .setStatusFilter(v),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<bool?>(
                          initialValue: state.canClearFilter,
                          items: const [
                            DropdownMenuItem(value: null, child: Text('All')),
                            DropdownMenuItem(
                                value: true, child: Text('Can clear')),
                            DropdownMenuItem(
                                value: false, child: Text('Not allowed')),
                          ],
                          onChanged: (v) => ref
                              .read(adminUsersProvider.notifier)
                              .setCanClearFilter(v),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
        const SizedBox(height: 16),
        if (state.isLoading && state.items.isEmpty)
          const _AdminSkeleton()
        else if (state.error != null && state.items.isEmpty)
          StateFeedbackCard(
            icon: Icons.cloud_off_outlined,
            title: 'Could not load users',
            message: state.error!,
            actionLabel: 'Retry',
            isError: true,
            onAction: () => ref.read(adminUsersProvider.notifier).refresh(),
          )
        else if (state.items.isEmpty)
          const StateFeedbackCard(
            icon: Icons.person_outline,
            title: 'No matching users',
            message: 'Adjust your search or filters to see user accounts.',
          )
        else
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppConstants.cardRadius),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              children: [
                if (isWide)
                  Container(
                    color: AppColors.tableHeader,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 14),
                    child: Row(
                      children: [
                        Expanded(
                            flex: 26, child: Text('USER', style: t.labelMedium)),
                        Expanded(
                            flex: 18,
                            child: Text('FAMILY', style: t.labelMedium)),
                        Expanded(
                            flex: 18,
                            child: Text('ROLE / ACCESS', style: t.labelMedium)),
                        Expanded(
                            flex: 14, child: Text('STATUS', style: t.labelMedium)),
                        Expanded(
                            flex: 14,
                            child: Text('CAN CLEAR', style: t.labelMedium)),
                        const SizedBox(width: 110),
                      ],
                    ),
                  ),
                for (var i = 0; i < state.items.length; i++) ...[
                  if (i > 0 || isWide) const Divider(height: 1),
                  _AdminUserRow(
                    user: state.items[i],
                    isWide: isWide,
                    isBusy: busyIds.contains(state.items[i].id),
                    statusChip: _statusChip(state.items[i].status),
                    onToggleCanClear: (val) =>
                        onToggleCanClear(state.items[i], val),
                    onToggleSuspend: () => onToggleSuspend(state.items[i]),
                  ),
                ],
                if (state.hasMore) ...[
                  const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: OutlinedButton(
                      onPressed: state.isLoadingMore
                          ? null
                          : () =>
                              ref.read(adminUsersProvider.notifier).loadMore(),
                      child: const Text('Load more'),
                    ),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _AdminUserRow extends StatelessWidget {
  final AppUser user;
  final bool isWide;
  final bool isBusy;
  final StatusChip statusChip;
  final ValueChanged<bool> onToggleCanClear;
  final VoidCallback onToggleSuspend;

  const _AdminUserRow({
    required this.user,
    required this.isWide,
    required this.isBusy,
    required this.statusChip,
    required this.onToggleCanClear,
    required this.onToggleSuspend,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final canEditClear = user.status == 'active';
    final canSuspend = user.status == 'active' ||
        user.status == 'pending' ||
        user.status == 'suspended';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      child: isWide
          ? Row(
              children: [
                Expanded(
                  flex: 26,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(user.name, style: t.titleMedium),
                      Text(user.email, style: t.labelSmall),
                    ],
                  ),
                ),
                Expanded(
                  flex: 18,
                  child: Text(user.familyName ?? '—', style: t.bodyMedium),
                ),
                Expanded(
                  flex: 18,
                  child: Text(
                    '${user.roleLabel} · ${user.displayAccessLevel}',
                    style: t.bodySmall,
                  ),
                ),
                Expanded(
                  flex: 14,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: statusChip,
                  ),
                ),
                Expanded(
                  flex: 14,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Semantics(
                      label: 'Can clear permission for ${user.name}',
                      child: Switch(
                        value: user.canClear,
                        activeThumbColor: AppColors.greenDark,
                        onChanged:
                            (!canEditClear || isBusy) ? null : onToggleCanClear,
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  width: 110,
                  child: canSuspend
                      ? Align(
                          alignment: Alignment.centerRight,
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              minimumSize:
                                  const Size(0, AppConstants.minTapTarget),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                              side: const BorderSide(color: AppColors.border),
                              foregroundColor: user.status == 'suspended'
                                  ? AppColors.greenDark
                                  : AppColors.danger,
                            ),
                            onPressed: isBusy ? null : onToggleSuspend,
                            child: Text(
                              user.status == 'suspended'
                                  ? 'Reactivate'
                                  : 'Suspend',
                            ),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(user.name, style: t.titleMedium),
                          Text(user.email, style: t.labelSmall),
                        ],
                      ),
                    ),
                    statusChip,
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '${user.familyName ?? '—'} · ${user.roleLabel} (${user.displayAccessLevel})',
                  style: t.bodySmall,
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Text('Can clear', style: TextStyle(fontSize: 13)),
                    const SizedBox(width: 8),
                    Switch(
                      value: user.canClear,
                      activeThumbColor: AppColors.greenDark,
                      onChanged:
                          (!canEditClear || isBusy) ? null : onToggleCanClear,
                    ),
                    const Spacer(),
                    if (canSuspend)
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: AppColors.border),
                          foregroundColor: user.status == 'suspended'
                              ? AppColors.greenDark
                              : AppColors.danger,
                        ),
                        onPressed: isBusy ? null : onToggleSuspend,
                        child: Text(
                          user.status == 'suspended'
                              ? 'Reactivate'
                              : 'Suspend',
                        ),
                      ),
                  ],
                ),
              ],
            ),
    );
  }
}

class _AdminSkeleton extends StatelessWidget {
  const _AdminSkeleton();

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
          SkeletonBox(height: 28),
          SizedBox(height: 16),
          SkeletonBox(height: 28),
          SizedBox(height: 16),
          SkeletonBox(height: 28),
        ],
      ),
    );
  }
}
