import '../widgets/trusend_mark.dart';

import 'package:flutter/material.dart';

import '../theme/kalkan_theme.dart';

const _green = KalkanColors.whatsApp;
const _navy = KalkanColors.navy;

/// Rehberin çizimleri: WhatsApp’a benzeyen ama ona ait olmayan sade sohbet
/// taslakları. Süstür, ekran okuyucuya okunmaz; anlatım altındaki yazıdadır.
/// Çizimlerdeki yazılar sistem yazı boyutundan etkilenmez.
class GuideArt extends StatelessWidget {
  const GuideArt(this.step, {super.key});

  /// 0 ile 4 arası: rehberin adımı.
  final int step;

  static const width = 300.0;
  static const height = 232.0;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.noScaling),
        child: FittedBox(
          fit: BoxFit.contain,
          child: SizedBox(
            width: width,
            height: height,
            child: switch (step) {
              0 => const _OpenChat(),
              1 => const _LongPress(),
              2 => const _PickKalkan(),
              3 => const _AskSender(),
              _ => const _Result(),
            },
          ),
        ),
      ),
    );
  }
}

Text _text(
  String value, {
  double size = 13.5,
  bool bold = false,
  Color color = _navy,
}) => Text(
  value,
  style: TextStyle(
    fontSize: size,
    height: 1.25,
    color: color,
    fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
  ),
);

/// Çizimdeki kısa etiketler tek satırda kalır; sığmazsa küçülür.
Widget _fit(Text label) => FittedBox(
  fit: BoxFit.scaleDown,
  alignment: Alignment.centerLeft,
  child: label,
);

class _Panel extends StatelessWidget {
  const _Panel({required this.header, required this.body});

  final Widget header;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: ColoredBox(
        color: _green.background,
        child: Column(
          children: [
            header,
            // İçerik panelden uzunsa kesilmez, küçülür.
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) => FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.topLeft,
                  child: SizedBox(width: constraints.maxWidth, child: body),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: _green.deep,
      child: SizedBox(
        height: 48,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(spacing: 10, children: children),
        ),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar(this.icon, {this.color, this.size = 30});

  final IconData icon;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color ?? Colors.white.withValues(alpha: .25),
        shape: BoxShape.circle,
      ),
      child: SizedBox.square(
        dimension: size,
        // Kalkan simgesi TruSend'in kendi işaretidir (WhatsApp'taki kişi).
        child: Center(
          child: icon == Icons.shield_rounded
              ? TrusendMark(size: size * .62)
              : Icon(icon, size: size * .6, color: Colors.white),
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble(this.message, {this.marked = false});

  final String message;
  final bool marked;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: marked ? Border.all(color: _navy, width: 2) : null,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        child: _text(message),
      ),
    );
  }
}

/// “Buraya dokunun” işareti.
class _Finger extends StatelessWidget {
  const _Finger();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: _navy.withValues(alpha: .14),
        shape: BoxShape.circle,
        border: Border.all(color: _navy, width: 2),
      ),
      child: const SizedBox.square(
        dimension: 46,
        child: Icon(Icons.touch_app_rounded, size: 28, color: _navy),
      ),
    );
  }
}

/// 1. adım: şüpheli mesajın olduğu sohbet.
class _OpenChat extends StatelessWidget {
  const _OpenChat();

  @override
  Widget build(BuildContext context) {
    return _Panel(
      header: _Bar(
        children: [
          const Icon(Icons.arrow_back_rounded, size: 20, color: Colors.white),
          const _Avatar(Icons.person_rounded),
          Expanded(
            child: _fit(
              _text(
                'Bilinmeyen numara',
                size: 14.5,
                bold: true,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(14, 16, 46, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            const _Bubble('Merhaba, acil 15.000 TL lazım. IBAN’ı yolluyorum.'),
            const _Bubble('Kimseye söyleme, hemen gönder.'),
          ],
        ),
      ),
    );
  }
}

/// 2. adım: mesaja basılı tutup İlet okuna dokunmak.
class _LongPress extends StatelessWidget {
  const _LongPress();

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        _Panel(
          header: _Bar(
            children: [
              const Icon(Icons.close_rounded, size: 22, color: Colors.white),
              _text('1', size: 17, bold: true, color: Colors.white),
              const Spacer(),
              const DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
                child: SizedBox.square(
                  dimension: 34,
                  child: Icon(Icons.forward_rounded, size: 22, color: _navy),
                ),
              ),
            ],
          ),
          body: Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Align(
              alignment: Alignment.topLeft,
              child: ColoredBox(
                color: _navy.withValues(alpha: .10),
                child: const SizedBox(
                  width: double.infinity,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(14, 8, 46, 8),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: _Bubble(
                        'Merhaba, acil 15.000 TL lazım. IBAN’ı yolluyorum.',
                        marked: true,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          right: 6,
          top: 54,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: _navy,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              child: _text('İlet', size: 12.5, bold: true, color: Colors.white),
            ),
          ),
        ),
        const Positioned(left: 150, top: 112, child: _Finger()),
      ],
    );
  }
}

/// 3. adım: kişi listesinden TruSend’i seçip göndermek.
class _PickKalkan extends StatelessWidget {
  const _PickKalkan();

