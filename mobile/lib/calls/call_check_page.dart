import 'package:flutter/material.dart';

import '../check/check_scope.dart';
import '../widgets/step_page.dart';
import 'call_check.dart';

class CallCheckPage extends StatefulWidget {
  const CallCheckPage({super.key});

  @override
  State<CallCheckPage> createState() => _CallCheckPageState();
}

class _CallCheckPageState extends State<CallCheckPage> {
  CallCheckState? _state;
  bool _busy = false;
  String? _message;

  CallCheck get _callCheck => CheckScope.of(context).callCheck;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_state == null) _load();
  }

  Future<void> _load() async {
    final state = await _callCheck.state();
    if (mounted) setState(() => _state = state);
  }

  Future<void> _toggle(bool on) async {
    setState(() {
      _busy = true;
      _message = null;
    });
    var enabled = false;
    if (on) {
      enabled = await _callCheck.enable();
    } else {
      await _callCheck.disable();
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _state = enabled ? CallCheckState.on : CallCheckState.off;
      if (on && !enabled) {
        _message = 'İzin verilmedi. Arama kontrolü kapalı.';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final state = _state;

    return StepPage(
      title: 'Arama kontrolü',
      subtitle: 'Şikâyet edilen bir numara arayınca bildirim gelir.',
      children: [
        if (state == null)
          const Center(child: CircularProgressIndicator())
        else if (state == CallCheckState.unsupported)
          Text(
            'Bu telefonda kullanılamıyor. Android 10 ya da üzeri gerekir.',
            style: theme.textTheme.bodyLarge,
          )
        else ...[
          Material(
            color: colors.surface,
            borderRadius: BorderRadius.circular(20),
            clipBehavior: Clip.antiAlias,
            child: SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 18,
                vertical: 8,
              ),
              title: Text(
                'Gelen aramaları kontrol et',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontSize: 18,
                ),
              ),
              subtitle: Text(
                state == CallCheckState.on ? 'Açık' : 'Kapalı',
                style: theme.textTheme.bodyLarge,
              ),
              value: state == CallCheckState.on,
              onChanged: _busy ? null : _toggle,
            ),
          ),
          if (_message case final message?) ...[
            const SizedBox(height: 12),
            Semantics(
              liveRegion: true,
              child: Text(
                message,
                style: theme.textTheme.bodyLarge?.copyWith(color: colors.error),
              ),
            ),
          ],
          const SizedBox(height: 20),
          for (final line in const [
            'Yalnızca rehberinizde olmayan numaralar sorulur.',
            'Arama kaydedilmez ve engellenmez.',
            'Arayan numara kontrol için sunucuya sorulur.',
            'Açarken Android bildirim ve arayan numara izni ister.',
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                line,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ],
    );
  }
}
