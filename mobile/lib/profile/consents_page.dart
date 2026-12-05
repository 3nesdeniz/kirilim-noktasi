import 'package:flutter/material.dart';

import '../account/account.dart';
import '../people/event_tile.dart';
import '../widgets/step_page.dart';
import 'document_page.dart';

/// Onaylanan metinler ve kişi eklerken verilen beyanlar.
class ConsentsPage extends StatelessWidget {
  const ConsentsPage({super.key, required this.account, required this.viewer});

  final Account account;
  final String viewer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
      fontSize: 15,
    );
    // Onaylar kişiye özeldir; kurucunun metin onayı yöneticiye ait değildir.
    final agreements = viewer == account.phone
        ? account.agreements
        : const <Agreement>[];

    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Semantics(
        header: true,
        child: Text(
          text,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );

    Widget row(String title, List<String> lines, {VoidCallback? onTap}) =>
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Material(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(16),
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              onTap: onTap,
              title: Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Text(lines.join('\n'), style: muted),
              trailing: onTap == null
                  ? null
                  : const Icon(Icons.chevron_right_rounded),
            ),
          ),
        );

    return StepPage(
      title: 'Onaylarım',
      children: [
        heading('Metinler'),
        if (agreements.isEmpty)
          Text('Kayıtlı onay yok.', style: theme.textTheme.bodyLarge),
        for (final agreement in agreements)
          row(
            agreement.title,
            [
              '${agreement.action}: ${eventTime(agreement.when)}',
              agreement.version,
            ],
            onTap: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => agreement.title.startsWith('Aydınlatma')
                    ? const DocumentPage.notice()
                    : const DocumentPage.terms(),
              ),
            ),
          ),
        const SizedBox(height: 14),
        heading('Kişi ekleme beyanları'),
        if (account.declarations.isEmpty)
          Text('Henüz beyan yok.', style: theme.textTheme.bodyLarge),
        for (final declaration in account.declarations.reversed)
          row('${declaration.name} için beyan', [
            '+90 ••• ••• •• ${declaration.phone.substring(8)}',
            '${declaration.by}, ${eventTime(declaration.when)}',
          ]),
      ],
    );
  }
}
