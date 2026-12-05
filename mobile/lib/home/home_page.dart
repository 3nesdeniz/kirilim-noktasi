import 'package:flutter/material.dart';

import '../theme/kalkan_theme.dart';
import '../widgets/kalkan_brand.dart';

enum _Service {
  messageCheck('Mesaj kontrolü', 'WhatsApp', Icons.chat_bubble_outline_rounded),
  protectionGroup('Koruma grubu', 'Henüz grup yok', Icons.group_outlined),
  alerts(
    'Uyarılar',
    'Henüz paylaşılan uyarı yok',
    Icons.notifications_none_rounded,
  );

  const _Service(this.label, this.description, this.icon);

  final String label;
  final String description;
  final IconData icon;
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  static const _quickServices = [
    _Service.messageCheck,
    _Service.protectionGroup,
  ];
  _Service? _selectedService;

  Widget _tile(_Service service, {bool stacked = false}) {
    return _ServiceTile(
      service: service,
      isOpen: _selectedService == service,
      stacked: stacked,
      onTap: () => setState(() {
        _selectedService = _selectedService == service ? null : service;
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 28),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 432),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const KalkanBrand(),
                  const SizedBox(height: 24),
                  const _HomeBanner(),
                  const SizedBox(height: 26),
                  Semantics(
                    header: true,
                    child: Text(
                      'Hizmetler',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final twoColumns =
                          constraints.maxWidth >= 332 &&
                          MediaQuery.textScalerOf(context).scale(16) <= 21;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 10,
                        children: [
                          if (twoColumns) ...[
                            IntrinsicHeight(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                spacing: 10,
                                children: [
                                  for (final service in _quickServices)
                                    Expanded(
                                      child: _tile(service, stacked: true),
                                    ),
                                ],
                              ),
                            ),
                            if (_quickServices.contains(_selectedService))
                              _ServiceDetails(service: _selectedService!),
                          ] else
                            for (final service in _quickServices) ...[
                              _tile(service),
                              if (_selectedService == service)
                                _ServiceDetails(service: service),
                            ],
                          _tile(_Service.alerts),
                          if (_selectedService == _Service.alerts)
                            const _ServiceDetails(service: _Service.alerts),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HomeBanner extends StatelessWidget {
  const _HomeBanner();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: KalkanColors.navy,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Padding(
        padding: const EdgeInsets.all(21),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final showEmblem =
                constraints.maxWidth >= 257 &&
                MediaQuery.textScalerOf(context).scale(16) <= 21;
            return Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          'Önce kontrol edin',
                          style: theme.textTheme.headlineMedium?.copyWith(
                            color: colors.onPrimary,
                            fontWeight: FontWeight.w700,
                            height: 1.06,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Para, bağlantı veya kod istenirse acele etmeyin.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.surfaceContainer,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
                if (showEmblem) ...[
                  const SizedBox(width: 14),
                  const _ShieldEmblem(),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ShieldEmblem extends StatelessWidget {
  const _ShieldEmblem();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: colors.surface.withValues(alpha: .3)),
      ),
      child: SizedBox.square(
        dimension: 82,
        child: Center(
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: colors.surface.withValues(alpha: .12),
            ),
            child: SizedBox.square(
              dimension: 62,
              child: Icon(
                Icons.shield_outlined,
                color: colors.onPrimary,
                size: 36,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ServiceTile extends StatelessWidget {
  const _ServiceTile({
    required this.service,
    required this.isOpen,
    required this.stacked,
    required this.onTap,
  });

  final _Service service;
  final bool isOpen;
  final bool stacked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final icon = DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceContainer,
        borderRadius: BorderRadius.circular(10),
      ),
      child: SizedBox.square(
        dimension: 40,
        child: Icon(service.icon, size: 22, color: colors.primary),
      ),
    );
    final chevron = Icon(
      isOpen ? Icons.expand_less_rounded : Icons.expand_more_rounded,
      color: colors.primary,
    );
    final caption = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          service.label,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          service.description,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      ],
    );

    return Material(
      color: isOpen ? colors.surfaceContainerLow : colors.surface,
      shape: RoundedRectangleBorder(
        side: BorderSide(
          color: isOpen ? colors.primary : colors.outlineVariant,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      clipBehavior: Clip.antiAlias,
      child: Semantics(
        button: true,
        expanded: isOpen,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: stacked
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [icon, const Spacer(), chevron]),
                      const SizedBox(height: 10),
                      caption,
                    ],
                  )
                : Row(
                    spacing: 12,
                    children: [
                      icon,
                      Expanded(child: caption),
                      chevron,
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _ServiceDetails extends StatelessWidget {
  const _ServiceDetails({required this.service});

  final _Service service;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lines = switch (service) {
      _Service.messageCheck => const [
        '1. WhatsApp’ta mesaja basılı tutun ve İlet’e dokunun.',
        '2. Kalkan sohbetini seçin. Sonucu aynı sohbette okuyun.',
      ],
      _Service.protectionGroup => const [
        'Grubunuzdaki kişiler, onay verdikten sonra uyarı özetlerini paylaşabilir.',
      ],
      _Service.alerts => const [
        'Sizinle bir uyarı paylaşıldığında özetini burada görürsünüz.',
      ],
    };

    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            for (final line in lines)
              Text(line, style: theme.textTheme.bodyLarge),
          ],
        ),
      ),
    );
  }
}
