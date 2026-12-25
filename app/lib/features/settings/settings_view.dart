import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state.dart';
import '../../widgets/common.dart';
import 'change_password_screen.dart';
import 'security_screens.dart';

class SettingsView extends ConsumerWidget {
  const SettingsView({super.key});

  Future<void> _rename(BuildContext context, WidgetRef ref, String current) async {
    final TextEditingController text = TextEditingController(text: current);
    final String? name = await showDialog<String>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Firma adı'),
        content: TextField(
          controller: text,
          autofocus: true,
          maxLength: 120,
          decoration: const InputDecoration(counterText: ''),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
          TextButton(onPressed: () => Navigator.pop(context, text.text.trim()), child: const Text('Kaydet')),
        ],
      ),
    );
    if (name == null || name.isEmpty || name == current) return;
    try {
      await ref.read(accountProvider).renameFirm(name);
      ref.invalidate(profileProvider);
    } catch (e) {
      if (context.mounted) showMessage(context, errorText(e));
    }
  }

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    final bool yes = await confirm(
      context,
      title: 'Çıkış yapılsın mı?',
      body: 'Bu telefondaki hatırlatmalar da kapanır. Kayıtlarınız silinmez.',
      action: 'Çıkış yap',
    );
    if (yes) await ref.read(sessionProvider.notifier).signOut();
  }

  Future<void> _reminders(BuildContext context, WidgetRef ref, bool on) async {
    if (on && !await ref.read(notificationsProvider).requestPermission() && context.mounted) {
      showMessage(context, 'Bildirim izni kapalı. Telefonun ayarlarından açabilirsiniz.');
    }
    await ref.read(remindersProvider.notifier).set(on ? 'acik' : 'kapali');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<Profile> profile = ref.watch(profileProvider);
    final String theme = ref.watch(themeProvider) ?? 'sistem';
    return ListView(
      padding: const EdgeInsets.only(bottom: 40),
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Text('Ayarlar', style: Theme.of(context).textTheme.headlineSmall),
        ),
        if (profile.value case final Profile p)
          Sheet(
            children: <Widget>[
              ListTile(
                title: Text(p.firmName),
                subtitle: const Text('Firma adı'),
                trailing: const Icon(Icons.edit_outlined),
                onTap: () => _rename(context, ref, p.firmName),
              ),
              ListTile(title: Text(p.fullName), subtitle: Text(p.email)),
            ],
          )
        else if (profile.hasError)
          Problem(message: errorText(profile.error!), onRetry: () => ref.invalidate(profileProvider)),
        const SectionTitle('Hatırlatma ve görünüm'),
        Sheet(
          children: <Widget>[
            SwitchListTile(
              title: const Text('Vade bildirimleri'),
              subtitle: const Text('3 gün önce, vade günü ve ertesi gün saat 09.00'),
              value: ref.watch(remindersProvider) != 'kapali',
              onChanged: (bool on) => _reminders(context, ref, on),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              child: SegmentedButton<String>(
                showSelectedIcon: false,
                segments: const <ButtonSegment<String>>[
                  ButtonSegment<String>(value: 'sistem', label: Text('Telefona uy')),
                  ButtonSegment<String>(value: 'acik', label: Text('Açık')),
                  ButtonSegment<String>(value: 'koyu', label: Text('Koyu')),
                ],
                selected: <String>{theme},
                onSelectionChanged: (Set<String> s) => ref.read(themeProvider.notifier).set(s.first),
              ),
            ),
          ],
        ),
        const SectionTitle('Güvenlik'),
        Sheet(
          children: <Widget>[
            ListTile(
              title: const Text('Parolayı değiştir'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => push<void>(context, const ChangePasswordScreen()),
            ),
            ListTile(
              title: const Text('Açık cihazlar'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => push<void>(context, const DevicesScreen()),
            ),
            ListTile(
              title: const Text('Giriş geçmişi'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => push<void>(context, const LoginsScreen()),
            ),
          ],
        ),
        const SizedBox(height: 28),
        Sheet(
          children: <Widget>[
            ListTile(
              key: const ValueKey<String>('cikis'),
              title: Text(
                'Çıkış yap',
                style: TextStyle(color: Tones.of(context).late, fontWeight: FontWeight.w600),
              ),
              onTap: () => _signOut(context, ref),
            ),
          ],
        ),
      ],
    );
  }
}
