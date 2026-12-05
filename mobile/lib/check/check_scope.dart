import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart' show XTypeGroup, openFile;
import 'package:flutter/widgets.dart';
import 'package:image_picker/image_picker.dart';

import '../account/read_store.dart';
import '../calls/call_check.dart';
import '../webguard/web_guard.dart';

import 'message_checker.dart';
import 'voice_recorder.dart';

typedef ScreenshotPicker = Future<Uint8List?> Function();
typedef AudioPicker = Future<AudioFile?> Function();

/// Kontrol servisini ve dosya seçicileri sayfalara taşır; testler değiştirir.
class CheckScope extends InheritedWidget {
  const CheckScope({
    super.key,
    required this.checker,
    required this.pickScreenshot,
    required this.pickAudio,
    required this.callCheck,
    required this.webGuard,
    required this.readStore,
    required this.recorder,
    required super.child,
  });

  final MessageChecker checker;
  final ScreenshotPicker pickScreenshot;
  final AudioPicker pickAudio;
  final CallCheck callCheck;
  final WebGuard webGuard;
  final ReadStore readStore;
  final VoiceRecorder recorder;

  static CheckScope of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CheckScope>()!;

  @override
  bool updateShouldNotify(CheckScope oldWidget) =>
      checker != oldWidget.checker ||
      pickScreenshot != oldWidget.pickScreenshot ||
      pickAudio != oldWidget.pickAudio ||
      callCheck != oldWidget.callCheck ||
      webGuard != oldWidget.webGuard ||
      readStore != oldWidget.readStore ||
      recorder != oldWidget.recorder;
}

Future<Uint8List?> pickScreenshotFromGallery() async {
  final file = await ImagePicker().pickImage(source: ImageSource.gallery);
  if (file == null) return null;
  try {
    return await file.readAsBytes();
  } finally {
    await _deleteCachedCopy(file.path);
  }
}

Future<AudioFile?> pickAudioFile() async {
  final file = await openFile(
    acceptedTypeGroups: const [
      XTypeGroup(
        label: 'Ses',
        mimeTypes: ['audio/*'],
        uniformTypeIdentifiers: ['public.audio'],
      ),
    ],
  );
  if (file == null) return null;
  try {
    return AudioFile(
      name: file.name,
      mimeType: file.mimeType,
      bytes: await file.readAsBytes(),
    );
  } finally {
    await _deleteCachedCopy(file.path);
  }
}

/// Seçilen dosyanın uygulama önbelleğindeki kopyası saklanmaz.
Future<void> _deleteCachedCopy(String path) async {
  try {
    await File(path).delete();
  } on FileSystemException {
    // Kopya yoksa silinecek bir şey de yoktur.
  }
}
