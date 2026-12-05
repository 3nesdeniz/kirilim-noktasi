import 'package:flutter/material.dart';

import '../theme/kalkan_theme.dart';
import 'guide_art.dart';

/// Adımlar: başlık ve anlatım. Çizimler [GuideArt] içinde aynı sırada.
const whatsAppSteps = [
  (
    'Şüpheli mesajı açın',
    'WhatsApp’ta size gelen şüpheli mesajın olduğu sohbeti açın. '
        'Görüntü ve sesli mesajı da iletebilirsiniz.',
  ),
  (
    'Mesaja basılı tutun',
    'Mesajın üzerine parmağınızı basılı tutun. Üstte beliren İlet okuna '
        'dokunun.',
  ),
  (
    'Kalkan’ı seçin',
    'Kişi listesinden Dolandırıcılık Kalkanı sohbetini seçin ve gönder '
        'düğmesine dokunun.',
  ),
  (
    'Soruyu cevaplayın',
    'Kalkan, mesajı kimin gönderdiğini sorabilir. Size uyan düğmeye dokunun.',
  ),
  (
    'Sonucu okuyun',
    'Sonuç aynı sohbette gelir: yüksek risk, şüpheli ya da bilinen tehdit '
        'bulunamadı.',
  ),
];

bool _isLargeText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(16) > 21;

/// WhatsApp’tan kontrolü kaydırmalı, çizimli adımlarla anlatır. Yeşil yalnızca
/// WhatsApp kanalının rengidir; sonuç seviyeleri yeşil gösterilmez.
class WhatsAppGuide extends StatefulWidget {
  const WhatsAppGuide({super.key});

  @override
  State<WhatsAppGuide> createState() => _WhatsAppGuideState();
}

class _WhatsAppGuideState extends State<WhatsAppGuide> {
  final _controller = PageController();
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _go(int page) => _controller.animateToPage(
    page,
    duration: const Duration(milliseconds: 250),
    curve: Curves.easeOut,
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    const green = KalkanColors.whatsApp;
    final (title, body) = whatsAppSteps[_page];
    final last = _page == whatsAppSteps.length - 1;

    final previous = Visibility(
      visible: _page > 0,
      maintainSize: true,
      maintainState: true,
      maintainAnimation: true,
      child: OutlinedButton(
        onPressed: () => _go(_page - 1),
        style: OutlinedButton.styleFrom(
          foregroundColor: green.deep,
          minimumSize: const Size(0, 54),
          side: BorderSide(color: green.accent, width: 1.5),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        child: const Text('Önceki'),
      ),
    );
    final next = FilledButton(
      onPressed: () => _go(last ? 0 : _page + 1),
      style: FilledButton.styleFrom(
        backgroundColor: green.accent,
        foregroundColor: Colors.white,
      ),
      child: Text(
        last ? 'Baştan izle' : 'Sonraki',
        textAlign: TextAlign.center,
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: LinearGradient(colors: [green.deep, green.accent]),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              spacing: 12,
              children: [
                const Icon(Icons.chat_rounded, color: Colors.white),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      'WhatsApp’tan nasıl kontrol edilir?',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Material(
          color: colors.surface,
          borderRadius: BorderRadius.circular(22),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 252,
                child: PageView.builder(
                  controller: _controller,
                  itemCount: whatsAppSteps.length,
                  onPageChanged: (page) => setState(() => _page = page),
                  itemBuilder: (_, index) => Padding(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
                    child: Center(child: GuideArt(index)),
                  ),
                ),
              ),
              ExcludeSemantics(
                child: Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    spacing: 8,
                    children: [
                      for (var i = 0; i < whatsAppSteps.length; i++)
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          width: i == _page ? 26 : 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: i == _page
                                ? green.accent
                                : colors.outlineVariant,
                            borderRadius: BorderRadius.circular(5),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
                // Kısa adımlarda da aynı yer ayrılır; kart adımlar arasında
                // zıplamaz.
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 132),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 4,
                    children: [
                      Text(
                        'Adım ${_page + 1} / ${whatsAppSteps.length}',
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: green.deep,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Semantics(
                        header: true,
                        liveRegion: true,
                        child: Text(
                          title,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Text(body, style: theme.textTheme.bodyLarge),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
                child: _isLargeText(context)
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 8,
                        children: [next, if (_page > 0) previous],
                      )
                    : Row(
                        spacing: 10,
                        children: [
                          Expanded(child: previous),
                          Expanded(flex: 2, child: next),
                        ],
                      ),
              ),
            ],
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            color: green.background,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                Icon(Icons.info_outline_rounded, color: green.foreground),
                Expanded(
                  child: Text(
                    'Para, bağlantı veya kod istenirse acele etmeyin.',
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: green.foreground,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
