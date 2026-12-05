import 'dart:async';

import 'package:flutter/widgets.dart';

import '../account/account.dart';
import 'backend.dart';
import 'backend_scope.dart';
import 'group_actions.dart';

/// Sunucuya bağlıyken ekranı 15 saniyede bir yeniler: yeni uyarılar ve
/// kişilerin onay durumu. Sunucu yoksa hiçbir şey yapmaz.
class LivePoll extends StatefulWidget {
  const LivePoll({super.key, required this.account, required this.builder});

  final Account account;
  final WidgetBuilder builder;

  static const every = Duration(seconds: 15);

  @override
  State<LivePoll> createState() => _LivePollState();
}

class _LivePollState extends State<LivePoll> {
  Timer? _timer;

  /// Bu ekranın en son çizdiği hesap sürümü. Ana sayfa da aynı hesabı
  /// yokladığı için değişikliği önce o görmüş olabilir.
  int _seen = 0;

  @override
  void initState() {
    super.initState();
    _seen = widget.account.revision;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_timer == null && BackendScope.maybeOf(context) != null) {
      _timer = Timer.periodic(LivePoll.every, (_) => _tick());
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _tick() async {
    if (!mounted) return;
    try {
      await GroupActions.of(context, widget.account).pollEvents();
      if (mounted && widget.account.revision != _seen) {
        setState(() => _seen = widget.account.revision);
      }
    } on ApiException {
      // Ağ kesintisi sessiz geçer; oturum bitişini ana sayfa ele alır.
    }
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}
