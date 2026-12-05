import 'package:flutter/material.dart';

import 'trusend_mark.dart';

class KalkanBrand extends StatelessWidget {
  const KalkanBrand({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: theme.colorScheme.primary,
            borderRadius: BorderRadius.circular(12),
          ),
          child: SizedBox.square(
            dimension: 38,
            child: Center(
              child: TrusendMark(size: 26, color: theme.colorScheme.onPrimary),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            'TruSend',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}
