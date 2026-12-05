import 'dart:async';
import 'dart:typed_data';

import 'package:record/record.dart';

import 'message_checker.dart';

/// Kullanıcının kendi anlatımını kaydeder; arama kaydetmez (Android arama
/// sırasında mikrofonu uygulamalara kapatır).
///
/// Ses diske yazılmaz; yalnızca bellekte tutulup kontrole gönderilir.
abstract interface class VoiceRecorder {
  /// Mikrofon izni verilmezse false.
  Future<bool> start();

  /// Kaydı bitirir; duyulacak kadar ses yoksa null.
  Future<AudioFile?> stop();

  /// Kaydı atar.
  Future<void> cancel();
}

const _sampleRate = 16000;

class MicRecorder implements VoiceRecorder {
  AudioRecorder? _recorder;
  final _pcm = BytesBuilder();
  Future<void>? _collected;

  @override
  Future<bool> start() async {
    final recorder = _recorder ??= AudioRecorder();
    if (!await recorder.hasPermission()) return false;
    _pcm.clear();
    final stream = await recorder.startStream(
      const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: _sampleRate,
        numChannels: 1,
      ),
    );
    _collected = stream.forEach(_pcm.add);
    return true;
  }

  @override
  Future<AudioFile?> stop() async {
    await _recorder?.stop();
    await _drain();
    final pcm = _pcm.takeBytes();
    // Yarım saniyeden kısa kayıtta anlatılacak bir şey yoktur.
    if (pcm.length < _sampleRate) return null;
    return AudioFile(
      name: 'anlatim.wav',
      mimeType: 'audio/wav',
      bytes: wavFromPcm16(pcm, sampleRate: _sampleRate),
    );
  }

  @override
  Future<void> cancel() async {
    await _recorder?.cancel();
    await _drain();
    _pcm.clear();
  }

  Future<void> _drain() async {
    await _collected?.timeout(const Duration(seconds: 2), onTimeout: () {});
    _collected = null;
  }
}

/// 16 bit, tek kanal PCM verisinin başına WAV başlığı ekler.
Uint8List wavFromPcm16(Uint8List pcm, {required int sampleRate}) {
  final header = ByteData(44);
  void tag(int offset, String value) {
    for (var i = 0; i < value.length; i++) {
      header.setUint8(offset + i, value.codeUnitAt(i));
    }
  }

  tag(0, 'RIFF');
  header.setUint32(4, 36 + pcm.length, Endian.little);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  header.setUint32(16, 16, Endian.little);
  header.setUint16(20, 1, Endian.little); // sıkıştırılmamış PCM
  header.setUint16(22, 1, Endian.little); // tek kanal
  header.setUint32(24, sampleRate, Endian.little);
  header.setUint32(28, sampleRate * 2, Endian.little);
  header.setUint16(32, 2, Endian.little);
  header.setUint16(34, 16, Endian.little);
  tag(36, 'data');
  header.setUint32(40, pcm.length, Endian.little);

  return (BytesBuilder()
        ..add(header.buffer.asUint8List())
        ..add(pcm))
      .takeBytes();
}
