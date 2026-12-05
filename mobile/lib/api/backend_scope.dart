import 'package:flutter/widgets.dart';

import 'backend.dart';

/// Sunucu bağlantısını sayfalara taşır. [backend] null ise uygulama
/// önizleme kipindedir: kayıtlar yalnızca bellekte durur.
class BackendScope extends InheritedWidget {
  const BackendScope({super.key, required this.backend, required super.child});

  final Backend? backend;

  static Backend? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<BackendScope>()?.backend;

  @override
  bool updateShouldNotify(BackendScope oldWidget) =>
      backend != oldWidget.backend;
}
