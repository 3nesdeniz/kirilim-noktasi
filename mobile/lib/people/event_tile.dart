import 'package:flutter/material.dart';

import '../account/account.dart';
import '../theme/kalkan_theme.dart';

const _months = [
  'Ocak',
  'Şubat',
  'Mart',
  'Nisan',
  'Mayıs',
  'Haziran',
  'Temmuz',
  'Ağustos',
  'Eylül',
  'Ekim',
  'Kasım',
  'Aralık',
];

/// “Bugün 10:42”, “Dün 18:05”, “3 Aralık 09:00”
String eventTime(DateTime time, {DateTime? now}) {
  String two(int value) => value.toString().padLeft(2, '0');
  final clock = '${two(time.hour)}:${two(time.minute)}';
  final days = DateUtils.dateOnly(now ?? DateTime.now())
      .difference(DateUtils.dateOnly(time))
      .inDays;
  return switch (days) {
    0 => 'Bugün $clock',
    1 => 'Dün $clock',
    _ => '${time.day} ${_months[time.month - 1]} $clock',
  };
}

/// Seviye renkle birlikte simge ve yazıyla da anlatılır.
({Color foreground, Color background, IconData icon}) eventStyle(
  AlertLevel? level,
) => switch (level) {
  AlertLevel.high => (
    foreground: KalkanColors.highRisk.foreground,
    background: KalkanColors.highRisk.background,
    icon: Icons.warning_amber_rounded,
  ),
  AlertLevel.suspicious => (
    foreground: KalkanColors.suspicious.foreground,
    background: KalkanColors.suspicious.background,
    icon: Icons.priority_high_rounded,
  ),
  null => (
    foreground: KalkanColors.navy,
    background: KalkanColors.surface,
    icon: Icons.history_rounded,
  ),
};

class EventTile extends StatelessWidget {
  const EventTile({super.key, required this.event, required this.onTap});

  final GroupEvent event;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = eventStyle(event.level);
    final level = event.level;

    return Material(
      color: style.background,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                Icon(style.icon, color: style.foreground),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 4,
                    children: [
                      Text(
                        level == null
                            ? event.who
                            : '${level.label}: ${event.who}',
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: style.foreground,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(event.title, style: theme.textTheme.bodyLarge),
                      Text(
                        event.calledBy == null
                            ? eventTime(event.when)
                            : '${eventTime(event.when)}, arandı',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: style.foreground),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
