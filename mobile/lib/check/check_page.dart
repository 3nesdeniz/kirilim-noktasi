import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../account/account.dart';
import '../api/backend.dart';
import '../api/backend_scope.dart';
import '../theme/kalkan_theme.dart';
import '../widgets/step_page.dart';
import 'check_scope.dart';
import 'check_widgets.dart';
import 'whatsapp_guide.dart';
import 'message_checker.dart';
import 'voice_recorder.dart';

enum _Channel { app, whatsApp }

/// Mesaj kontrolü: uygulama içinden ya da WhatsApp’tan.
///
/// Gönderilen mesaj sonuç ekranında geri yazılmaz ve sonuç gelince silinir.
class CheckPage extends StatefulWidget {
  const CheckPage({super.key, this.startOnWhatsApp = false});

  final bool startOnWhatsApp;

  @override
  State<CheckPage> createState() => _CheckPageState();
}

class _CheckPageState extends State<CheckPage> {
  static const _maxFileBytes = 8 * 1024 * 1024;

  /// En uzun anlatım; dolunca kendiliğinden gönderilir.
  static const _maxSeconds = 180;

  final _text = TextEditingController();
  late _Channel _channel = widget.startOnWhatsApp
      ? _Channel.whatsApp
      : _Channel.app;
  Uint8List? _image;
  AudioFile? _audio;
  String? _inputError;

  CheckMessage? _message;
  CheckResult? _result;
  bool _sending = false;

  /// Başarısız olan çağrıyı aynı cevaplarla yineler.
  VoidCallback? _retry;

  /// Sonuç sesten çıkarıldıysa yanlış anlaşılmış olabileceği söylenir.
  bool _fromVoice = false;

  /// Kayıt sürerken dolu olur.
  VoiceRecorder? _recording;
  Timer? _timer;
  int _seconds = 0;

  // Uygulama arkaya alınırsa mikrofon açık kalmaz.
  late final AppLifecycleListener _lifecycle = AppLifecycleListener(
    onHide: () {
      if (_recording != null) {
        _cancelRecording(message: 'Kayıt durduruldu.');
      }
    },
  );

  @override
  void initState() {
    super.initState();
    _lifecycle;
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _timer?.cancel();
    _recording?.cancel();
    _text.dispose();
    super.dispose();
  }

  Future<void> _startRecording() async {
    final recorder = CheckScope.of(context).recorder;
    FocusScope.of(context).unfocus();
    bool started;
    try {
      started = await recorder.start();
    } catch (_) {
      if (mounted) {
        setState(() => _inputError = 'Kayıt başlatılamadı. Tekrar deneyin.');
      }
      return;
    }
    if (!mounted) {
      if (started) await recorder.cancel();
      return;
    }
    if (!started) {
      setState(
        () => _inputError =
            'Mikrofon izni verilmedi. İzin verirseniz sesle anlatabilirsiniz.',
      );
      return;
    }
    setState(() {
      _inputError = null;
      _recording = recorder;
      _seconds = 0;
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      setState(() => _seconds++);
      if (_seconds >= _maxSeconds) _finishRecording();
    });
  }

  Future<void> _finishRecording() async {
    final recorder = _recording;
    if (recorder == null) return;
    _timer?.cancel();
    _recording = null;
    final audio = await recorder.stop();
    if (!mounted) return;
    if (audio == null) {
      setState(
        () => _inputError =
            'Ses duyulmadı ya da çok zayıf. Telefonu ağzınıza yaklaştırıp '
            'tekrar deneyin.',
      );
      return;
    }
    _message = CheckMessage.voice(audio.bytes, audio.supportedType!);
    await _send();
  }

