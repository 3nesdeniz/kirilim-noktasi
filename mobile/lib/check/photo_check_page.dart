import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api/backend_scope.dart';
import '../theme/kalkan_theme.dart';
import '../widgets/step_page.dart';
import 'check_page.dart';
import 'check_scope.dart';
import 'check_widgets.dart';
import 'message_checker.dart';
import 'save_summary.dart';

/// Size gelen bir fotoğraf için yapay zeka tahmini. Sonuç yalnızca bir
/// tahmindir; hiçbir durumda fotoğrafın gerçek olduğu söylenmez. Fotoğrafta
/// bir mesaj varsa dolandırıcılık sonucu da gösterilir.
class PhotoCheckPage extends StatefulWidget {
  const PhotoCheckPage({super.key});

  @override
  State<PhotoCheckPage> createState() => _PhotoCheckPageState();
}

class _PhotoCheckPageState extends State<PhotoCheckPage> {
  static const _maxFileBytes = 8 * 1024 * 1024;
  static const _advice =
      'Fotoğrafla para ya da bilgi isteniyorsa kişiyi bildiğiniz numaradan '
      'arayın.';

  Uint8List? _image;
  String? _error;
  bool _sending = false;
  bool _failed = false;
  CheckResult? _result;

  /// Yalnızca fotoğraftaki mesaj için ikinci adım gerekiyorsa tutulur.
  CheckMessage? _message;

  Future<void> _pick() async {
    Uint8List? bytes;
    String? error;
    try {
      bytes = await CheckScope.of(context).pickScreenshot();
      if (bytes != null && bytes.length > _maxFileBytes) {
        error = 'Fotoğraf çok büyük. Başka bir fotoğraf seçin.';
        bytes = null;
      }
    } on PlatformException {
      error = 'Fotoğraf açılamadı. Tekrar deneyin.';
    }
    if (!mounted) return;
    setState(() {
      _error = error;
      _image = bytes ?? _image;
    });
  }

