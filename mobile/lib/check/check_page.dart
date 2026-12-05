import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/kalkan_theme.dart';
import '../widgets/step_page.dart';
import 'check_scope.dart';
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
      children: [
        if (isInput) ...[
          SegmentedButton<_Channel>(
            showSelectedIcon: false,
            style: const ButtonStyle(
              minimumSize: WidgetStatePropertyAll(Size(0, 52)),
            ),
            segments: const [
              ButtonSegment(value: _Channel.app, label: Text('Uygulamada')),
              ButtonSegment(value: _Channel.whatsApp, label: Text('WhatsApp')),
            ],
            selected: {_channel},
            onSelectionChanged: (selection) => setState(() {
              FocusScope.of(context).unfocus();
              _channel = selection.single;
            }),
          ),
          const SizedBox(height: 20),
          if (_channel == _Channel.app)
            ..._buildInput(context)
          else
            const _WhatsAppSteps(),
        ] else if (_recording != null)
          ..._buildRecording(context)
        else if (_sending)
          const _Progress()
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
    final secondary = OutlinedButton.styleFrom(
      minimumSize: const Size(0, 52),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      textStyle: theme.textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w700,
      ),
    );

    return [
      if (_image == null && _audio == null) ...[
        // Yazmak zor gelen için en kolay yol en üstte.
        FilledButton.icon(
          onPressed: _startRecording,
          style: FilledButton.styleFrom(minimumSize: const Size(0, 72)),
          icon: const Icon(Icons.mic_rounded, size: 30),
          label: const Text('Sesle anlat'),
        ),
        const SizedBox(height: 8),
        Text(
          'Yazmak zor geliyorsa olanları kendi sesinizle anlatın.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyLarge?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'ya da mesajı ekleyin',
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 12),
      ],
      if (_image case final image?) ...[
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: ColoredBox(
            color: colors.surface,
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
          ),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () => setState(() => _image = null),
          style: secondary,
          icon: const Icon(Icons.close_rounded),
          label: const Text('Görseli kaldır'),
        ),
      ] else if (_audio case final audio?) ...[
        Material(
          color: colors.surface,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(18),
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
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () => setState(() => _audio = null),
          style: secondary,
          icon: const Icon(Icons.close_rounded),
          label: const Text('Sesi kaldır'),
        ),
      ] else ...[
        TextField(
          controller: _text,
          minLines: 5,
          maxLines: 10,
          keyboardType: TextInputType.multiline,
          enableIMEPersonalizedLearning: false,
          decoration: InputDecoration(
            hintText: 'Şüpheli mesajı buraya yapıştırın',
            filled: true,
            fillColor: colors.surface,
          ),
          style: theme.textTheme.bodyLarge,
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: _paste,
          style: secondary,
          icon: const Icon(Icons.content_paste_rounded),
          label: const Text('Panodan yapıştır'),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: _pickImage,
          style: secondary,
          icon: const Icon(Icons.add_photo_alternate_outlined),
          label: const Text('Ekran görüntüsü ekle'),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: _pickAudio,
          style: secondary,
          icon: const Icon(Icons.mic_none_rounded),
          label: const Text('Ses dosyası ekle'),
        ),
        const SizedBox(height: 8),
        // Arama kaydı istenmez; kullanıcı gelen sesi ya da anlatımını ekler.
        Text(
          'Size gelen sesli mesaj dosyası.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      ],
      if (_inputError case final error?) ...[
        const SizedBox(height: 10),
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
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Icon(
            Icons.lock_outline_rounded,
            size: 18,
            color: colors.onSurfaceVariant,
          ),
          Expanded(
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
              child: FilledButton(
                onPressed: () =>
                    _send(extraction: result.extraction, sender: claim),
                child: Text(claim.label, textAlign: TextAlign.center),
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

class _WhatsAppSteps extends StatelessWidget {
  const _WhatsAppSteps();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            for (final line in const [
              '1. WhatsApp’ta mesaja basılı tutun ve İlet’e dokunun.',
              '2. Kalkan sohbetini seçin. Sonucu aynı sohbette okuyun.',
              'Para, bağlantı veya kod istenirse acele etmeyin.',
            ])
              Text(line, style: theme.textTheme.bodyLarge),
          ],
        ),
      ),
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40),
      child: Column(
        spacing: 20,
        children: [
          const CircularProgressIndicator(),
          Semantics(
            liveRegion: true,
            child: Text(
              'Kontrol ediliyor. Bir dakika sürebilir.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ),
        ],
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
