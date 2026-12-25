import '../core/dates.dart';
import '../core/units.dart';
import 'api_client.dart';
import 'models.dart';

Chunk<T> _page<T>(Json json, T Function(Json) read) =>
    Chunk<T>((json['items']! as List<Object?>).cast<Json>().map(read).toList(), json['next'] as String?);

/// Cari, borç/alacak ve ödeme uçları. `requestId` ekranda bir kez üretilir:
/// düğmeye iki kez basmak ya da yeniden denemek ikinci kayıt açmaz (ODE-3).
class Ledger {
  const Ledger(this._api);
  final ApiClient _api;

  Future<Summary> summary() async => Summary(await _api.get('/summary'));

  Future<Chunk<Contact>> contacts({String search = '', bool archived = false, String? after}) async =>
      _page(await _api.get('/contacts', <String, String>{'q': search, 'archived': '$archived', 'after': ?after}), Contact.new);
  Future<Contact> contact(String id) async => Contact(await _api.get('/contacts/$id'));
  Future<String> addContact(String requestId, {required String name, String? phone, String? note}) async =>
      (await _api.post('/contacts', <String, Object?>{'requestId': requestId, 'name': name, 'phone': phone, 'note': note}))['id']! as String;
  Future<void> updateContact(String id, {required String name, String? phone, String? note}) =>
      _api.put('/contacts/$id', <String, Object?>{'name': name, 'phone': phone, 'note': note});
  Future<void> archiveContact(String id, {required bool archived}) => _api.post('/contacts/$id/archive', <String, Object?>{'archived': archived});

  Future<Chunk<Debt>> debts({required String status, Direction? direction, String? contactId, String? after}) async => _page(
    await _api.get('/debts', <String, String>{'status': status, 'direction': ?direction?.code, 'contactId': ?contactId, 'after': ?after}),
    Debt.new,
  );
  Future<List<Debt>> reminders() async => _page(await _api.get('/debts/reminders'), Debt.new).items;
  Future<DebtDetail> debt(String id) async => DebtDetail(await _api.get('/debts/$id'));
  Future<String> addDebt(
    String requestId, {
    required String contactId,
    required Direction direction,
    required Unit unit,
    required int amount,
    required DateTime issueDate,
    required DateTime? dueDate,
    String? description,
  }) async =>
      (await _api.post('/debts', <String, Object?>{
            'requestId': requestId,
            'contactId': contactId,
            'direction': direction.code,
            'unit': unit.code,
            'amount': amount,
            'issueDate': isoDay(issueDate),
            'dueDate': dueDate == null ? null : isoDay(dueDate),
            'description': description,
          }))['id']!
          as String;
  Future<void> updateDebt(String id, {required DateTime? dueDate, String? description}) =>
      _api.patch('/debts/$id', <String, Object?>{'dueDate': dueDate == null ? null : isoDay(dueDate), 'description': description});
  Future<void> cancelDebt(String id, String reason) => _api.post('/debts/$id/cancel', <String, Object?>{'reason': reason});

  Future<void> addPayment(String requestId, String debtId, {required int amount, required DateTime paidOn, String? note}) =>
      _api.post('/debts/$debtId/payments', <String, Object?>{'requestId': requestId, 'amount': amount, 'paidOn': isoDay(paidOn), 'note': note});
  Future<void> voidPayment(String debtId, String paymentId, String reason) =>
      _api.post('/debts/$debtId/payments/$paymentId/void', <String, Object?>{'reason': reason});
}

class Account {
  const Account(this._api);
  final ApiClient _api;

  Future<String> register({required String fullName, required String firmName, required String email, required String password}) async =>
      (await _api.open('/auth/register', <String, Object?>{
            'fullName': fullName,
            'firmName': firmName,
            'email': email,
            'password': password,
          }))['registrationId']!
          as String;
  Future<void> verifyRegistration(String registrationId, String code) async =>
      _api.acceptTokens(await _api.open('/auth/register/verify', <String, Object?>{'registrationId': registrationId, 'code': code}));
  Future<void> login(String email, String password) async =>
      _api.acceptTokens(await _api.open('/auth/login', <String, Object?>{'email': email, 'password': password}));
  Future<String> forgotPassword(String email) async =>
      (await _api.open('/auth/forgot-password', <String, Object?>{'email': email}))['resetId']! as String;
  Future<void> resetPassword(String resetId, String code, String newPassword) =>
      _api.open('/auth/reset-password', <String, Object?>{'resetId': resetId, 'code': code, 'newPassword': newPassword});

  Future<Profile> profile() async => Profile(await _api.get('/me'));
  Future<void> renameFirm(String name) => _api.patch('/firm', <String, Object?>{'name': name});
  Future<void> changePassword(String current, String next) =>
      _api.post('/me/password', <String, Object?>{'currentPassword': current, 'newPassword': next});
  Future<List<Device>> devices() async => _page(await _api.get('/me/sessions'), Device.new).items;
  Future<void> closeDevice(String id) => _api.delete('/me/sessions/$id');
  Future<void> closeOtherDevices() => _api.post('/me/sessions/close-others');
  Future<List<LoginEvent>> logins() async => _page(await _api.get('/me/logins'), LoginEvent.new).items;
}
