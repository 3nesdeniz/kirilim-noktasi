import 'package:flutter/material.dart';

import '../account/account.dart';
import '../account/phone.dart';
import '../widgets/step_page.dart';
import 'event_list.dart';

/// Bir kişinin rolü, durumu ve olayları.
class PersonPage extends StatefulWidget {
  const PersonPage({
    super.key,
    required this.account,
    required this.viewer,
    required this.phone,
  });

  final Account account;
  final String viewer;
  final String phone;

  @override
  State<PersonPage> createState() => _PersonPageState();
}

class _PersonPageState extends State<PersonPage> {
  Future<bool> _confirm({
    required String title,
    required String body,
    required String action,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(title),
        content: Text(body, style: Theme.of(context).textTheme.bodyLarge),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Vazgeç'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(action),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  Future<void> _changeRole(Person person) async {
    final toAdmin = person.role != Role.admin;
    final name = person.displayName;
    final confirmed = await _confirm(
      title: toAdmin
          ? '$name yönetici yapılsın mı?'
          : '$name korunan kişi olsun mu?',
      body: toAdmin
          ? 'Kişi ekleyip çıkarabilir ve uyarı özetlerini görebilir; rol '
                'veremez. Korunan kişiler onaylamadan uyarıları ona '
                'gönderilmez. Uygulamayı kurması gerekir.'
          : 'Artık kişi ekleyemez ve uyarıları göremez. Mesajlarının özeti '
                'için ayrıca onayı gerekir.',
      action: toAdmin ? 'Yönetici yap' : 'Korunan kişi yap',
    );
    if (!confirmed || !mounted) return;
    setState(
      () => widget.account.setRole(
        person,
        toAdmin ? Role.admin : Role.protectedPerson,
        by: widget.viewer,
      ),
    );
  }

  Future<void> _remove(Person person) async {
    final confirmed = await _confirm(
      title: '${person.displayName} gruptan çıkarılsın mı?',
      body: 'Uyarı özetleri silinir ve ondan artık uyarı gelmez.',
      action: 'Gruptan çıkar',
    );
    if (!confirmed || !mounted) return;
    widget.account.removePerson(person, by: widget.viewer);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final account = widget.account;
    final person = account.personWith(widget.phone);
    final role = account.roleOf(widget.phone);
    final isSelf = widget.phone == widget.viewer;
    final events = account.events
        .where(
          (event) =>
              event.phone == widget.phone || event.actorPhone == widget.phone,
        )
        .toList();

    return StepPage(
      title: isSelf
          ? '${account.nameOf(widget.phone)} (siz)'
          : account.nameOf(widget.phone),
      subtitle: formatPhone(widget.phone),
      children: [
        Material(
          color: colors.surface,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 6,
              children: [
                Text(
                  'Rol: ${role.label}',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontSize: 19,
                  ),
                ),
                Text(role.description, style: theme.textTheme.bodyLarge),
                if (role == Role.protectedPerson && person != null)
                  Text(
                    person.approved
                        ? 'Onay verdi.'
                        : 'Davet henüz gönderilmedi.',
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                if (role == Role.founder)
                  Text(
                    'Paket: ${account.plan.label}',
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (person != null && account.canChangeRoles(widget.viewer)) ...[
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () => _changeRole(person),
            child: Text(
              person.role == Role.admin ? 'Korunan kişi yap' : 'Yönetici yap',
              textAlign: TextAlign.center,
            ),
          ),
        ],
        const SizedBox(height: 24),
        Semantics(
          header: true,
          child: Text(
            'Olaylar',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: 10),
        EventList(
          account: account,
          viewer: widget.viewer,
          events: events,
          onChanged: () => setState(() {}),
        ),
        if (person != null &&
            !isSelf &&
            account.canRemove(widget.viewer, person)) ...[
          const SizedBox(height: 16),
          TextButton(
            onPressed: () => _remove(person),
            style: TextButton.styleFrom(
              foregroundColor: colors.error,
              minimumSize: const Size(0, 52),
            ),
            child: const Text('Gruptan çıkar'),
          ),
        ],
      ],
    );
  }
}
