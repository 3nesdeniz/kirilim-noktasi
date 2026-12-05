import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../account/account.dart';
import '../widgets/step_page.dart';
import 'corporate_home.dart';
import 'organization.dart';

/// Kurumsal kaydın üçüncü adımı: kurumun adı ve çalışan sayısı aralığı.
class OrganizationPage extends StatefulWidget {
  const OrganizationPage({
    super.key,
    required this.accounts,
    required this.account,
  });

  final AccountStore accounts;
  final Account account;

  @override
  State<OrganizationPage> createState() => _OrganizationPageState();
}

class _OrganizationPageState extends State<OrganizationPage> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  EmployeeRange _range = EmployeeRange.small;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _finish() {
    if (!_formKey.currentState!.validate()) return;

    final account = widget.account;
    account.organization = Organization(name: _name.text.trim(), range: _range);
    widget.accounts.save(account);
    FocusScope.of(context).unfocus();
    Navigator.of(context).pushAndRemoveUntil<void>(
      MaterialPageRoute(
        builder: (_) =>
            CorporateHome(accounts: widget.accounts, account: account),
      ),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return StepPage(
      step: 3,
      title: 'Kurumunuzu tanıtın',
      subtitle:
          'Çalışanların ilettiği şüpheli mesajlar bu kurum için gruplanır.',
      children: [
        Form(
          key: _formKey,
          child: TextFormField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.done,
            inputFormatters: [LengthLimitingTextInputFormatter(60)],
            scrollPadding: const EdgeInsets.only(bottom: 120),
            decoration: const InputDecoration(labelText: 'Kurum adı'),
            style: theme.textTheme.bodyLarge,
            validator: (value) =>
                (value ?? '').trim().isEmpty ? 'Kurum adını girin.' : null,
            onFieldSubmitted: (_) => _finish(),
          ),
        ),
        const SizedBox(height: 24),
        Semantics(
          header: true,
          child: Text(
            'Kaç çalışanınız var?',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: 10),
        RadioGroup<EmployeeRange>(
          groupValue: _range,
          onChanged: (range) => setState(() => _range = range!),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              for (final range in EmployeeRange.values)
                Material(
                  color: colors.surface,
                  clipBehavior: Clip.antiAlias,
                  shape: RoundedRectangleBorder(
                    side: BorderSide(
                      color: _range == range
                          ? colors.primary
                          : colors.outlineVariant,
                      width: _range == range ? 2 : 1,
                    ),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: RadioListTile<EmployeeRange>(
                    value: range,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    title: Text(
                      range.label,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        fontSize: 18,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 10,
          children: [
            Icon(Icons.lock_outline_rounded, color: colors.onSurfaceVariant),
            Expanded(
              child: Text(
                'Çalışanların adı ve mesajın kendisi size görünmez; yalnızca '
                'aynı saldırının kaç çalışana geldiği görünür.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        FilledButton(onPressed: _finish, child: const Text('Bitir')),
      ],
    );
  }
}
