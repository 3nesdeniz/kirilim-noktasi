import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../account/account.dart';
import '../api/backend.dart';
import '../api/backend_scope.dart';
import '../api/remote_account.dart';
import '../check/check_scope.dart';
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
  /// Sunucu yokken (önizleme kipi) geçerli olan deneme kodu.
  static const _previewCode = '123456';
  final _formKey = GlobalKey<FormState>();
  final _code = TextEditingController();
  bool _busy = false;

  /// Sunucunun reddettiği kodun nedeni; kullanıcı yazınca silinir.
  String? _serverError;

  /// Korunan kişi numarasıyla girilirse uygulama görünümü yoktur.
  String? _notice;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  String? _validateCode(String? input) {
    if (input?.length != _previewCode.length) return '6 haneli kodu girin.';
    if (_serverError != null) return _serverError;
    if (BackendScope.maybeOf(context) == null && input != _previewCode) {
      return 'Kod yanlış. Tekrar deneyin.';
    }
    return null;
  }

  Widget _homeFor(Account account, String viewer) =>
      account.isCorporate && account.organization != null
      ? CorporateHome(accounts: widget.accounts, account: account)
      : HomePage(accounts: widget.accounts, account: account, viewer: viewer);

  void _open(Widget page) => Navigator.of(context).pushAndRemoveUntil<void>(
    MaterialPageRoute(builder: (_) => page),
    (_) => false,
  );

  Future<void> _verify() async {
    if (_busy || !_formKey.currentState!.validate()) return;

    FocusScope.of(context).unfocus();
    final backend = BackendScope.maybeOf(context);
    if (backend == null) {
      // Kayıtlı numara ana sayfaya, yeni numara kayıt adımlarına gider.
      final session = widget.accounts.find(widget.phone);
      _open(
        session != null
            ? _homeFor(session.account, session.viewer)
            : NamePage(
                accounts: widget.accounts,
                account: Account(phone: widget.phone),
              ),
      );
      return;
    }

    final callCheck = CheckScope.of(context).callCheck;
    setState(() {
      _busy = true;
      _notice = null;
    });
    try {
      final login = await backend.verify(widget.phone, _code.text);
      // Arama sırasında numara sorgusu da bu anahtarla gider.
      await callCheck.setToken(login.token);

      if (login.role == 'protected') {
        await backend.logout();
        await callCheck.setToken(null);
        if (!mounted) return;
        setState(() {
          _busy = false;
          _notice =
              'Bu numara korunan kişi olarak kayıtlı. Uygulama kurmanız '
              'gerekmez; şüpheli mesajı WhatsApp’tan kontrol ettirebilirsiniz.';
        });
        return;
      }

      final account = login.role == null
          ? null
          : await RemoteAccount(backend).load();
      if (!mounted) return;
      _open(
        account == null
            ? NamePage(
                accounts: widget.accounts,
                account: Account(phone: widget.phone),
              )
            : _homeFor(account, widget.phone),
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _serverError = error.message;
      });
      _formKey.currentState!.validate();
    }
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
                            if (BackendScope.maybeOf(context) == null)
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
                              )
                            else
                              Text(
                                'Deneme sürümünde SMS gönderilmez. Kodu '
                                'demoyu hazırlayan kişiden alın.',
                                style: theme.textTheme.bodyMedium,
                              ),
                            const SizedBox(height: 14),
                            TextFormField(
                              controller: _code,
                              onChanged: (_) {
                                if (_serverError != null) {
                                  setState(() => _serverError = null);
                                }
                              },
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
                              onPressed: _busy ? null : _verify,
                              child: Text(_busy ? 'Doğrulanıyor…' : 'Doğrula'),
                            ),
                            if (_notice case final notice?) ...[
                              const SizedBox(height: 14),
                              Semantics(
                                liveRegion: true,
                                child: Text(
                                  notice,
                                  style: theme.textTheme.bodyLarge,
                                ),
                              ),
                            ],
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
