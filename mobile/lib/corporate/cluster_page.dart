import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../people/event_tile.dart';
import '../widgets/step_page.dart';
import 'organization.dart';

/// Bir saldırı grubunun ayrıntısı. Çalışanın adı ve mesajın kendisi gelmez.
class ClusterPage extends StatefulWidget {
  const ClusterPage({
    super.key,
    required this.organization,
    required this.cluster,
    required this.manager,
  });

  final Organization organization;
  final AttackCluster cluster;

  /// “Ele aldım” diyen kişinin adı.
  final String manager;

  @override
  State<ClusterPage> createState() => _ClusterPageState();
}

class _ClusterPageState extends State<ClusterPage> {
  Future<void> _copyAddress(String address) async {
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: address));
    messenger.showSnackBar(const SnackBar(content: Text('Kopyalandı.')));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final cluster = widget.cluster;
    final style = eventStyle(cluster.level);

    Widget section(String label, Widget body) => Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 4,
        children: [
          Semantics(
            header: true,
            child: Text(
              label,
              style: theme.textTheme.titleSmall?.copyWith(
                color: colors.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          body,
        ],
      ),
    );
    Widget text(String value) => Text(value, style: theme.textTheme.bodyLarge);

    return StepPage(
      title: cluster.level.label,
      subtitle: 'Saldırı grubu',
      children: [
        Material(
          color: style.background,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                Icon(style.icon, color: style.foreground, size: 32),
                Expanded(
                  child: Text(
                    cluster.title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: style.foreground,
                      fontWeight: FontWeight.w700,
                      fontSize: 19,
                    ),
                  ),
                ),
              ],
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
              spacing: 16,
              children: [
                Text(
                  '${cluster.employees}',
                  style: theme.textTheme.displaySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: style.foreground,
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Text(
                        'çalışana aynı mesaj geldi',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'İlk bildirim: ${eventTime(cluster.firstSeen)}\n'
                        'Son bildirim: ${eventTime(cluster.lastSeen)}',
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
        section('Ne görüldü', text(cluster.summary)),
        section('Hangi yoldan geldi', text(cluster.channels.join(', '))),
        if (cluster.address case final address?)
          section(
            'Bildirilen adres',
            Row(
              spacing: 8,
              children: [
                Expanded(
                  child: Text(
                    address,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Adresi kopyala',
                  onPressed: () => _copyAddress(address),
                  icon: const Icon(Icons.copy_rounded),
                ),
              ],
            ),
          ),
        if (cluster.ruleReason != null || cluster.modelReason != null)
          section(
            'Neden bu sonuç',
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                if (cluster.ruleReason case final reason?)
                  text('Kural kontrolü: $reason'),
                if (cluster.modelReason case final reason?)
                  text('Yapay zeka değerlendirmesi: $reason'),
              ],
            ),
          ),
        section('Ne yapmalı', text(cluster.advice)),
        const SizedBox(height: 20),
        Text(
          'Çalışanların adı ve mesajın kendisi gösterilmez, yalnızca özeti.',
          style: theme.textTheme.bodyLarge?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 18),
        if (cluster.handledBy case final by?) ...[
          Semantics(
            liveRegion: true,
            child: Text(
              'Ele alındı: $by, ${eventTime(cluster.handledAt!)}',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          TextButton(
            onPressed: () =>
                setState(() => widget.organization.reopen(cluster)),
            style: TextButton.styleFrom(minimumSize: const Size(0, 52)),
            child: const Text('Yeniden aç'),
          ),
        ] else
          FilledButton.icon(
            onPressed: () => setState(
              () =>
                  widget.organization.markHandled(cluster, by: widget.manager),
            ),
            icon: const Icon(Icons.task_alt_rounded),
            label: const Text('Ele aldım'),
          ),
      ],
    );
  }
}
