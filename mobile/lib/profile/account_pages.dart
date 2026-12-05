import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../account/account.dart';
import '../api/group_actions.dart';
import '../onboarding/plan_choices.dart';
import '../widgets/step_page.dart';

class EditNamePage extends StatefulWidget {
  const EditNamePage({super.key, required this.account, required this.viewer});

  final Account account;
  final String viewer;

  @override
  State<EditNamePage> createState() => _EditNamePageState();
}

class _EditNamePageState extends State<EditNamePage> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(
    text: widget.account.nameOf(widget.viewer),
  );

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final actions = GroupActions.of(context, widget.account);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await actions.rename(widget.viewer, _name.text.trim());
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(errorMessage(error))));
      return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return StepPage(
      title: 'Adınız',
      subtitle: widget.account.isCorporate
          ? 'Kurumunuzun panelinde bu ad görünür.'
          : 'Eklediğiniz kişiye giden davette bu ad görünür.',
      children: [
        Form(
          key: _formKey,
          child: TextFormField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            inputFormatters: [LengthLimitingTextInputFormatter(40)],
            scrollPadding: const EdgeInsets.only(bottom: 120),
            decoration: const InputDecoration(labelText: 'Adınız'),
            style: Theme.of(context).textTheme.bodyLarge,
            validator: (value) =>
                (value ?? '').trim().isEmpty ? 'Adınızı girin.' : null,
            onFieldSubmitted: (_) => _save(),
          ),
        ),
        const SizedBox(height: 16),
        FilledButton(onPressed: _save, child: const Text('Kaydet')),
      ],
    );
  }
}

class ChangePlanPage extends StatefulWidget {
  const ChangePlanPage({
    super.key,
    required this.account,
    required this.viewer,
  });

  final Account account;
  final String viewer;

  @override
  State<ChangePlanPage> createState() => _ChangePlanPageState();
}

class _ChangePlanPageState extends State<ChangePlanPage> {
  late Plan _selected = widget.account.plan;

  Future<void> _save() async {
    final actions = GroupActions.of(context, widget.account);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await actions.setPlan(_selected, by: widget.viewer);
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(errorMessage(error))));
      return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fits = widget.account.fitsPlan(_selected);

    return StepPage(
      title: 'Paketi değiştir',
      subtitle: 'Şimdi ödeme alınmaz.',
      children: [
        PlanChoices(
          options: widget.account.availablePlans,
          selected: _selected,
          onChanged: (plan) => setState(() => _selected = plan),
        ),
        const SizedBox(height: 12),
        Text(
          'Kurumsal paket yalnızca kayıt sırasında seçilebilir.',
          style: theme.textTheme.bodyLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        if (!fits) ...[
          const SizedBox(height: 12),
          Text(
            '${_selected.label} pakette en fazla ${_selected.personLimit} '
            'korunan kişi olur. Önce kişi çıkarın.',
            style: theme.textTheme.bodyLarge?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        ],
        const SizedBox(height: 20),
        FilledButton(
          onPressed: fits ? _save : null,
          child: const Text('Kaydet'),
        ),
      ],
    );
  }
}
