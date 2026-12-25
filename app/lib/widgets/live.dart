import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:material_ui/material_ui.dart';

/// `ref.watch`, üstü başka ekranla örtülen ekranı duraklatır; ödeme girip dönünce değişikliği
/// kaçırabildiği görüldü. Bu parça duraklatmadan dinler: alttaki ekran her zaman günceldir.
class Live<T> extends StatefulWidget {
  const Live(this.provider, {required this.builder, super.key});
  final ProviderListenable<T> provider;
  final Widget Function(BuildContext context, T value) builder;

  @override
  State<Live<T>> createState() => _LiveState<T>();
}

class _LiveState<T> extends State<Live<T>> {
  ProviderSubscription<T>? _subscription;

  void _listen() {
    _subscription?.close();
    _subscription = ProviderScope.containerOf(context, listen: false).listen<T>(widget.provider, (_, _) {
      if (mounted) setState(() {});
    });
  }

  @override
  void initState() {
    super.initState();
    _listen();
  }

  @override
  void didUpdateWidget(Live<T> old) {
    super.didUpdateWidget(old);
    if (old.provider != widget.provider) _listen();
  }

  @override
  void dispose() {
    _subscription?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _subscription!.read());
}
