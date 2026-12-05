import 'package:flutter/services.dart';

final _pattern = RegExp(r'^(?:90|0)?5[0-9]{9}$');
final _separators = RegExp(r'[+() -]');

final phoneInputFormatters = <TextInputFormatter>[
  FilteringTextInputFormatter.allow(RegExp(r'[0-9+() -]')),
  LengthLimitingTextInputFormatter(20),
];

/// Numarayı 5 ile başlayan 10 haneye indirir; geçersizse null döner.
String? normalizePhone(String? input) {
  final digits = (input ?? '').replaceAll(_separators, '');
  if (!_pattern.hasMatch(digits)) return null;
  return digits.substring(digits.length - 10);
}

/// `5000000042` → `+90 500 000 00 42`
String formatPhone(String phone) =>
    '+90 ${phone.substring(0, 3)} ${phone.substring(3, 6)} '
    '${phone.substring(6, 8)} ${phone.substring(8)}';
