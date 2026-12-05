import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'account/account.dart';
import 'theme/kalkan_theme.dart';
import 'welcome/welcome_page.dart';

void main() {
  LicenseRegistry.addLicense(() async* {
    final license = await rootBundle.loadString(
      'assets/fonts/AtkinsonHyperlegibleNext-OFL.txt',
    );
    yield LicenseEntryWithLineBreaks(['Atkinson Hyperlegible Next'], license);
  });
  runApp(const KalkanApp());
}

class KalkanApp extends StatefulWidget {
  const KalkanApp({super.key});

  @override
  State<KalkanApp> createState() => _KalkanAppState();
}

class _KalkanAppState extends State<KalkanApp> {
  final _accounts = AccountStore();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Dolandırıcılık Kalkanı',
      debugShowCheckedModeBanner: false,
      theme: createKalkanTheme(),
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: const [Locale('tr')],
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark,
        child: child!,
      ),
      home: WelcomePage(accounts: _accounts),
    );
  }
}
