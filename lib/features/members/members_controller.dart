import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/members_repository.dart';
import '../auth/auth_controller.dart';

final membersRepositoryProvider = Provider<MembersRepository>((ref) {
  return MembersRepository(ref.watch(apiClientProvider));
});

final membersOverviewProvider = FutureProvider<MembersOverview>((ref) async {
  final user = ref.watch(authProvider.select((s) => s.user));
  final isHead = user?.isFamilyHead ?? false;
  return ref
      .watch(membersRepositoryProvider)
      .fetchMembersOverview(isFamilyHead: isHead);
});
