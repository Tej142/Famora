import 'package:material_ui/material_ui.dart';

import '../core/app_colors.dart';
import '../core/format.dart';
import '../models/activity_entry.dart';

/// Returns the semantic dot color for a given activity action.
Color activityDotColor(String action) {
  return switch (action) {
    'expense_cleared_full' ||
    'expense_cleared_partial' ||
    'earning_added' =>
      AppColors.green,
    'expense_uploaded' => AppColors.donutRemaining,
    'expense_edited' || 'earning_edited' => AppColors.chipEditedText,
    'earning_voided' => AppColors.danger,
    _ => AppColors.donutPending,
  };
}

class ActivityDot extends StatelessWidget {
  final String action;
  const ActivityDot({super.key, required this.action});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(
        color: activityDotColor(action),
        shape: BoxShape.circle,
      ),
    );
  }
}

/// Renders bold actor + readable activity description matching Home.png / Activity.png.
class ActivityInlineText extends StatelessWidget {
  final ActivityEntry entry;
  final bool includeTrailingAmount;

  const ActivityInlineText({
    super.key,
    required this.entry,
    this.includeTrailingAmount = true,
  });

  @override
  Widget build(BuildContext context) {
    final actorLabel = entry.actor?.roleLabel ?? '';
    final summary = entry.summary;
    final amount = entry.details['amount'];

    String trailingAmount = '';
    if (includeTrailingAmount &&
        (entry.action == 'expense_uploaded' ||
            entry.action == 'expense_cleared_full' ||
            entry.action == 'expense_cleared_partial' ||
            entry.action == 'earning_added' ||
            entry.action == 'earning_voided') &&
        amount is num &&
        !summary.contains('₹')) {
      trailingAmount = ' ${rupees(amount.toInt())}';
    }

    if (actorLabel.isNotEmpty && summary.startsWith('$actorLabel ')) {
      final rest = summary.substring(actorLabel.length);
      return RichText(
        text: TextSpan(
          style: const TextStyle(fontSize: 14, color: AppColors.ink),
          children: [
            TextSpan(
              text: actorLabel,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            TextSpan(text: '$rest$trailingAmount'),
          ],
        ),
      );
    }

    return Text(
      '$summary$trailingAmount',
      style: const TextStyle(fontSize: 14, color: AppColors.ink),
    );
  }
}
