import 'package:flutter/material.dart';

import '../account/account.dart';
import '../corporate/organization_page.dart';
import '../home/home_page.dart';
import '../people/add_people_page.dart';
import '../widgets/step_page.dart';
import 'plan_choices.dart';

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
    // Kurumsal hesapta üçüncü adım kişi eklemek değil, kurumu tanıtmaktır.
    if (account.isCorporate) {
      Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) =>
              OrganizationPage(accounts: accounts, account: account),
        ),
      );
      return;
    }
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
                builder: (_) => HomePage(
                  accounts: accounts,
                  account: account,
                  viewer: account.phone,
                ),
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
    return StepPage(
      step: 2,
      title: 'Paketinizi seçin',
      subtitle: 'Şimdi ödeme alınmaz.',
      children: [
        PlanChoices(
          selected: widget.account.plan,
          onChanged: (plan) => setState(() => widget.account.plan = plan),
        ),
        const SizedBox(height: 20),
        FilledButton(onPressed: _continue, child: const Text('Devam et')),
      ],
    );
  }
}
