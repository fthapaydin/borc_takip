-- Hesap, oturum ve giriş kayıtları (spec: HSP, OTR, YET-3).
--
-- İki veritabanı rolü vardır ve ikisi de tablo sahibi değildir:
--   borc_oturum : yalnızca hesap ve oturum tabloları
--   borc_firma  : yalnızca firma kayıtları, satır güvenliği (RLS) altında
-- Sunucu borc_api ile bağlanır; NOINHERIT olduğu için rol seçilmeden hiçbir tabloya erişemez.

do $$ begin
  if not exists (select from pg_roles where rolname = 'borc_oturum') then create role borc_oturum nologin; end if;
  if not exists (select from pg_roles where rolname = 'borc_firma') then create role borc_firma nologin; end if;
  if not exists (select from pg_roles where rolname = 'borc_api') then create role borc_api login noinherit; end if;
end $$;
grant borc_oturum, borc_firma to borc_api;

revoke create on schema public from public;
grant usage on schema public to borc_oturum, borc_firma;

create table firms (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 1 and 120),
  created_at timestamptz not null default now()
);

create table users (
  id uuid primary key default gen_random_uuid(),
  firm_id uuid not null references firms(id),
  email text not null unique check (email = lower(email) and char_length(email) <= 254),
  full_name text not null check (char_length(full_name) between 1 and 120),
  password_hash text not null,
  password_changed_at timestamptz not null default now(),
  created_at timestamptz not null default now()
);

-- E-posta zaten kayıtlıysa da satır açılır: yanıt ve süre farkı hesabın varlığını belli etmesin (HSP-2).
-- Kod onaylanana kadar hesap yoktur; kişi ve firma burada bekler
create table pending_registrations (
  id uuid primary key default gen_random_uuid(),
  email text not null,
  full_name text not null,
  firm_name text not null,
  password_hash text not null,
  code_hash text not null,
  attempts int not null default 0,
  expires_at timestamptz not null,
  used_at timestamptz,
  created_at timestamptz not null default now()
);

create table password_resets (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references users(id), -- hesabı olmayan e-posta için boş
  code_hash text not null,
  attempts int not null default 0,
  expires_at timestamptz not null,
  used_at timestamptz,
  created_at timestamptz not null default now()
);

create table sessions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references users(id),
  firm_id uuid not null references firms(id),
  access_hash text not null unique,
  access_expires_at timestamptz not null,
  refresh_hash text not null unique,
  -- Bir önceki yenileme anahtarı. Yenisi kullanılana kadar kabul edilir (yanıt yolda kaybolmuş olabilir),
  -- kullanıldıktan sonra gelirse çalınmış sayılır (OTR-4).
  previous_refresh_hash text,
  confirmed boolean not null default false,
  device_name text not null,
  ip text,
  created_at timestamptz not null default now(),
  last_used_at timestamptz not null default now(),
  expires_at timestamptz not null,
  revoked_at timestamptz,
  revoke_reason text
);
create index sessions_user_idx on sessions (user_id, created_at desc);
create index sessions_previous_idx on sessions (previous_refresh_hash);

-- Her giriş denemesi. Hesabı olmayan e-posta açık yazılmaz, yalnızca özeti durur.
create table login_events (
  id uuid primary key default gen_random_uuid(),
  email_hash text not null,
  user_id uuid references users(id),
  kind text not null check (kind in ('login', 'register', 'password_reset', 'code_request')),
  outcome text not null check (outcome in ('pending', 'success', 'failed', 'blocked')),
  ip text,
  device_name text not null,
  created_at timestamptz not null default now()
);
create index login_events_email_idx on login_events (email_hash, created_at desc);
create index login_events_user_idx on login_events (user_id, created_at desc);

grant select, insert, update on firms, users, pending_registrations, password_resets, sessions, login_events to borc_oturum;
grant delete on pending_registrations, password_resets to borc_oturum;

-- Bu tablolara başka hiçbir rol (ör. Supabase'in hazır rolleri) erişemesin
do $$ declare t text; begin
  foreach t in array array['firms', 'users', 'pending_registrations', 'password_resets', 'sessions', 'login_events'] loop
    execute format('alter table %I enable row level security', t);
    execute format('create policy oturum on %I for all to borc_oturum using (true) with check (true)', t);
  end loop;
end $$;
