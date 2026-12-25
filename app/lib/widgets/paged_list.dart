import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../state.dart';
import 'common.dart';

/// Sayfa sayfa yüklenen liste (VAD-5). `source` değişince baştan yüklenir, kayıtlar
/// değişince eldeki satırlar ekrandayken yenilenir.
class PagedList<T> extends StatefulWidget {
  const PagedList({required this.source, required this.fetch, required this.row, required this.empty, super.key});

  final Object source;
  final Future<Chunk<T>> Function(String? after) fetch;
  final Widget Function(T item) row;
  final Widget empty;

  @override
  State<PagedList<T>> createState() => _PagedListState<T>();
}

class _PagedListState<T> extends State<PagedList<T>> {
  List<T>? _items;
  String? _next;
  Object? _error;
  bool _loading = false;
  int _run = 0;
  late final ProviderSubscription<int> _version;

  @override
  void initState() {
    super.initState();
    _version = ProviderScope.containerOf(context, listen: false).listen<int>(ledgerVersionProvider, (_, _) => _load());
    _load();
  }

  @override
  void dispose() {
    _version.close();
    super.dispose();
  }

  @override
  void didUpdateWidget(PagedList<T> old) {
    super.didUpdateWidget(old);
    if (old.source == widget.source) return;
    _items = null;
    _load();
  }

  Future<void> _load({bool more = false}) async {
    if (more && (_loading || _next == null)) return;
    // Filtre değişince geç gelen eski yanıt yok sayılır
    final int run = ++_run;
    _loading = true;
    _error = null;
    try {
      final Chunk<T> page = await widget.fetch(more ? _next : null);
      if (!mounted || run != _run) return;
      setState(() {
        _items = <T>[if (more) ..._items!, ...page.items];
        _next = page.next;
      });
    } catch (e) {
      if (mounted && run == _run) setState(() => _error = e);
    } finally {
      if (run == _run) _loading = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<T>? items = _items;
    if (items == null) {
      return _error == null ? const Center(child: CircularProgressIndicator()) : Problem(message: errorText(_error!), onRetry: () => setState(_load));
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 96),
        itemCount: items.isEmpty ? 1 : items.length + (_next == null ? 0 : 1),
        separatorBuilder: (_, _) => const Divider(indent: 20),
        itemBuilder: (BuildContext context, int i) {
          if (items.isEmpty) return widget.empty;
          if (i < items.length) return widget.row(items[i]);
          if (_error != null) return Problem(message: errorText(_error!), onRetry: () => setState(() => _load(more: true)));
          WidgetsBinding.instance.addPostFrameCallback((_) => _load(more: true));
          return const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          );
        },
      ),
    );
  }
}
