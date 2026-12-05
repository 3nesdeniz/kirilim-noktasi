import 'package:flutter/material.dart';

import '../api/backend_scope.dart';
import '../check/check_scope.dart';
import '../widgets/step_page.dart';
import 'web_guard.dart';

/// Web koruması: Chrome'da zararlı listedeki bir adres açılırsa tam ekran uyarı.
class WebGuardPage extends StatefulWidget {
  const WebGuardPage({super.key});

  @override
  State<WebGuardPage> createState() => _WebGuardPageState();
}

class _WebGuardPageState extends State<WebGuardPage> {
  WebGuardState? _state;
  bool _busy = false;
  late final AppLifecycleListener _lifecycle = AppLifecycleListener(
    // Ayardan dönünce durum yenilenir.
    onResume: _load,
  );

  WebGuard get _webGuard => CheckScope.of(context).webGuard;

  @override
  void initState() {
    super.initState();
    _lifecycle;
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_state == null) _load();
  }

  Future<void> _load() async {
    final state = await _webGuard.state();
    if (mounted) setState(() => _state = state);
  }

  Future<void> _turnOff() async {
    setState(() => _busy = true);
    await _webGuard.disable();
    await _load();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final state = _state;
    final connected = BackendScope.maybeOf(context) != null;

    Widget point(String text) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 10,
      children: [
        Icon(Icons.check_rounded, color: colors.primary, size: 22),
        Expanded(child: Text(text, style: theme.textTheme.bodyLarge)),
      ],
    );

    return StepPage(
      title: 'Web koruması',
      subtitle: 'Chrome’da zararlı listedeki bir adres açılırsa tam ekran uyarı çıkar.',
      children: [
        if (state == null)
          const Center(child: CircularProgressIndicator())
        else if (state == WebGuardState.unsupported)
          Text(
            'Bu telefonda kullanılamıyor. Yalnızca Android’de çalışır.',
            style: theme.textTheme.bodyLarge,
          )
        else ...[
          Material(
            color: colors.surface,
            borderRadius: BorderRadius.circular(20),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 10,
                children: [
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      state == WebGuardState.on ? 'Açık' : 'Kapalı',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (state == WebGuardState.off) ...[
                    Text(
                      'Açmak için Android ayarında “Dolandırıcılık Kalkanı: '
                      'web koruması”nı açın. Önce Ayarlar > Erişilebilirlik > '
                      'Yüklü uygulamalar bölümüne gidilir.',
                      style: theme.textTheme.bodyLarge,
                    ),
                    FilledButton(
                      onPressed: _webGuard.openSettings,
                      child: const Text('Ayarlardan aç'),
                    ),
                    Text(
                      'İzin gri görünüyorsa: Ayarlar > Uygulamalar > '
                      'Dolandırıcılık Kalkanı > sağ üstteki ⋮ > Kısıtlanmış '
                      'ayarlara izin ver.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ] else
                    OutlinedButton(
                      onPressed: _busy ? null : _turnOff,
                      child: const Text('Kapat'),
                    ),
                ],
              ),
            ),
          ),
          if (!connected) ...[
            const SizedBox(height: 16),
            Text(
              'Bu sürüm sunucuya bağlı değil; web koruması çalışmaz.',
              style: theme.textTheme.bodyLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          const SizedBox(height: 24),
          Semantics(
            header: true,
            child: Text(
              'Nasıl çalışır?',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              point(
                'Yalnızca Chrome’un adres çubuğundaki alan adı okunur. Sayfa '
                'içeriği, parolalar ve yazdıklarınız okunmaz.',
              ),
              point(
                'Alan adı kontrol için sunucumuza gider ve saklanmaz. '
                'Sunucumuz adresi Siber Güvenlik Başkanlığı’nın (USOM) zararlı '
                'adres listesinde de arar.',
              ),
              point(
                'Listede olmayan adreslerde hiçbir uyarı çıkmaz. Bu, adresin '
                'sorunsuz olduğu anlamına gelmez.',
              ),
            ],
          ),
        ],
      ],
    );
  }
}
