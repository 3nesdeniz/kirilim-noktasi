import 'package:flutter/material.dart';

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
            child: Icon(
              Icons.shield_outlined,
              color: theme.colorScheme.onPrimary,
              size: 23,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            'Dolandırıcılık Kalkanı',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}
