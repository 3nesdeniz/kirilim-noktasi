import 'package:flutter/material.dart';

import '../account/account.dart';
import '../people/add_people_page.dart';
import '../theme/kalkan_theme.dart';
import 'home_hero.dart';
import 'home_status.dart';

enum _Info {
  messageCheck('Mesaj kontrolü', [
    '1. WhatsApp’ta mesaja basılı tutun ve İlet’e dokunun.',
    '2. Kalkan sohbetini seçin. Sonucu aynı sohbette okuyun.',
    'Para, bağlantı veya kod istenirse acele etmeyin.',
  ]),
  alerts('Uyarılar', [
    'Henüz paylaşılan uyarı yok.',
    'Sizinle bir uyarı paylaşıldığında özetini burada görürsünüz.',
  ]);

  const _Info(this.title, this.lines);

  final String title;
  final List<String> lines;
}

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.account});

  final Account account;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _tab = 0;

  // Şimdilik yalnızca ekranda tutulur; anlık bildirim henüz bağlı değil.
  bool _alertNotifications = false;

  void _show(_Info info) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _InfoSheet(info: info),
    );
  }

  void _showAlerts() {
    final alerts = widget.account.alerts;
    if (alerts.isEmpty) return _show(_Info.alerts);

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _AlertsSheet(alerts: alerts),
    );
  }

  void _runStatusAction(StatusAction action) {
    switch (action) {
      case StatusAction.howTo:
        _show(_Info.messageCheck);
      case StatusAction.addPerson || StatusAction.showPeople:
        _addPeople();
      case StatusAction.showAlerts:
        _showAlerts();
    }
  }

  Future<void> _addPeople() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => AddPeoplePage(
          account: widget.account,
          onDone: (context) => Navigator.of(context).pop(),
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      body: switch (_tab) {
        0 => _buildHome(),
        1 => const _ComingNext(title: 'Tüm özellikler'),
        _ => const _ComingNext(title: 'Profil'),
      },
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        backgroundColor: colors.surface,
        indicatorColor: colors.surfaceContainer,
        onDestinationSelected: (index) => setState(() => _tab = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.shield_outlined),
            selectedIcon: Icon(Icons.shield_rounded),
            label: 'Ana sayfa',
          ),
          NavigationDestination(
            icon: Icon(Icons.grid_view_outlined),
            selectedIcon: Icon(Icons.grid_view_rounded),
            label: 'Tüm özellikler',
          ),
          NavigationDestination(
            icon: Icon(Icons.account_circle_outlined),
            selectedIcon: Icon(Icons.account_circle_rounded),
            label: 'Profil',
          ),
        ],
      ),
    );
  }

  Widget _buildHome() {
    final theme = Theme.of(context);
    final account = widget.account;
    final status = HomeStatus.of(account);
    final peopleCount = account.people.length;
    final allApproved = account.people.every((person) => person.approved);

    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 432),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              HomeHero(
                status: status,
                alertCount: account.alerts.length,
                hasHighRisk: account.alerts.any(
                  (alert) => alert.level == AlertLevel.high,
                ),
                onAlerts: _showAlerts,
                onAction: () => _runStatusAction(status.action),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Semantics(
                            header: true,
                            child: Text(
                              'Hızlı işlemler',
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () => setState(() => _tab = 1),
                            child: const Text('Tüm özellikler'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    _buildQuickActions(),
                    const SizedBox(height: 12),
                    _NotificationCard(
                      enabled: _alertNotifications,
                      onChanged: (value) =>
                          setState(() => _alertNotifications = value),
                      onShowAlerts: _showAlerts,
                    ),
                    const SizedBox(height: 12),
                    _HomeCard(
                      onTap: _addPeople,
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: _CardText(
                          title: 'Koruma grubu',
                          description: peopleCount == 0
                              ? 'Henüz grup yok. Eklediğiniz kişi onay '
                                    'verirse uyarı özetlerini görürsünüz.'
                              : allApproved
                              ? '$peopleCount kişi onay verdi.'
                              : '$peopleCount kişi eklendi. Davet henüz '
                                    'gönderilmedi.',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildQuickActions() {
    final messageCheck = _ActionCard(
      icon: Icons.manage_search_rounded,
      label: 'Mesaj kontrolü',
      onTap: () => _show(_Info.messageCheck),
    );
    final addPerson = _ActionCard(
      icon: Icons.person_add_alt_rounded,
      label: 'Kişi ekle',
      onTap: _addPeople,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final twoColumns =
            constraints.maxWidth >= 300 &&
            MediaQuery.textScalerOf(context).scale(16) <= 21;
        if (!twoColumns) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [messageCheck, addPerson],
          );
        }
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              Expanded(child: messageCheck),
              Expanded(child: addPerson),
            ],
          ),
        );
      },
    );
  }
}

