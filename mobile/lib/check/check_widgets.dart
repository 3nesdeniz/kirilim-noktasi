import 'package:flutter/material.dart';

import '../theme/kalkan_theme.dart';

bool _isLargeText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(16) > 21;

/// “Uygulamada” ve “WhatsApp” arasında seçim. Seçili WhatsApp yeşildir;
/// bu yalnızca kanalın rengidir, sonuç seviyeleri hiçbir zaman yeşil olmaz.
class ChannelSwitch extends StatelessWidget {
  const ChannelSwitch({
    super.key,
    required this.whatsApp,
    required this.onChanged,
  });

  final bool whatsApp;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final segments = [
      _Segment(
        icon: Icons.smartphone_rounded,
        label: 'Uygulamada',
        color: colors.primary,
        selected: !whatsApp,
        onTap: () => onChanged(false),
      ),
      _Segment(
        icon: Icons.chat_rounded,
        label: 'WhatsApp',
        color: KalkanColors.whatsApp.accent,
        selected: whatsApp,
        onTap: () => onChanged(true),
      ),
    ];

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: _isLargeText(context)
            ? Column(spacing: 4, children: segments)
            : Row(
                spacing: 4,
                children: [
                  for (final segment in segments) Expanded(child: segment),
                ],
              ),
      ),
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({
    required this.icon,
    required this.label,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = selected ? Colors.white : theme.colorScheme.onSurface;

    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: Material(
        color: selected ? color : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 8,
                children: [
                  Icon(icon, size: 22, color: foreground),
                  Flexible(
                    child: Text(
                      label,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: foreground,
                        fontWeight: FontWeight.w700,
                        fontSize: 17,
                      ),
                    ),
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

/// Yazmak zor gelenler için en kolay yol: büyük, tek dokunuşluk kart.
class VoiceCard extends StatelessWidget {
  const VoiceCard({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Material(
      color: theme.colorScheme.primary,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 92),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
              child: Row(
                spacing: 14,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .18),
                      shape: BoxShape.circle,
                    ),
                    child: const SizedBox.square(
                      dimension: 56,
                      child: Icon(
                        Icons.mic_rounded,
                        size: 30,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 2,
                      children: [
                        Text(
                          'Sesle anlat',
                          style: theme.textTheme.titleLarge?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'Yazmak zor geliyorsa olanları anlatın.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: Colors.white,
                            fontSize: 15,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: Colors.white,
                    size: 28,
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

/// “— ya da —” ayracı: yazı tam ortadadır, çizgi arkasından geçer.
class OrDivider extends StatelessWidget {
  const OrDivider(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Stack(
      alignment: Alignment.center,
      children: [
        Divider(height: 1, color: theme.colorScheme.outlineVariant),
        ColoredBox(
          color: theme.scaffoldBackgroundColor,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontSize: 15,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Girdi kartı: yazı alanı, altında ekleme satırları.
class InputCard extends StatelessWidget {
  const InputCard({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(22),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
  }
}

InputDecoration messageDecoration(BuildContext context) {
  final colors = Theme.of(context).colorScheme;
  OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: BorderSide(color: color, width: width),
  );
  return InputDecoration(
    hintText: 'Şüpheli mesajı buraya yazın ya da yapıştırın',
    filled: true,
    fillColor: colors.surfaceContainerLow,
    border: border(Colors.transparent, 0),
    enabledBorder: border(Colors.transparent, 0),
    focusedBorder: border(colors.primary, 2),
  );
}

/// Kartın içindeki dokunulabilir satır: simge kutusu ve yazı.
class AttachRow extends StatelessWidget {
  const AttachRow({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.hint,
  });

  final IconData icon;
  final String label;
  final String? hint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            child: Row(
              spacing: 14,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.surfaceContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: SizedBox.square(
                    dimension: 44,
                    child: Icon(icon, color: colors.primary),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontSize: 17,
                        ),
                      ),
                      if (hint != null)
                        Text(
                          hint!,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                            fontSize: 14,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Seçilen görsel ya da ses ve onu kaldıran düğme.
class AttachmentPreview extends StatelessWidget {
  const AttachmentPreview({
    super.key,
    required this.child,
    required this.removeLabel,
    required this.onRemove,
  });

  final Widget child;
  final String removeLabel;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: ColoredBox(color: colors.surfaceContainerLow, child: child),
        ),
        const SizedBox(height: 6),
        TextButton.icon(
          onPressed: onRemove,
          style: TextButton.styleFrom(minimumSize: const Size(0, 52)),
          icon: const Icon(Icons.close_rounded),
          label: Text(removeLabel),
        ),
      ],
    );
  }
}

/// Gönderen sorusunun seçenekleri.
class ChoiceTile extends StatelessWidget {
  const ChoiceTile({
    super.key,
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
    final colors = theme.colorScheme;

    return Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 68),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
              child: Row(
                spacing: 14,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: colors.surfaceContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: SizedBox.square(
                      dimension: 44,
                      child: Icon(icon, color: colors.primary),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      label,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        fontSize: 18,
                      ),
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: colors.primary),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Kontrol sürerken: bekleme kartı.
class CheckProgress extends StatelessWidget {
  const CheckProgress({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Material(
      color: theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(22),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 36),
        child: Semantics(
          liveRegion: true,
          child: Column(
            spacing: 6,
            children: [
              const Padding(
                padding: EdgeInsets.only(bottom: 14),
                child: SizedBox.square(
                  dimension: 48,
                  child: CircularProgressIndicator(strokeWidth: 5),
                ),
              ),
              Text(
                'Kontrol ediliyor',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                'Bir dakika sürebilir.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bir görsel için yapay zeka tahmini. Bir seviye değildir: seviye renkleri
/// kullanılmaz, yüzde verilmez. Tahmin çıkmaması fotoğrafın gerçek olduğu
/// anlamına gelmez ve bu açıkça yazılır.
class ImageGuessNote extends StatelessWidget {
  const ImageGuessNote({super.key, required this.guessed, this.advice});

  final bool guessed;

  /// Altına yazılacak öneri.
  final String? advice;

  static const guessText =
      'Bu görsel yapay zekayla üretilmiş olabilir. Bu bir tahmindir.';
  static const noGuessText =
      'Bir tahmin çıkmadı. Bu, fotoğrafın gerçek olduğu anlamına gelmez.';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border.all(color: colors.outline, width: 1.5),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            Icon(
              guessed
                  ? Icons.auto_awesome_outlined
                  : Icons.info_outline_rounded,
              color: colors.primary,
            ),
            Expanded(
              child: Semantics(
                liveRegion: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 8,
                  children: [
                    Text(
                      guessed ? guessText : noGuessText,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (advice case final advice?)
                      Text(advice, style: theme.textTheme.bodyLarge),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
