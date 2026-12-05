import 'package:flutter/material.dart';

import '../account/account.dart';
import '../account/phone.dart';
import '../api/backend.dart';
import '../api/backend_scope.dart';
import '../theme/kalkan_theme.dart';
import '../widgets/kalkan_brand.dart';
import 'verification_page.dart';

class WelcomePage extends StatefulWidget {
  const WelcomePage({super.key, required this.accounts});

  final AccountStore accounts;

  @override
  State<WelcomePage> createState() => _WelcomePageState();
}

class _WelcomePageState extends State<WelcomePage> {
  final _formKey = GlobalKey<FormState>();
  final _phoneController = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _phoneController.dispose();
    super.dispose();
  }

  String? _validatePhone(String? input) {
    if ((input ?? '').trim().isEmpty) return 'Telefon numaranızı girin.';
    if (normalizePhone(input) == null) {
      return '5 ile başlayan 10 haneli cep telefonu numaranızı girin.';
    }
    return null;
  }

  Future<void> _continue() async {
    if (_sending || !_formKey.currentState!.validate()) return;

    final phone = normalizePhone(_phoneController.text)!;
    FocusScope.of(context).unfocus();
    final backend = BackendScope.maybeOf(context);
    if (backend != null) {
      setState(() => _sending = true);
      try {
        await backend.requestCode(phone);
      } on ApiException catch (error) {
        if (!mounted) return;
        setState(() => _sending = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
        return;
      }
      if (!mounted) return;
      setState(() => _sending = false);
    }
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            VerificationPage(accounts: widget.accounts, phone: phone),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 28),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 432),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const KalkanBrand(),
                  const SizedBox(height: 24),
                  const _WelcomeArtwork(),
                  const SizedBox(height: 24),
                  Semantics(
                    header: true,
                    child: LayoutBuilder(
                      builder: (context, constraints) => Text(
                        'DOLANDIRILMAYIN!',
                        style: theme.textTheme.headlineLarge?.copyWith(
                          fontSize: (constraints.maxWidth / 10).clamp(
                            26.0,
                            36.0,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  // TÜİK’in %2,8 oranı, yaklaşık 36 kişide 1 kişiye karşılık gelir.
                  // https://veriportali.tuik.gov.tr/tr/press/62061/metadata
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: 'Yaklaşık her 36 kişiden biri',
                          style: TextStyle(
                            color: colors.onSurface,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const TextSpan(
                          text:
                              ', bir yılda tüketici dolandırıcılığına '
                              'maruz kaldı.',
                        ),
                      ],
                    ),
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'TÜİK 2025, Türkiye, 15 yaş ve üzeri',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 26),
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
                            Text(
                              'Telefon numarası',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Semantics(
                              label: 'Telefon numarası',
                              child: TextFormField(
                                controller: _phoneController,
                                keyboardType: TextInputType.phone,
                                textInputAction: TextInputAction.done,
                                inputFormatters: phoneInputFormatters,
                                decoration: const InputDecoration(
                                  prefixText: '+90  ',
                                  floatingLabelBehavior:
                                      FloatingLabelBehavior.always,
                                  hintText: '5XX XXX XX XX',
                                  errorMaxLines: 4,
                                ),
                                style: theme.textTheme.bodyLarge,
                                autovalidateMode:
                                    AutovalidateMode.onUserInteraction,
                                validator: _validatePhone,
                                onFieldSubmitted: (_) => _continue(),
                              ),
                            ),
                            const SizedBox(height: 14),
                            FilledButton(
                              onPressed: _sending ? null : _continue,
                              child: Text(
                                _sending ? 'Kod isteniyor…' : 'Devam et',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: Icon(
                          Icons.lock_outline_rounded,
                          color: colors.onSurfaceVariant,
                          size: 18,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Bildirimler onayınızla paylaşılır.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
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

class _WelcomeArtwork extends StatelessWidget {
  const _WelcomeArtwork();

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(
        color: Color(0xFFE9EFF5),
        borderRadius: BorderRadius.all(Radius.circular(22)),
      ),
      child: SizedBox(
        height: 162,
        width: double.infinity,
        child: CustomPaint(painter: _ConversationShield()),
      ),
    );
  }
}

class _ConversationShield extends CustomPainter {
  const _ConversationShield();

  @override
  void paint(Canvas canvas, Size size) {
    final scale = (size.width / 264).clamp(0.0, size.height / 162);
    canvas.save();
    canvas.translate(
      (size.width - 264 * scale) / 2,
      (size.height - 162 * scale) / 2,
    );
    canvas.scale(scale);

    final halo = Paint()..color = const Color(0xFFD9E5F1);
    canvas.drawCircle(const Offset(132, 81), 65, halo);

    final bubble = Paint()..color = KalkanColors.surface;
    final line = Paint()
      ..color = const Color(0xFF9AAFC5)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final left = RRect.fromRectAndRadius(
      const Rect.fromLTWH(31, 45, 71, 43),
      const Radius.circular(11),
    );
    final right = RRect.fromRectAndRadius(
      const Rect.fromLTWH(162, 73, 71, 43),
      const Radius.circular(11),
    );
    canvas.drawRRect(left, bubble);
    canvas.drawRRect(right, bubble);
    canvas.drawPath(
      Path()
        ..moveTo(43, 84)
        ..lineTo(43, 97)
        ..lineTo(55, 86)
        ..close(),
      bubble,
    );
    canvas.drawPath(
      Path()
        ..moveTo(222, 112)
        ..lineTo(222, 125)
        ..lineTo(210, 114)
        ..close(),
      bubble,
    );
    canvas.drawLine(const Offset(44, 61), const Offset(74, 61), line);
    canvas.drawLine(const Offset(44, 71), const Offset(65, 71), line);
    canvas.drawLine(const Offset(187, 90), const Offset(220, 90), line);
    canvas.drawLine(const Offset(197, 100), const Offset(220, 100), line);

    final shield = Path()
      ..moveTo(132, 25)
      ..quadraticBezierTo(150, 38, 172, 41)
      ..lineTo(172, 76)
      ..quadraticBezierTo(170, 112, 132, 137)
      ..quadraticBezierTo(94, 112, 92, 76)
      ..lineTo(92, 41)
      ..quadraticBezierTo(114, 38, 132, 25)
      ..close();
    canvas.drawPath(shield, Paint()..color = KalkanColors.navy);

    final group = Paint()
      ..color = KalkanColors.surface
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;
    for (final x in [122.0, 142.0]) {
      canvas.drawCircle(Offset(x, 70), 5, group);
      canvas.drawPath(
        Path()
          ..moveTo(x - 8, 91)
          ..quadraticBezierTo(x - 8, 82, x, 82)
          ..quadraticBezierTo(x + 8, 82, x + 8, 91),
        group,
      );
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ConversationShield oldDelegate) => false;
}