class _HomeCard extends StatelessWidget {
  const _HomeCard({required this.child, this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: onTap == null
          ? child
          : Semantics(
              button: true,
              child: InkWell(onTap: onTap, child: child),
            ),
    );
  }
}

class _ActionCard extends StatelessWidget {
  const _ActionCard({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _HomeCard(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 36, color: theme.colorScheme.primary),
            const SizedBox(height: 18),
            Text(
              label,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                fontSize: 17,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CardText extends StatelessWidget {
  const _CardText({required this.title, required this.description});

  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          description,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontSize: 15,
          ),
        ),
      ],
    );
  }
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({
    required this.enabled,
    required this.onChanged,
    required this.onShowAlerts,
  });

  final bool enabled;
  final ValueChanged<bool> onChanged;
  final VoidCallback onShowAlerts;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return _HomeCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MergeSemantics(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 14, 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 12,
                children: [
                  const Expanded(
                    child: _CardText(
                      title: 'Uyarı bildirimleri',
                      description:
                          'Onay veren kişiden uyarı gelince haber verir.',
                    ),
                  ),
                  Switch(value: enabled, onChanged: onChanged),
                ],
              ),
            ),
          ),
          Divider(
            height: 1,
            indent: 18,
            endIndent: 18,
            color: colors.outlineVariant,
          ),
          Semantics(
            button: true,
            child: InkWell(
              onTap: onShowAlerts,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Uyarıları gör',
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: colors.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, color: colors.primary),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoSheet extends StatelessWidget {
  const _InfoSheet({required this.info});

  final _Info info;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Semantics(
            header: true,
            child: Text(
              info.title,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          for (final line in info.lines)
            Text(line, style: theme.textTheme.bodyLarge),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Anladım'),
          ),
        ],
      ),
    );
  }
}

/// Yalnızca özet gösterir; ham mesaj uygulamaya hiç gelmez.
class _AlertsSheet extends StatelessWidget {
  const _AlertsSheet({required this.alerts});

  final List<Alert> alerts;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Semantics(
            header: true,
            child: Text(
              'Uyarılar',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          for (final alert in alerts) _AlertTile(alert: alert),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Anladım'),
          ),
        ],
      ),
    );
  }
}

class _AlertTile extends StatelessWidget {
  const _AlertTile({required this.alert});

  final Alert alert;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isHigh = alert.level == AlertLevel.high;
    final tone = isHigh ? KalkanColors.highRisk : KalkanColors.suspicious;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: tone.background,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            Icon(
              isHigh
                  ? Icons.warning_amber_rounded
                  : Icons.priority_high_rounded,
              color: tone.foreground,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  Text(
                    '${alert.level.label}: ${alert.personName}',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: tone.foreground,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(alert.summary, style: theme.textTheme.bodyLarge),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ComingNext extends StatelessWidget {
  const _ComingNext({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            spacing: 8,
            children: [
              Semantics(
                header: true,
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                'Bu sayfa henüz hazır değil.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
