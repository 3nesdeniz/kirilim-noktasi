import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:image_picker/image_picker.dart';

import 'message_checker.dart';

typedef ScreenshotPicker = Future<Uint8List?> Function();

/// Kontrol servisini ve görsel seçiciyi sayfalara taşır; testler değiştirir.
class CheckScope extends InheritedWidget {
  const CheckScope({
    super.key,
    required this.checker,
    required this.pickScreenshot,
    required super.child,
  });

  final MessageChecker checker;
  final ScreenshotPicker pickScreenshot;

  static CheckScope of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CheckScope>()!;

  @override
  bool updateShouldNotify(CheckScope oldWidget) =>
      checker != oldWidget.checker ||
      pickScreenshot != oldWidget.pickScreenshot;
}

Future<Uint8List?> pickScreenshotFromGallery() async {
  final file = await ImagePicker().pickImage(source: ImageSource.gallery);
  if (file == null) return null;
  try {
    return await file.readAsBytes();
  } finally {
    // Seçilen görselin uygulama önbelleğindeki kopyası saklanmaz.
    try {
      await File(file.path).delete();
    } on FileSystemException {
      // Kopya yoksa silinecek bir şey de yoktur.
    }
  }
}