  Future<void> _cancelRecording({String? message}) async {
    final recorder = _recording;
    if (recorder == null) return;
    _timer?.cancel();
    setState(() {
      _recording = null;
      _inputError = message;
    });
    await recorder.cancel();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) return;
    final text = data?.text?.trim() ?? '';
    setState(() {
      _inputError = text.isEmpty ? 'Panoda yapıştırılacak yazı yok.' : null;
      if (text.isNotEmpty) _text.text = text;
    });
  }

  Future<void> _pickImage() async {
    Uint8List? bytes;
    String? error;
    try {
      bytes = await CheckScope.of(context).pickScreenshot();
      if (bytes != null && bytes.length > _maxFileBytes) {
        error = 'Görsel çok büyük. Ekran görüntüsü seçin.';
        bytes = null;
      }
    } on PlatformException {
      error = 'Görsel açılamadı. Tekrar deneyin.';
    }
    if (!mounted) return;
    setState(() {
      _inputError = error;
      _image = bytes ?? _image;
    });
  }

  Future<void> _pickAudio() async {
    AudioFile? audio;
    String? error;
    try {
      audio = await CheckScope.of(context).pickAudio();
      if (audio != null && audio.supportedType == null) {
        error = 'Bu ses dosyası desteklenmiyor. OGG, MP3 ya da M4A seçin.';
        audio = null;
      } else if (audio != null && audio.bytes.length > _maxFileBytes) {
        error = 'Ses dosyası çok büyük. Daha kısa bir kayıt seçin.';
        audio = null;
      }
    } on PlatformException {
      error = 'Ses dosyası açılamadı. Tekrar deneyin.';
    }
    if (!mounted) return;
    setState(() {
      _inputError = error;
      _audio = audio ?? _audio;
    });
  }

  void _start() {
    final text = _text.text.trim();
    final image = _image;
    final audio = _audio;
    if (image == null && audio == null && text.isEmpty) {
      setState(
        () => _inputError = 'Mesajı yapıştırın ya da görüntü veya ses ekleyin.',
      );
      return;
    }
    FocusScope.of(context).unfocus();
    _inputError = null;
    _message = image != null
        ? CheckMessage.image(image)
        : audio != null
        ? CheckMessage.voice(audio.bytes, audio.supportedType!)
        : CheckMessage.text(text);
    _send();
  }

  Future<void> _send({
    Map<String, dynamic>? extraction,
    SenderClaim? sender,
  }) async {
    final message = _message!;
    final checker = CheckScope.of(context).checker;
    final backend = BackendScope.maybeOf(context);
    setState(() {
      _sending = true;
      _retry = null;
      _fromVoice = message.type == 'voice';
    });
    try {
      final result = await checker.check(
        message,
        extraction: extraction,
        sender: sender,
      );
      unawaited(_saveSummary(backend, result));
      if (!mounted) return;
      setState(() {
        _sending = false;
        _result = result;
        if (result.status == CheckStatus.done) _forgetMessage();
      });
    } on CheckException {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _retry = () => _send(extraction: extraction, sender: sender);
      });
    }
  }

  /// Sunucuya bağlıyken yüksek riskli ve şüpheli sonuçların özeti gruba
  /// yazılır: seviye, kural kimlikleri ve göstergeler. Mesaj gönderilmez;
  /// “bilinen tehdit bulunamadı” hiç yazılmaz. Yazılamazsa sonuç yine gösterilir.
  Future<void> _saveSummary(Backend? backend, CheckResult result) async {
    final level = switch (result.level) {
      CheckLevel.highRisk => AlertLevel.high,
      CheckLevel.suspicious => AlertLevel.suspicious,
      _ => null,
    };
    if (backend == null || result.status != CheckStatus.done || level == null) {
      return;
    }
    try {
      await backend.saveEvent(
        level: level,
        ruleIds: result.ruleIds,
        indicators: result.indicators,
      );
    } on ApiException {
      // Özet kaydı kontrolün sonucunu etkilemez.
    }
  }

  void _forgetMessage() {
    _message = null;
    _image = null;
    _audio = null;
    _text.clear();
  }

  void _editAgain() => setState(() {
    _result = null;
    _retry = null;
    _message = null;
  });

  @override
  Widget build(BuildContext context) {
    final isInput =
        _recording == null && !_sending && _retry == null && _result == null;

    return StepPage(
      title: 'Mesaj kontrolü',
      subtitle: isInput
          ? 'Şüpheli bir mesajı, görüntüyü ya da sesi kontrol edin.'
          : null,
      children: [
        if (isInput) ...[
          ChannelSwitch(
            whatsApp: _channel == _Channel.whatsApp,
            onChanged: (whatsApp) => setState(() {
              FocusScope.of(context).unfocus();
              _channel = whatsApp ? _Channel.whatsApp : _Channel.app;
            }),
          ),
          const SizedBox(height: 20),
          if (_channel == _Channel.app)
            ..._buildInput(context)
          else
            const WhatsAppGuide(),
        ] else if (_recording != null)
          ..._buildRecording(context)
        else if (_sending)
          const CheckProgress()
        else if (_retry != null)
          ..._buildFailure(context)
        else
          ..._buildResult(context, _result!),
      ],
    );
  }

  List<Widget> _buildInput(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final hasAttachment = _image != null || _audio != null;

    return [
      // Yazmak zor gelen için en kolay yol en üstte.
      if (!hasAttachment) ...[
        VoiceCard(onTap: _startRecording),
        const SizedBox(height: 16),
        const OrDivider('ya da mesajı ekleyin'),
        const SizedBox(height: 16),
      ],
      InputCard(
        children: [
          if (_image case final image?)
            AttachmentPreview(
              removeLabel: 'Görseli kaldır',
              onRemove: () => setState(() => _image = null),
              child: Image.memory(
                image,
                height: 240,
                fit: BoxFit.contain,
                semanticLabel: 'Seçilen ekran görüntüsü',
                errorBuilder: (_, _, _) => const SizedBox(
                  height: 240,
                  child: Icon(Icons.image_outlined, size: 48),
                ),
              ),
            )
          else if (_audio case final audio?)
            AttachmentPreview(
              removeLabel: 'Sesi kaldır',
              onRemove: () => setState(() => _audio = null),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  spacing: 12,
                  children: [
                    Icon(
                      Icons.audio_file_outlined,
                      size: 36,
                      color: colors.primary,
                    ),
                    Expanded(
                      child: Text(audio.name, style: theme.textTheme.bodyLarge),
                    ),
                  ],
                ),
              ),
            )
          else ...[
            TextField(
              controller: _text,
              minLines: 4,
              maxLines: 10,
              keyboardType: TextInputType.multiline,
              enableIMEPersonalizedLearning: false,
              decoration: messageDecoration(context),
              style: theme.textTheme.bodyLarge,
            ),
            const SizedBox(height: 6),
            Divider(height: 1, color: colors.outlineVariant),
            AttachRow(
              icon: Icons.content_paste_rounded,
              label: 'Panodan yapıştır',
              onTap: _paste,
            ),
            AttachRow(
              icon: Icons.add_photo_alternate_outlined,
              label: 'Ekran görüntüsü ekle',
              onTap: _pickImage,
            ),
            // Arama kaydı istenmez; kullanıcı gelen sesi ya da anlatımını ekler.
            AttachRow(
              icon: Icons.mic_none_rounded,
              label: 'Ses dosyası ekle',
              hint: 'Size gelen sesli mesaj',
              onTap: _pickAudio,
            ),
          ],
        ],
      ),
      if (_inputError case final error?) ...[
        const SizedBox(height: 12),
        Semantics(
          liveRegion: true,
          child: Text(
            error,
            style: theme.textTheme.bodyLarge?.copyWith(color: colors.error),
          ),
        ),
      ],
      const SizedBox(height: 16),
      FilledButton(onPressed: _start, child: const Text('Kontrol et')),
      const SizedBox(height: 14),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Icon(
            Icons.lock_outline_rounded,
            size: 18,
            color: colors.onSurfaceVariant,
          ),
          Flexible(
            child: Text(
              'Mesajınız, görseliniz ve sesiniz saklanmaz.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    ];
  }

  List<Widget> _buildRecording(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final time =
        '${_seconds ~/ 60}:${(_seconds % 60).toString().padLeft(2, '0')}';

    return [
      const SizedBox(height: 12),
      Center(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.errorContainer,
            shape: BoxShape.circle,
          ),
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Icon(Icons.mic_rounded, size: 64, color: colors.error),
          ),
        ),
      ),
      const SizedBox(height: 20),
      Semantics(
        liveRegion: true,
        child: Text(
          'Dinliyorum',
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      const SizedBox(height: 8),
      Text(
        'Kim aradı ya da yazdı, sizden ne istedi? Anlatın.',
        textAlign: TextAlign.center,
        style: theme.textTheme.bodyLarge,
      ),
      const SizedBox(height: 8),
      Text(
        time,
        textAlign: TextAlign.center,
        style: theme.textTheme.titleLarge,
      ),
      const SizedBox(height: 24),
      FilledButton(
        onPressed: _finishRecording,
        style: FilledButton.styleFrom(minimumSize: const Size(0, 72)),
        child: const Text('Bitir ve kontrol et', textAlign: TextAlign.center),
      ),
      const SizedBox(height: 8),
      TextButton(
        onPressed: _cancelRecording,
        style: TextButton.styleFrom(minimumSize: const Size(0, 52)),
        child: const Text('Vazgeç'),
      ),
    ];
  }

  List<Widget> _buildFailure(BuildContext context) {
    final theme = Theme.of(context);
    return [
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
        'Bu mesaj kontrol edilmedi. Bağlantınızı denetleyip tekrar deneyin.',
        style: theme.textTheme.bodyLarge,
      ),
      const SizedBox(height: 20),
      FilledButton(onPressed: _retry, child: const Text('Tekrar dene')),
      const SizedBox(height: 8),
      TextButton(onPressed: _editAgain, child: const Text('Mesaja dön')),
    ];
  }

  List<Widget> _buildResult(BuildContext context, CheckResult result) {
    final theme = Theme.of(context);

    switch (result.status) {
      case CheckStatus.needsSender:
        return [
          Semantics(
            liveRegion: true,
            child: Text(
              // Sesle anlatılan olayda "mesaj" yoktur: arayan ya da yazan vardır.
              _fromVoice
                  ? 'Sizi arayan ya da yazan kişiyi tanıyor musunuz?'
                  : 'Bu mesajı kim gönderdi?',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 16),
          for (final claim in SenderClaim.values)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: ChoiceTile(
                icon: switch (claim) {
                  SenderClaim.known => Icons.person_rounded,
                  SenderClaim.unknown => Icons.person_off_rounded,
                  SenderClaim.unsure => Icons.question_mark_rounded,
                },
                label: claim.label,
                onTap: () =>
                    _send(extraction: result.extraction, sender: claim),
              ),
            ),
        ];
      case CheckStatus.done:
        return [
          _Verdict(result: result, fromVoice: _fromVoice),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _editAgain,
            child: const Text('Yeni mesaj kontrol et'),
          ),
        ];
      case CheckStatus.offTopic:
      case CheckStatus.needsAddress:
      case CheckStatus.unreadable:
        return [
          // Yazısız bir fotoğraf “okunamadı” döner; tahmin yine de gösterilir.
          if (result.aiImageGuess) ...[
            const _AiImageNote(),
            const SizedBox(height: 16),
          ],
          Semantics(
            liveRegion: true,
            child: Text(
              result.reply ?? 'Bu mesaj için sonuç verilemedi.',
              style: theme.textTheme.bodyLarge,
            ),
          ),
          const SizedBox(height: 20),
          FilledButton(onPressed: _editAgain, child: const Text('Mesaja dön')),
        ];
    }
  }
}

