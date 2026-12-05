import 'package:flutter/material.dart';

import '../account/documents.dart';
import '../widgets/step_page.dart';

/// Aydınlatma metni ve kullanım koşulları. Taslak olduğu en üstte yazar.
class DocumentPage extends StatelessWidget {
  const DocumentPage({super.key, required this.title, required this.sections});

  const DocumentPage.notice({super.key})
    : title = noticeTitle,
      sections = noticeSections;

  const DocumentPage.terms({super.key})
    : title = termsTitle,
      sections = termsSections;

  final String title;
  final List<DocumentSection> sections;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return StepPage(
      title: title,
      subtitle: '$documentsVersion. Hukuki incelemeden geçmedi.',
      children: [
        for (final (heading, paragraphs) in sections) ...[
          Semantics(
            header: true,
            child: Text(
              heading,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                fontSize: 19,
              ),
            ),
          ),
          for (final paragraph in paragraphs)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(paragraph, style: theme.textTheme.bodyLarge),
            ),
          const SizedBox(height: 20),
        ],
      ],
    );
  }
}
