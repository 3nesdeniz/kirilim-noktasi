import 'package:flutter/material.dart';

import '../account/account.dart';
import '../api/live_poll.dart';
import '../widgets/step_page.dart';
import 'add_people_page.dart';
import 'event_list.dart';
import 'event_tile.dart';
import 'person_page.dart';

/// Kişilerim: önce siz, sonra grubun diğer kişileri.
class PeoplePage extends StatefulWidget {
  const PeoplePage({super.key, required this.account, required this.viewer});

  final Account account;
  final String viewer;

  @override
  State<PeoplePage> createState() => _PeoplePageState();
}

class _PeoplePageState extends State<PeoplePage> {
  Future<void> _open(Widget page) async {
    await Navigator.of(context)
        .push<void>(MaterialPageRoute(builder: (_) => page));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) =>
      LivePoll(account: widget.account, builder: _content);

  Widget _content(BuildContext context) {
    final account = widget.account;
    final viewer = widget.viewer;
    final phones = [
      viewer,
      if (account.phone != viewer) account.phone,
      for (final person in account.people)
        if (person.phone != viewer) person.phone,
    ];

    return StepPage(
      title: 'Kişilerim',
      children: [
        for (final phone in phones)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _PersonRow(
              account: account,
              phone: phone,
              isSelf: phone == viewer,
              onTap: () => _open(
                PersonPage(account: account, viewer: viewer, phone: phone),
              ),
            ),
          ),
        const SizedBox(height: 6),
        if (account.canManagePeople(viewer))
          FilledButton.icon(
            onPressed: () => _open(
              AddPeoplePage(
                account: account,
                viewer: viewer,
                onDone: (context) => Navigator.of(context).pop(),
              ),
            ),
            icon: const Icon(Icons.person_add_alt_rounded),
            label: const Text('Kişi ekle'),
          ),
        const SizedBox(height: 8),
        TextButton.icon(
          onPressed: () => _open(EventsPage(account: account, viewer: viewer)),
          style: TextButton.styleFrom(minimumSize: const Size(0, 52)),
          icon: const Icon(Icons.history_rounded),
          label: const Text('Tüm olaylar'),
        ),
      ],
    );
  }
}

class _PersonRow extends StatelessWidget {
  const _PersonRow({
    required this.account,
    required this.phone,
    required this.isSelf,
    required this.onTap,
  });

  final Account account;
  final String phone;
  final bool isSelf;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final name = account.nameOf(phone);
    final role = account.roleOf(phone);
    final person = account.personWith(phone);
    final alerts = account.openAlerts
        .where((event) => event.phone == phone)
        .toList();
    final worst = alerts.any((event) => event.level == AlertLevel.high)
        ? AlertLevel.high
        : alerts.firstOrNull?.level;
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: colors.onSurfaceVariant,
      fontSize: 15,
    );

    return Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              spacing: 14,
              children: [
                ExcludeSemantics(
                  child: CircleAvatar(
                    radius: 24,
                    backgroundColor: colors.surfaceContainer,
                    foregroundColor: colors.primary,
                    child: Text(
                      name.characters.first,
                      textScaler: TextScaler.noScaling,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Text(
                        isSelf ? '$name (siz)' : name,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontSize: 18,
                        ),
                      ),
                      Text(role.label, style: muted),
                      if (role == Role.protectedPerson &&
                          person?.approved == false)
                        Text('Onay bekleniyor', style: muted),
                      if (worst != null)
                        Row(
                          spacing: 6,
                          children: [
                            Icon(
                              eventStyle(worst).icon,
                              size: 18,
                              color: eventStyle(worst).foreground,
                            ),
                            Flexible(
                              child: Text(
                                '${alerts.length} açık uyarı',
                                style: muted?.copyWith(
                                  color: eventStyle(worst).foreground,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: colors.primary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