  Future<void> _check() async {
    final image = _image;
    if (image == null || _sending) return;
    final message = CheckMessage.image(image, imageCheck: true);
    final checker = CheckScope.of(context).checker;
    final backend = BackendScope.maybeOf(context);
    setState(() {
      _sending = true;
      _failed = false;
    });
    try {
      final result = await checker.check(message);
      unawaited(saveCheckSummary(backend, result));
      if (!mounted) return;
      // İnceleme çalışmadıysa “belirti görülmedi” denmez: bakılmamıştır.
      final notChecked = !_hasMessage(result) && _photoNotChecked(result);
      setState(() {
        _sending = false;
        if (notChecked) {
          _failed = true;
          return;
        }
        _result = result;
        _message = result.status == CheckStatus.done ? null : message;
      });
    } on CheckException {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _failed = true;
      });
    }
  }

  static bool _hasMessage(CheckResult result) =>
      result.status != CheckStatus.unreadable &&
      result.status != CheckStatus.offTopic;

  static bool _photoNotChecked(CheckResult result) =>
      !result.aiImageGuess &&
      (result.aiImageFailed ||
          result.status == CheckStatus.unreadable && result.modelFailed);

  void _reset() => setState(() {
    _image = null;
    _error = null;
    _failed = false;
    _result = null;
    _message = null;
  });

  /// Fotoğraftaki mesajın sorusunu ya da sonucunu kontrol ekranında sürdürür.
  void _openMessage(CheckResult result) {
    final message = _message ?? const CheckMessage.text('');
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => CheckPage(resume: (message: message, result: result)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StepPage(
      title: 'Şüpheli fotoğraf kontrolü',
      subtitle: _result == null && !_sending && !_failed
          ? 'Size gelen fotoğrafı seçin. Yapay zekayla üretilmiş gibi '
                'görünüyorsa söyleriz; sonuç bir tahmindir.'
          : null,
      children: [
        if (_sending)
          const CheckProgress()
        else if (_failed)
          ..._buildFailure(context)
        else if (_result case final result?)
          ..._buildResult(context, result)
        else
          ..._buildInput(context),
      ],
    );
  }

  List<Widget> _buildInput(BuildContext context) {
    final theme = Theme.of(context);
    final image = _image;
    return [
      if (image == null)
        FilledButton.icon(
          onPressed: _pick,
          icon: const Icon(Icons.add_photo_alternate_outlined),
          label: const Text('Fotoğraf seç'),
        )
      else ...[
        AttachmentPreview(
          removeLabel: 'Fotoğrafı kaldır',
          onRemove: () => setState(() => _image = null),
          child: _photo(image, 'Seçilen fotoğraf'),
        ),
        const SizedBox(height: 12),
        FilledButton(onPressed: _check, child: const Text('Kontrol et')),
      ],
      if (_error case final error?) ...[
        const SizedBox(height: 12),
        Semantics(
          liveRegion: true,
          child: Text(
            error,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        ),
      ],
      const SizedBox(height: 16),
      Text(
        'Fotoğraf saklanmaz.',
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    ];
  }

  List<Widget> _buildFailure(BuildContext context) {
    final theme = Theme.of(context);
    return [
      if (_image case final image?) ...[
        _CheckedPhoto(image),
        const SizedBox(height: 16),
      ],
      Semantics(
        liveRegion: true,
        child: Text(
          'Kontrol yapılamadı',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      const SizedBox(height: 8),
      Text(
        'Bağlantıyı kontrol edip yeniden deneyin.',
        style: theme.textTheme.bodyLarge,
      ),
      const SizedBox(height: 20),
      FilledButton(onPressed: _check, child: const Text('Yeniden dene')),
      TextButton(
        onPressed: _reset,
        style: TextButton.styleFrom(minimumSize: const Size(0, 52)),
        child: const Text('Başka fotoğraf seç'),
      ),
    ];
  }

  List<Widget> _buildResult(BuildContext context, CheckResult result) {
    final theme = Theme.of(context);
    final hasMessage = _hasMessage(result);

    return [
      if (_image case final image?) ...[
        _CheckedPhoto(image),
        const SizedBox(height: 16),
      ],
      // Mesaj sonucu varken fotoğraf incelenemediyse sonuç yine gösterilir.
      if (_photoNotChecked(result))
        Text(
          'Fotoğraf yapay zeka açısından incelenemedi.',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        )
      else
        _PhotoResult(guessed: result.aiImageGuess),
      const SizedBox(height: 14),
      Text(_advice, style: theme.textTheme.bodyLarge),
      if (hasMessage) ...[
        const SizedBox(height: 16),
        if (result.level case final level?)
          _MessageLevel(level: level)
        else
          Text(
            'Fotoğrafta bir mesaj da var. Dolandırıcılık açısından da kontrol '
            'edin.',
            style: theme.textTheme.bodyLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: () => _openMessage(result),
          child: Text(
            result.level == null ? 'Mesajı da kontrol et' : 'Sonucu gör',
          ),
        ),
      ],
      const SizedBox(height: 8),
      TextButton(
        onPressed: _reset,
        style: TextButton.styleFrom(minimumSize: const Size(0, 52)),
        child: const Text('Başka fotoğraf seç'),
      ),
    ];
  }
}

/// Fotoğrafın tamamı, kırpılmadan.
Widget _photo(Uint8List image, String label) => Image.memory(
  image,
  height: 220,
  fit: BoxFit.contain,
  semanticLabel: label,
  errorBuilder: (_, _, _) => const SizedBox(
    height: 80,
    child: Center(child: Icon(Icons.broken_image_outlined)),
  ),
);

/// Sonucun hangi fotoğrafa ait olduğunu gösterir. Fotoğraf yalnızca ekran
/// açıkken bellekte durur.
class _CheckedPhoto extends StatelessWidget {
  const _CheckedPhoto(this.image);

  final Uint8List image;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        Text(
          'İncelenen fotoğraf',
          style: theme.textTheme.titleSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w700,
          ),
        ),
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: ColoredBox(
            color: theme.colorScheme.surfaceContainerLow,
            child: _photo(image, 'İncelenen fotoğraf'),
          ),
        ),
      ],
    );
  }
}

/// Kontrolün sonucu. İki durumda da “gerçek” ya da “güvenli” denmez ve seviye
/// renkleri kullanılmaz.
class _PhotoResult extends StatelessWidget {
  const _PhotoResult({required this.guessed});

  final bool guessed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border.all(color: colors.outline, width: 1.5),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Semantics(
          liveRegion: true,
          child: Column(
            spacing: 8,
            children: [
              Icon(
                guessed
                    ? Icons.auto_awesome_outlined
                    : Icons.image_search_rounded,
                size: 48,
                color: colors.primary,
              ),
              Text(
                guessed
                    ? 'Yapay zekayla üretilmiş olabilir'
                    : 'Yapay zeka belirtisi görülmedi',
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                guessed ? 'Bu bir tahmindir.' : 'Yine de dikkatli olun.',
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

/// Fotoğraftaki mesaj için verilen seviye; tahminden ayrı durur.
class _MessageLevel extends StatelessWidget {
  const _MessageLevel({required this.level});

  final CheckLevel level;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (text, icon, tone) = switch (level) {
      CheckLevel.highRisk => (
        'Mesaj sonucu: Yüksek risk',
        Icons.warning_amber_rounded,
        KalkanColors.highRisk,
      ),
      CheckLevel.suspicious => (
        'Mesaj sonucu: Şüpheli',
        Icons.priority_high_rounded,
        KalkanColors.suspicious,
      ),
      CheckLevel.noKnownThreat => (
        'Mesaj sonucu: Bilinen tehdit bulunamadı. Yine de dikkatli olun.',
        Icons.info_outline_rounded,
        KalkanColors.noKnownThreat,
      ),
    };

    return DecoratedBox(
      decoration: BoxDecoration(
        color: tone.background,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            Icon(icon, color: tone.foreground),
            Expanded(
              child: Text(
                text,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: tone.foreground,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
