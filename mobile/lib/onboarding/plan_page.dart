import 'package:flutter/material.dart';

import '../account/account.dart';
import '../api/backend_scope.dart';
import '../api/group_actions.dart';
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
  bool _busy = false;

  Future<void> _continue() async {
    if (_busy) return;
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

    // Sunucuya bağlıyken grup burada kurulur; kişiler sonra eklenir.
    final actions = GroupActions.of(context, account);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await actions.createGroup();
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      messenger.showSnackBar(SnackBar(content: Text(errorMessage(error))));
      return;
    }
    if (!mounted) return;
    setState(() => _busy = false);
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
          // Kurumsal hesabın kurum uçları sunucuda henüz yok.
          options: BackendScope.maybeOf(context) == null
              ? Plan.values
              : [Plan.free, Plan.largeFamily],
          selected: widget.account.plan,
          onChanged: (plan) => setState(() => widget.account.plan = plan),
        ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: _busy ? null : _continue,
          child: Text(_busy ? 'Kaydediliyor…' : 'Devam et'),
        ),
      ],
    );
  }
}
