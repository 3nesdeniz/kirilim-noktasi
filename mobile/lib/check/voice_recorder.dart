import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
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

/// Bunun altındaki en yüksek ses (16 bitte 32767 üzerinden) sessizlik sayılır:
/// konuşma bile normalde birkaç bin değerine çıkar.
const quietPeak = 600;

/// 16 bit PCM verisindeki en yüksek ses seviyesi.
int peakOfPcm16(Uint8List pcm) {
  final data = ByteData.sublistView(pcm);
  var peak = 0;
  for (var i = 0; i + 1 < pcm.length; i += 2) {
    final value = data.getInt16(i, Endian.little).abs();
    if (value > peak) peak = value;
  }
  return peak;
}

class MicRecorder implements VoiceRecorder {
  AudioRecorder? _recorder;
  final _pcm = BytesBuilder();
  Future<void>? _collected;

  // Telefonun gerçekte seçtiği biçim; istenenden farklıysa bildirilir.
  int _rate = _sampleRate;
  int _channels = 1;

  @override
  Future<bool> start() async {
    final recorder = _recorder ??= AudioRecorder();
    if (!await recorder.hasPermission()) return false;
    _pcm.clear();
    _rate = _sampleRate;
    _channels = 1;
    await recorder.setOnConfigChanged((config) {
      _rate = config.sampleRate;
      _channels = config.numChannels;
    });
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
    final bytesPerSecond = _rate * _channels * 2;
    final peak = peakOfPcm16(pcm);
    if (kDebugMode) {
      // Yalnızca sayılar; ses içeriği yazılmaz.
      debugPrint(
        'KalkanSes: ${(pcm.length / bytesPerSecond).toStringAsFixed(1)} sn, '
        'tepe=$peak, kanal=$_channels, hız=$_rate',
      );
    }
    // Yarım saniyeden kısa ya da neredeyse sessiz kayıtta anlaşılacak bir şey
    // yoktur; yazıya çevirme saçmalar ve "tehdit yok" gibi görünür.
    if (pcm.length < bytesPerSecond ~/ 2 || peak < quietPeak) return null;
    return AudioFile(
      name: 'anlatim.wav',
      mimeType: 'audio/wav',
      bytes: wavFromPcm16(pcm, sampleRate: _rate, channels: _channels),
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

/// 16 bit PCM verisinin başına WAV başlığı ekler.
Uint8List wavFromPcm16(
  Uint8List pcm, {
  required int sampleRate,
  int channels = 1,
}) {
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
  header.setUint16(22, channels, Endian.little);
  header.setUint32(24, sampleRate, Endian.little);
  header.setUint32(28, sampleRate * 2 * channels, Endian.little);
  header.setUint16(32, 2 * channels, Endian.little);
  header.setUint16(34, 16, Endian.little);
  tag(36, 'data');
  header.setUint32(40, pcm.length, Endian.little);

  return (BytesBuilder()
        ..add(header.buffer.asUint8List())
        ..add(pcm))
      .takeBytes();
}
