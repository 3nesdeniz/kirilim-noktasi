import 'package:flutter/material.dart';

import '../account/account.dart';
import '../api/group_actions.dart';
import '../check/check_scope.dart';
import '../widgets/step_page.dart';
import 'event_tile.dart';

/// Bir olayın ayrıntısı. Yalnızca özet gösterir; mesajın kendisi gelmez.
class EventPage extends StatefulWidget {
  const EventPage({
    super.key,
    required this.account,
    required this.viewer,
    required this.event,
  });

  final Account account;
  final String viewer;
  final GroupEvent event;

  @override
  State<EventPage> createState() => _EventPageState();
}

class _EventPageState extends State<EventPage> {
  bool _busy = false;

  Future<void> _markRead() async {
    widget.account.acknowledge(widget.event);
    setState(() {});
    await CheckScope.of(context).readStore
        .save(widget.viewer, widget.account.acknowledged);
  }

  Future<void> _markCalling() async {
    final actions = GroupActions.of(context, widget.account);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await actions.markCalling(widget.event, by: widget.viewer);
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(errorMessage(error))));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyLarge?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final event = widget.event;
    final style = eventStyle(event.level);

    Widget section(String label, String text) => Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 2,
        children: [
          Text(
            label,
            style: theme.textTheme.titleSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(text, style: theme.textTheme.bodyLarge),
        ],
      ),
    );

    return StepPage(
      title: event.level?.label ?? 'Grup kaydı',
      subtitle: '${event.who}, ${eventTime(event.when)}',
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
                    event.title,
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
        if (event.detail case final detail?) section('Ayrıntı', detail),
        if (event.actor case final actor?) section('Yapan', actor),
        if (event.advice case final advice?) section('Ne yapmalı', advice),
        if (event.level != null) ...[
          const SizedBox(height: 18),
          Text('Mesajın kendisi gösterilmez, yalnızca özeti.', style: muted),
          const SizedBox(height: 18),
          if (event.calledBy case final caller?)
            Semantics(
              liveRegion: true,
              child: Text(
                'ARIYOR: $caller, ${eventTime(event.calledAt!)}',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            )
          else
            FilledButton.icon(
              onPressed: _busy ? null : _markCalling,
              icon: const Icon(Icons.call_rounded),
              label: const Text('ARIYOR'),
            ),
          // Aranmadan da "okudum" denebilir: ana sayfa kırmızı kalmasın.
          if (event.calledBy == null && !widget.account.isAcknowledged(event))
            OutlinedButton.icon(
              onPressed: _markRead,
              icon: const Icon(Icons.done_rounded),
              label: const Text('Okudum'),
            )
          else if (event.calledBy == null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('Okundu olarak işaretlendi.', style: muted),
            ),
        ],
      ],
    );
  }
}
