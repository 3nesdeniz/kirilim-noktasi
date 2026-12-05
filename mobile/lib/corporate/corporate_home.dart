import 'dart:async';

import 'package:flutter/material.dart';

import '../account/account.dart';
import '../api/session.dart';
import '../check/check_page.dart';
import '../home/all_features.dart';
import '../home/home_hero.dart';
import '../home/home_status.dart';
import '../people/event_tile.dart';
import '../profile/profile_tab.dart';
import '../theme/kalkan_theme.dart';
import '../welcome/welcome_page.dart';
import 'cluster_page.dart';
import 'organization.dart';

/// Kurumsal hesabın ana ekranı: açık saldırı grupları ve katılım.
class CorporateHome extends StatefulWidget {
  const CorporateHome({
    super.key,
    required this.accounts,
    required this.account,
  });

  final AccountStore accounts;
  final Account account;

  @override
  State<CorporateHome> createState() => _CorporateHomeState();
}

class _CorporateHomeState extends State<CorporateHome> {
  int _tab = 0;

  Account get _account => widget.account;
  Organization get _organization => _account.organization!;

  Future<void> _open(Widget page) async {
    await Navigator.of(context)
        .push<void>(MaterialPageRoute(builder: (_) => page));
    if (mounted) setState(() {});
  }

  void _openCluster(AttackCluster cluster) => _open(
    ClusterPage(
      organization: _organization,
      cluster: cluster,
      manager: _account.name,
    ),
  );

  void _signOut() {
    final accounts = widget.accounts;
    unawaited(endSession(context));
    Navigator.of(context).pushAndRemoveUntil<void>(
      MaterialPageRoute(builder: (_) => WelcomePage(accounts: accounts)),
      (_) => false,
    );
  }

  void _delete() {
    widget.accounts.delete(_account.phone);
    _signOut();
  }

  void _runAction(StatusAction action) {
    switch (action) {
      case StatusAction.showCluster:
        final open = _organization.open;
        if (open.isNotEmpty) _openCluster(open.first);
      case StatusAction.checkMessage:
        _open(const CheckPage());
      default:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      body: switch (_tab) {
        0 => _buildPanel(),
        _ => ProfileTab(
          account: _account,
          viewer: _account.phone,
          onOpen: _open,
          onSignOut: _signOut,
          onDelete: _delete,
        ),
      },
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        backgroundColor: colors.surface,
        indicatorColor: colors.surfaceContainer,
        onDestinationSelected: (index) => setState(() => _tab = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.space_dashboard_outlined),
            selectedIcon: Icon(Icons.space_dashboard_rounded),
            label: 'Panel',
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

  Widget _buildPanel() {
    final theme = Theme.of(context);
    final organization = _organization;
    final open = organization.open;
    final handled = organization.handled;
    final status = HomeStatus.corporate(organization);

    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 432),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              HomeHero(
                title: organization.name,
                status: status,
                alertCount: open.length,
                hasHighRisk: open.any((c) => c.level == AlertLevel.high),
                onAlerts: () => _runAction(StatusAction.showCluster),
                onAction: () => _runAction(status.action),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Stats(
                      open: open.length,
                      handled: handled.length,
                      joined: organization.joined,
                    ),
                    const SizedBox(height: 24),
                    const SectionTitle('Saldırı grupları'),
                    const SizedBox(height: 10),
                    if (open.isEmpty)
                      _EmptyCard(
                        text: organization.clusters.isEmpty
                            ? 'Burada henüz saldırı grubu yok.'
                            : 'Açık saldırı grubu yok.',
                      )
                    else
                      Column(
                        spacing: 10,
                        children: [
                          for (final cluster in open)
                            ClusterTile(
                              cluster: cluster,
                              onTap: () => _openCluster(cluster),
                            ),
                        ],
                      ),
                    if (handled.isNotEmpty) ...[
                      const SizedBox(height: 24),
                      const SectionTitle('Ele alınanlar'),
                      const SizedBox(height: 10),
                      Column(
                        spacing: 10,
                        children: [
                          for (final cluster in handled)
                            ClusterTile(
                              cluster: cluster,
                              onTap: () => _openCluster(cluster),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 24),
                    FeatureCard(
                      features: [
                        Feature(
                          icon: Icons.manage_search_rounded,
                          title: 'Mesaj kontrol et',
                          description: 'Mesaj, ekran görüntüsü ya da ses',
                          onTap: () => _open(const CheckPage()),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _HowEmployeesReport(organization: organization),
                    const SizedBox(height: 4),
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        'Kurum büyüklüğü: ${organization.range.label}',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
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
}

class _Stats extends StatelessWidget {
  const _Stats({
    required this.open,
    required this.handled,
    required this.joined,
  });

  final int open;
  final int handled;
  final int joined;

  @override
  Widget build(BuildContext context) {
    final cards = [
      _Stat(value: '$open', label: 'Açık grup'),
      _Stat(value: '$handled', label: 'Ele alınan'),
      _Stat(value: '$joined', label: 'Katılan çalışan'),
    ];
    final large = MediaQuery.textScalerOf(context).scale(16) > 21;
    return large
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: cards,
          )
        : IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [for (final card in cards) Expanded(child: card)],
            ),
          );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 2,
          children: [
            Text(
              value,
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontSize: 15,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Text(text, style: theme.textTheme.bodyLarge),
      ),
    );
  }
}

/// Bir saldırı grubunun satırı. Ele alınanlar sönük görünür.
class ClusterTile extends StatelessWidget {
  const ClusterTile({super.key, required this.cluster, required this.onTap});

  final AttackCluster cluster;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final open = cluster.isOpen;
    final style = open ? eventStyle(cluster.level) : eventStyle(null);

    return Material(
      color: style.background,
      borderRadius: BorderRadius.circular(18),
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
                Icon(
                  open ? style.icon : Icons.task_alt_rounded,
                  color: open ? style.foreground : colors.onSurfaceVariant,
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 4,
                    children: [
                      Text(
                        open ? cluster.level.label : 'Ele alındı',
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: open
                              ? style.foreground
                              : colors.onSurfaceVariant,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(cluster.title, style: theme.textTheme.bodyLarge),
                      Text(
                        '${cluster.employees} çalışana geldi · '
                        'Son: ${eventTime(cluster.lastSeen)}',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: open ? style.foreground : colors.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Çalışanlar bildirimi nasıl yapar ve kurum neyi görür.
class _HowEmployeesReport extends StatelessWidget {
  const _HowEmployeesReport({required this.organization});

  final Organization organization;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: KalkanColors.noKnownThreat.background,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            Text(
              'Çalışanlar nasıl bildirir?',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: KalkanColors.noKnownThreat.foreground,
              ),
            ),
            Text(
              'Çalışan, şüpheli mesajın ya da e-postanın ekran görüntüsünü '
              'kurumun TruSend kanalına iletir. Benzer olanlar tek grupta '
              'toplanır.',
              style: theme.textTheme.bodyLarge,
            ),
            Text(
              'Siz yalnızca aynı saldırının kaç çalışana geldiğini görürsünüz. '
              'Çalışanın adı ve mesajın kendisi size gösterilmez.',
              style: theme.textTheme.bodyLarge?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
