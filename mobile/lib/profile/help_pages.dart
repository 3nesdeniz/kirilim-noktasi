import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_version.dart';
import '../widgets/step_page.dart';

Widget _card(BuildContext context, Widget child) => Material(
  color: Theme.of(context).colorScheme.surface,
  borderRadius: BorderRadius.circular(18),
  clipBehavior: Clip.antiAlias,
  child: child,
);

class ScamHelpPage extends StatelessWidget {
  const ScamHelpPage({super.key});

  static const steps = [
    'Bankanızı kartınızın arkasındaki numaradan hemen arayın.',
    '112’yi arayın ya da en yakın karakola veya savcılığa başvurun.',
    'Mesajları, ekran görüntülerini ve dekontları silmeyin.',
    'Şifre ya da kod verdiyseniz şifrenizi hemen değiştirin.',
    'Bir yakınınıza haber verin. Utanmayın; herkesin başına gelebilir.',
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return StepPage(
      title: 'Dolandırıldıysanız',
      subtitle: 'Sırayla ve vakit kaybetmeden:',
      children: [
        for (final (index, step) in steps.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _card(
              context,
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  '${index + 1}. $step',
                  style: theme.textTheme.bodyLarge,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class FaqPage extends StatelessWidget {
  const FaqPage({super.key});

  static const questions = [
    (
      'Mesajım saklanıyor mu?',
      'Hayır. Ham mesaj, görsel ve ses saklanmaz; yalnızca özet tutulur.',
    ),
    (
      'Yakınlarım mesajımı görür mü?',
      'Hayır. Onay verirseniz yalnızca uyarının özetini görürler.',
    ),
    (
      'Uyarı paylaşımını nasıl durdururum?',
      'WhatsApp’ta TruSend sohbetine KAPAT yazın.',
    ),
    (
      '“Bilinen tehdit bulunamadı” ne demek?',
      'Mesajın zararsız olduğu anlamına gelmez. Para, bağlantı ya da kod '
          'isteniyorsa kişiyi bildiğiniz numaradan arayın.',
    ),
    (
      'Aramalarım kaydediliyor mu?',
      'Hayır. Arama kontrolü yalnızca arayan numaraya bakar; arama '
          'kaydedilmez ve engellenmez.',
    ),
    (
      'Uygulama benim yerime işlem yapar mı?',
      'Hayır. Para göndermez, aramayı açmaz ya da reddetmez.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return StepPage(
      title: 'Sık sorulan sorular',
      children: [
        for (final (question, answer) in questions)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _card(
              context,
              ExpansionTile(
                shape: const Border(),
                title: Text(
                  question,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                children: [Text(answer, style: theme.textTheme.bodyLarge)],
              ),
            ),
          ),
      ],
    );
  }
}

class SupportPage extends StatelessWidget {
  const SupportPage({super.key});

  // Gerçek iletişim bilgisi derlemede verilir; verilmezse örnek gösterilir.
  static const _email = String.fromEnvironment('KALKAN_SUPPORT_EMAIL');
  static const _phone = String.fromEnvironment('KALKAN_SUPPORT_PHONE');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isSample = _email.isEmpty && _phone.isEmpty;
    final email = isSample ? 'destek@kalkan.example' : _email;
    final phone = isSample ? '0850 000 00 00' : _phone;

    Widget contact(IconData icon, String label, String value) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: _card(
        context,
        ListTile(
          contentPadding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
          leading: Icon(icon, color: theme.colorScheme.primary),
          title: Text(label, style: theme.textTheme.bodyMedium),
          subtitle: Text(value, style: theme.textTheme.bodyLarge),
          trailing: IconButton(
            tooltip: '$label: kopyala',
            icon: const Icon(Icons.copy_rounded),
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              await Clipboard.setData(ClipboardData(text: value));
              messenger.showSnackBar(
                const SnackBar(content: Text('Kopyalandı.')),
              );
            },
          ),
        ),
      ),
    );

    return StepPage(
      title: 'Müşteri hizmetleri',
      subtitle: 'Para kaybı varsa önce bankanızı ve 112’yi arayın.',
      children: [
        if (isSample) ...[
          Text(
            'Aşağıdaki bilgiler örnektir; henüz destek hattı yok.',
            style: theme.textTheme.bodyLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (phone.isNotEmpty) contact(Icons.call_outlined, 'Telefon', phone),
        if (email.isNotEmpty) contact(Icons.mail_outline, 'E-posta', email),
      ],
    );
  }
}

class ReleaseNotesPage extends StatelessWidget {
  const ReleaseNotesPage({super.key});

  static const changes = [
    'Mesaj, ekran görüntüsü ve ses kontrolü; sesle anlatma.',
    'WhatsApp’tan kontrol adımları.',
    'Koruma grubu: roller, onay beyanı ve uyarı özetleri.',
    'Android’de gelen arama kontrolü ve uyarı ekranı.',
    'Aydınlatma metni, kullanım koşulları ve onay kayıtları.',
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return StepPage(
      title: 'Sürüm notları',
      children: [
        _card(
          context,
          Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                Text(
                  'Sürüm $appVersion, Aralık 2026',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                for (final change in changes)
                  Text('• $change', style: theme.textTheme.bodyLarge),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
