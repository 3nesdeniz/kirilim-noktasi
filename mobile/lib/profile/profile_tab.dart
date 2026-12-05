import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../account/account.dart';
import '../account/phone.dart';
import '../app_version.dart';
import '../calls/call_check_page.dart';
import '../webguard/web_guard_page.dart';
import '../home/all_features.dart';
import '../widgets/confirm_dialog.dart';
import 'account_pages.dart';
import 'consents_page.dart';
import 'document_page.dart';
import 'help_pages.dart';

/// Profil: hesap, abonelik, ayarlar, destek, sözleşmeler.
class ProfileTab extends StatelessWidget {
  const ProfileTab({
    super.key,
    required this.account,
    required this.viewer,
    required this.onOpen,
    required this.onSignOut,
    required this.onDelete,
  });

  final Account account;
  final String viewer;
  final ValueChanged<Widget> onOpen;
  final VoidCallback onSignOut;

  /// Kurucu için hesabı siler, yönetici için gruptan ayrılır.
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isFounder = account.roleOf(viewer) == Role.founder;
    final isCorporate = account.isCorporate;
    final name = account.nameOf(viewer);

    Widget section(String title, List<Feature> features) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 24),
        SectionTitle(title),
        const SizedBox(height: 10),
        FeatureCard(features: features),
      ],
    );

    Feature link(IconData icon, String title, String description, Widget to) =>
        Feature(
          icon: icon,
          title: title,
          description: description,
          onTap: () => onOpen(to),
        );

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 432),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    'Profil',
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Material(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(20),
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Row(
                      spacing: 14,
                      children: [
                        ExcludeSemantics(
                          child: CircleAvatar(
                            radius: 28,
                            backgroundColor: colors.primary,
                            foregroundColor: colors.onPrimary,
                            child: Text(
                              name.characters.first,
                              textScaler: TextScaler.noScaling,
                              style: const TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 2,
                            children: [
                              Text(
                                name,
                                style: theme.textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                formatPhone(viewer),
                                style: theme.textTheme.bodyLarge,
                              ),
                              Text(
                                isCorporate
                                    ? 'Kurum yöneticisi'
                                    : account.roleOf(viewer).label,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                const SectionTitle('Abonelik'),
                const SizedBox(height: 10),
                _Subscription(
                  account: account,
                  // Kurumsal hesap pakete bağlıdır; paket değiştirilemez.
                  onChange: isFounder && !isCorporate
                      ? () => onOpen(
                          ChangePlanPage(account: account, viewer: viewer),
                        )
                      : null,
                ),
                section('Hesap ayarları', [
                  link(
                    Icons.badge_outlined,
                    'Adınız',
                    name,
                    EditNamePage(account: account, viewer: viewer),
                  ),
                  if (defaultTargetPlatform == TargetPlatform.android)
                    link(
                      Icons.phone_in_talk_outlined,
                      'Arama kontrolü',
                      'Gelen arama uyarısı ayarları',
                      const CallCheckPage(),
                    ),
                  if (defaultTargetPlatform == TargetPlatform.android)
                    link(
                      Icons.language_rounded,
                      'Web koruması',
                      'Zararlı adres açılırsa uyarır',
                      const WebGuardPage(),
                    ),
                ]),
                section('Yardım ve destek', [
                  link(
                    Icons.warning_amber_rounded,
                    'Dolandırıldıysanız',
                    'Hemen yapılacaklar',
                    const ScamHelpPage(),
                  ),
                  link(
                    Icons.help_outline_rounded,
                    'Sık sorulan sorular',
                    'Kısa cevaplar',
                    const FaqPage(),
                  ),
                  link(
                    Icons.support_agent_rounded,
                    'Müşteri hizmetleri',
                    'Bize ulaşın',
                    const SupportPage(),
                  ),
                ]),
                section('Sözleşmeler ve gizlilik', [
                  link(
                    Icons.privacy_tip_outlined,
                    'Aydınlatma metni',
                    'Verileriniz nasıl işlenir',
                    const DocumentPage.notice(),
                  ),
                  link(
                    Icons.description_outlined,
                    'Kullanım koşulları',
                    'Hizmetin kuralları',
                    const DocumentPage.terms(),
                  ),
                  link(
                    Icons.task_alt_rounded,
                    'Onaylarım',
                    'Onaylanan metinler ve beyanlar',
                    ConsentsPage(account: account, viewer: viewer),
                  ),
                ]),
                section('Uygulama', [
                  link(
                    Icons.new_releases_outlined,
                    'Sürüm notları',
                    'Sürüm $appVersion',
                    const ReleaseNotesPage(),
                  ),
                  Feature(
                    icon: Icons.code_rounded,
                    title: 'Açık kaynak lisansları',
                    description: 'Kullanılan kütüphaneler',
                    onTap: () => showLicensePage(
                      context: context,
                      applicationName: 'Dolandırıcılık Kalkanı',
                      applicationVersion: appVersion,
                    ),
                  ),
                ]),
                const SizedBox(height: 24),
                OutlinedButton.icon(
                  onPressed: onSignOut,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 54),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.logout_rounded),
                  label: const Text('Çıkış yap'),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () async {
                    final confirmed = await confirm(
                      context,
                      title: isFounder
                          ? 'Hesabınız silinsin mi?'
                          : 'Gruptan ayrılmak istiyor musunuz?',
                      body: isCorporate
                          ? 'Hesabınız ve kurumunuzun tüm saldırı grupları '
                                'silinir. Geri alınamaz.'
                          : isFounder
                          ? 'Hesabınız ve grubunuzun tüm kayıtları silinir. '
                                'Geri alınamaz.'
                          : 'Artık bu grubun uyarılarını göremezsiniz.',
                      action: isFounder ? 'Hesabı sil' : 'Gruptan ayrıl',
                    );
                    if (confirmed) onDelete();
                  },
                  style: TextButton.styleFrom(
                    foregroundColor: colors.error,
                    minimumSize: const Size(0, 52),
                  ),
                  child: Text(isFounder ? 'Hesabımı sil' : 'Gruptan ayrıl'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Subscription extends StatelessWidget {
  const _Subscription({required this.account, this.onChange});

  final Account account;

  /// Yalnızca kurucu değiştirebilir.
  final VoidCallback? onChange;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final limit = account.plan.personLimit;
    final count = account.protectedCount;
    final organization = account.organization;

    return Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Text(
              'Paketiniz: ${account.plan.label}',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                fontSize: 19,
              ),
            ),
            if (organization != null) ...[
              Text(organization.name, style: theme.textTheme.bodyLarge),
              Text(
                '${organization.range.label} · '
                'Katılan çalışan: ${organization.joined}',
                style: theme.textTheme.bodyLarge,
              ),
            ] else
              Text(
                limit == null
                    ? '$count korunan kişi'
                    : '$count / $limit korunan kişi',
                style: theme.textTheme.bodyLarge,
              ),
            if (limit != null && organization == null)
              ExcludeSemantics(
                child: LinearProgressIndicator(
                  value: (count / limit).clamp(0, 1),
                  minHeight: 8,
                  borderRadius: BorderRadius.circular(4),
                  backgroundColor: colors.surfaceContainer,
                ),
              ),
            Text(
              'Şimdi ödeme alınmaz.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            if (onChange != null)
              FilledButton(
                onPressed: onChange,
                child: const Text('Paketi değiştir'),
              ),
          ],
        ),
      ),
    );
  }
}
