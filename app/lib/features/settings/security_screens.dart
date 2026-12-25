import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state.dart';
import '../../widgets/common.dart';

final FutureProvider<List<Device>> _devicesProvider = FutureProvider.autoDispose<List<Device>>((Ref ref) => ref.watch(accountProvider).devices());
final FutureProvider<List<LoginEvent>> _loginsProvider = FutureProvider.autoDispose<List<LoginEvent>>(
  (Ref ref) => ref.watch(accountProvider).logins(),
);

String _where(String? ip, DateTime at) => <String>[dateTimeText(at), if (ip != null) 'IP $ip'].join(', ');

class DevicesScreen extends ConsumerWidget {
  const DevicesScreen({super.key});

  Future<void> _close(BuildContext context, WidgetRef ref, Future<void> Function() work) async {
    try {
      await work();
    } catch (e) {
      if (context.mounted) showMessage(context, errorText(e));
    }
    ref.invalidate(_devicesProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('Açık cihazlar')),
    body: Narrow(
      child: AsyncView<List<Device>>(
        value: ref.watch(_devicesProvider),
        onRetry: () => ref.invalidate(_devicesProvider),
        builder: (List<Device> devices) => ListView(
          padding: const EdgeInsets.symmetric(vertical: 12),
          children: <Widget>[
            Sheet(
              children: <Widget>[
                for (final Device d in devices)
                  ListTile(
                    title: Text(d.name),
                    subtitle: Text(d.current ? 'Bu cihaz' : _where(d.ip, d.lastUsedAt)),
                    trailing: d.current
                        ? null
                        : TextButton(
                            onPressed: () => _close(context, ref, () => ref.read(accountProvider).closeDevice(d.id)),
                            child: const Text('Kapat'),
                          ),
                  ),
              ],
            ),
            if (devices.length > 1)
              Padding(
                padding: const EdgeInsets.all(20),
                child: OutlinedButton(
                  onPressed: () => _close(context, ref, ref.read(accountProvider).closeOtherDevices),
                  child: const Text('Diğer cihazların hepsini kapat'),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class LoginsScreen extends ConsumerWidget {
  const LoginsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('Giriş geçmişi')),
    body: Narrow(
      child: AsyncView<List<LoginEvent>>(
        value: ref.watch(_loginsProvider),
        onRetry: () => ref.invalidate(_loginsProvider),
        builder: (List<LoginEvent> events) => ListView(
          padding: const EdgeInsets.symmetric(vertical: 12),
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Text('Tanımadığınız bir giriş görürseniz parolanızı değiştirin.', style: TextStyle(color: Tones.of(context).muted)),
            ),
            Sheet(
              children: <Widget>[
                for (final LoginEvent e in events)
                  ListTile(
                    title: Text(
                      e.title,
                      style: TextStyle(color: e.success ? null : Tones.of(context).late, fontWeight: FontWeight.w500),
                    ),
                    subtitle: Text('${e.device}\n${_where(e.ip, e.at)}'),
                    isThreeLine: true,
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
