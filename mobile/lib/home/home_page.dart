import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../account/account.dart';
import '../api/backend.dart';
import '../api/backend_scope.dart';
import '../api/group_actions.dart';
import '../api/session.dart';
import '../calls/call_check_page.dart';
import '../webguard/web_guard_page.dart';
import '../check/check_page.dart';
import '../check/check_scope.dart';
import '../check/photo_check_page.dart';
import '../people/add_people_page.dart';
import '../people/event_list.dart';
import '../people/event_page.dart';
import '../people/event_tile.dart';
import '../people/people_page.dart';
import '../profile/profile_tab.dart';
import '../welcome/welcome_page.dart';
import 'all_features.dart';
import 'home_hero.dart';
import 'home_status.dart';

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.accounts,
    required this.account,
    required this.viewer,
  });

  final AccountStore accounts;
  final Account account;

  /// Gruba hangi numarayla bakılıyor: kurucu ya da yönetici.
  final String viewer;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _tab = 0;

  // Şimdilik yalnızca ekranda tutulur; anlık bildirim henüz bağlı değil.
  bool _alertNotifications = false;

  /// Sunucuya bağlıyken yeni uyarılar için yoklama. Anlık bildirim yok.
  Timer? _poll;
  static const _pollEvery = Duration(seconds: 15);

  /// Ana sayfanın en son çizdiği hesap sürümü; bkz. [Account.revision].
  int _seen = 0;

  @override
  void initState() {
    super.initState();
    _seen = widget.account.revision;
  }

  bool _readLoaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_poll == null && BackendScope.maybeOf(context) != null) {
      _poll = Timer.periodic(_pollEvery, (_) => _refreshEvents());
    }
    // Daha önce okunan uyarılar telefondan gelir; bir kez yüklenir.
    if (!_readLoaded) {
      _readLoaded = true;
      CheckScope.of(context).readStore.load(widget.viewer).then((keys) {
        if (!mounted) return;
        setState(() => widget.account.acknowledged.addAll(keys));
      });
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _saveRead() =>
      CheckScope.of(context).readStore
          .save(widget.viewer, widget.account.acknowledged);

  Future<void> _refreshEvents() async {
    if (!mounted) return;
    try {
      await GroupActions.of(context, widget.account).pollEvents();
      if (mounted && widget.account.revision != _seen) {
        setState(() => _seen = widget.account.revision);
      }
    } on ApiException catch (error) {
      // Ağ kesintisi sessiz geçer; oturum bittiyse yeniden girişe dönülür.
      if (error.isUnauthorized && mounted) _signOut();
    }
  }

  Future<void> _open(Widget page) async {
    await Navigator.of(context)
        .push<void>(MaterialPageRoute(builder: (_) => page));
    if (!mounted) return;
    setState(() {});
    _refreshEvents();
  }

  void _openCheck() => _open(const CheckPage());

  void _openPhotoCheck() => _open(const PhotoCheckPage());

  void _signOut() {
    final accounts = widget.accounts;
    unawaited(endSession(context));
    Navigator.of(context).pushAndRemoveUntil<void>(
      MaterialPageRoute(builder: (_) => WelcomePage(accounts: accounts)),
      (_) => false,
    );
  }

  /// Kurucu hesabını siler; yönetici yalnızca gruptan ayrılır.
  Future<void> _delete() async {
    if (BackendScope.maybeOf(context) == null) {
      if (widget.viewer == widget.account.phone) {
        widget.accounts.delete(widget.account.phone);
      } else {
        widget.account.leave(widget.viewer);
      }
      _signOut();
      return;
    }

    final actions = GroupActions.of(context, widget.account);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await actions.leaveOrDelete(widget.viewer);
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(errorMessage(error))));
      return;
    }
    if (mounted) _signOut();
  }

  void _openPeople() =>
      _open(PeoplePage(account: widget.account, viewer: widget.viewer));

  void _openAddPerson() => _open(
    AddPeoplePage(
      account: widget.account,
      viewer: widget.viewer,
      onDone: (context) => Navigator.of(context).pop(),
    ),
  );

  Map<String, List<Feature>> _features() {
    final account = widget.account;
    final openCount = account.openAlerts.length;

    return {
      'Mesaj kontrolü': [
        Feature(
          icon: Icons.manage_search_rounded,
          title: 'Uygulamada kontrol et',
          description: 'Mesaj, ekran görüntüsü ya da ses',
          onTap: _openCheck,
        ),
        Feature(
          icon: Icons.image_search_rounded,
          title: 'Şüpheli fotoğraf kontrolü',
          description: 'Yapay zekayla üretilmiş olabilir mi, tahmin edelim',
          onTap: _openPhotoCheck,
        ),
        Feature(
          icon: Icons.chat_bubble_outline_rounded,
          title: 'WhatsApp’tan kontrol et',
          description: 'Mesajı TruSend sohbetine iletin',
          onTap: () => _open(const CheckPage(startOnWhatsApp: true)),
        ),
      ],
      // Arama kontrolü yalnızca Android’de var.
      if (defaultTargetPlatform == TargetPlatform.android)
        'Aramalar': [
          Feature(
            icon: Icons.phone_in_talk_outlined,
            title: 'Arama kontrolü',
            description: 'Şikâyet edilen numara arayınca uyarır',
            onTap: () => _open(const CallCheckPage()),
          ),
          Feature(
            icon: Icons.language_rounded,
            title: 'Web koruması',
            description: 'Chrome’da zararlı adres açılırsa uyarır',
            onTap: () => _open(const WebGuardPage()),
          ),
        ],
      'Koruma grubu': [
        Feature(
          icon: Icons.people_alt_rounded,
          title: 'Kişilerim',
          description: 'Roller, onaylar ve kişi olayları',
          onTap: _openPeople,
        ),
        if (account.canManagePeople(widget.viewer))
          Feature(
            icon: Icons.person_add_alt_rounded,
            title: 'Kişi ekle',
            description: 'Yakınınızı gruba ekleyin',
            onTap: _openAddPerson,
          ),
      ],
      'Uyarılar ve kayıtlar': [
        Feature(
          icon: Icons.notifications_none_rounded,
          title: 'Uyarılar',
          description: openCount == 0
              ? 'Açık uyarı yok'
              : '$openCount açık uyarı',
          onTap: _showAlerts,
        ),
        Feature(
          icon: Icons.history_rounded,
          title: 'Tüm olaylar',
          description: 'Uyarılar ve grup kayıtları',
          onTap: () =>
              _open(EventsPage(account: account, viewer: widget.viewer)),
        ),
      ],
    };
  }

  void _showAlerts() {
    // Okunmamış uyarılar önde; okunan ve aranan uyarılar arkada.
    final unread = widget.account.openAlerts;
    final alerts = [
      ...unread,
      ...widget.account.events.where(
        (e) => e.level != null && !unread.contains(e),
      ),
    ];
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheet) => _AlertsSheet(
        alerts: alerts,
        unreadCount: unread.length,
        onMarkRead: () {
          // Tüm açık uyarılar okundu olur; yeni gelen uyarı yine kırmızı yapar.
          widget.account.acknowledgeAll();
          _saveRead();
          Navigator.of(sheet).pop();
          setState(() {});
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Uyarılar okundu olarak işaretlendi.'),
            ),
          );
        },
        onOpen: (event) {
          Navigator.of(sheet).pop();
          _open(
            EventPage(
              account: widget.account,
              viewer: widget.viewer,
              event: event,
            ),
          );
        },
      ),
    );
  }

  void _runStatusAction(StatusAction action) {
    switch (action) {
      case StatusAction.howTo:
        _openCheck();
      case StatusAction.addPerson:
        _openAddPerson();
      case StatusAction.showPeople:
        _openPeople();
      case StatusAction.showAlerts:
        _showAlerts();
      // Yalnızca kurum panelinde kullanılır.
      case StatusAction.showCluster || StatusAction.checkMessage:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      body: switch (_tab) {
        0 => _buildHome(),
        1 => AllFeatures(sections: _features()),
        _ => ProfileTab(
          account: widget.account,
          viewer: widget.viewer,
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
    final protected = account.people.where(
      (person) => person.role == Role.protectedPerson,
    );
    final allApproved = protected.every((person) => person.approved);
    final openAlerts = account.openAlerts;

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
                alertCount: openAlerts.length,
                hasHighRisk: openAlerts.any(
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
                    _HomeCard(
                      onTap: _openPhotoCheck,
                      child: const Padding(
                        padding: EdgeInsets.all(18),
                        child: _CardText(
                          title: 'Şüpheli fotoğraf kontrolü',
                          description:
                              'Gelen fotoğraf yapay zekayla üretilmiş '
                              'olabilir mi?',
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _NotificationCard(
                      enabled: _alertNotifications,
                      onChanged: (value) =>
                          setState(() => _alertNotifications = value),
                      onShowAlerts: _showAlerts,
                    ),
                    const SizedBox(height: 12),
                    _HomeCard(
                      onTap: _openPeople,
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: _CardText(
                          title: 'Koruma grubu',
                          description: peopleCount == 0
                              ? 'Henüz grup yok. Eklediğiniz kişi onay '
                                    'verirse uyarı özetlerini görürsünüz.'
                              : allApproved
                              ? '${protected.length} kişi onay verdi.'
                              : '$peopleCount kişi eklendi. Onay bekleniyor.',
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
      onTap: _openCheck,
    );
    final addPerson = _ActionCard(
      icon: Icons.people_alt_rounded,
      label: 'Kişilerim',
      onTap: _openPeople,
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

/// Yalnızca özet gösterir; ham mesaj uygulamaya hiç gelmez.
class _AlertsSheet extends StatelessWidget {
  const _AlertsSheet({
    required this.alerts,
    required this.unreadCount,
    required this.onMarkRead,
    required this.onOpen,
  });

  final List<GroupEvent> alerts;

  /// Okunmamış uyarı sayısı; sıfırsa "Hepsini okudum" gösterilmez.
  final int unreadCount;
  final VoidCallback onMarkRead;
  final ValueChanged<GroupEvent> onOpen;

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
          if (alerts.isEmpty) ...[
            Text(
              'Henüz paylaşılan uyarı yok.',
              style: theme.textTheme.bodyLarge,
            ),
            Text(
              'Sizinle bir uyarı paylaşıldığında özetini burada görürsünüz.',
              style: theme.textTheme.bodyLarge,
            ),
          ],
          for (final alert in alerts)
            EventTile(event: alert, onTap: () => onOpen(alert)),
          if (unreadCount > 0)
            FilledButton.icon(
              onPressed: onMarkRead,
              icon: const Icon(Icons.done_all_rounded),
              label: const Text('Hepsini okudum'),
            ),
          unreadCount > 0
              ? TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: TextButton.styleFrom(minimumSize: const Size(0, 52)),
                  child: const Text('Anladım'),
                )
              : FilledButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Anladım'),
                ),
        ],
      ),
    );
  }
}
