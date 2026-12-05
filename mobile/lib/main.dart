import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'account/account.dart';
import 'calls/call_check.dart';
import 'check/check_scope.dart';
import 'check/message_checker.dart';
import 'check/voice_recorder.dart';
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
  const KalkanApp({
    super.key,
    this.checker,
    this.pickScreenshot,
    this.pickAudio,
    this.callCheck,
    this.recorder,
  });

  /// Boşsa gerçek servis, galeri ve dosya seçici kullanılır.
  final MessageChecker? checker;
  final ScreenshotPicker? pickScreenshot;
  final AudioPicker? pickAudio;
  final CallCheck? callCheck;
  final VoiceRecorder? recorder;

  @override
  State<KalkanApp> createState() => _KalkanAppState();
}

class _KalkanAppState extends State<KalkanApp> {
  final _accounts = AccountStore();
  late final _checker = widget.checker ?? HttpMessageChecker();
  late final _recorder = widget.recorder ?? MicRecorder();

  @override
  Widget build(BuildContext context) {
    final app = MaterialApp(
      title: 'Dolandırıcılık Kalkanı',
      debugShowCheckedModeBanner: false,
      theme: createKalkanTheme(),
      scrollBehavior: const _NoStretchScrollBehavior(),
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: const [Locale('tr')],
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark,
        child: child!,
      ),
      home: WelcomePage(accounts: _accounts),
    );
    return CheckScope(
      checker: _checker,
      pickScreenshot: widget.pickScreenshot ?? pickScreenshotFromGallery,
      pickAudio: widget.pickAudio ?? pickAudioFile,
      callCheck: widget.callCheck ?? const PlatformCallCheck(),
      recorder: _recorder,
      child: app,
    );
  }
}

/// Kaydırma sonunda ekran esnemez ve yaylanmaz.
class _NoStretchScrollBehavior extends MaterialScrollBehavior {
  const _NoStretchScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const ClampingScrollPhysics();

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;
}
