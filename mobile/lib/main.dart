import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'account/account.dart';
import 'account/read_store.dart';
import 'api/backend.dart';
import 'api/backend_scope.dart';
import 'calls/call_check.dart';
import 'check/check_scope.dart';
import 'check/message_checker.dart';
import 'check/voice_recorder.dart';
import 'theme/kalkan_theme.dart';
import 'webguard/web_guard.dart';
import 'welcome/welcome_page.dart';

/// Boş değilse uygulama bu API’ye bağlanır (ör. http://127.0.0.1:5080).
const _backendUrl = String.fromEnvironment('KALKAN_BACKEND_URL');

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
    this.backend,
    this.checker,
    this.pickScreenshot,
    this.pickAudio,
    this.callCheck,
    this.webGuard,
    this.readStore,
    this.recorder,
  });

  /// Boşsa `KALKAN_BACKEND_URL` tanımlıysa o adres kullanılır; o da yoksa
  /// uygulama önizleme kipindedir ve kayıtlar yalnızca bellekte durur.
  final Backend? backend;

  /// Boşsa gerçek servis, galeri ve dosya seçici kullanılır.
  final MessageChecker? checker;
  final ScreenshotPicker? pickScreenshot;
  final AudioPicker? pickAudio;
  final CallCheck? callCheck;
  final WebGuard? webGuard;

  /// Boşsa okunan uyarılar telefonda saklanır.
  final ReadStore? readStore;
  final VoiceRecorder? recorder;

  @override
  State<KalkanApp> createState() => _KalkanAppState();
}

class _KalkanAppState extends State<KalkanApp> {
  final _accounts = AccountStore();
  late final Backend? _backend =
      widget.backend ??
      (_backendUrl.isEmpty
          ? null
          : HttpBackend(baseUrl: Uri.parse(_backendUrl)));
  late final _checker =
      widget.checker ??
      (_backend == null
          ? HttpMessageChecker()
          : HttpMessageChecker(
              baseUrl: _backend.baseUrl,
              token: () => _backend.token,
            ));
  late final _recorder = widget.recorder ?? MicRecorder();

  @override
  Widget build(BuildContext context) {
    final app = MaterialApp(
      title: 'TruSend',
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
    return BackendScope(
      backend: _backend,
      child: CheckScope(
        checker: _checker,
        pickScreenshot: widget.pickScreenshot ?? pickScreenshotFromGallery,
        pickAudio: widget.pickAudio ?? pickAudioFile,
        callCheck:
            widget.callCheck ??
            PlatformCallCheck(apiUrl: _backend?.baseUrl.toString()),
        webGuard: widget.webGuard ?? const PlatformWebGuard(),
        readStore: widget.readStore ?? const PrefsReadStore(),
        recorder: _recorder,
        child: app,
      ),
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