/// Görselin yapay zeka üretimi olabileceği tahmini. Bir seviye değildir:
/// seviye renkleri kullanılmaz, yüzde verilmez, tersi (“gerçek”) söylenmez.
class _AiImageNote extends StatelessWidget {
  const _AiImageNote();

  static const text =
      'Bu görsel yapay zekayla üretilmiş olabilir. Bu bir tahmindir.';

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
            Icon(Icons.auto_awesome_outlined, color: colors.primary),
            Expanded(
              child: Semantics(
                liveRegion: true,
                child: Text(
                  text,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Seviye, anlatım ve gerekçeler. Kural ve yapay zeka ayrı satırlarda durur.
class _Verdict extends StatelessWidget {
  const _Verdict({required this.result, required this.fromVoice});

  final CheckResult result;
  final bool fromVoice;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (title, icon, tone) = switch (result.level!) {
      CheckLevel.highRisk => (
        'Yüksek risk',
        Icons.warning_amber_rounded,
        KalkanColors.highRisk,
      ),
      CheckLevel.suspicious => (
        'Şüpheli',
        Icons.priority_high_rounded,
        KalkanColors.suspicious,
      ),
      CheckLevel.noKnownThreat => (
        'Bilinen tehdit bulunamadı',
        Icons.info_outline_rounded,
        KalkanColors.noKnownThreat,
      ),
    };

    Widget reason(String label, String text) => Padding(
      padding: const EdgeInsets.only(top: 14),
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: tone.background,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Semantics(
              liveRegion: true,
              child: Column(
                spacing: 8,
                children: [
                  Icon(icon, size: 48, color: tone.foreground),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      color: tone.foreground,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (result.level == CheckLevel.noKnownThreat)
                    Text(
                      'Yine de dikkatli olun.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: tone.foreground,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        if (result.aiImageGuess)
          const Padding(
            padding: EdgeInsets.only(top: 16),
            child: _AiImageNote(),
          ),
        if (fromVoice && result.level == CheckLevel.noKnownThreat)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Text(
              'Sesiniz yanlış anlaşılmış olabilir. Olanları yazarak da '
              'kontrol edin. Para, altın ya da kod isteniyorsa vermeyin.',
              style: theme.textTheme.bodyLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        if (result.explanation case final explanation?)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Text(explanation, style: theme.textTheme.bodyLarge),
          ),
        if (result.ruleReason case final text?) reason('Kural kontrolü', text),
        if (result.modelReason case final text?)
          reason('Yapay zeka değerlendirmesi', text),
        if (result.listedAddresses.isNotEmpty)
          reason('Zararlı adres listesinde', result.listedAddresses.join('\n')),
        if (result.modelFailed)
          reason(
            'Eksik kontrol',
            'Yapay zeka değerlendirmesi çalışmadı; sonuç eksik olabilir.',
          ),
      ],
    );
  }
}
