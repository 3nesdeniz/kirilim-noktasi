import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../account/account.dart';
import '../account/documents.dart';
import '../api/backend.dart';
import '../api/group_actions.dart';
import '../profile/document_page.dart';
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
  bool _accepted = false;
  bool _askAccept = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _open(Widget page) {
    FocusScope.of(context).unfocus();
    Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => page));
  }

  bool _busy = false;

  Future<void> _continue() async {
    if (_busy) return;
    final nameValid = _formKey.currentState!.validate();
    setState(() => _askAccept = !_accepted);
    if (!nameValid || !_accepted) return;

    // Sunucuya bağlıyken kabul edilen metinler orada da kaydedilir.
    final actions = GroupActions.of(context, widget.account);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await actions.recordTerms();
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      messenger.showSnackBar(SnackBar(content: Text(error.message)));
      return;
    }
    if (!mounted) return;
    setState(() => _busy = false);

    widget.account.name = _name.text.trim();
    final now = DateTime.now();
    // Aydınlatma bilgilendirmedir, onay değildir; ayrı kaydedilir.
    widget.account
      ..recordAgreement(
        Agreement(
          title: termsTitle,
          version: documentsVersion,
          when: now,
          action: 'Kabul edildi',
        ),
      )
      ..recordAgreement(
        Agreement(
          title: noticeTitle,
          version: documentsVersion,
          when: now,
          action: 'Gösterildi',
        ),
      );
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
        Text(
          'Verilerinizin nasıl işlendiğini aydınlatma metninde okuyabilirsiniz.',
          style: Theme.of(context).textTheme.bodyLarge,
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => _open(const DocumentPage.notice()),
            child: const Text('Aydınlatma metni'),
          ),
        ),
        CheckboxListTile(
          value: _accepted,
          onChanged: (value) => setState(() {
            _accepted = value!;
            if (_accepted) _askAccept = false;
          }),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: Text(
            'Kullanım koşullarını kabul ediyorum.',
            style: Theme.of(context).textTheme.bodyLarge,
          ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => _open(const DocumentPage.terms()),
            child: const Text('Kullanım koşulları'),
          ),
        ),
        if (_askAccept)
          Semantics(
            liveRegion: true,
            child: Text(
              'Devam etmek için kullanım koşullarını kabul edin.',
              style: Theme.of(context).textTheme.bodyLarge
                  ?.copyWith(color: Theme.of(context).colorScheme.error),
            ),
          ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: _busy ? null : _continue,
          child: Text(_busy ? 'Kaydediliyor…' : 'Devam et'),
        ),
      ],
    );
  }
}
