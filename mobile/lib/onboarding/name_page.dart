import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../account/account.dart';
import '../widgets/step_page.dart';
import 'plan_page.dart';

class NamePage extends StatefulWidget {
  const NamePage({super.key, required this.accounts, required this.account});

  final AccountStore accounts;
  final Account account;

  @override
  State<NamePage> createState() => _NamePageState();
}

class _NamePageState extends State<NamePage> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _continue() {
    if (!_formKey.currentState!.validate()) return;

    widget.account.name = _name.text.trim();
    FocusScope.of(context).unfocus();
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            PlanPage(accounts: widget.accounts, account: widget.account),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StepPage(
      step: 1,
      title: 'Adınız nedir?',
      subtitle: 'Eklediğiniz kişiye giden davette bu ad görünür.',
      children: [
        Form(
          key: _formKey,
          child: TextFormField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.givenName],
            inputFormatters: [LengthLimitingTextInputFormatter(40)],
            scrollPadding: const EdgeInsets.only(bottom: 120),
            decoration: const InputDecoration(labelText: 'Adınız'),
            style: Theme.of(context).textTheme.bodyLarge,
            validator: (value) =>
                (value ?? '').trim().isEmpty ? 'Adınızı girin.' : null,
            onFieldSubmitted: (_) => _continue(),
          ),
        ),
        const SizedBox(height: 16),
        FilledButton(onPressed: _continue, child: const Text('Devam et')),
      ],
    );
  }
}
