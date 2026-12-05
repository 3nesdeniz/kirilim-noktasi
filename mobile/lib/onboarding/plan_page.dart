import 'package:flutter/material.dart';

import '../account/account.dart';
import '../home/home_page.dart';
import '../people/add_people_page.dart';
import '../widgets/step_page.dart';

class PlanPage extends StatefulWidget {
  const PlanPage({super.key, required this.accounts, required this.account});

  final AccountStore accounts;
  final Account account;

  @override
  State<PlanPage> createState() => _PlanPageState();
}

class _PlanPageState extends State<PlanPage> {
  void _continue() {
    final accounts = widget.accounts;
    final account = widget.account;
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => AddPeoplePage(
          account: account,
          viewer: account.phone,
          step: 3,
          onDone: (context) {
            accounts.save(account);
            Navigator.of(context).pushAndRemoveUntil<void>(
              MaterialPageRoute(
                builder: (_) =>
                    HomePage(account: account, viewer: account.phone),
              ),
              (_) => false,
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return StepPage(
      step: 2,
      title: 'Paketinizi seçin',
      subtitle: 'Şimdi ödeme alınmaz.',
      children: [
        RadioGroup<Plan>(
          groupValue: widget.account.plan,
          onChanged: (plan) => setState(() => widget.account.plan = plan!),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              for (final plan in Plan.values)
                Material(
                  color: colors.surface,
                  clipBehavior: Clip.antiAlias,
                  shape: RoundedRectangleBorder(
                    side: BorderSide(
                      color: widget.account.plan == plan
                          ? colors.primary
                          : colors.outlineVariant,
                      width: widget.account.plan == plan ? 2 : 1,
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
        ),
        const SizedBox(height: 20),
        FilledButton(onPressed: _continue, child: const Text('Devam et')),
      ],
    );
  }
}
