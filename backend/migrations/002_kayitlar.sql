-- Cari, borç/alacak, ödeme ve işlem geçmişi (spec: YET, CAR, KYT, ODE).

create function app_firm_id() returns uuid language sql stable as
  $$ select nullif(current_setting('app.firm_id', true), '')::uuid $$;
create function app_user_id() returns uuid language sql stable as
  $$ select nullif(current_setting('app.user_id', true), '')::uuid $$;

-- Arama Türkçe harfe ve büyüklüğe takılmaz: "isik" yazınca "Işık" bulunur
create function search_fold(value text) returns text language sql immutable as
  $$ select lower(translate(value, 'ÇĞIİÖŞÜçğıöşüÂâÎîÛû', 'cgiiosucgiosuaaiiuu')) $$;

create table contacts (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references firms(id),
  request_id uuid not null,
  name text not null check (char_length(name) between 1 and 120),
  phone text check (char_length(phone) <= 30),
  note text check (char_length(note) <= 1000),
  archived_at timestamptz,
  created_at timestamptz not null default now(),
  unique (firm_id, id),
  unique (firm_id, request_id)
);

create table debts (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references firms(id),
  request_id uuid not null,
  contact_id uuid not null,
  direction text not null check (direction in ('receivable', 'payable')),
  -- Tutar birimin en küçük parçasıyla tam sayıdır: kuruş, sent, miligram (KYT-3)
  unit text not null check (unit in ('TRY', 'USD', 'EUR', 'GBP', 'XAU24', 'XAU22')),
  amount bigint not null check (amount between 1 and 1000000000000),
  issue_date date not null,
  due_date date check (due_date >= issue_date),
  description text check (char_length(description) <= 500),
  cancelled_at timestamptz,
  cancel_reason text check (char_length(cancel_reason) between 1 and 300),
  created_at timestamptz not null default now(),
  unique (firm_id, id),
  unique (firm_id, request_id),
  foreign key (firm_id, contact_id) references contacts (firm_id, id),
  check ((cancelled_at is null) = (cancel_reason is null))
);
create index debts_due_idx on debts (firm_id, coalesce(due_date, 'infinity'::date), id) where cancelled_at is null;
create index debts_contact_idx on debts (firm_id, contact_id);

create table payments (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references firms(id),
  request_id uuid not null,
  debt_id uuid not null,
  amount bigint not null check (amount > 0),
  paid_on date not null,
  note text check (char_length(note) <= 300),
  voided_at timestamptz,
  void_reason text check (char_length(void_reason) between 1 and 300),
  created_at timestamptz not null default now(),
  unique (firm_id, request_id),
  foreign key (firm_id, debt_id) references debts (firm_id, id),
  check ((voided_at is null) = (void_reason is null))
);
create index payments_debt_idx on payments (firm_id, debt_id);

create table activity_log (
  id bigint generated always as identity primary key,
  firm_id uuid not null references firms(id),
  user_id uuid,
  action text not null,
  contact_id uuid,
  debt_id uuid,
  details jsonb not null default '{}',
  created_at timestamptz not null default now()
);
create index activity_log_debt_idx on activity_log (firm_id, debt_id, id desc);

-- Kurallar veritabanında durur: hangi uçtan gelinirse gelinsin geçerlidir.
-- Mesajdaki kod (ör. odeme_kalandan_fazla) sunucuda Türkçe açıklamaya çevrilir.

create function payments_guard() returns trigger language plpgsql as $$
declare d debts%rowtype; paid numeric;
begin
  if tg_op = 'UPDATE' then
    if old.voided_at is not null then raise exception 'odeme_zaten_iptal' using errcode = 'P0001'; end if;
    return new;
  end if;
  -- Kayıt kilitlenir: aynı anda gelen iki ödeme sırayla değerlendirilir (ODE-2)
  select * into d from debts where firm_id = new.firm_id and id = new.debt_id for update;
  if not found then raise exception 'kayit_yok' using errcode = 'P0001'; end if;
  if d.cancelled_at is not null then raise exception 'kayit_iptal' using errcode = 'P0001'; end if;
  select coalesce(sum(amount), 0) into paid from payments
    where firm_id = new.firm_id and debt_id = new.debt_id and voided_at is null;
  if paid + new.amount > d.amount then raise exception 'odeme_kalandan_fazla' using errcode = 'P0001'; end if;
  return new;
end $$;
create trigger payments_guard before insert or update on payments for each row execute function payments_guard();

create function debts_guard() returns trigger language plpgsql as $$
begin
  if tg_op = 'INSERT' then
    perform 1 from contacts where firm_id = new.firm_id and id = new.contact_id and archived_at is null for update;
    if not found then raise exception 'cari_yok_ya_da_arsivde' using errcode = 'P0001'; end if;
    return new;
  end if;
  if old.cancelled_at is not null then raise exception 'kayit_iptal' using errcode = 'P0001'; end if;
  if new.cancelled_at is not null and exists (
    select from payments where firm_id = old.firm_id and debt_id = old.id and voided_at is null
  ) then raise exception 'kaydin_odemesi_var' using errcode = 'P0001'; end if;
  return new;
