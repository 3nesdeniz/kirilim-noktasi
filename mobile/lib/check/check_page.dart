import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api/backend_scope.dart';
import '../theme/kalkan_theme.dart';
import '../widgets/step_page.dart';
import 'check_scope.dart';
import 'check_widgets.dart';
import 'whatsapp_guide.dart';
import 'message_checker.dart';
import 'save_summary.dart';
import 'voice_recorder.dart';

enum _Channel { app, whatsApp }

/// Mesaj kontrolü: uygulama içinden ya da WhatsApp’tan.
///
/// Gönderilen mesaj sonuç ekranında geri yazılmaz ve sonuç gelince silinir.
class CheckPage extends StatefulWidget {
  const CheckPage({super.key, this.startOnWhatsApp = false, this.resume});

  final bool startOnWhatsApp;

  /// Başka bir ekranda başlamış kontrol: sonuç ya da soru buradan sürer ve
  /// ilk çağrı yinelenmez.
  final ({CheckMessage message, CheckResult result})? resume;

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
    if (widget.resume case (:final message, :final result)) {
      _result = result;
      if (result.status != CheckStatus.done) _message = message;
    }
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
      unawaited(saveCheckSummary(backend, result));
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
            const ImageGuessNote(),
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

/// Sonuç tek bakışta okunur: büyük renkli kart (seviye, simge, tek cümle ne
/// yapılacağı). Uzun açıklama ve gerekçeler “Neden böyle?” altında durur.
/// Seviye renkleri: kırmızı yüksek risk, kehribar şüpheli, gri-mavi bilinen
/// tehdit bulunamadı. Yeşil kullanılmaz: sonuç bir güvence gibi okunmasın.
class _Verdict extends StatelessWidget {
  const _Verdict({required this.result, required this.fromVoice});

  final CheckResult result;
  final bool fromVoice;

  /// Açıklama “ne yapmalı” ile biter; kartta yalnızca o cümle görünür.
  static String? summaryOf(CheckResult result) {
    if (result.level == CheckLevel.noKnownThreat) {
      return 'Yine de dikkatli olun.';
    }
    final text = result.explanation?.trim();
    if (text == null || text.isEmpty) return null;
    final sentences = text
        .split(RegExp(r'(?<=[.!?])\s+'))
        .where((sentence) => sentence.isNotEmpty);
    return sentences.isEmpty ? null : sentences.last;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final (title, icon, top, bottom) = switch (result.level!) {
      CheckLevel.highRisk => (
        'Yüksek risk',
        Icons.warning_amber_rounded,
        const Color(0xFFB4293F),
        const Color(0xFF741A2A),
      ),
      CheckLevel.suspicious => (
        'Şüpheli',
        Icons.priority_high_rounded,
        const Color(0xFF956607),
        const Color(0xFF624204),
      ),
      CheckLevel.noKnownThreat => (
        'Bilinen tehdit bulunamadı',
        Icons.info_outline_rounded,
        KalkanColors.slate,
        KalkanColors.noKnownThreat.foreground,
      ),
    };
    final summary = summaryOf(result);

    Widget reason(String label, String text) => Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 2,
        children: [
          Text(
            label,
            style: theme.textTheme.titleSmall?.copyWith(
              color: colors.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(text, style: theme.textTheme.bodyLarge),
        ],
      ),
    );

    final hasDetails =
        result.explanation != null ||
        result.ruleReason != null ||
        result.modelReason != null ||
        result.listedAddresses.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [top, bottom],
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 28),
            child: Semantics(
              liveRegion: true,
              child: Column(
                spacing: 14,
                children: [
                  ExcludeSemantics(
                    child: DecoratedBox(
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Color(0x24FFFFFF),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: DecoratedBox(
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: Color(0x2EFFFFFF),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(18),
                            child: Icon(icon, size: 44, color: Colors.white),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineMedium?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (summary != null)
                    Text(
                      summary,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                        height: 1.3,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        // Görsel için yapay zeka tahmini; seviyeyi değiştirmez.
        if (result.aiImageGuess)
          const Padding(
            padding: EdgeInsets.only(top: 16),
            child: ImageGuessNote(),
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
        if (result.modelFailed)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: colors.surface,
                border: Border.all(color: colors.outline),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    Text(
                      'Eksik kontrol',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Yapay zeka değerlendirmesi çalışmadı; sonuç eksik '
                      'olabilir.',
                      style: theme.textTheme.bodyLarge,
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (hasDetails)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Material(
              color: colors.surface,
              borderRadius: BorderRadius.circular(20),
              clipBehavior: Clip.antiAlias,
              child: Theme(
                data: theme.copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  tilePadding: const EdgeInsets.symmetric(horizontal: 18),
                  childrenPadding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
                  expandedCrossAxisAlignment: CrossAxisAlignment.start,
                  title: Text(
                    'Neden böyle?',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  children: [
                    if (result.explanation case final explanation?)
                      Text(explanation, style: theme.textTheme.bodyLarge),
                    if (result.ruleReason case final text?)
                      reason('Kural kontrolü', text),
                    if (result.modelReason case final text?)
                      reason('Yapay zeka değerlendirmesi', text),
                    if (result.listedAddresses.isNotEmpty)
                      reason(
                        'Zararlı adres listesinde',
                        result.listedAddresses.join('\n'),
                      ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
