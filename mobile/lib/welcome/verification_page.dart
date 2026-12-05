import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../account/account.dart';
import '../corporate/corporate_home.dart';
import '../home/home_page.dart';
import '../onboarding/name_page.dart';

class VerificationPage extends StatefulWidget {
  const VerificationPage({
    super.key,
    required this.accounts,
    required this.phone,
  });

  final AccountStore accounts;
  final String phone;

  @override
  State<VerificationPage> createState() => _VerificationPageState();
}

class _VerificationPageState extends State<VerificationPage> {
  static const _previewCode = '123456';
  final _formKey = GlobalKey<FormState>();

  String? _validateCode(String? input) {
    if (input?.length != _previewCode.length) return '6 haneli kodu girin.';
    if (input != _previewCode) return 'Kod yanlış. Tekrar deneyin.';
    return null;
  }

  void _verify() {
    if (!_formKey.currentState!.validate()) return;

    FocusScope.of(context).unfocus();
    // Kayıtlı numara ana sayfaya, yeni numara kayıt adımlarına gider.
    final session = widget.accounts.find(widget.phone);
    Navigator.of(context).pushAndRemoveUntil<void>(
      MaterialPageRoute(
        builder: (_) => session != null
            ? (session.account.isCorporate
                  ? CorporateHome(
                      accounts: widget.accounts,
                      account: session.account,
                    )
                  : HomePage(
                      accounts: widget.accounts,
                      account: session.account,
                      viewer: session.viewer,
                    ))
            : NamePage(
                accounts: widget.accounts,
                account: Account(phone: widget.phone),
              ),
      ),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final phoneEnding = widget.phone.substring(widget.phone.length - 2);

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 432),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => Navigator.of(context).pop(),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      icon: const Icon(Icons.arrow_back_rounded, size: 20),
                      label: const Text('Numarayı değiştir'),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: colors.surfaceContainer,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: SizedBox.square(
                        dimension: 64,
                        child: Icon(
                          Icons.sms_outlined,
                          size: 30,
                          color: colors.primary,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Semantics(
                    header: true,
                    child: Text(
                      'Kodu girin',
                      style: theme.textTheme.headlineLarge,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Semantics(
                    label: 'Telefon numaranızın sonu $phoneEnding',
                    excludeSemantics: true,
                    child: Text(
                      '+90 ••• ••• •• $phoneEnding',
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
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
                            Text.rich(
                              const TextSpan(
                                text: 'Deneme kodu ',
                                children: [
                                  TextSpan(
                                    text: _previewCode,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                              style: theme.textTheme.bodyMedium,
                            ),
                            const SizedBox(height: 14),
                            TextFormField(
                              keyboardType: TextInputType.number,
                              textInputAction: TextInputAction.done,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                                LengthLimitingTextInputFormatter(
                                  _previewCode.length,
                                ),
                              ],
                              decoration: const InputDecoration(
                                labelText: '6 haneli kod',
                                errorMaxLines: 3,
                              ),
                              style: theme.textTheme.bodyLarge,
                              validator: _validateCode,
                              onFieldSubmitted: (_) => _verify(),
                            ),
                            const SizedBox(height: 14),
                            FilledButton(
                              onPressed: _verify,
                              child: const Text('Doğrula'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
