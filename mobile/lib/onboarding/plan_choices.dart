import 'package:flutter/material.dart';

import '../account/account.dart';

/// Paket seçenekleri: kayıtta ve profilde aynı görünür.
class PlanChoices extends StatelessWidget {
  const PlanChoices({
    super.key,
    required this.selected,
    required this.onChanged,
    this.options = Plan.values,
  });

  final List<Plan> options;
  final Plan selected;
  final ValueChanged<Plan> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return RadioGroup<Plan>(
      groupValue: selected,
      onChanged: (plan) => onChanged(plan!),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          for (final plan in options)
            Material(
              color: colors.surface,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                side: BorderSide(
                  color: selected == plan
                      ? colors.primary
                      : colors.outlineVariant,
                  width: selected == plan ? 2 : 1,
                ),
                borderRadius: BorderRadius.circular(18),
              ),
              child: RadioListTile<Plan>(
                value: plan,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                title: Text(
                  plan.label,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontSize: 19,
                  ),
                ),
                subtitle: Text(
                  plan.description,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontSize: 15,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
