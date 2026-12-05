import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../account/account.dart';
import '../account/phone.dart';
import '../api/group_actions.dart';
import '../widgets/step_page.dart';

/// Koruma grubuna kişi ekleme: hem kayıtta hem ana sayfadan açılır.
///
/// Rıza kutusu işaretlenmeden kişi eklenmez ve kutu her kişi için boş başlar.
class AddPeoplePage extends StatefulWidget {
  const AddPeoplePage({
    super.key,
    required this.account,
    required this.viewer,
    required this.onDone,
    this.step,
  });

  final Account account;

  /// Ekleyen kişinin numarası.
  final String viewer;
  final void Function(BuildContext context) onDone;

  /// Kayıt sırasındaysa adım numarası.
  final int? step;

  @override
  State<AddPeoplePage> createState() => _AddPeoplePageState();
}

class _AddPeoplePageState extends State<AddPeoplePage> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  bool _busy = false;

  /// Sunucunun reddettiği ekleme ya da çıkarmanın nedeni.
  String? _error;

  List<Person> get _people => widget.account.people;
  int? get _limit => widget.account.plan.personLimit;
  bool get _isFull =>
      _limit != null && widget.account.protectedCount >= _limit!;
  bool get _isOverLimit =>
      _limit != null && widget.account.protectedCount > _limit!;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  String? _validatePhone(String? input) {
    if ((input ?? '').trim().isEmpty) return 'Telefon numarasını girin.';
    final phone = normalizePhone(input);
    if (phone == null) {
      return '5 ile başlayan 10 haneli cep telefonu numarasını girin.';
    }
    if (phone == widget.viewer) return 'Kendi numaranızı ekleyemezsiniz.';
    if (phone == widget.account.phone ||
        _people.any((person) => person.phone == phone)) {
      return 'Bu numara zaten eklendi.';
    }
    return null;
  }

  Future<bool> _add() async {
    if (_busy || !_formKey.currentState!.validate()) return false;

    final person = Person(
      name: _name.text.trim(),
      phone: normalizePhone(_phone.text)!,
    );
    FocusScope.of(context).unfocus();
    final actions = GroupActions.of(context, widget.account);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await actions.addPerson(person, by: widget.viewer);
    } catch (error) {
      // Alanlar dolu kalır; kullanıcı düzeltip yeniden dener.
      if (!mounted) return false;
      setState(() {
        _busy = false;
        _error = errorMessage(error);
      });
      return false;
    }
    if (!mounted) return true;
    // Alanlar ve rıza kutusu sıradaki kişi için boşalır.
    _formKey.currentState!.reset();
    _name.clear();
    _phone.clear();
    setState(() => _busy = false);
    return true;
  }

  Future<void> _removePerson(Person person) async {
    final actions = GroupActions.of(context, widget.account);
    setState(() => _error = null);
    try {
      await actions.removePerson(person, by: widget.viewer);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = errorMessage(error));
      return;
    }
    if (mounted) setState(() {});
  }

  Future<void> _finish() async {
    // Numara yazılıp eklenmeden bitirilirse sessizce kaybolmasın.
    if (!_isFull && _phone.text.trim().isNotEmpty && !await _add()) return;
    if (mounted) widget.onDone(context);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: colors.onSurfaceVariant,
      fontSize: 15,
    );

    return StepPage(
      step: widget.step,
      title: widget.step == null ? 'Kişi ekle' : 'Yakınınızı ekleyin',
      subtitle:
          'Kişi WhatsApp’tan “Evet” derse uyarı özetleri size gelir. '
          '“KAPAT” yazarak durdurabilir.',
      children: [
        // Kayıtta eklenenler burada görünür; sonrasında liste Kişilerim’dedir.
        for (final person in widget.step == null ? const <Person>[] : _people)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Material(
              color: colors.surface,
              borderRadius: BorderRadius.circular(16),
              child: ListTile(
                contentPadding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
                title: Text(
                  person.name.isEmpty ? formatPhone(person.phone) : person.name,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: Text(
                  [
                    if (person.name.isNotEmpty) formatPhone(person.phone),
                    person.approved ? 'Onay verdi' : 'Davet henüz gönderilmedi',
                  ].join('\n'),
                  style: muted,
                ),
                trailing: IconButton(
                  tooltip: 'Listeden çıkar',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => _removePerson(person),
                ),
              ),
            ),
          ),
        if (_isFull)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              _isOverLimit
                  ? '${widget.account.plan.label} pakette en fazla $_limit '
                        'kişi olabilir. Listeden kişi çıkarın.'
                  : '${widget.account.plan.label} paketteki $_limit kişilik '
                        'yer doldu.',
              style: theme.textTheme.bodyLarge,
            ),
          )
        else
          Material(
            color: colors.surface,
            shape: RoundedRectangleBorder(
              side: BorderSide(color: colors.outlineVariant),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      key: const Key('person-name'),
                      controller: _name,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      inputFormatters: [LengthLimitingTextInputFormatter(40)],
                      decoration: const InputDecoration(
                        labelText: 'Adı (isteğe bağlı)',
                      ),
                      style: theme.textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      key: const Key('person-phone'),
                      controller: _phone,
                      keyboardType: TextInputType.phone,
                      textInputAction: TextInputAction.done,
                      inputFormatters: phoneInputFormatters,
                      scrollPadding: const EdgeInsets.only(bottom: 200),
                      decoration: const InputDecoration(
                        labelText: 'Telefon numarası',
                        prefixText: '+90  ',
                        floatingLabelBehavior: FloatingLabelBehavior.always,
                        hintText: '5XX XXX XX XX',
                        errorMaxLines: 4,
                      ),
                      style: theme.textTheme.bodyLarge,
                      validator: _validatePhone,
                    ),
                    const SizedBox(height: 8),
                    FormField<bool>(
                      initialValue: false,
                      validator: (checked) => checked == true
                          ? null
                          : 'Eklemek için bu kutuyu işaretleyin.',
                      builder: (field) => Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CheckboxListTile(
                            value: field.value,
                            onChanged: field.didChange,
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            title: Text(
                              'Bu numaranın sahibi, Dolandırıcılık '
                              'Kalkanı’ndan WhatsApp mesajı almayı kabul etti.',
                              style: muted?.copyWith(color: colors.onSurface),
                            ),
                          ),
                          if (field.hasError)
                            Text(
                              field.errorText!,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.error,
                                fontSize: 14,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (_error case final error?) ...[
                      const SizedBox(height: 4),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          error,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: colors.error,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: _busy
                          ? null
                          : () async {
                              if (await _add() &&
                                  widget.step == null &&
                                  context.mounted) {
                                widget.onDone(context);
                              }
                            },
                      child: Text(_busy ? 'Ekleniyor…' : 'Kişiyi ekle'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        const SizedBox(height: 12),
        if (widget.step != null)
          TextButton(
            onPressed: _isOverLimit || _busy ? null : _finish,
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 52),
              textStyle: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            child: Text(_people.isNotEmpty ? 'Bitir' : 'Şimdilik geç'),
          ),
      ],
    );
  }
}