  Widget _row(String name, IconData icon, {bool selected = false}) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: selected ? Colors.white : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        border: selected ? Border.all(color: _green.accent, width: 2) : null,
      ),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Row(
          spacing: 10,
          children: [
            _Avatar(
              icon,
              size: 34,
              color: selected ? _navy : const Color(0xFF9AAFC5),
            ),
            Expanded(child: _fit(_text(name, size: 14, bold: selected))),
            if (selected)
              Icon(Icons.check_circle_rounded, size: 22, color: _green.accent),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        _Panel(
          header: _Bar(
            children: [
              const Icon(
                Icons.arrow_back_rounded,
                size: 20,
                color: Colors.white,
              ),
              _text('İlet…', size: 15, bold: true, color: Colors.white),
            ],
          ),
          body: Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 0),
            child: Column(
              spacing: 6,
              children: [
                _row('Annem', Icons.person_rounded),
                _row('TruSend', Icons.shield_rounded, selected: true),
                _row('Ayşe', Icons.person_rounded),
              ],
            ),
          ),
        ),
        Positioned(
          right: 12,
          bottom: 12,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: _green.accent,
              shape: BoxShape.circle,
            ),
            child: const SizedBox.square(
              dimension: 46,
              child: Icon(Icons.send_rounded, size: 22, color: Colors.white),
            ),
          ),
        ),
        const Positioned(right: 4, top: 106, child: _Finger()),
      ],
    );
  }
}

class _KalkanHeader extends StatelessWidget {
  const _KalkanHeader();

  @override
  Widget build(BuildContext context) {
    return _Bar(
      children: [
        const Icon(Icons.arrow_back_rounded, size: 20, color: Colors.white),
        const _Avatar(Icons.shield_rounded, color: _navy),
        Expanded(
          child: _fit(
            _text('TruSend', size: 14.5, bold: true, color: Colors.white),
          ),
        ),
      ],
    );
  }
}

/// 4. adım: “kim gönderdi?” sorusunu düğmeyle cevaplamak.
class _AskSender extends StatelessWidget {
  const _AskSender();

  Widget _choice(String label) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFD3DFEB)),
      ),
      child: SizedBox(
        width: double.infinity,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 12),
          child: _fit(
            _text(label, size: 13.5, bold: true, color: KalkanColors.blue),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        _Panel(
          header: const _KalkanHeader(),
          body: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 60, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: [
                const _Bubble('Bu mesajı kim gönderdi?'),
                _choice('Tanıdığım biri'),
                _choice('Tanımadığım numara'),
                _choice('Emin değilim'),
              ],
            ),
          ),
        ),
        const Positioned(right: 12, top: 118, child: _Finger()),
      ],
    );
  }
}

/// 5. adım: üç olası sonuç. Hiçbiri yeşil değildir.
class _Result extends StatelessWidget {
  const _Result();

  Widget _level(
    String label,
    IconData icon,
    ({Color foreground, Color background}) tone,
  ) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tone.background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: SizedBox(
        width: double.infinity,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            spacing: 10,
            children: [
              Icon(icon, size: 22, color: tone.foreground),
              Expanded(
                child: _fit(
                  _text(label, size: 14, bold: true, color: tone.foreground),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return _Panel(
      header: const _KalkanHeader(),
      body: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          spacing: 8,
          children: [
            _level(
              'Yüksek risk',
              Icons.warning_amber_rounded,
              KalkanColors.highRisk,
            ),
            _level(
              'Şüpheli',
              Icons.priority_high_rounded,
              KalkanColors.suspicious,
            ),
            _level(
              'Bilinen tehdit bulunamadı',
              Icons.info_outline_rounded,
              KalkanColors.noKnownThreat,
            ),
          ],
        ),
      ),
    );
  }
}
