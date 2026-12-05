import 'package:flutter/widgets.dart';

import '../check/check_scope.dart';
import 'backend.dart';
import 'backend_scope.dart';

/// Çıkışta sunucudaki oturumu kapatır ve arama kontrolündeki anahtarı siler.
/// Sunucuya ulaşılamasa da anahtar bu cihazdan silinir.
Future<void> endSession(BuildContext context) async {
  final backend = BackendScope.maybeOf(context);
  final callCheck = CheckScope.of(context).callCheck;
  try {
    await backend?.logout();
  } on ApiException {
    // Anahtar zaten silindi; sunucudaki oturum kendiliğinden biter.
  }
  await callCheck.setToken(null);
}
