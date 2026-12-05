import 'package:flutter/material.dart';

import '../account/account.dart';
import '../widgets/step_page.dart';
import 'event_page.dart';
import 'event_tile.dart';

/// Dokununca ayrıntısı açılan olay satırları.
class EventList extends StatefulWidget {
  const EventList({
    super.key,
    required this.account,
    required this.viewer,
    required this.events,
    this.onChanged,
  });

  final Account account;
  final String viewer;
  final List<GroupEvent> events;
  final VoidCallback? onChanged;

  @override
  State<EventList> createState() => _EventListState();
}

class _EventListState extends State<EventList> {
  Future<void> _open(GroupEvent event) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => EventPage(
          account: widget.account,
          viewer: widget.viewer,
          event: event,
        ),
      ),
    );
    if (!mounted) return;
    setState(() {});
    widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.events.isEmpty) {
      return Text(
        'Henüz kayıt yok.',
        style: Theme.of(context).textTheme.bodyLarge,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        for (final event in widget.events)
          EventTile(event: event, onTap: () => _open(event)),
      ],
    );
  }
}

class EventsPage extends StatelessWidget {
  const EventsPage({super.key, required this.account, required this.viewer});

  final Account account;
  final String viewer;

  @override
  Widget build(BuildContext context) {
    return StepPage(
      title: 'Tüm olaylar',
      children: [
        EventList(account: account, viewer: viewer, events: account.events),
      ],
    );
  }
}
