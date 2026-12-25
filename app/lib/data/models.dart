import '../core/dates.dart';
import '../core/units.dart';
import 'api_client.dart';

enum Direction {
  receivable('receivable', 'Alacak'),
  payable('payable', 'Borç');

  const Direction(this.code, this.label);
  final String code;
  final String label;
  static Direction fromCode(Object? code) => code == 'payable' ? payable : receivable;
}

enum DebtStatus {
  open('Açık'),
  today('Bugün'),
  overdue('Geciken'),
  paid('Kapandı'),
  cancelled('İptal');

  const DebtStatus(this.label);
  final String label;
}

List<Json> _list(Object? value) => (value! as List<Object?>).cast<Json>();
DateTime? _day(Object? value) => value == null ? null : parseDay(value as String);

class Balance {
  Balance(Json j)
    : direction = Direction.fromCode(j['direction']),
      unit = Unit.fromCode(j['unit']! as String),
      remaining = j['remaining']! as int,
      overdue = j['overdue'] as int? ?? 0;

  final Direction direction;
  final Unit unit;
  final int remaining;
  final int overdue;
}

class Contact {
  Contact(Json j)
    : id = j['id']! as String,
      name = j['name']! as String,
      phone = j['phone'] as String?,
      note = j['note'] as String?,
      archived = j['archived']! as bool,
      balances = _list(j['balances']).map(Balance.new).toList();

  final String id;
  final String name;
  final String? phone;
  final String? note;
  final bool archived;
  final List<Balance> balances;
}

class Debt {
  Debt(Json j)
    : id = j['id']! as String,
      contactId = j['contactId']! as String,
      contactName = j['contactName']! as String,
      direction = Direction.fromCode(j['direction']),
      unit = Unit.fromCode(j['unit']! as String),
      amount = j['amount']! as int,
      paid = j['paid']! as int,
      remaining = j['remaining']! as int,
      issueDate = parseDay(j['issueDate']! as String),
      dueDate = _day(j['dueDate']),
      description = j['description'] as String?,
      cancelReason = j['cancelReason'] as String?,
      status = DebtStatus.values.byName(j['status']! as String);

  final String id;
  final String contactId;
  final String contactName;
  final Direction direction;
  final Unit unit;
  final int amount;
  final int paid;
  final int remaining;
  final DateTime issueDate;
  final DateTime? dueDate;
  final String? description;
  final String? cancelReason;
  final DebtStatus status;

  bool get isOpen => status != DebtStatus.paid && status != DebtStatus.cancelled;
}

class Payment {
  Payment(Json j)
    : id = j['id']! as String,
      amount = j['amount']! as int,
      paidOn = parseDay(j['paidOn']! as String),
      note = j['note'] as String?,
      voidReason = j['voidReason'] as String?;

  final String id;
  final int amount;
  final DateTime paidOn;
  final String? note;
  final String? voidReason;
}

class HistoryEntry {
  HistoryEntry(Json j)
    : action = j['action']! as String,
      details = j['details']! as Json,
      at = DateTime.parse(j['createdAt']! as String);

  final String action;
  final Json details;
  final DateTime at;

  String describe(Unit unit) {
    String date(Object? iso) => iso == null ? 'belli değil' : longDate(parseDay(iso as String));
    return switch (action) {
      'kayit_eklendi' => 'Kayıt eklendi: ${unit.format(details['amount']! as int)}',
      'vade_degisti' => 'Vade değişti: ${date(details['from'])} yerine ${date(details['to'])}',
      'aciklama_degisti' => 'Açıklama değişti',
      'odeme_eklendi' => 'Ödeme girildi: ${unit.format(details['amount']! as int)}',
      'odeme_iptal' => 'Ödeme iptal edildi: ${unit.format(details['amount']! as int)}',
      'kayit_iptal' => 'Kayıt iptal edildi',
      _ => 'Değişiklik yapıldı',
    };
  }
}

class DebtDetail extends Debt {
  DebtDetail(super.j)
    : payments = _list(j['payments']).map(Payment.new).toList(),
      history = _list(j['history']).map(HistoryEntry.new).toList();

  final List<Payment> payments;
  final List<HistoryEntry> history;
}

class Summary {
  Summary(Json j)
    : totals = _list(j['totals']).map(Balance.new).toList(),
      todayCount = j['todayCount']! as int,
      overdueCount = j['overdueCount']! as int,
      weekCount = j['weekCount']! as int,
      dueToday = _list(j['dueToday']).map(Debt.new).toList(),
      overdue = _list(j['overdue']).map(Debt.new).toList(),
      week = _list(j['week']).map(Debt.new).toList();

  final List<Balance> totals;
  final int todayCount;
  final int overdueCount;
  final int weekCount;
  final List<Debt> dueToday;
  final List<Debt> overdue;
  final List<Debt> week;

  bool get isEmpty => totals.isEmpty;
}

class Profile {
  Profile(Json j) : fullName = j['fullName']! as String, email = j['email']! as String, firmName = j['firmName']! as String;

  final String fullName;
  final String email;
  final String firmName;
}

class Device {
  Device(Json j)
    : id = j['id']! as String,
      name = j['device']! as String,
      ip = j['ip'] as String?,
      lastUsedAt = DateTime.parse(j['lastUsedAt']! as String),
      current = j['current']! as bool;

  final String id;
  final String name;
  final String? ip;
  final DateTime lastUsedAt;
  final bool current;
}

class LoginEvent {
  LoginEvent(Json j)
    : kind = j['kind']! as String,
      success = j['outcome'] == 'success',
      ip = j['ip'] as String?,
      device = j['device']! as String,
      at = DateTime.parse(j['createdAt']! as String);

  final String kind;
  final bool success;
  final String? ip;
  final String device;
  final DateTime at;

  String get title => switch (kind) {
    'register' => 'Hesap açıldı',
    'password_reset' => 'Parola sıfırlandı',
    _ => success ? 'Giriş yapıldı' : 'Yanlış parola denendi',
  };
}

class Page<T> {
  const Page(this.items, this.next);
  final List<T> items;
  final String? next;
}