end $$;
create trigger debts_guard before insert or update on debts for each row execute function debts_guard();

create function contacts_guard() returns trigger language plpgsql as $$
begin
  if new.archived_at is not null and old.archived_at is null and exists (
    select from debts d where d.firm_id = old.firm_id and d.contact_id = old.id and d.cancelled_at is null
      and d.amount > (select coalesce(sum(p.amount), 0) from payments p
                      where p.firm_id = d.firm_id and p.debt_id = d.id and p.voided_at is null)
  ) then raise exception 'carinin_acik_kaydi_var' using errcode = 'P0001'; end if;
  return new;
end $$;
create trigger contacts_guard before update on contacts for each row execute function contacts_guard();

-- Geçmişi tetikleyici yazar: uygulama rolü bu tabloya yazamaz, unutamaz, değiştiremez (KYT-7)
create function write_activity() returns trigger language plpgsql security definer set search_path = public as $$
declare act text; det jsonb := '{}'; c uuid; d uuid;
begin
  if tg_table_name = 'contacts' then
    c := new.id;
    if tg_op = 'INSERT' then act := 'cari_eklendi';
    elsif new.archived_at is distinct from old.archived_at then
      act := case when new.archived_at is null then 'cari_arsivden_cikti' else 'cari_arsivlendi' end;
    else act := 'cari_degisti'; det := jsonb_build_object('eski_ad', old.name, 'yeni_ad', new.name); end if;
  elsif tg_table_name = 'debts' then
    c := new.contact_id; d := new.id;
    if tg_op = 'INSERT' then
      act := 'kayit_eklendi';
      det := jsonb_build_object('amount', new.amount, 'unit', new.unit, 'due_date', new.due_date);
    elsif new.cancelled_at is not null then act := 'kayit_iptal'; det := jsonb_build_object('reason', new.cancel_reason);
    elsif new.due_date is distinct from old.due_date then
      act := 'vade_degisti'; det := jsonb_build_object('from', old.due_date, 'to', new.due_date);
    else act := 'aciklama_degisti'; end if;
  else
    d := new.debt_id;
    select contact_id into c from debts where id = d;
    if tg_op = 'INSERT' then act := 'odeme_eklendi'; det := jsonb_build_object('amount', new.amount, 'paid_on', new.paid_on);
    else act := 'odeme_iptal'; det := jsonb_build_object('amount', new.amount, 'reason', new.void_reason); end if;
  end if;
  insert into activity_log (firm_id, user_id, action, contact_id, debt_id, details)
    values (new.firm_id, app_user_id(), act, c, d, det);
  return null;
end $$;
create trigger contacts_activity after insert or update on contacts for each row execute function write_activity();
create trigger debts_activity after insert or update on debts for each row execute function write_activity();
create trigger payments_activity after insert or update on payments for each row execute function write_activity();

-- Her kaydın ödenen ve kalan tutarı tek yerde hesaplanır.
create view debt_balances with (security_invoker = true) as
  select d.*, c.name as contact_name, c.phone as contact_phone,
         coalesce(p.paid, 0)::bigint as paid,
         (d.amount - coalesce(p.paid, 0))::bigint as remaining
  from debts d
  join contacts c on c.firm_id = d.firm_id and c.id = d.contact_id
  left join lateral (
    select sum(amount) as paid from payments
    where firm_id = d.firm_id and debt_id = d.id and voided_at is null
  ) p on true;

alter table contacts enable row level security;
alter table debts enable row level security;
alter table payments enable row level security;
alter table activity_log enable row level security;

create policy firma on firms for all to borc_firma using (id = app_firm_id()) with check (id = app_firm_id());
create policy firma on contacts for all to borc_firma using (firm_id = app_firm_id()) with check (firm_id = app_firm_id());
create policy firma on debts for all to borc_firma using (firm_id = app_firm_id()) with check (firm_id = app_firm_id());
create policy firma on payments for all to borc_firma using (firm_id = app_firm_id()) with check (firm_id = app_firm_id());
create policy firma on activity_log for select to borc_firma using (firm_id = app_firm_id());

-- Sütun yetkisi: tutar, birim, yön ve cari sonradan değişemez (KYT-5). Silme yetkisi hiç yoktur.
grant select on firms, contacts, debts, payments, activity_log, debt_balances to borc_firma;
grant update (name) on firms to borc_firma;
grant insert (firm_id, request_id, name, phone, note), update (name, phone, note, archived_at) on contacts to borc_firma;
grant insert (firm_id, request_id, contact_id, direction, unit, amount, issue_date, due_date, description),
      update (due_date, description, cancelled_at, cancel_reason) on debts to borc_firma;
grant insert (firm_id, request_id, debt_id, amount, paid_on, note), update (voided_at, void_reason) on payments to borc_firma;
