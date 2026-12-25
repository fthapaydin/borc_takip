import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../data/api_client.dart';

String errorText(Object e) => e is ApiException ? e.message : 'Beklenmeyen bir hata oldu. Lütfen tekrar deneyin.';

void showMessage(BuildContext context, String text) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(text)));

Future<T?> push<T>(BuildContext context, Widget screen) => Navigator.of(context).push<T>(MaterialPageRoute<T>(builder: (_) => screen));

/// Geniş ekranda (web, tablet) satırlar aşırı uzamaz.
class Narrow extends StatelessWidget {
  const Narrow({required this.child, super.key});
  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640), child: child),
  );
}

/// Yükleniyor, hata ve dolu halleri. Yenilenirken eski veri ekranda kalır.
class AsyncView<T> extends StatelessWidget {
  const AsyncView({required this.value, required this.onRetry, required this.builder, super.key});
  final AsyncValue<T> value;
  final VoidCallback onRetry;
  final Widget Function(T data) builder;

  @override
  Widget build(BuildContext context) => switch (value) {
    AsyncValue<T>(hasValue: true, :final T value) => builder(value),
    AsyncValue<T>(:final Object error) => Problem(message: errorText(error), onRetry: onRetry),
    _ => const Center(child: CircularProgressIndicator()),
  };
}

class Problem extends StatelessWidget {
  const Problem({required this.message, required this.onRetry, super.key});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          OutlinedButton(onPressed: onRetry, child: const Text('Tekrar dene')),
        ],
      ),
    ),
  );
}

class EmptyNote extends StatelessWidget {
  const EmptyNote({required this.title, this.body, super.key});
  final String title;
  final String? body;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 32, 20, 32),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        if (body != null) ...<Widget>[const SizedBox(height: 6), Text(body!, style: TextStyle(color: Tones.of(context).muted))],
      ],
    ),
  );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {this.trailing, this.color, super.key});
  final String text;
  final String? trailing;
  final Color? color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 28, 20, 8),
    child: Row(
      children: <Widget>[
        Expanded(
          child: Semantics(
            header: true,
            child: Text(text, style: Theme.of(context).textTheme.titleMedium?.copyWith(color: color)),
          ),
        ),
        if (trailing != null) Text(trailing!, style: TextStyle(color: Tones.of(context).muted)),
      ],
    ),
  );
}

/// Defter yaprağı: üstü ve altı çizgili, satırları ince çizgiyle ayrılan blok.
class Sheet extends StatelessWidget {
  const Sheet({required this.children, super.key});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final Tones ink = Tones.of(context);
    return Material(
      color: ink.sheet,
      shape: Border.symmetric(horizontal: BorderSide(color: ink.rule)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (final (int i, Widget child) in children.indexed) ...<Widget>[if (i > 0) const Divider(indent: 20), child],
        ],
      ),
    );
  }
}

/// Bekleyen işlemde kilitlenir; iki kez basılamaz.
class BusyButton extends StatelessWidget {
  const BusyButton({required this.label, required this.busy, required this.onPressed, super.key});
  final String label;
  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: busy ? null : onPressed,
    child: busy
        ? Semantics(
            label: 'Bekleyin',
            child: const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)),
          )
        : Text(label),
  );
}

/// Form ekranlarının ortak davranışı: tek istek, tek hata satırı.
mixin SubmitState<W extends ConsumerStatefulWidget> on ConsumerState<W> {
  bool busy = false;
  String? error;

  Future<void> submit(Future<void> Function() work) async {
    if (busy) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await work();
    } catch (e) {
      if (mounted) setState(() => error = errorText(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget errorLine() => error == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Semantics(
            liveRegion: true,
            child: Text(
              error!,
              key: const ValueKey<String>('hata'),
              style: TextStyle(color: Tones.of(context).late, fontWeight: FontWeight.w500),
            ),
          ),
        );
}

/// İptal nedenini sorar; vazgeçilirse null döner.
Future<String?> askReason(BuildContext context, {required String title, required String body, required String action}) {
  final TextEditingController text = TextEditingController();
  final GlobalKey<FormState> form = GlobalKey<FormState>();
  return showDialog<String>(
    context: context,
    builder: (BuildContext context) => AlertDialog(
      title: Text(title),
      content: Form(
        key: form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(body),
            const SizedBox(height: 16),
            TextFormField(
              key: const ValueKey<String>('neden'),
              controller: text,
              autofocus: true,
              maxLength: 300,
              decoration: const InputDecoration(labelText: 'Neden', counterText: ''),
              validator: (String? v) => v!.trim().isEmpty ? 'Kısaca nedenini yazın.' : null,
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
        TextButton(
          onPressed: () {
            if (form.currentState!.validate()) Navigator.pop(context, text.text.trim());
          },
          child: Text(action, style: TextStyle(color: Tones.of(context).late)),
        ),
      ],
    ),
  );
}

Future<bool> confirm(BuildContext context, {required String title, required String body, required String action}) async =>
    await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Vazgeç')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: Text(action)),
        ],
      ),
    ) ??
    false;

/// Solda ad, sağda tutar. Büyük yazıda ya da uzun tutarda sağ taraf en çok %60 yer kaplar ve küçülür.
class SplitRow extends StatelessWidget {
  const SplitRow({required this.left, required this.right, super.key});
  final Widget left;
  final Widget right;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (BuildContext context, BoxConstraints box) => Row(
      children: <Widget>[
        Expanded(child: left),
        const SizedBox(width: 12),
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: box.maxWidth * 0.6),
          child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: right),
        ),
      ],
    ),
  );
}
