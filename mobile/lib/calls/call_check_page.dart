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
  bool _showsScreen = false;
  bool _busy = false;
  String? _message;

  CallCheck get _callCheck => CheckScope.of(context).callCheck;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_state == null) _load();
  }

  Future<void> _load() async {
    final callCheck = _callCheck;
    final state = await callCheck.state();
    final showsScreen =
        state == CallCheckState.on && await callCheck.showsScreen();
    if (mounted) {
      setState(() {
        _state = state;
        _showsScreen = showsScreen;
      });
    }
  }

  Future<void> _chooseScreen(bool? value) async {
    if (value == null || _busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    final result = await _callCheck.setShowsScreen(value);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _showsScreen = result;
      if (value && !result) {
        _message = 'İzin verilmedi. Yalnızca bildirim gelecek.';
      }
    });
  }

  Future<void> _toggle(bool on) async {
    setState(() {
      _busy = true;
      _message = null;
    });
    final callCheck = _callCheck;
    var enabled = false;
    var showsScreen = false;
    if (on) {
      enabled = await callCheck.enable();
      if (enabled) showsScreen = await callCheck.showsScreen();
    } else {
      await callCheck.disable();
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _showsScreen = showsScreen;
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
          if (state == CallCheckState.on) ...[
            const SizedBox(height: 20),
            Semantics(
              header: true,
              child: Text(
                'Uyarı nasıl gelsin?',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 10),
            RadioGroup<bool>(
              groupValue: _showsScreen,
              onChanged: _chooseScreen,
              child: const Column(
                spacing: 10,
                children: [
                  _Choice(
                    value: false,
                    title: 'Bildirim',
                    description: 'Telefonun bildirim alanında görünür.',
                  ),
                  _Choice(
                    value: true,
                    title: 'Bildirim ve uyarı ekranı',
                    description:
                        'Arama gelince büyük bir uyarı ekranı açılır. '
                        'Bildirimi kaçırabilecek kişiler için.',
                  ),
                ],
              ),
            ),
          ],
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
            'Uyarı ekranı için Android ek bir izin isteyebilir.',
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

class _Choice extends StatelessWidget {
  const _Choice({
    required this.value,
    required this.title,
    required this.description,
  });

  final bool value;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: RadioListTile<bool>(
        value: value,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        title: Text(
          title,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
        subtitle: Text(
          description,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontSize: 15,
          ),
        ),
      ),
    );
  }
}
